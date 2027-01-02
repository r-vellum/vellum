//! The tiny-skia raster backend (PNG and in-memory RGBA).

use super::fit::{self, Fit};
use super::*;

/// Snap a device coordinate so a stroke of `width` covers whole pixels: an
/// odd-pixel-wide stroke wants its centre on a half-integer, an even one on an
/// integer. Only meaningful for axis-parallel edges.
fn snap_coord(v: f32, width: f32) -> f32 {
    let w = width.round().max(1.0);
    if (w as i32) % 2 == 1 {
        v.floor() + 0.5
    } else {
        v.round()
    }
}

fn skia_cap(c: LineCap) -> tiny_skia::LineCap {
    match c {
        LineCap::Round => tiny_skia::LineCap::Round,
        LineCap::Butt => tiny_skia::LineCap::Butt,
        LineCap::Square => tiny_skia::LineCap::Square,
    }
}

fn skia_join(j: LineJoin) -> tiny_skia::LineJoin {
    match j {
        LineJoin::Round => tiny_skia::LineJoin::Round,
        LineJoin::Mitre => tiny_skia::LineJoin::Miter,
        LineJoin::Bevel => tiny_skia::LineJoin::Bevel,
    }
}

pub(super) fn skia_stroke(s: &StrokeStyle) -> Stroke {
    Stroke {
        width: s.width,
        miter_limit: s.miter,
        line_cap: skia_cap(s.cap),
        line_join: skia_join(s.join),
        dash: if s.dash.is_empty() {
            None
        } else {
            StrokeDash::new(s.dash.clone(), s.phase)
        },
    }
}

fn skia_masktype(k: MaskKind) -> tiny_skia::MaskType {
    match k {
        MaskKind::Alpha => tiny_skia::MaskType::Alpha,
        MaskKind::Luminance => tiny_skia::MaskType::Luminance,
    }
}

// --- range-safe tiny-skia calls ----------------------------------------------
//
// Every path the backend draws goes through these, so geometry far beyond the
// page is cut to it before tiny-skia sees it, and geometry beyond the PDF
// coordinate cap is skipped as PDF skips it (see `fit`). In range, each is
// exactly the tiny-skia call it wraps.

fn fill_fit(
    pm: &mut Pixmap,
    path: &Path,
    paint: &Paint,
    rule: FillRule,
    t: Transform,
    mask: Option<&Mask>,
) {
    if fit::beyond_cap(path, t) {
        return;
    }
    let (w, h) = fit::dims(pm);
    match fit::fit_fill(path, t, w, h) {
        Fit::Keep(p) => pm.fill_path(p, paint, rule, t, mask),
        Fit::Clipped(dev) => {
            // Device-px geometry: move the shader to device space too, which is
            // what tiny-skia does itself under a non-identity transform.
            let mut paint = paint.clone();
            paint.shader.transform(t);
            pm.fill_path(&dev, &paint, rule, Transform::identity(), mask);
        }
        Fit::Outline | Fit::Skip => {}
    }
}

/// How far (device px) a pen reaches from its centreline under `t`, with room
/// for a mitre or square cap and a pixel of anti-aliasing.
pub(super) fn pen_reach(sk: &Stroke, t: &Transform) -> f64 {
    // The largest singular value of the linear part: the most `t` stretches
    // any direction, so a skewed pen is covered too.
    let (a, b, c, d) = (t.sx as f64, t.ky as f64, t.kx as f64, t.sy as f64);
    let sq = a * a + b * b + c * c + d * d;
    let det = a * d - b * c;
    let scale = (0.5 * (sq + (sq * sq - 4.0 * det * det).max(0.0).sqrt())).sqrt();
    let mut k: f64 = 1.0;
    if matches!(
        sk.line_join,
        tiny_skia::LineJoin::Miter | tiny_skia::LineJoin::MiterClip
    ) {
        k = k.max(sk.miter_limit as f64);
    }
    if matches!(sk.line_cap, tiny_skia::LineCap::Square) {
        k = k.max(std::f64::consts::SQRT_2);
    }
    sk.width as f64 * 0.5 * scale * k + 2.0
}

/// Stroke `path`. `dash` is the stroke's dash pattern and phase as given (so
/// a fitted dashed stroke can keep its phase); `None` for a solid stroke.
fn stroke_fit(
    pm: &mut Pixmap,
    path: &Path,
    paint: &Paint,
    sk: &Stroke,
    t: Transform,
    mask: Option<&Mask>,
    dash: Option<(&[f32], f32)>,
) {
    if fit::beyond_cap(path, t) {
        return;
    }
    let reach = pen_reach(sk, &t);
    let (w, h) = fit::dims(pm);
    if let Some((intervals, phase)) = dash.filter(|_| sk.dash.is_some()) {
        match fit::fit_dashed(path, t, reach, w, h, intervals, phase) {
            fit::DashFit::Keep(p) => pm.stroke_path(p, paint, sk, t, mask),
            fit::DashFit::Runs(runs) => {
                for (run, offset) in runs {
                    let mut sk = sk.clone();
                    sk.dash = StrokeDash::new(intervals.to_vec(), offset);
                    pm.stroke_path(&run, paint, &sk, t, mask);
                }
            }
            fit::DashFit::Outline => stroke_outline(pm, path, paint, sk, t, mask),
            fit::DashFit::Skip => {}
        }
        return;
    }
    match fit::fit_stroke(path, t, reach, w, h) {
        Fit::Keep(p) => pm.stroke_path(p, paint, sk, t, mask),
        Fit::Clipped(local) => pm.stroke_path(&local, paint, sk, t, mask),
        Fit::Outline => stroke_outline(pm, path, paint, sk, t, mask),
        Fit::Skip => {}
    }
}

/// A stroke whose pen alone reaches past the safe range: stroked to its
/// outline as tiny-skia would (dashed first, at the same resolution scale),
/// and the outline filled through [`fill_fit`].
fn stroke_outline(
    pm: &mut Pixmap,
    path: &Path,
    paint: &Paint,
    sk: &Stroke,
    t: Transform,
    mask: Option<&Mask>,
) {
    let res = tiny_skia::PathStroker::compute_resolution_scale(&t);
    let dashed = match &sk.dash {
        Some(d) => match path.dash(d, res) {
            Some(p) => Some(p),
            None => return,
        },
        None => None,
    };
    let solid = Stroke {
        dash: None,
        ..sk.clone()
    };
    if let Some(outline) = dashed.as_ref().unwrap_or(path).stroke(&solid, res) {
        fill_fit(pm, &outline, paint, FillRule::Winding, t, mask);
    }
}

/// Intersect a clip mask with `path`. Geometry that cannot be drawn at all
/// (not finite) clips everything away, as tiny-skia's own failed fill does.
fn intersect_fit(m: &mut Mask, path: &Path, rule: FillRule, t: Transform) {
    match fit::fitted_fill(path, t, m.width(), m.height()) {
        Some((p, t)) => m.intersect_path(&p, rule, true, t),
        None => m.clear(),
    }
}

/// `draw_pixmap(0, 0, src, ..)` under `t`. Out of range, the same pattern fill
/// tiny-skia would do, over the image rect cut to the page.
fn draw_pixmap_fit(
    pm: &mut Pixmap,
    src: &Pixmap,
    ppaint: &tiny_skia::PixmapPaint,
    t: Transform,
    mask: Option<&Mask>,
) {
    let (w, h) = fit::dims(pm);
    let Some(rect) = rect_path(0.0, 0.0, src.width() as f64, src.height() as f64) else {
        return;
    };
    if fit::beyond_cap(&rect, t) {
        return;
    }
    match fit::fit_fill(&rect, t, w, h) {
        Fit::Keep(_) => pm.draw_pixmap(0, 0, src.as_ref(), ppaint, t, mask),
        Fit::Clipped(dev) => {
            let mut paint = Paint {
                shader: tiny_skia::Pattern::new(
                    src.as_ref(),
                    tiny_skia::SpreadMode::Pad,
                    ppaint.quality,
                    ppaint.opacity,
                    Transform::identity(),
                ),
                blend_mode: ppaint.blend_mode,
                anti_alias: false,
                ..Paint::default()
            };
            paint.shader.transform(t);
            pm.fill_path(&dev, &paint, FillRule::Winding, Transform::identity(), mask);
        }
        Fit::Outline | Fit::Skip => {}
    }
}

// --- shared geometry helpers ------------------------------------------------

/// Sub-pixel placement steps per axis for the stroked-circle sprite:
/// each sprite is rasterised at one of `SPRITE_PHASES^2` fractional offsets, so a
/// blit lands within `1 / (2 * SPRITE_PHASES)` px (1/32) of the exact centre.
const SPRITE_PHASES: i64 = 16;

/// An AA circle of radius `r` (device px), drawn exactly as the per-element path
/// draws one (the solid fill, then the solid undashed stroke over it, either one
/// optional), into a square sprite whose centre sits at `(c0 + fx, c0 + fy)`.
/// Compositing the sprite source-over equals the two draws (source-over is
/// associative).
fn phased_circle_sprite(
    r: f64,
    fill: Option<Rgba>,
    stroke: Option<(Rgba, &StrokeStyle)>,
    dim: u32,
    c0: f64,
    fx: f64,
    fy: f64,
) -> Option<Pixmap> {
    let mut pm = Pixmap::new(dim, dim)?;
    let mut pb = PathBuilder::new();
    pb.push_circle((c0 + fx) as f32, (c0 + fy) as f32, r as f32);
    let path = pb.finish()?;
    if let Some(fc) = fill {
        let mut paint = Paint::default();
        paint.set_color(fc.to_skia());
        paint.anti_alias = true;
        pm.fill_path(
            &path,
            &paint,
            FillRule::Winding,
            Transform::identity(),
            None,
        );
    }
    if let Some((color, st)) = stroke {
        let mut paint = Paint::default();
        paint.set_color(color.to_skia());
        paint.anti_alias = true;
        pm.stroke_path(&path, &paint, &skia_stroke(st), Transform::identity(), None);
    }
    Some(pm)
}

/// `a * b / 255`, rounded, for 8-bit channels.
#[inline]
fn mul255(a: u32, b: u32) -> u32 {
    let t = a * b + 128;
    (t + (t >> 8)) >> 8
}

/// The smallest rectangle of `src` holding every pixel with non-zero alpha,
/// as `(x0, y0, x1, y1)` (end-exclusive), or `None` for a fully transparent
/// pixmap. An anti-aliased disc sprite keeps a transparent border for its
/// sub-pixel phases; blitting only this rectangle skips it.
fn opaque_span(src: &Pixmap) -> Option<(u32, u32, u32, u32)> {
    let w = src.width() as usize;
    let (mut x0, mut y0, mut x1, mut y1) = (usize::MAX, usize::MAX, 0, 0);
    for (py, row) in src.data().chunks_exact(w * 4).enumerate() {
        for (px, p) in row.as_chunks::<4>().0.iter().enumerate() {
            if p[3] != 0 {
                x0 = x0.min(px);
                x1 = x1.max(px + 1);
                y0 = y0.min(py);
                y1 = y1.max(py + 1);
            }
        }
    }
    (x0 < x1).then_some((x0 as u32, y0 as u32, x1 as u32, y1 as u32))
}

/// Source-over of one premultiplied pixel `s` (alpha `sa`) onto `d`.
#[inline]
fn over_px(d: &mut [u8], sr: u32, sg: u32, sb: u32, sa: u32) {
    let inv = 255 - sa;
    d[0] = (sr + mul255(d[0] as u32, inv)).min(255) as u8;
    d[1] = (sg + mul255(d[1] as u32, inv)).min(255) as u8;
    d[2] = (sb + mul255(d[2] as u32, inv)).min(255) as u8;
    d[3] = (sa + mul255(d[3] as u32, inv)).min(255) as u8;
}

/// Source-over blit of the premultiplied `src` onto `dst` with its top-left at
/// the integer pixel `(x, y)`, coverage scaled by the page-sized `mask` when
/// given. Only the `span` rectangle of `src` (from [`opaque_span`]) is read;
/// the pixels outside it are transparent and would leave `dst` unchanged.
///
/// A plain byte loop: tiny-skia's `draw_pixmap` runs its general (shader +
/// high-precision) pipeline per call, which dominated stamping 1e5+ small
/// sprites. It walks row slices so the inner loop needs no bounds checks,
/// and copies an opaque source pixel outright: over full alpha the blend
/// leaves exactly the source.
fn blit_over(
    dst: &mut Pixmap,
    x: i32,
    y: i32,
    src: &Pixmap,
    span: (u32, u32, u32, u32),
    mask: Option<&Mask>,
) {
    let (dw, dh) = (dst.width() as i32, dst.height() as i32);
    let sw = src.width() as i32;
    let (sx0, sy0, sx1, sy1) = (span.0 as i32, span.1 as i32, span.2 as i32, span.3 as i32);
    // Saturating: a sprite placed near i32::MAX must clip away, not wrap
    // onto the page.
    let x0 = x.saturating_add(sx0).max(0);
    let y0 = y.saturating_add(sy0).max(0);
    let x1 = x.saturating_add(sx1).min(dw);
    let y1 = y.saturating_add(sy1).min(dh);
    if x0 >= x1 || y0 >= y1 {
        return;
    }
    let cols = (x1 - x0) as usize;
    let sd = src.data();
    let md = mask.map(|m| m.data());
    let dd = dst.data_mut();
    for py in y0..y1 {
        let si = (((py - y) * sw + (x0 - x)) * 4) as usize;
        let di = ((py * dw + x0) * 4) as usize;
        let srow = &sd[si..si + cols * 4];
        let drow = &mut dd[di..di + cols * 4];
        match md {
            None => {
                for (s, d) in srow
                    .as_chunks::<4>()
                    .0
                    .iter()
                    .zip(drow.as_chunks_mut::<4>().0)
                {
                    match s[3] {
                        0 => {}
                        255 => *d = *s,
                        sa => over_px(d, s[0] as u32, s[1] as u32, s[2] as u32, sa as u32),
                    }
                }
            }
            Some(md) => {
                let mi = (py * dw + x0) as usize;
                let mrow = &md[mi..mi + cols];
                for ((s, d), &m) in srow
                    .as_chunks::<4>()
                    .0
                    .iter()
                    .zip(drow.as_chunks_mut::<4>().0)
                    .zip(mrow)
                {
                    let sa = s[3] as u32;
                    if sa == 0 || m == 0 {
                        continue;
                    }
                    if m == 255 {
                        if sa == 255 {
                            *d = *s;
                        } else {
                            over_px(d, s[0] as u32, s[1] as u32, s[2] as u32, sa);
                        }
                    } else {
                        let m = m as u32;
                        over_px(
                            d,
                            mul255(s[0] as u32, m),
                            mul255(s[1] as u32, m),
                            mul255(s[2] as u32, m),
                            mul255(sa, m),
                        );
                    }
                }
            }
        }
    }
}

/// The tile -> local-px transform: scale the `tw` x `th` tile into a `w` x `h`
/// cell centred at `(x, y)`. The backend's draw transform then maps local->device.
fn pattern_transform(tw: u32, th: u32, x: f64, y: f64, w: f64, h: f64) -> Transform {
    Transform::from_row(
        (w / tw as f64) as f32,
        0.0,
        0.0,
        (h / th as f64) as f32,
        (x - w / 2.0) as f32,
        (y - h / 2.0) as f32,
    )
}

/// A fully-visible (all-255) page-sized mask, the starting point for clipping.
fn page_mask(w: u32, h: u32) -> Mask {
    let mut m = Mask::new(w, h).expect("non-zero mask dimensions");
    if let Some(p) = rect_path(0.0, 0.0, w as f64, h as f64) {
        m.fill_path(&p, FillRule::Winding, true, Transform::identity());
    }
    m
}

// --- raster backend ---------------------------------------------------------

pub struct RasterBackend {
    /// A stack of draw targets: `targets[0]` is the page; `begin_group` pushes an
    /// isolated layer that drawing then targets until `end_group` composites it.
    targets: Vec<Pixmap>,
    /// Per-open-group mask, opacity, and blend mode (parallel to the layer stack
    /// above the page); applied when the group closes.
    group_masks: Vec<Option<MaskLayer>>,
    group_alpha: Vec<f32>,
    group_blend: Vec<BlendKind>,
    group_effect: Vec<GroupEffect>,
    /// Per open group, whether it is a plain (effect-free) group: no mask,
    /// full opacity, normal blend, no effect. A plain group is not isolated:
    /// its content draws straight onto the current target, as the
    /// SVG and PDF backends draw it, and as SVG/CSS compositing treats a group
    /// that has no opacity, mask, filter or blend mode. Only the non-plain
    /// groups push a layer (and an entry on the stacks above).
    group_plain: Vec<bool>,
    /// Bounded LRU of compiled clip masks (most-recent first). tiny-skia requires
    /// a clip `Mask` to match the target pixmap size, so each entry is page-sized
    /// and cannot be shrunk to a bounding box; instead we cap how many stay
    /// resident. Primitives sharing a clip are drawn contiguously, so a small
    /// cache captures essentially all reuse while keeping memory bounded on pages
    /// with very many distinct clips or deep clip trees.
    clip_cache: Vec<(usize, Option<Rc<Mask>>)>,
    w: u32,
    h: u32,
    /// Glyph-bitmap fast path enabled? Set only on the page backend (never on
    /// mask/measurement backends — a colour-baked sprite would corrupt what a
    /// luminance mask reads). See `draw_text`.
    bitmap_text: bool,
    /// Anti-aliasing for the primitive being drawn, set by the scene walk from
    /// the node's folded gpar before each draw (see `RenderBackend::set_antialias`).
    antialias: bool,
}

/// Max page-sized clip masks kept resident at once (see `clip_cache`).
const CLIP_CACHE_CAP: usize = 8;

/// Most segments stroked as one path on the raster fast path. Long enough that a
/// contour or a typical line is a single run (and so identical to the combined
/// stroke), short enough that a run of a page-spanning scribble stays local.
const STROKE_RUN: usize = 256;

/// Stroke a polyline (user-space vertices) as one round-capped, round-joined
/// path per [`STROKE_RUN`] segments.
///
/// Adjacent runs share a vertex, and each draws a round cap there. Inside the
/// cap both are fully covered, which blends idempotently, but the antialiased
/// pixels on the cap's rim are blended twice and come out darker: a faint bead at
/// every joint. So before drawing, keep the pixels in a small box around each
/// joint; after drawing, put them back and stroke every segment near the joint
/// over them as one path, which is what the combined stroke draws there. Outside
/// those boxes the result is exactly the runs; inside, exactly one stroke.
fn stroke_polyline(
    target: &mut Pixmap,
    pts: &[(f32, f32)],
    paint: &Paint,
    sk: &Stroke,
    transform: Transform,
    mask: Option<&Mask>,
) {
    let nseg = pts.len().saturating_sub(1);
    if nseg == 0 {
        return;
    }
    let stroke_range = |target: &mut Pixmap, a: usize, b: usize| {
        let mut pb = PathBuilder::new();
        pb.move_to(pts[a].0, pts[a].1);
        for &(x, y) in &pts[a + 1..=b] {
            pb.line_to(x, y);
        }
        if let Some(p) = pb.finish() {
            stroke_fit(target, &p, paint, sk, transform, mask, None);
        }
    };
    if nseg <= STROKE_RUN {
        stroke_range(target, 0, nseg);
        return;
    }

    // Device-space geometry: the vertices, and a half-width that bounds the
    // stroke under any scale or skew in `transform`.
    let dev: Vec<(f32, f32)> = pts
        .iter()
        .map(|&(x, y)| {
            let mut p = tiny_skia::Point::from_xy(x, y);
            transform.map_point(&mut p);
            (p.x, p.y)
        })
        .collect();
    let scale = (transform.sx.hypot(transform.ky)).max(transform.kx.hypot(transform.sy));
    let half_w = sk.width * scale * 0.5;
    // Every doubly blended pixel lies within a cap radius plus its antialiasing
    // of the joint vertex.
    let reach = half_w + 2.0;
    let (pw, ph) = (target.width() as i32, target.height() as i32);
    struct Joint {
        v: (f32, f32),
        x0: i32,
        y0: i32,
        w: u32,
        h: u32,
        saved: Vec<u8>,
    }
    let stride = pw as usize * 4;
    let mut joints: Vec<Joint> = Vec::new();
    let mut k = STROKE_RUN;
    while k < nseg {
        let v = dev[k];
        let x0 = ((v.0 - reach).floor() as i32).max(0);
        let y0 = ((v.1 - reach).floor() as i32).max(0);
        let x1 = ((v.0 + reach).ceil() as i32).min(pw);
        let y1 = ((v.1 + reach).ceil() as i32).min(ph);
        if v.0.is_finite() && v.1.is_finite() && x1 > x0 && y1 > y0 {
            let (w, h) = ((x1 - x0) as u32, (y1 - y0) as u32);
            let mut saved = Vec::with_capacity(w as usize * h as usize * 4);
            let data = target.data();
            for row in y0..y1 {
                let at = row as usize * stride + x0 as usize * 4;
                saved.extend_from_slice(&data[at..at + w as usize * 4]);
            }
            joints.push(Joint {
                v,
                x0,
                y0,
                w,
                h,
                saved,
            });
        }
        k += STROKE_RUN;
    }

    let mut a = 0;
    while a < nseg {
        let b = (a + STROKE_RUN).min(nseg);
        stroke_range(target, a, b);
        a = b;
    }

    // A segment can touch a joint's box if it passes within the box's corner
    // radius plus the stroke's half-width (and a pixel of antialiasing).
    let near = reach * std::f32::consts::SQRT_2 + half_w + 1.5;
    for j in joints {
        let Some(mut scratch) = Pixmap::new(j.w, j.h) else {
            continue;
        };
        scratch.data_mut().copy_from_slice(&j.saved);
        // Every segment near the joint, grouped into consecutive pieces. A far
        // part of the polyline crossing the box is included too, so restoring
        // the box cannot erase it.
        let mut pb = PathBuilder::new();
        let mut open = false;
        for i in 0..nseg {
            if seg_dist(j.v, dev[i], dev[i + 1]) <= near {
                if !open {
                    pb.move_to(pts[i].0, pts[i].1);
                    open = true;
                }
                pb.line_to(pts[i + 1].0, pts[i + 1].1);
            } else {
                open = false;
            }
        }
        let Some(local) = pb.finish() else {
            continue;
        };
        let local_mask = mask.and_then(|m| {
            let mut lm = Mask::new(j.w, j.h)?;
            let mw = m.width() as usize;
            for row in 0..j.h as usize {
                let src = (j.y0 as usize + row) * mw + j.x0 as usize;
                lm.data_mut()[row * j.w as usize..(row + 1) * j.w as usize]
                    .copy_from_slice(&m.data()[src..src + j.w as usize]);
            }
            Some(lm)
        });
        let t = transform.post_translate(-(j.x0 as f32), -(j.y0 as f32));
        stroke_fit(
            &mut scratch,
            &local,
            paint,
            sk,
            t,
            local_mask.as_ref(),
            None,
        );
        let data = target.data_mut();
        let row_len = j.w as usize * 4;
        for row in 0..j.h as usize {
            let at = (j.y0 as usize + row) * stride + j.x0 as usize * 4;
            data[at..at + row_len]
                .copy_from_slice(&scratch.data()[row * row_len..(row + 1) * row_len]);
        }
    }
}

/// Distance from `p` to the segment `a`-`b` (device px).
fn seg_dist(p: (f32, f32), a: (f32, f32), b: (f32, f32)) -> f32 {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len2 = dx * dx + dy * dy;
    let t = if len2 > 0.0 {
        (((p.0 - a.0) * dx + (p.1 - a.1) * dy) / len2).clamp(0.0, 1.0)
    } else {
        0.0
    };
    (p.0 - a.0 - t * dx).hypot(p.1 - a.1 - t * dy)
}

impl RasterBackend {
    pub fn new(w: u32, h: u32, bg: Rgba) -> Self {
        // Clamp to >=1 so a 0-sized target can't panic here (page dimensions are
        // already validated to >=1 by px_dim; this guards the constructor directly
        // and keeps the stored w/h — reused for every group/subraster layer and
        // clip mask below — non-zero). A valid render is unaffected.
        let (w, h) = (w.max(1), h.max(1));
        let mut pm = Pixmap::new(w, h).expect("non-zero pixmap dimensions");
        // `Pixmap::new` is already zeroed (transparent); only paint a non-empty
        // background. This skips a full-page write for every rasterized mask,
        // whose backdrop is always transparent.
        if bg.a != 0 {
            pm.fill(bg.to_skia());
        }
        RasterBackend {
            targets: vec![pm],
            group_masks: Vec::new(),
            group_alpha: Vec::new(),
            group_effect: Vec::new(),
            group_blend: Vec::new(),
            group_plain: Vec::new(),
            clip_cache: Vec::new(),
            w,
            h,
            bitmap_text: false,
            antialias: true,
        }
    }

    /// Enable the glyph-bitmap fast path for this backend (page backend only).
    pub fn set_bitmap_text(&mut self, on: bool) {
        self.bitmap_text = on;
    }

    /// The page as drawn so far (outside any open group).
    pub fn page(&self) -> &Pixmap {
        &self.targets[0]
    }

    pub fn into_pixmap(mut self) -> Pixmap {
        // Balanced groups leave only the page; if not, the base is still first.
        self.targets.swap_remove(0)
    }

    fn target(&mut self) -> &mut Pixmap {
        self.targets.last_mut().expect("at least the page target")
    }

    fn mask_for(&mut self, clip: &Clip) -> Option<Rc<Mask>> {
        if clip.shapes.is_empty() {
            return None;
        }
        if let Some(pos) = self.clip_cache.iter().position(|(id, _)| *id == clip.id) {
            // Cache hit: promote to most-recent and return.
            let entry = self.clip_cache.remove(pos);
            let val = entry.1.clone();
            self.clip_cache.insert(0, entry);
            return val;
        }
        let mut m = page_mask(self.w, self.h);
        for shape in clip.shapes {
            match shape {
                ClipShape::Rect { w, h, transform } => match rect_path(0.0, 0.0, *w, *h) {
                    Some(rect) => intersect_fit(&mut m, &rect, FillRule::Winding, *transform),
                    None => m.clear(),
                },
                ClipShape::Path {
                    path,
                    evenodd,
                    transform,
                } => {
                    let rule = if *evenodd {
                        FillRule::EvenOdd
                    } else {
                        FillRule::Winding
                    };
                    intersect_fit(&mut m, path, rule, *transform);
                }
            }
        }
        let m = Some(Rc::new(m));
        // Insert most-recent-first; evicting the oldest keeps memory bounded. An
        // evicted mask still in use survives via the Rc the caller already holds.
        self.clip_cache.insert(0, (clip.id, m.clone()));
        self.clip_cache.truncate(CLIP_CACHE_CAP);
        m
    }
}

fn solid_paint(color: Rgba, aa: bool) -> Paint<'static> {
    let mut paint = Paint::default();
    paint.set_color(color.to_skia());
    paint.anti_alias = aa;
    paint
}

fn skia_spread(extend: Extend) -> tiny_skia::SpreadMode {
    match extend {
        Extend::Pad => tiny_skia::SpreadMode::Pad,
        Extend::Repeat => tiny_skia::SpreadMode::Repeat,
        Extend::Reflect => tiny_skia::SpreadMode::Reflect,
    }
}

fn skia_stops(stops: &[Stop]) -> Vec<tiny_skia::GradientStop> {
    stops
        .iter()
        .map(|s| tiny_skia::GradientStop::new(s.offset, s.color.to_skia()))
        .collect()
}

/// Build a tiny-skia paint for a resolved fill. Gradient geometry is in local px
/// with an identity gradient transform; `fill_path`'s ctm maps it like the path.
/// Run `f` with the tiny-skia paint for `paint`, including a tiled pattern,
/// whose shader borrows a tile `Pixmap` and so cannot come out of `paint_for`.
/// `None` when the paint has nothing to draw (a hatch, a degenerate tile).
fn with_paint<R>(paint: &ResolvedPaint, aa: bool, f: impl FnOnce(&Paint) -> R) -> Option<R> {
    if let ResolvedPaint::Pattern {
        tile,
        tw,
        th,
        x,
        y,
        w,
        h,
        extend,
        opacity,
    } = paint
    {
        let pm = pixmap_from_straight(tile, *tw, *th)?;
        let t = pattern_transform(*tw, *th, *x, *y, *w, *h);
        let p = Paint {
            shader: tiny_skia::Pattern::new(
                pm.as_ref(),
                skia_spread(*extend),
                FilterQuality::Bilinear,
                *opacity,
                t,
            ),
            anti_alias: aa,
            ..Paint::default()
        };
        return Some(f(&p));
    }
    paint_for(paint, aa).map(|p| f(&p))
}

fn paint_for(paint: &ResolvedPaint, aa: bool) -> Option<Paint<'static>> {
    let shader = match paint {
        ResolvedPaint::Solid(c) => return Some(solid_paint(*c, aa)),
        ResolvedPaint::Linear {
            x1,
            y1,
            x2,
            y2,
            stops,
            extend,
        } => tiny_skia::LinearGradient::new(
            tiny_skia::Point::from_xy(*x1 as f32, *y1 as f32),
            tiny_skia::Point::from_xy(*x2 as f32, *y2 as f32),
            skia_stops(stops),
            skia_spread(*extend),
            Transform::identity(),
        ),
        ResolvedPaint::Radial {
            cx,
            cy,
            r,
            fx,
            fy,
            fr,
            stops,
            extend,
        } => tiny_skia::RadialGradient::new(
            // tiny-skia 0.12: new(start_point, start_radius, end_point, end_radius, …).
            // The focal circle `(fx, fy, fr)` is the start (stop offset 0); the outer
            // circle `(cx, cy, r)` is the end (offset 1). A concentric gradient has
            // `fr = 0` and `(fx, fy) == (cx, cy)`.
            tiny_skia::Point::from_xy(*fx as f32, *fy as f32),
            *fr as f32,
            tiny_skia::Point::from_xy(*cx as f32, *cy as f32),
            *r as f32,
            skia_stops(stops),
            skia_spread(*extend),
            Transform::identity(),
        ),
        // Patterns borrow a Pixmap and are handled inline in RasterBackend::fill_path;
        // a hatch is expanded to stroked spans by the walk before it gets here.
        ResolvedPaint::Pattern { .. } | ResolvedPaint::Hatch { .. } => return None,
    }?;
    Some(Paint {
        shader,
        anti_alias: aa,
        ..Paint::default()
    })
}

/// The fewest circles a batch needs before they are stamped from sprites:
/// below it, rasterising the sprites costs more than it saves.
const SPRITE_MIN: usize = 10_000;
/// The largest sprite radius (device px); it only guards against absurd
/// per-blit areas.
const SPRITE_MAX_R: f64 = 64.0;
/// The most distinct (fill, stroke) pairs one batch is stamped with; each
/// takes up to `SPRITE_PHASES^2` sprites.
const SPRITE_MAX_PAINTS: usize = 64;
/// The most bytes one batch's sprites may take if every paint is drawn at
/// every phase (`paints * SPRITE_PHASES^2 * dim^2 * 4`); a batch over it is
/// drawn without sprites. 32 MiB holds the sprites of any one-colour cloud up
/// to `SPRITE_MAX_R` with a stroke up to 48 px wide (18 MiB at the radius
/// cap with a 1 px stroke), so a plain cloud is stamped as it always was,
/// while a styled batch is bounded: 64 paints fit up to a radius of about
/// 8 px, 5 paints up to about 37 px. Above that the sprites cost more memory
/// than their speed is worth; unbounded, 64 paints at a 60 px radius would
/// take about 1 GB.
const SPRITE_BUDGET: usize = 32 << 20;

/// Whether a stroke can be baked into a circle sprite: solid and undashed.
fn sprite_pen(st: &StrokeStyle) -> bool {
    st.width > 0.0 && st.paint.is_none() && st.dash.is_empty()
}

impl RasterBackend {
    /// Stamp a large cloud of equal-radius circles from sprites: element `i`
    /// is painted with `paints[paint_of(i)]`, a solid fill and/or a solid
    /// stroke drawn with `style` (`None` when no element is stroked). Returns
    /// `false`, having drawn nothing, when the batch doesn't qualify.
    ///
    /// The circle is rasterised once per paint and sub-pixel phase, exactly
    /// as the per-element path draws it, and blitted in element order, so
    /// each mark lands within 1/32 px of where the exact path would put it,
    /// for stroked and fill-only marks alike (a whole-pixel-snapped sprite
    /// drawn with `draw_pixmap` would be up to half a pixel off).
    ///
    /// Measured: the sprite blit beats both alternatives across the
    /// whole tested radius range — per-element circle fills (~1.2x slower at
    /// r=24px) and a single combined-path fill of all discs (much slower:
    /// 3e5 discs in one rasterizer sweep is ~2.7x slower than the sprite).
    /// So the sprite is kept for all uniform small-to-large markers;
    /// SPRITE_MAX_R only guards against absurd per-blit areas. For huge
    /// overplotted clouds use vl_datashade() instead.
    #[allow(clippy::too_many_arguments)]
    fn sprite_circles(
        &mut self,
        cx: &[f64],
        cy: &[f64],
        r: &[f64],
        paints: &[(Option<Rgba>, Option<Rgba>)],
        paint_of: impl Fn(usize) -> usize,
        style: Option<&StrokeStyle>,
        transform: Transform,
        clip: &Clip,
    ) -> bool {
        // The fixed-radius sprite is placed at the mapped centre, so it is exact
        // only when the CTM's linear part preserves length — a rotation/reflection
        // at unit scale keeps a circle the same-radius circle (viewport transforms
        // are isometries by invariant, enforced by a debug_assert in resolve_one).
        // A non-unit scale would need a resized sprite, so verify at runtime and
        // fall back to per-element fills (which apply the full CTM) otherwise —
        // keeping raster identical to SVG/PDF even if the invariant is ever broken.
        // The sprite is antialiased, so with antialiasing off the per-element path
        // draws instead.
        let m = &transform;
        let unit_scale = (m.sx * m.sx + m.ky * m.ky - 1.0).abs() < 1e-6
            && (m.kx * m.kx + m.sy * m.sy - 1.0).abs() < 1e-6
            && (m.sx * m.kx + m.ky * m.sy).abs() < 1e-6;
        let n = cx.len().min(cy.len()).min(r.len());
        let uniform = n >= SPRITE_MIN
            && unit_scale
            && self.antialias
            && r[0] > 0.0
            && r[0] <= SPRITE_MAX_R
            && r[..n].iter().all(|&v| (v - r[0]).abs() < 1e-9);
        if !uniform {
            return false;
        }
        let phases = (SPRITE_PHASES * SPRITE_PHASES) as usize;
        // Per paint: the sprite size and centre, and its phase sprites, made
        // on first use.
        let geometry: Vec<(u32, f64)> = paints
            .iter()
            .map(|(_, sc)| {
                let pen = sc.and(style).map_or(0.0, |st| st.width as f64 / 2.0);
                let dim = ((r[0] + pen + 2.0) * 2.0).ceil() as u32;
                (dim, (dim / 2) as f64)
            })
            .collect();
        let bytes: usize = geometry
            .iter()
            .map(|&(dim, _)| phases * (dim as usize).pow(2) * 4)
            .sum();
        if bytes > SPRITE_BUDGET {
            return false;
        }
        // Each phase sprite with the rectangle of it that holds any ink; a
        // sprite with none is `None` and draws nothing.
        type Sprite = Option<(Pixmap, (u32, u32, u32, u32))>;
        let mut sprites: Vec<Option<Sprite>> = vec![None; phases * paints.len()];
        let mask = self.mask_for(clip);
        let target = self.targets.last_mut().expect("at least the page target");
        let (tw, th) = (target.width() as i64, target.height() as i64);
        let p = SPRITE_PHASES as f64;
        for i in 0..n {
            if !cx[i].is_finite() || !cy[i].is_finite() {
                continue;
            }
            let k = paint_of(i);
            let (fc, sc) = paints[k];
            if fc.is_none() && sc.is_none() {
                continue;
            }
            let (dim, c0) = geometry[k];
            let dx =
                transform.sx as f64 * cx[i] + transform.kx as f64 * cy[i] + transform.tx as f64;
            let dy =
                transform.ky as f64 * cx[i] + transform.sy as f64 * cy[i] + transform.ty as f64;
            let qx = ((dx - c0) * p).round() as i64;
            let qy = ((dy - c0) * p).round() as i64;
            let (ix, px) = (qx.div_euclid(SPRITE_PHASES), qx.rem_euclid(SPRITE_PHASES));
            let (iy, py) = (qy.div_euclid(SPRITE_PHASES), qy.rem_euclid(SPRITE_PHASES));
            // A sprite that cannot touch the page is skipped before the
            // position is narrowed to i32, so a far-off point never wraps
            // onto the page.
            let d = dim as i64;
            if ix + d <= 0 || iy + d <= 0 || ix >= tw || iy >= th {
                continue;
            }
            let (Ok(ix), Ok(iy)) = (i32::try_from(ix), i32::try_from(iy)) else {
                continue;
            };
            let slot = k * phases + (py * SPRITE_PHASES + px) as usize;
            if sprites[slot].is_none() {
                let pen = sc.zip(style);
                let sp = phased_circle_sprite(r[0], fc, pen, dim, c0, px as f64 / p, py as f64 / p);
                sprites[slot] = Some(sp.and_then(|sp| opaque_span(&sp).map(|span| (sp, span))));
            }
            if let Some(Some((sp, span))) = &sprites[slot] {
                blit_over(target, ix, iy, sp, *span, mask.as_deref());
            }
        }
        true
    }
}

impl RenderBackend for RasterBackend {
    fn set_antialias(&mut self, on: bool) {
        self.antialias = on;
    }

    fn far_window(&self, transform: Transform) -> FarWin {
        let (w, h) = fit::dims(self.targets.last().expect("at least the page target"));
        FarWin::for_page(transform, w, h)
    }
    fn fill_path(
        &mut self,
        path: &Path,
        transform: Transform,
        paint: &ResolvedPaint,
        rule: FillRule,
        clip: &Clip,
    ) {
        let mask = self.mask_for(clip);
        let aa = self.antialias;
        with_paint(paint, aa, |p| {
            fill_fit(self.target(), path, p, rule, transform, mask.as_deref())
        });
    }

    fn stroke_path(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        if stroke.width <= 0.0 {
            return;
        }
        let mask = self.mask_for(clip);
        let sk = skia_stroke(stroke);
        let dash = (!stroke.dash.is_empty()).then_some((stroke.dash.as_slice(), stroke.phase));
        // A gradient/pattern stroke is the same shader a fill would use, applied
        // to the stroked region instead of the enclosed one.
        match &stroke.paint {
            Some(paint) => {
                with_paint(paint, self.antialias, |p| {
                    stroke_fit(
                        self.target(),
                        path,
                        p,
                        &sk,
                        transform,
                        mask.as_deref(),
                        dash,
                    )
                });
            }
            None => {
                let p = solid_paint(color, self.antialias);
                stroke_fit(
                    self.target(),
                    path,
                    &p,
                    &sk,
                    transform,
                    mask.as_deref(),
                    dash,
                );
            }
        }
    }

    fn stroke_lines(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        if stroke.width <= 0.0 {
            return;
        }
        // Fast path for grid's default line style: opaque, solid (no dash), round
        // cap + round join. Stroke each subpath on its own, in runs of at most
        // `RUN` segments. The combined winding-fill pays O(active_edges x height):
        // for a self-intersecting polyline (many outline edges crossing every
        // scanline) or a page-spanning batch of disjoint segments that is the
        // dominant cost, and a short run touches only its own few scanlines.
        //
        // Runs rather than single segments: drawing an overlap twice is only
        // idempotent where coverage is full. An antialiased edge pixel blended
        // twice comes out darker, so stroking every segment separately put a dark
        // bead on each vertex, and a densely sampled thin line (a contour, a
        // smooth curve) looked stippled next to the same line in SVG or PDF. A
        // run is one stroke, so its interior vertices match the combined stroke
        // exactly. Where two runs of a very long polyline meet, both draw a round
        // cap on the shared vertex, which would bead the joint just the same; the
        // joints are redrawn once from a combined stroke (see `stroke_polyline`).
        let fast = color.a == 255
            && stroke.paint.is_none() // a shader must see the whole path at once
            && stroke.dash.is_empty()
            && matches!(stroke.cap, LineCap::Round)
            && matches!(stroke.join, LineJoin::Round);
        if !fast {
            self.stroke_path(path, transform, color, stroke, clip);
            return;
        }
        let mask = self.mask_for(clip);
        let sk = skia_stroke(stroke);
        let paint = solid_paint(color, self.antialias); // fast path: no stroke paint
        let target = self.targets.last_mut().expect("at least the page target");
        use tiny_skia::PathSegment;
        // The current subpath's vertices, stroked when the next one starts.
        let mut pts: Vec<(f32, f32)> = Vec::new();
        let mut prev: Option<(f32, f32)> = None;
        let mut start: Option<tiny_skia::Point> = None;
        for seg in path.segments() {
            // A closed subpath (a closed arrowhead) is stroked as the open
            // polyline back to its start: with round caps and joins the cap at
            // that vertex covers what the join would.
            let seg = match seg {
                PathSegment::MoveTo(p) => {
                    start = Some(p);
                    seg
                }
                PathSegment::Close => match (start, prev) {
                    (Some(s), Some((x, y))) if (s.x, s.y) != (x, y) => PathSegment::LineTo(s),
                    _ => continue,
                },
                _ => seg,
            };
            match seg {
                PathSegment::MoveTo(p) => {
                    stroke_polyline(target, &pts, &paint, &sk, transform, mask.as_deref());
                    pts.clear();
                    prev = Some((p.x, p.y));
                }
                PathSegment::LineTo(p) => {
                    let Some((ax, ay)) = prev else {
                        prev = Some((p.x, p.y));
                        continue;
                    };
                    if stroke.crisp {
                        // Crisp mode: a horizontal or vertical run gets its
                        // constant coordinate snapped so the stroke lands on whole
                        // pixels. Diagonals are left alone -- there is no pixel
                        // grid to snap them to. Snapping moves each segment's ends
                        // independently, so crisp segments stay separate strokes.
                        let dev_w = stroke.width * transform.sx.abs().max(transform.sy.abs());
                        let (ax, ay, bx, by) = if (ay - p.y).abs() < 1e-6 {
                            let sy = (snap_coord(transform.ty + ay * transform.sy, dev_w)
                                - transform.ty)
                                / transform.sy;
                            (ax, sy, p.x, sy)
                        } else if (ax - p.x).abs() < 1e-6 {
                            let sx = (snap_coord(transform.tx + ax * transform.sx, dev_w)
                                - transform.tx)
                                / transform.sx;
                            (sx, ay, sx, p.y)
                        } else {
                            (ax, ay, p.x, p.y)
                        };
                        stroke_polyline(
                            target,
                            &[(ax, ay), (bx, by)],
                            &paint,
                            &sk,
                            transform,
                            mask.as_deref(),
                        );
                    } else {
                        if pts.is_empty() {
                            pts.push((ax, ay));
                        }
                        pts.push((p.x, p.y));
                    }
                    prev = Some((p.x, p.y));
                }
                // Lines/segments are polylines only; curves shouldn't occur,
                // but track the endpoint so any stragglers connect sensibly.
                PathSegment::QuadTo(_, p) | PathSegment::CubicTo(_, _, p) => {
                    prev = Some((p.x, p.y))
                }
                PathSegment::Close => {}
            }
        }
        stroke_polyline(target, &pts, &paint, &sk, transform, mask.as_deref());
    }

    fn draw_text(&mut self, run: &TextRun, transform: Transform, clip: &Clip) {
        let mask = self.mask_for(clip);
        let paint = solid_paint(run.color, self.antialias);
        let base = if run.rot != 0.0 {
            transform.pre_concat(rotation_about(run.rot, run.ax, run.ay))
        } else {
            transform
        };
        // Glyph-bitmap fast path (FW: high-distinct-label text). Legal only when
        // `base` is a pure translation — rotated text OR a rotated/scaled viewport
        // both make it non-translation, and must fall back to the exact outline
        // fill (which also keeps SVG/PDF and small renders byte-identical). Large
        // glyphs stay exact (quantisation is visible there; per-blit cost grows).
        const GLYPH_SPRITE_MAX_PX: f64 = 40.0;
        // A sprite bakes the *fill* only, so a halo forces the exact outline path
        // (which is what draws the stroke). Haloed text is rare and usually a
        // handful of labels, so the lost fast path costs nothing in practice.
        let sprite_ok = self.bitmap_text
            && run.halo.is_none()
            && base.sx == 1.0
            && base.sy == 1.0
            && base.kx == 0.0
            && base.ky == 0.0;
        let n = run
            .gid
            .len()
            .min(run.gx.len())
            .min(run.gy.len())
            .min(run.gsize.len())
            .min(run.gpath.len())
            .min(run.gface.len());
        // Halo pass. Every glyph is stroked before *any* is filled, so a wide halo
        // on one glyph cannot paint over the neighbour that was already filled --
        // the same reason SVG needs `paint-order: stroke fill`.
        if let Some((hcol, hw)) = run.halo {
            let hpaint = solid_paint(hcol, self.antialias);
            // Stroke is centred on the outline, so half of it lands inside the
            // glyph and is then covered by the fill. Double the width so `hw` is
            // the visible outer thickness, which is what a caller means by it.
            let stroke = tiny_skia::Stroke {
                width: (hw * 2.0) as f32,
                line_join: tiny_skia::LineJoin::Round,
                line_cap: tiny_skia::LineCap::Round,
                ..Default::default()
            };
            for i in 0..n {
                let outline = match glyph_outline_cached(
                    &run.gpath[i],
                    run.gface[i],
                    run.gid[i],
                    run.gsize[i] as f32,
                ) {
                    Some(p) => p,
                    None => continue,
                };
                let ox = run.ax + run.gx[i] - run.hjust * run.w;
                let oy = run.ay - (run.gy[i] - run.vjust * run.h);
                let place = Transform::from_row(1.0, 0.0, 0.0, -1.0, ox as f32, oy as f32);
                stroke_fit(
                    self.targets.last_mut().expect("at least the page target"),
                    outline.as_ref(),
                    &hpaint,
                    &stroke,
                    base.pre_concat(place),
                    mask.as_deref(),
                    None,
                );
            }
            // A vl_tex() label's bars take the halo with its glyphs.
            for r in run.rules {
                if let Some(p) = text_rule_path(run, r) {
                    stroke_fit(
                        self.targets.last_mut().expect("at least the page target"),
                        &p,
                        &hpaint,
                        &stroke,
                        base,
                        mask.as_deref(),
                        None,
                    );
                }
            }
        }
        for i in 0..n {
            let ox = run.ax + run.gx[i] - run.hjust * run.w;
            let oy = run.ay - (run.gy[i] - run.vjust * run.h);
            if sprite_ok && run.gsize[i] <= GLYPH_SPRITE_MAX_PX {
                // Device pen; quantise the fraction to a sub-pixel phase, carrying
                // a round-up into the integer cell (round(f*N)==N means f≈1.0).
                // The cell is kept in i64 until the sprite is known to touch
                // the page: a glyph about 2^31 px off it would overflow an i32.
                // A pen clamped to 2^40 px stays far off any page while no sum
                // below can overflow the i64.
                const FAR: f64 = (1u64 << 40) as f64;
                let px = (base.tx as f64 + ox).clamp(-FAR, FAR);
                let py = (base.ty as f64 + oy).clamp(-FAR, FAR);
                let mut ix = px.floor() as i64;
                let mut iy = py.floor() as i64;
                let mut qx = ((px - ix as f64) * PHASE_X as f64).round() as i32;
                if qx >= PHASE_X as i32 {
                    ix += 1;
                    qx = 0;
                }
                let mut qy = ((py - iy as f64) * PHASE_Y as f64).round() as i32;
                if qy >= PHASE_Y as i32 {
                    iy += 1;
                    qy = 0;
                }
                let c = run.gcolor.get(i).copied().unwrap_or(run.color);
                let cc = [c.r, c.g, c.b, c.a];
                if let Some(sprite) = glyph_sprite_cached(
                    &run.gpath[i],
                    run.gface[i],
                    run.gid[i],
                    run.gsize[i] as f32,
                    cc,
                    qx as u8,
                    qy as u8,
                ) {
                    let target = self.targets.last_mut().expect("at least the page target");
                    let x = ix + sprite.dx as i64;
                    let y = iy + sprite.dy as i64;
                    let (sw, sh) = (sprite.pixmap.width() as i64, sprite.pixmap.height() as i64);
                    let (tw, th) = (target.width() as i64, target.height() as i64);
                    if x + sw <= 0 || y + sh <= 0 || x >= tw || y >= th {
                        continue;
                    }
                    let (Ok(x), Ok(y)) = (i32::try_from(x), i32::try_from(y)) else {
                        continue;
                    };
                    let pmp = tiny_skia::PixmapPaint::default();
                    target.draw_pixmap(
                        x,
                        y,
                        sprite.pixmap.as_ref(),
                        &pmp,
                        Transform::identity(),
                        mask.as_deref(),
                    );
                    continue;
                }
                // sprite None (whitespace / oversize) -> fall through to exact fill.
            }
            let outline = match glyph_outline_cached(
                &run.gpath[i],
                run.gface[i],
                run.gid[i],
                run.gsize[i] as f32,
            ) {
                Some(p) => p,
                None => continue,
            };
            let place = Transform::from_row(1.0, 0.0, 0.0, -1.0, ox as f32, oy as f32);
            // Per-glyph colour for rich labels; otherwise the one shared paint.
            let glyph_paint = match run.gcolor.get(i) {
                Some(&c) => solid_paint(c, self.antialias),
                None => paint.clone(),
            };
            fill_fit(
                self.targets.last_mut().expect("at least the page target"),
                outline.as_ref(),
                &glyph_paint,
                FillRule::Winding,
                base.pre_concat(place),
                mask.as_deref(),
            );
        }
        // Rules (a vl_tex() label's fraction bars and radical overbars), in the
        // label's own transform.
        for r in run.rules {
            if let Some(p) = text_rule_path(run, r) {
                fill_fit(
                    self.targets.last_mut().expect("at least the page target"),
                    &p,
                    &solid_paint(r.col, self.antialias),
                    FillRule::Winding,
                    base,
                    mask.as_deref(),
                );
            }
        }
    }

    fn begin_group(
        &mut self,
        mask: Option<MaskLayer>,
        alpha: f32,
        blend: BlendKind,
        effect: GroupEffect,
    ) {
        // A plain group composites as if it weren't there (source-over is
        // associative), except that a blend inside it would blend against its
        // transparent layer instead of the backdrop: draw it in place.
        let plain =
            mask.is_none() && alpha >= 1.0 && blend == BlendKind::Normal && effect.is_none();
        self.group_plain.push(plain);
        if plain {
            return;
        }
        // A transparent isolated layer; subsequent drawing targets it. The mask,
        // opacity, and blend mode are held until the group closes.
        self.targets
            .push(Pixmap::new(self.w, self.h).expect("non-zero layer dimensions"));
        self.group_masks.push(mask);
        self.group_alpha.push(alpha);
        self.group_blend.push(blend);
        self.group_effect.push(effect);
    }

    fn end_group(&mut self) {
        if self.group_plain.pop().unwrap_or(false) {
            return; // its content is already on the target
        }
        let mask = self.group_masks.pop().flatten();
        let alpha = self.group_alpha.pop().unwrap_or(1.0);
        let blend = self.group_blend.pop().unwrap_or(BlendKind::Normal);
        let effect = self.group_effect.pop().unwrap_or_default();
        let layer = match self.targets.pop() {
            Some(l) if !self.targets.is_empty() => l,
            other => {
                // Unbalanced end_group: nothing to composite onto. Restore and bail.
                if let Some(l) = other {
                    self.targets.push(l);
                }
                return;
            }
        };
        let mut layer = layer;
        // Shadow first: the group's own coverage, tinted and blurred, painted
        // underneath. Derived from the layer *before* it is blurred, so a blurred
        // group still casts a sharp-ish shadow of its own shape.
        let shadow_pm = effect.shadow.map(|sh| {
            let mut sp = Pixmap::new(self.w, self.h).expect("non-zero layer dimensions");
            // Recolour the layer's alpha with the shadow colour: the silhouette,
            // not the artwork. Premultiplied throughout.
            let (sr, sg, sb, sa) = (
                sh.col.r as u32,
                sh.col.g as u32,
                sh.col.b as u32,
                sh.col.a as u32,
            );
            for (dst, src) in sp.pixels_mut().iter_mut().zip(layer.pixels().iter()) {
                let a = (src.alpha() as u32 * sa) / 255;
                *dst = tiny_skia::ColorU8::from_rgba(
                    (sr * a / 255) as u8,
                    (sg * a / 255) as u8,
                    (sb * a / 255) as u8,
                    a as u8,
                )
                .premultiply();
            }
            box_blur(&mut sp, sh.blur);
            sp
        });
        if let (Some(sp), Some(sh)) = (shadow_pm.as_ref(), effect.shadow) {
            let paint = tiny_skia::PixmapPaint {
                opacity: alpha.clamp(0.0, 1.0),
                ..Default::default()
            };
            self.target().draw_pixmap(
                sh.dx.round() as i32,
                sh.dy.round() as i32,
                sp.as_ref(),
                &paint,
                Transform::identity(),
                None,
            );
        }
        if let Some(r) = effect.blur {
            box_blur(&mut layer, r);
        }
        let m = mask.map(|ml| Mask::from_pixmap(ml.pixmap.as_ref(), skia_masktype(ml.kind)));
        // Compositing the layer as a whole at `alpha` (and through `blend`) is what
        // makes group opacity/blend differ from per-element: overlaps inside the
        // layer don't compound, and the blend is against the backdrop below.
        let paint = tiny_skia::PixmapPaint {
            opacity: alpha.clamp(0.0, 1.0),
            blend_mode: blend.to_skia(),
            ..Default::default()
        };
        self.target().draw_pixmap(
            0,
            0,
            layer.as_ref(),
            &paint,
            Transform::identity(),
            m.as_ref(),
        );
    }

    // Repaint boundaries: like begin/end_group but without mask/opacity/blend, and
    // the layer is returned (not composited) so the walk can memoise it and then
    // composite it here at identity. Source-over compositing is associative, so a
    // captured-then-composited layer is byte-identical to drawing the subtree inline.
    fn caches_subrasters(&self) -> bool {
        true
    }

    fn subraster_begin(&mut self) {
        self.targets
            .push(Pixmap::new(self.w, self.h).expect("non-zero layer dimensions"));
    }

    fn subraster_end(&mut self) -> Option<Pixmap> {
        if self.targets.len() <= 1 {
            return None; // never pop the base page target (unbalanced)
        }
        self.targets.pop()
    }

    fn composite_subraster(&mut self, pm: &Pixmap) {
        let paint = tiny_skia::PixmapPaint::default();
        self.target()
            .draw_pixmap(0, 0, pm.as_ref(), &paint, Transform::identity(), None);
    }

    fn draw_circles(
        &mut self,
        cx: &[f64],
        cy: &[f64],
        r: &[f64],
        fill: Option<&ResolvedPaint>,
        stroke: Option<(Rgba, StrokeStyle)>,
        transform: Transform,
        clip: &Clip,
        _keys: &[String],
    ) {
        // A large cloud of equal circles in one solid paint is stamped from a
        // sprite (`sprite_circles()`); anything else falls back to
        // per-element path fills.
        let fill_solid = match fill {
            None => Some(None),
            Some(ResolvedPaint::Solid(c)) => Some(Some(*c)),
            _ => None,
        };
        let paint = match (&stroke, fill_solid) {
            (None, Some(Some(fc))) => Some((Some(fc), None)),
            (Some((color, st)), Some(fc)) if sprite_pen(st) => Some((fc, Some(*color))),
            _ => None,
        };
        if let Some(p) = paint {
            let st = stroke.as_ref().map(|(_, st)| st);
            if self.sprite_circles(cx, cy, r, &[p], |_| 0, st, transform, clip) {
                return;
            }
        }
        circles_by_path(self, cx, cy, r, fill, stroke.as_ref(), transform, clip);
    }

    fn wants_styled_circles(&self, n: usize) -> bool {
        n >= SPRITE_MIN && self.antialias
    }

    fn draw_styled_circles(
        &mut self,
        cx: &[f64],
        cy: &[f64],
        r: &[f64],
        fill: &[Option<Rgba>],
        stroke: &[Option<Rgba>],
        style: &StrokeStyle,
        transform: Transform,
        clip: &Clip,
    ) -> bool {
        // The sprite's minimum counts the whole batch, not each run of one
        // colour: with interleaved colours a run is a point or two, and run by
        // run every point would fall back to a path fill. Each distinct
        // (fill, stroke) gets its own sprites, stamped in element order.
        let n = cx.len().min(cy.len()).min(r.len());
        if fill.len() < n || stroke.len() < n {
            return false;
        }
        let stroked = stroke[..n].iter().any(Option::is_some);
        if stroked && !sprite_pen(style) {
            return false;
        }
        let mut paints: Vec<(Option<Rgba>, Option<Rgba>)> = Vec::new();
        let mut slot = Vec::with_capacity(n);
        for i in 0..n {
            let p = (fill[i], stroke[i]);
            let k = match paints.iter().position(|q| *q == p) {
                Some(k) => k,
                None => {
                    // Too many colours to keep a sprite set each: path fills.
                    if paints.len() == SPRITE_MAX_PAINTS {
                        return false;
                    }
                    paints.push(p);
                    paints.len() - 1
                }
            };
            slot.push(k);
        }
        let st = stroked.then_some(style);
        self.sprite_circles(cx, cy, r, &paints, |i| slot[i], st, transform, clip)
    }

    fn draw_image(
        &mut self,
        rgba: &[u8],
        iw: u32,
        ih: u32,
        x: f64,
        y: f64,
        w: f64,
        h: f64,
        interpolate: bool,
        transform: Transform,
        clip: &Clip,
    ) {
        // A far image is cut to the part over the page first, as on the
        // vector backends: its f32 shader matrix cannot place a
        // source px 1e9 px wide to the pixel.
        let (pw, ph) = fit::dims(self.targets.last().expect("at least the page target"));
        let fitted;
        let (rgba, iw, ih, x, y, w, h, interpolate) =
            match fit::vector_image(rgba, iw, ih, x, y, w, h, interpolate, transform, pw, ph) {
                fit::VecImage::Keep => (rgba, iw, ih, x, y, w, h, interpolate),
                fit::VecImage::Draw(f) => {
                    fitted = f;
                    (
                        &fitted.rgba[..],
                        fitted.iw,
                        fitted.ih,
                        fitted.x,
                        fitted.y,
                        fitted.w,
                        fitted.h,
                        fitted.interpolate,
                    )
                }
                fit::VecImage::Skip => return,
            };
        let pm = match pixmap_from_straight(rgba, iw, ih) {
            Some(p) => p,
            None => return,
        };
        let mask = self.mask_for(clip);
        // Map the iw x ih pixmap into the w x h cell at (x-w/2, y-h/2); `transform` then to device.
        let place = transform.pre_concat(Transform::from_row(
            (w / iw as f64) as f32,
            0.0,
            0.0,
            (h / ih as f64) as f32,
            (x - w / 2.0) as f32,
            (y - h / 2.0) as f32,
        ));
        let paint = tiny_skia::PixmapPaint {
            quality: if interpolate {
                FilterQuality::Bilinear
            } else {
                FilterQuality::Nearest
            },
            ..tiny_skia::PixmapPaint::default()
        };
        draw_pixmap_fit(
            self.targets.last_mut().expect("at least the page target"),
            &pm,
            &paint,
            place,
            mask.as_deref(),
        );
    }
}

// --- SVG backend ------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;

    fn rgba(r: u8, g: u8, b: u8, a: u8) -> Rgba {
        Rgba { r, g, b, a }
    }

    // A 10 x 10 grey page, then `inner` filled with `fill` under the groups
    // `wrap` opens (outermost first); returns the centre pixel.
    fn render(wrap: &[(f32, BlendKind)], fill: Rgba) -> [u8; 4] {
        let mut b = RasterBackend::new(10, 10, rgba(128, 128, 128, 255));
        for &(alpha, blend) in wrap {
            b.begin_group(None, alpha, blend, GroupEffect::default());
        }
        let rect = tiny_skia::PathBuilder::from_rect(
            tiny_skia::Rect::from_xywh(0.0, 0.0, 10.0, 10.0).unwrap(),
        );
        let clip = Clip { id: 0, shapes: &[] };
        b.fill_path(
            &rect,
            Transform::identity(),
            &ResolvedPaint::Solid(fill),
            FillRule::Winding,
            &clip,
        );
        for _ in wrap {
            b.end_group();
        }
        let pm = b.into_pixmap();
        let p = pm.pixel(5, 5).unwrap();
        [p.red(), p.green(), p.blue(), p.alpha()]
    }

    #[test]
    fn a_plain_group_does_not_isolate_a_blend_inside_it() {
        let yellow = rgba(255, 255, 0, 255);
        let page = render(&[(1.0, BlendKind::Multiply)], yellow);
        assert_eq!(page, [128, 128, 0, 255]); // multiply with the grey page
                                              // the same blend inside one or two plain groups blends with the page too
        assert_eq!(
            render(
                &[(1.0, BlendKind::Normal), (1.0, BlendKind::Multiply)],
                yellow
            ),
            page
        );
        assert_eq!(
            render(
                &[
                    (1.0, BlendKind::Normal),
                    (1.0, BlendKind::Normal),
                    (1.0, BlendKind::Multiply)
                ],
                yellow
            ),
            page
        );
        // an isolating group (opacity) still blends within its own layer:
        // multiply against transparent is the source, then composited at 0.99
        let iso = render(
            &[(0.99, BlendKind::Normal), (1.0, BlendKind::Multiply)],
            yellow,
        );
        assert!(iso[0] > 240 && iso[1] > 240 && iso[2] < 5, "{iso:?}");
    }

    #[test]
    fn a_plain_group_of_normal_content_draws_as_without_it() {
        let red = rgba(255, 0, 0, 100);
        assert_eq!(render(&[(1.0, BlendKind::Normal)], red), render(&[], red));
    }

    // The per-pixel source-over every sprite blit has to match: the whole
    // sprite, every pixel bounds-checked, coverage scaled by the mask.
    fn blit_reference(dst: &mut Pixmap, x: i32, y: i32, src: &Pixmap, mask: Option<&Mask>) {
        let (dw, dh) = (dst.width() as i32, dst.height() as i32);
        let sw = src.width() as i32;
        let md = mask.map(|m| m.data().to_vec());
        let sd = src.data().to_vec();
        let dd = dst.data_mut();
        for py in y.max(0)..(y + src.height() as i32).min(dh) {
            for px in x.max(0)..(x + sw).min(dw) {
                let si = (((py - y) * sw + (px - x)) * 4) as usize;
                let m = md
                    .as_ref()
                    .map_or(255, |md| md[(py * dw + px) as usize] as u32);
                let s = [0, 1, 2, 3].map(|c| mul255(sd[si + c] as u32, m));
                let di = ((py * dw + px) * 4) as usize;
                let inv = 255 - s[3];
                for c in 0..4 {
                    dd[di + c] = (s[c] + mul255(dd[di + c] as u32, inv)).min(255) as u8;
                }
            }
        }
    }

    // A page of varied, valid premultiplied pixels.
    fn busy_page(w: u32, h: u32) -> Pixmap {
        let mut pm = Pixmap::new(w, h).unwrap();
        for (i, p) in pm.data_mut().as_chunks_mut::<4>().0.iter_mut().enumerate() {
            let a = (i * 37 % 256) as u8;
            p[3] = a;
            for (c, k) in [11, 5, 3].into_iter().enumerate() {
                p[c] = ((i * k % 256) as u16 % (a as u16 + 1)) as u8;
            }
        }
        pm
    }

    #[test]
    fn a_sprite_blit_matches_per_pixel_source_over() {
        let (w, h) = (23, 17);
        let mut mask = Mask::new(w, h).unwrap();
        for (i, m) in mask.data_mut().iter_mut().enumerate() {
            *m = [0, 255, 90, 255, 1, 254][i % 6];
        }
        let fill = Some(rgba(200, 40, 90, 255));
        let translucent = Some(rgba(10, 200, 250, 120));
        let pen = StrokeStyle {
            width: 1.5,
            dash: Vec::new(),
            cap: LineCap::Butt,
            join: LineJoin::Mitre,
            miter: 4.0,
            crisp: false,
            paint: None,
            phase: 0.0,
        };
        let sprites = [
            phased_circle_sprite(4.0, fill, None, 12, 6.0, 0.0, 0.0).unwrap(),
            phased_circle_sprite(4.0, fill, None, 12, 6.0, 0.25, 0.75).unwrap(),
            phased_circle_sprite(
                3.0,
                translucent,
                Some((rgba(0, 0, 0, 255), &pen)),
                12,
                6.0,
                0.5,
                0.5,
            )
            .unwrap(),
        ];
        for sp in &sprites {
            let span = opaque_span(sp).unwrap();
            // A transparent border is trimmed, and no ink is left outside the span.
            assert!(span.2 - span.0 < sp.width() || span.3 - span.1 < sp.height());
            for (px, p) in sp.data().as_chunks::<4>().0.iter().enumerate() {
                let (x, y) = ((px as u32) % sp.width(), (px as u32) / sp.width());
                if x < span.0 || x >= span.2 || y < span.1 || y >= span.3 {
                    assert_eq!(p[3], 0);
                }
            }
            // Inside, at every edge of the page and off it entirely.
            for &(x, y) in &[
                (5, 3),
                (-4, -5),
                (16, 10),
                (-7, 9),
                (20, -2),
                (30, 30),
                (-12, 0),
            ] {
                for m in [None, Some(&mask)] {
                    let mut got = busy_page(w, h);
                    let mut want = got.clone();
                    blit_over(&mut got, x, y, sp, span, m);
                    blit_reference(&mut want, x, y, sp, m);
                    assert_eq!(
                        got.data(),
                        want.data(),
                        "at ({x}, {y}), mask {}",
                        m.is_some()
                    );
                }
            }
        }
    }

    // A page of SPRITE_MIN equal discs in a grid, plus the points in `extra`.
    fn sprite_page(extra: &[(f64, f64)]) -> Vec<u8> {
        let mut b = RasterBackend::new(40, 30, rgba(255, 255, 255, 255));
        let (mut cx, mut cy): (Vec<f64>, Vec<f64>) = (0..SPRITE_MIN)
            .map(|i| (5.0 + (i % 7) as f64 * 5.0, 5.0 + (i % 5) as f64 * 5.0))
            .unzip();
        for &(x, y) in extra {
            cx.push(x);
            cy.push(y);
        }
        let r = vec![1.5; cx.len()];
        let fill = ResolvedPaint::Solid(rgba(200, 30, 30, 255));
        let clip = Clip { id: 0, shapes: &[] };
        b.draw_circles(
            &cx,
            &cy,
            &r,
            Some(&fill),
            None,
            Transform::identity(),
            &clip,
            &[],
        );
        b.into_pixmap().data().to_vec()
    }

    #[test]
    fn a_sprite_far_off_the_page_draws_nothing_on_it() {
        let base = sprite_page(&[]);
        let two32 = 4_294_967_296.0;
        let two31 = 2_147_483_648.0;
        for &(x, y) in &[
            (two32 + 20.0, 15.0),
            (15.0, two32 + 10.0),
            (-two32 + 20.0, 15.0),
            (two31 - 2.0, 15.0),
            (two31 + 2.0, 15.0),
            (15.0, two31 - 1.0),
            (-two31 - 3.0, -two31 - 3.0),
        ] {
            assert_eq!(sprite_page(&[(x, y)]), base, "a point at ({x}, {y})");
        }
        // A point on the page still draws.
        assert_ne!(sprite_page(&[(37.0, 27.0)]), base);
    }

    // A 40 x 30 page with bitmap text on, and one 12 px STIX glyph drawn with
    // its pen at `(x, y)` through a pure translation, so it takes the sprite
    // path.
    fn glyph_page(x: f64, y: f64) -> Vec<u8> {
        const STIX: &str = concat!(
            env!("CARGO_MANIFEST_DIR"),
            "/../../inst/fonts/STIXTwoMath-Regular.otf"
        );
        let mut b = RasterBackend::new(40, 30, rgba(255, 255, 255, 255));
        b.set_bitmap_text(true);
        let gpath = [STIX.to_string()];
        let run = TextRun {
            ax: x,
            ay: y,
            w: 10.0,
            h: 10.0,
            hjust: 0.0,
            vjust: 0.0,
            rot: 0.0,
            color: rgba(0, 0, 0, 255),
            gid: &[36],
            gx: &[0.0],
            gy: &[0.0],
            gsize: &[12.0],
            gpath: &gpath,
            gface: &[0],
            gcolor: &[],
            rules: &[],
            gtext: "",
            spans: &[],
            halo: None,
            label: "a",
            family: "",
            primary: "",
            face: "",
            size: 12.0,
            lineheight: crate::render::LINEHEIGHT,
            dpi: 72.0,
        };
        let clip = Clip { id: 0, shapes: &[] };
        b.draw_text(&run, Transform::identity(), &clip);
        b.into_pixmap().data().to_vec()
    }

    #[test]
    fn a_glyph_sprite_far_off_the_page_draws_nothing_on_it() {
        let blank = RasterBackend::new(40, 30, rgba(255, 255, 255, 255))
            .into_pixmap()
            .data()
            .to_vec();
        // A glyph on the page draws, so the comparisons below can fail.
        assert_ne!(glyph_page(10.0, 20.0), blank);
        let two32 = 4_294_967_296.0;
        let two31 = 2_147_483_648.0;
        for &(x, y) in &[
            (two31, 20.0),
            (two31 - 0.01, 20.0),
            (-two31, 20.0),
            (-two31 - 20.0, 20.0),
            (10.0, two31 - 0.01),
            (10.0, -two31),
            (two32, 20.0),
            (-two32, -two32),
            (10.0, two32 + 0.99),
            (1e300, 20.0),
            (-1e300, 20.0),
        ] {
            assert_eq!(glyph_page(x, y), blank, "a glyph at ({x}, {y})");
        }
    }

    #[test]
    fn a_blit_placed_near_i32_max_clips_away() {
        let sp =
            phased_circle_sprite(4.0, Some(rgba(1, 2, 3, 255)), None, 12, 6.0, 0.0, 0.0).unwrap();
        let span = opaque_span(&sp).unwrap();
        let page = busy_page(10, 10);
        for &(x, y) in &[(i32::MAX - 2, 0), (0, i32::MAX - 2), (i32::MAX, i32::MAX)] {
            let mut got = page.clone();
            blit_over(&mut got, x, y, &sp, span, None);
            assert_eq!(got.data(), page.data(), "at ({x}, {y})");
        }
    }

    #[test]
    fn a_fully_transparent_sprite_has_no_span() {
        assert_eq!(opaque_span(&Pixmap::new(6, 4).unwrap()), None);
    }
}

//! Shared paint helpers used by the mark drawers: gpar -> stroke/paint
//! resolution, hatch expansion, sketch painting, variable-width strokes, text on
//! a path and arrowheads.

use super::*;

/// Fill then stroke a shape according to its effective gpar, using `rule` for the
/// fill. Gradient fill geometry is resolved against `vp` into viewport-local px.
pub(super) fn fill_then_stroke<B: RenderBackend>(
    b: &mut B,
    path: &tiny_skia::Path,
    gp: &Gpar,
    t: Transform,
    clip: &Clip,
    vp: &Vp,
    rule: FillRule,
) {
    let fill = gp.fill.as_ref().map(|f| resolve_paint(f, vp));
    let stroke = gp
        .col
        .map(|col| (col, stroke_style(gp, vp)))
        .filter(|(_, style)| style.width > 0.0);
    fill_paint_then_stroke(b, path, t, fill.as_ref(), stroke.as_ref(), rule, clip);
}

/// Fill (expanding a hatch) then stroke `path`. A non-hatch fill with a stroke
/// goes through [`RenderBackend::fill_and_stroke_path`], so a backend can draw
/// the pair as one element; `stroke` must have `width > 0`.
pub(super) fn fill_paint_then_stroke<B: RenderBackend>(
    b: &mut B,
    path: &tiny_skia::Path,
    t: Transform,
    fill: Option<&ResolvedPaint>,
    stroke: Option<&(Rgba, StrokeStyle)>,
    rule: FillRule,
    clip: &Clip,
) {
    match (fill, stroke) {
        (None, None) => b.pick_only_path(path, t, rule, clip),
        (Some(rp), Some((col, style))) if !matches!(rp, ResolvedPaint::Hatch { .. }) => {
            b.fill_and_stroke_path(path, t, rp, rule, *col, style, clip);
        }
        (fill, stroke) => {
            if let Some(rp) = fill {
                fill_or_hatch(b, path, t, rp, rule, clip);
            }
            if let Some((col, style)) = stroke {
                b.stroke_path(path, t, *col, style, clip);
            }
        }
    }
}

/// Build a device-space [`StrokeStyle`] from a resolved gpar. The dash nibbles are
/// scaled by the line width (grid's convention, so thicker lines get longer dashes).
pub(super) fn stroke_style(gp: &Gpar, vp: &Vp) -> StrokeStyle {
    let width = gp.lwd_px(vp.dpi);
    // `blank` suppresses the stroke (width 0 -> backends skip it). A dash pattern
    // scales by the line width (grid convention).
    let (width, dash) = match &gp.lty {
        Lty::Blank => (0.0, Vec::new()),
        Lty::Solid => (width, Vec::new()),
        Lty::Dash(nibs) => {
            let px: Vec<f32> = nibs.iter().map(|n| n * width).collect();
            (width, crate::render::normalize_dash(&px))
        }
    };
    // A gradient/pattern stroke resolves its geometry against the viewport exactly
    // as a fill does, so the two cannot disagree about where the ramp sits.
    // A hatch is fill geometry with no stroke meaning (R rejects it for `col`);
    // one arriving from an older scene spec strokes in its rule colour, the same
    // on every backend.
    let paint = gp.col_paint.as_ref().map(|p| match resolve_paint(p, vp) {
        ResolvedPaint::Hatch { col, .. } => ResolvedPaint::Solid(col),
        rp => rp,
    });
    StrokeStyle {
        width,
        dash,
        cap: gp.lineend,
        join: gp.linejoin,
        miter: gp.linemitre as f32,
        crisp: gp.crisp,
        paint,
        phase: {
            let ph = gp.dash_phase as f32 * gp.lwd_px(vp.dpi);
            if ph.is_finite() {
                ph
            } else {
                0.0
            }
        },
    }
}

/// Resolve a paint's gradient geometry through the viewport into local px.
/// Fill a path, expanding a hatch paint into stroked spans.
///
/// A hatch is geometry rather than a tile, and every backend already knows how
/// to stroke, so it is expanded here in the shared walk instead of becoming a
/// primitive each backend must implement. One consequence worth knowing: SVG
/// gets one `<path>` of spans rather than a `<pattern>` reference.
pub(super) fn fill_or_hatch<B: RenderBackend>(
    b: &mut B,
    path: &tiny_skia::Path,
    t: Transform,
    paint: &ResolvedPaint,
    rule: FillRule,
    clip: &Clip,
) {
    let (angle, spacing, width, col, bg) = match paint {
        ResolvedPaint::Hatch {
            angle,
            spacing,
            width,
            col,
            bg,
        } => (*angle, *spacing, *width, *col, *bg),
        _ => {
            b.fill_path(path, t, paint, rule, clip);
            return;
        }
    };
    b.begin_hatch();
    // An opaque background behind the rules, when asked for: a hatch over white
    // and a hatch over the map beneath it are different designs.
    if let Some(c) = bg {
        b.fill_path(path, t, &ResolvedPaint::Solid(c), rule, clip);
    }
    if let Some(lines) = crate::render::hatch_path(path, angle, spacing) {
        let style = StrokeStyle {
            width: width as f32,
            dash: Vec::new(),
            cap: crate::color::LineCap::Butt,
            join: crate::color::LineJoin::Round,
            miter: 10.0,
            crisp: false,
            paint: None,
            phase: 0.0,
        };
        b.stroke_lines(&lines, t, col, &style, clip);
    }
}

pub(super) fn resolve_paint(paint: &Paint, vp: &Vp) -> ResolvedPaint {
    match paint {
        Paint::Solid(c) => ResolvedPaint::Solid(*c),
        // Spacing and width arrive in device px already (scaled R-side from
        // points, like the text halo), so there is nothing to resolve.
        Paint::Hatch {
            angle,
            spacing,
            width,
            col,
            bg,
        } => ResolvedPaint::Hatch {
            angle: *angle,
            spacing: *spacing,
            width: *width,
            col: *col,
            bg: *bg,
        },
        Paint::Linear {
            x1,
            y1,
            x2,
            y2,
            unit,
            stops,
            extend,
        } => ResolvedPaint::Linear {
            x1: vp.x_pos(*x1, *unit),
            y1: vp.y_pos(*y1, *unit),
            x2: vp.x_pos(*x2, *unit),
            y2: vp.y_pos(*y2, *unit),
            stops: stops.clone(),
            extend: *extend,
        },
        Paint::Radial {
            cx,
            cy,
            r,
            fx,
            fy,
            fr,
            unit,
            stops,
            extend,
        } => ResolvedPaint::Radial {
            cx: vp.x_pos(*cx, *unit),
            cy: vp.y_pos(*cy, *unit),
            r: vp.r_len(*r, *unit),
            fx: vp.x_pos(*fx, *unit),
            fy: vp.y_pos(*fy, *unit),
            fr: vp.r_len(*fr, *unit),
            stops: stops.clone(),
            extend: *extend,
        },
        Paint::Pattern(p) => {
            let (mut x, mut y) = (vp.x_pos(p.x, p.unit), vp.y_pos(p.y, p.unit));
            let (mut w, mut h) = (vp.x_len(p.w, p.size_unit), vp.y_len(p.h, p.size_unit));
            // A reflected pattern was turned into a 2x2 mirrored tile at parse
            // time: the tile now spans two cells each way from the same top-left.
            if p.mirrored {
                x += w / 2.0;
                y += h / 2.0;
                w *= 2.0;
                h *= 2.0;
            }
            ResolvedPaint::Pattern {
                tile: p.tile.clone(),
                tw: p.tw,
                th: p.th,
                x,
                y,
                w,
                h,
                extend: p.extend,
                opacity: p.opacity as f32,
            }
        }
    }
}

/// Resolve sketch options to device pixels for a given render (dpi + gpar): the
/// wobble amplitude and any explicit fill weight / hachure gap scale with dpi so
/// the look is resolution-independent; an auto fill weight derives from `lwd`.
pub(super) fn resolve_sketch(
    o: &crate::sketch::SketchOpts,
    gp: &Gpar,
    dpi: f64,
) -> crate::sketch::SketchOpts {
    let s = dpi / 96.0;
    let mut r = o.clone();
    r.max_offset = o.max_offset * s;
    r.fill_weight = if o.fill_weight > 0.0 {
        o.fill_weight * s
    } else {
        (gp.lwd_px(dpi) as f64 * 0.5).max(0.5 * s)
    };
    if o.hachure_gap > 0.0 {
        r.hachure_gap = o.hachure_gap * s;
    }
    r
}

/// Paint a generated [`crate::sketch::Sketched`] through the backend: the solid
/// fill region (or hachure lines in the fill colour) first, then the wobbly
/// outline in `col`/`lwd`. Hachure lines are supported only for a solid fill
/// colour; a gradient/pattern fill degrades to a solid region fill.
pub(super) fn paint_sketch<B: RenderBackend>(
    b: &mut B,
    s: &crate::sketch::Sketched,
    gp: &Gpar,
    t: Transform,
    clip: &Clip,
    vp: &Vp,
    fill_weight: f64,
) {
    if let Some(fill) = &gp.fill {
        let hachure_col = if s.fill_sketch.is_empty() {
            None
        } else {
            match fill {
                Paint::Solid(c) => Some(*c),
                _ => None,
            }
        };
        match hachure_col {
            Some(c) => {
                let mut style = stroke_style(gp, vp);
                style.width = fill_weight.max(0.1) as f32;
                style.dash = Vec::new();
                for p in &s.fill_sketch {
                    b.stroke_path(p, t, c, &style, clip);
                }
            }
            None => {
                if let Some(region) = &s.fill_solid {
                    fill_or_hatch(
                        b,
                        region,
                        t,
                        &resolve_paint(fill, vp),
                        FillRule::Winding,
                        clip,
                    );
                }
            }
        }
    }
    if let Some(col) = gp.col {
        let style = stroke_style(gp, vp);
        if style.width > 0.0 {
            for p in &s.stroke {
                b.stroke_path(p, t, col, &style, clip);
            }
        }
    }
}

/// Draw a hand-drawn (sketch) polyline (open path) in `col`/`lwd`. It ignores
/// per-line offset/caps/arrows (documented) — the wobble is the whole point.
#[allow(clippy::too_many_arguments)]
/// Draw a variable-width stroke: build the ribbon outline for a per-vertex
/// half-width profile and FILL it.
///
/// A stroke whose width varies along its length is not something any backend can
/// stroke -- raster, SVG and PDF alike take one width per path -- so it is
/// generated as an outline and filled. The upside is that it degrades nowhere:
/// all three backends get the same geometry, unlike the group effects.
///
/// The geometry is `ribbon.rs`'s, unchanged: external common tangents (not
/// perpendicular offsets, which waist a taper), every contour wound CCW, and one
/// non-zero self-union to resolve tight bends and the inner side of each join.
pub(super) fn draw_var_stroke<B: RenderBackend>(
    b: &mut B,
    x: &[f64],
    y: &[f64],
    xu: &[Unit],
    yu: &[Unit],
    hw: &[f64],
    gp: &Gpar,
    t: Transform,
    clip: &Clip,
    vp: &Vp,
) {
    // Painted with the STROKE colour: this is a stroke that happens to be drawn
    // as a fill, so a gradient/pattern `col` paints the ribbon the way it would
    // ramp along the stroke.
    // A blank line type draws no stroke, as on the constant-width path.
    if matches!(gp.lty, Lty::Blank) {
        return;
    }
    let paint = match (&gp.col_paint, gp.col) {
        (Some(p), _) => resolve_paint(p, vp),
        (None, Some(c)) => ResolvedPaint::Solid(c),
        (None, None) => return,
    };
    let n = x
        .len()
        .min(y.len())
        .min(xu.len())
        .min(yu.len())
        .min(hw.len());
    if n < 2 {
        return;
    }
    let half = gp.lwd_px(vp.dpi) as f64 * 0.5;
    let (mut px, mut py, mut phw) = (
        Vec::with_capacity(n),
        Vec::with_capacity(n),
        Vec::with_capacity(n),
    );
    for i in 0..n {
        let (a, c) = (vp.x_pos(x[i], xu[i]), vp.y_pos(y[i], yu[i]));
        if !a.is_finite() || !c.is_finite() || !hw[i].is_finite() {
            continue;
        }
        px.push(a);
        py.push(c);
        // `hw` is a multiplier of the RESOLVED lwd (which may be inherited), and
        // `lwd_px` already carries the `dpi / 96` convention. Half, because the
        // generator offsets each side by a half-width.
        phw.push((half * hw[i]).max(0.0));
    }
    if px.len() < 2 {
        return;
    }
    let nib = crate::ribbon::Nib {
        cap: match gp.lineend {
            crate::color::LineCap::Butt => crate::ribbon::Cap::Butt,
            crate::color::LineCap::Square => crate::ribbon::Cap::Square,
            _ => crate::ribbon::Cap::Round,
        },
        join: match gp.linejoin {
            crate::color::LineJoin::Mitre => crate::ribbon::Join::Miter,
            crate::color::LineJoin::Bevel => crate::ribbon::Join::Bevel,
            _ => crate::ribbon::Join::Round,
        },
        miter: gp.linemitre,
        arc: 0,
    };
    // A dashed stroke is cut into its dashes along the centre line first, and
    // each dash becomes a tapered ribbon of its own, with the line's caps at
    // both ends and its joins inside. The pattern scales by the line width, as
    // a constant-width dash does; for a width that varies, by its mean along
    // the line, so the dashes keep one rhythm from the thin end to the thick.
    // A zero-length dash is a dot under round or square caps, nothing under
    // butt caps, as a constant-width stroke draws it.
    let dash = var_stroke_dash(gp, &px, &py, &phw);
    let split = dash.as_ref().and_then(|(pattern, phase)| {
        let dots = nib.cap != crate::ribbon::Cap::Butt;
        let pieces = crate::ribbon::dash_split(&px, &py, &phw, pattern, *phase, dots);
        if pieces.is_none() {
            super::draw::note_walk_warning(format!(
                "a dashed variable-width line would be cut into more than {} dashes, so it is drawn solid",
                crate::ribbon::MAX_DASHES
            ));
        }
        pieces
    });
    let (px, py, phw, nper) = match split {
        Some(pieces) => pieces,
        None => {
            let n = px.len() as i32;
            (px, py, phw, vec![n])
        }
    };
    if nper.is_empty() {
        return;
    }
    // `Node::Lines` is an open polyline; a closed ring comes through `Polygon`.
    let (ox, oy, onper) = crate::ribbon::variable_stroke(&px, &py, &nper, &phw, false, &nib);
    let mut pb = PathBuilder::new();
    let mut at = 0usize;
    for &cnt in &onper {
        let cnt = cnt.max(0) as usize;
        if cnt >= 3 && at + cnt <= ox.len() {
            pb.move_to(ox[at] as f32, oy[at] as f32);
            for j in 1..cnt {
                pb.line_to(ox[at + j] as f32, oy[at + j] as f32);
            }
            pb.close();
        }
        at += cnt;
    }
    if let Some(path) = pb.finish() {
        // Non-zero: what `variable_stroke` already unioned the contours under.
        fill_or_hatch(b, &path, t, &paint, FillRule::Winding, clip);
    }
}

/// The dash pattern of a variable-width stroke in px, and its phase, or `None`
/// for a solid one. Grid scales a dash pattern by the line width; a stroke whose
/// half-widths `hw` vary along the polyline `x`, `y` takes its mean full width,
/// weighted by arc length.
fn var_stroke_dash(gp: &Gpar, x: &[f64], y: &[f64], hw: &[f64]) -> Option<(Vec<f64>, f64)> {
    let Lty::Dash(nibs) = &gp.lty else {
        return None;
    };
    let (mut len, mut area) = (0.0, 0.0);
    for i in 1..x.len().min(y.len()).min(hw.len()) {
        let l = (x[i] - x[i - 1]).hypot(y[i] - y[i - 1]);
        len += l;
        area += l * (hw[i - 1] + hw[i]);
    }
    let width = area / len;
    if !(width.is_finite() && width > 0.0) {
        return None;
    }
    let px: Vec<f32> = nibs.iter().map(|n| n * width as f32).collect();
    let pattern: Vec<f64> = crate::render::normalize_dash(&px)
        .into_iter()
        .map(f64::from)
        .collect();
    if pattern.is_empty() {
        return None;
    }
    let phase = gp.dash_phase * width;
    Some((pattern, if phase.is_finite() { phase } else { 0.0 }))
}

// A sketched polyline's geometry, stroke and roughness settings.
#[allow(clippy::too_many_arguments)]
pub(super) fn draw_sketch_polyline<B: RenderBackend>(
    b: &mut B,
    x: &[f64],
    y: &[f64],
    xu: &[Unit],
    yu: &[Unit],
    gp: &Gpar,
    sk: &crate::sketch::SketchOpts,
    t: Transform,
    clip: &Clip,
    vp: &Vp,
) {
    let Some(col) = gp.col else {
        return;
    };
    let n = x.len().min(y.len()).min(xu.len()).min(yu.len());
    let pts: Vec<(f64, f64)> = (0..n)
        .map(|i| (vp.x_pos(x[i], xu[i]), vp.y_pos(y[i], yu[i])))
        .filter(|p| p.0.is_finite() && p.1.is_finite())
        .collect();
    if pts.len() < 2 {
        return;
    }
    let o = resolve_sketch(sk, gp, vp.dpi);
    let s = crate::sketch::polyline(&pts, &o);
    let style = stroke_style(gp, vp);
    if style.width > 0.0 {
        for p in &s.stroke {
            b.stroke_path(p, t, col, &style, clip);
        }
    }
}

/// Draw a hand-drawn (sketch) closed shape from one or more rings (already in
/// local px). Handles outline + fill (hachure or solid).
pub(super) fn draw_sketch_rings<B: RenderBackend>(
    b: &mut B,
    rings: &[Vec<(f64, f64)>],
    gp: &Gpar,
    sk: &crate::sketch::SketchOpts,
    t: Transform,
    clip: &Clip,
    vp: &Vp,
) {
    let o = resolve_sketch(sk, gp, vp.dpi);
    let s = crate::sketch::rings(rings, &o, gp.fill.is_some());
    paint_sketch(b, &s, gp, t, clip, vp, o.fill_weight);
}

/// The tip and two barb ends of one arrowhead at `(px, py)` whose line
/// travels in direction `(dx, dy)` (pointing toward the head), or `None` for
/// a line with no direction.
fn arrow_head_points(
    a: &Arrow,
    dpi: f64,
    px: f32,
    py: f32,
    dx: f64,
    dy: f64,
) -> Option<[(f32, f32); 3]> {
    let mag = (dx * dx + dy * dy).sqrt();
    if mag < 1e-9 {
        return None;
    }
    let (bx, by) = (-dx / mag, -dy / mag); // unit vector back along the line
    let ang = a.angle.to_radians();
    let (ca, sa) = (ang.cos(), ang.sin());
    let l = a.len * dpi;
    let b1 = (
        px + ((bx * ca - by * sa) * l) as f32,
        py + ((bx * sa + by * ca) * l) as f32,
    );
    let b2 = (
        px + ((bx * ca + by * sa) * l) as f32,
        py + ((-bx * sa + by * ca) * l) as f32,
    );
    Some([(px, py), b1, b2])
}

/// Append one arrowhead at `(px, py)` whose line travels in direction `(dx, dy)`
/// (pointing toward the head). Open heads add two barb strokes to `open`; closed
/// heads add a filled triangle to `fill`.
#[allow(clippy::too_many_arguments)]
fn push_arrow_head(
    open: &mut PathBuilder,
    fill: &mut PathBuilder,
    a: &Arrow,
    dpi: f64,
    px: f32,
    py: f32,
    dx: f64,
    dy: f64,
) {
    let Some([_, b1, b2]) = arrow_head_points(a, dpi, px, py, dx, dy) else {
        return;
    };
    if a.closed {
        fill.move_to(px, py);
        fill.line_to(b1.0, b1.1);
        fill.line_to(b2.0, b2.1);
        fill.close();
    } else {
        open.move_to(b1.0, b1.1);
        open.line_to(px, py);
        open.move_to(b2.0, b2.1);
        open.line_to(px, py);
    }
}

/// Set one shaped run along a polyline baseline.
///
/// Each glyph keeps the pen position shaping gave it (`gx[i]`, device px) and is
/// re-placed at the point that far along the resolved path, rotated to the local
/// tangent. The run is emitted one glyph at a time through the backend's normal
/// `draw_text`, so raster, SVG and PDF all get correct output — including halos,
/// per-glyph colours and clipping — without any backend changes.
///
/// Assumes one glyph per character: the per-glyph label slice used for PDF
/// `ToUnicode` and SVG `<text>` falls back to the whole label if shaping produced
/// a different glyph count (ligatures, complex scripts), which is why
/// `vl_text_path_grob()` documents itself as Latin-oriented.
pub(super) fn draw_text_on_path<B: RenderBackend>(
    b: &mut B,
    run: &TextRun,
    tp: &TextPath,
    vp: &Vp,
    t: Transform,
    clip: &Clip,
) {
    let n = run
        .gid
        .len()
        .min(run.gx.len())
        .min(run.gy.len())
        .min(run.gsize.len())
        .min(run.gpath.len())
        .min(run.gface.len());
    if n == 0 {
        return;
    }
    // Resolve the baseline to device px, dropping repeated points (a zero-length
    // segment has no tangent).
    let mut ptx: Vec<f64> = Vec::with_capacity(tp.px.len());
    let mut pty: Vec<f64> = Vec::with_capacity(tp.py.len());
    for i in 0..tp.px.len().min(tp.py.len()) {
        let (qx, qy) = (
            vp.x_pos(
                tp.px[i],
                tp.pxu
                    .get(i)
                    .copied()
                    .unwrap_or(Unit::from_code_off(0, 0.0)),
            ),
            vp.y_pos(
                tp.py[i],
                tp.pyu
                    .get(i)
                    .copied()
                    .unwrap_or(Unit::from_code_off(0, 0.0)),
            ),
        );
        if let (Some(&lx), Some(&ly)) = (ptx.last(), pty.last()) {
            if (qx - lx).abs() < 1e-9 && (qy - ly).abs() < 1e-9 {
                continue;
            }
        }
        ptx.push(qx);
        pty.push(qy);
    }
    if ptx.len() < 2 {
        return;
    }
    // Cumulative arc length at each vertex.
    let mut cum: Vec<f64> = Vec::with_capacity(ptx.len());
    cum.push(0.0);
    for i in 1..ptx.len() {
        let d = ((ptx[i] - ptx[i - 1]).powi(2) + (pty[i] - pty[i - 1]).powi(2)).sqrt();
        cum.push(cum[i - 1] + d);
    }
    let total = *cum.last().expect("cum is non-empty");
    if total <= 0.0 {
        return;
    }
    // `hjust` slides the run along the baseline, mirroring what it does to a
    // straight label: 0 starts at the path start, 1 ends at the path end.
    let start = run.hjust * (total - run.w);
    // Perpendicular offset, points -> device px, same scale glyph sizes use.
    let off_px = tp.offset * vp.dpi / 72.0;

    // Point and tangent angle (radians, +y down in device space) at arc length s.
    let at = |s: f64| -> (f64, f64, f64) {
        let s = s.clamp(0.0, total);
        let mut k =
            match cum.binary_search_by(|v| v.partial_cmp(&s).unwrap_or(std::cmp::Ordering::Less)) {
                Ok(i) => i,
                Err(i) => i.saturating_sub(1),
            };
        k = k.min(ptx.len() - 2);
        let seg = cum[k + 1] - cum[k];
        let u = if seg > 0.0 { (s - cum[k]) / seg } else { 0.0 };
        let (dx, dy) = (ptx[k + 1] - ptx[k], pty[k + 1] - pty[k]);
        (ptx[k] + u * dx, pty[k] + u * dy, dy.atan2(dx))
    };

    let bounds: Vec<usize> = run
        .label
        .char_indices()
        .map(|(bi, _)| bi)
        .chain(std::iter::once(run.label.len()))
        .collect();
    let exact = n + 1 == bounds.len();

    // Two rounds when there is a halo: every glyph stroked, then every glyph
    // filled.
    //
    // Fanning one run out into per-glyph runs quietly broke the invariant the
    // raster backend spells out for ordinary text -- "every glyph is stroked
    // before *any* is filled, so a wide halo on one glyph cannot paint over the
    // neighbour that was already filled". Doing stroke-then-fill per glyph meant
    // each glyph's halo chewed into the previous one, which on a tight curve ate
    // the letters visibly.
    //
    // Round 1 asks for a stroke with a fully transparent fill; round 2 fills with
    // no halo. Unhaloed text runs round 2 only, so the common path is unchanged.
    let passes: &[bool] = if run.halo.is_some() {
        &[true, false]
    } else {
        &[false]
    };
    for &halo_pass in passes {
        for i in 0..n {
            let (cx, cy, ang) = at(start + run.gx[i]);
            // Glyphs follow the tangent unconditionally, which is what SVG
            // `textPath` does: on the underside of a closed curve they read
            // upside-down. Flipping them individually would turn the run into
            // mirror-writing, so the fix is to reverse the path, not the glyph.
            // Normal to the path, pointing left of travel in device space (+y down).
            let (nx, ny) = (ang.sin() * off_px, -ang.cos() * off_px);
            let glyph_label: &str = if exact {
                &run.label[bounds[i]..bounds[i + 1]]
            } else {
                run.label
            };
            let one = TextRun {
                // `w = 0` with `hjust = 0` puts this glyph's pen exactly at (ax, ay);
                // the along-path offset is already baked into the point.
                ax: cx + nx,
                ay: cy + ny,
                w: 0.0,
                h: run.h,
                hjust: 0.0,
                vjust: run.vjust,
                // Device y grows downward, `rot` is counter-clockwise in user space.
                rot: -ang.to_degrees(),
                // A transparent fill on the halo pass leaves the stroke alone.
                color: if halo_pass { TRANSPARENT } else { run.color },
                gid: &run.gid[i..i + 1],
                gx: &ZERO_GX,
                gy: &run.gy[i..i + 1],
                gsize: &run.gsize[i..i + 1],
                gpath: &run.gpath[i..i + 1],
                gface: &run.gface[i..i + 1],
                gcolor: if halo_pass {
                    &[]
                } else if run.gcolor.len() > i {
                    &run.gcolor[i..i + 1]
                } else {
                    &[]
                },
                // vl_tex() labels can't be set on a path (vl_text_path_grob() takes
                // plain strings), so a path run never has rules or gtext.
                rules: &[],
                gtext: "",
                spans: &[],
                halo: if halo_pass { run.halo } else { None },
                label: glyph_label,
                family: run.family,
                primary: run.primary,
                face: run.face,
                size: run.size,
                lineheight: run.lineheight,
                dpi: run.dpi,
            };
            b.draw_text(&one, t, clip);
        }
    }
}

/// A fully transparent fill, for the halo-only pass of on-path text.
const TRANSPARENT: Rgba = Rgba {
    r: 0,
    g: 0,
    b: 0,
    a: 0,
};

/// The single-element `gx` every on-path glyph uses (its pen offset is folded
/// into the anchor instead).
static ZERO_GX: [f64; 1] = [0.0];

/// Draw a batch's arrowheads, `owner[k]` being the element head `k` belongs
/// to. An arrow without a fill of its own draws every head in one pass, filled
/// with `col`. One with its own fill paints its closed heads as grid does,
/// head after head in element order, each with its element's fill under
/// `alpha`: a later head covers an earlier one's outline, and a translucent
/// overlap shows twice. Drawing each head on its own is slow for many heads,
/// so they go into layers (see [`head_layers`]) in which no two overlap, and
/// each layer draws as one pass per fill.
#[allow(clippy::too_many_arguments)]
pub(super) fn draw_batch_arrows<B: RenderBackend>(
    b: &mut B,
    arrow: &Arrow,
    ends: &[(f32, f32, f64, f64)],
    owner: &[usize],
    col: Rgba,
    alpha: f64,
    style: &StrokeStyle,
    t: Transform,
    clip: &Clip,
    dpi: f64,
) {
    if !arrow.own_fill() || !arrow.closed {
        draw_arrows(b, arrow, ends, col, Some(col), style, t, clip, dpi);
        return;
    }
    // Each head's extent, padded by its outline and a pixel of antialiasing.
    let mitre = match style.join {
        crate::color::LineJoin::Mitre => style.miter.max(1.0),
        _ => 1.0,
    };
    let pad = style.width * 0.5 * mitre + 1.0;
    let mut heads = Vec::with_capacity(ends.len());
    let mut boxes = Vec::with_capacity(ends.len());
    for (k, &(px, py, dx, dy)) in ends.iter().enumerate() {
        if let Some(p) = arrow_head_points(arrow, dpi, px, py, dx, dy) {
            let xs = p.map(|q| q.0);
            let ys = p.map(|q| q.1);
            let lo = |v: [f32; 3]| v[0].min(v[1]).min(v[2]);
            let hi = |v: [f32; 3]| v[0].max(v[1]).max(v[2]);
            let bx = [lo(xs) - pad, lo(ys) - pad, hi(xs) + pad, hi(ys) + pad];
            if bx.iter().all(|v| v.is_finite()) {
                heads.push(k);
                boxes.push(bx);
            }
        }
    }
    let layers = head_layers(&boxes);
    let mut by_layer: Vec<Vec<usize>> = Vec::new();
    for (j, &l) in layers.iter().enumerate() {
        if by_layer.len() <= l {
            by_layer.resize_with(l + 1, Vec::new);
        }
        by_layer[l].push(heads[j]);
    }
    let mut part: Vec<(f32, f32, f64, f64)> = Vec::new();
    for layer in &by_layer {
        // The heads of one layer do not overlap, so heads that share a fill
        // draw together in any order.
        let mut fills: Vec<Option<Rgba>> = Vec::new();
        for &k in layer {
            let f = arrow.fill_at(owner[k], col, alpha);
            if !fills.contains(&f) {
                fills.push(f);
            }
        }
        for f in fills {
            part.clear();
            part.extend(
                layer
                    .iter()
                    .filter(|&&k| arrow.fill_at(owner[k], col, alpha) == f)
                    .map(|&k| ends[k]),
            );
            draw_arrows(b, arrow, &part, col, f, style, t, clip, dpi);
        }
    }
}

/// Paint layers for boxes `[x0, y0, x1, y1]` in paint order: each box goes one
/// layer above the highest layer it overlaps, so the boxes of a layer never
/// overlap and drawing the layers in turn keeps every overlapping pair in
/// order. Overlap is judged on a grid of cells; a shared cell counts as an
/// overlap, which can add a layer but never reorders. Layers count from 0.
fn head_layers(boxes: &[[f32; 4]]) -> Vec<usize> {
    const CELLS: usize = 64;
    if boxes.is_empty() {
        return Vec::new();
    }
    let (mut x0, mut y0) = (f32::INFINITY, f32::INFINITY);
    let (mut x1, mut y1) = (f32::NEG_INFINITY, f32::NEG_INFINITY);
    for bx in boxes {
        x0 = x0.min(bx[0]);
        y0 = y0.min(bx[1]);
        x1 = x1.max(bx[2]);
        y1 = y1.max(bx[3]);
    }
    let wx = ((x1 - x0) / CELLS as f32).max(1e-6);
    let wy = ((y1 - y0) / CELLS as f32).max(1e-6);
    let cell = |v: f32, lo: f32, w: f32| (((v - lo) / w) as usize).min(CELLS - 1);
    let mut top = vec![0usize; CELLS * CELLS];
    boxes
        .iter()
        .map(|bx| {
            let (cx0, cx1) = (cell(bx[0], x0, wx), cell(bx[2], x0, wx));
            let (cy0, cy1) = (cell(bx[1], y0, wy), cell(bx[3], y0, wy));
            let mut l = 0;
            for cy in cy0..=cy1 {
                for cx in cx0..=cx1 {
                    l = l.max(top[cy * CELLS + cx]);
                }
            }
            for cy in cy0..=cy1 {
                for cx in cx0..=cx1 {
                    top[cy * CELLS + cx] = l + 1;
                }
            }
            l
        })
        .collect()
}

/// Draw arrowheads: `ends` is a list of `(point, incoming-direction)` already
/// resolved to local px. Open barbs stroke in `col`; closed heads fill with
/// `fill` (none leaves them hollow) and are outlined in `col`, as grid draws
/// them.
#[allow(clippy::too_many_arguments)]
pub(super) fn draw_arrows<B: RenderBackend>(
    b: &mut B,
    arrow: &Arrow,
    ends: &[(f32, f32, f64, f64)],
    col: Rgba,
    fill: Option<Rgba>,
    style: &StrokeStyle,
    t: Transform,
    clip: &Clip,
    dpi: f64,
) {
    let mut open = PathBuilder::new();
    let mut heads = PathBuilder::new();
    for &(px, py, dx, dy) in ends {
        push_arrow_head(&mut open, &mut heads, arrow, dpi, px, py, dx, dy);
    }
    if let Some(path) = open.finish() {
        if style.width > 0.0 {
            b.stroke_lines(&path, t, col, style, clip);
        }
    }
    if let Some(path) = heads.finish() {
        if let Some(fill) = fill {
            fill_or_hatch(
                b,
                &path,
                t,
                &ResolvedPaint::Solid(fill),
                FillRule::Winding,
                clip,
            );
        }
        if style.width > 0.0 {
            b.stroke_lines(&path, t, col, style, clip);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn overlapping_heads_go_to_later_layers_and_apart_ones_share_one() {
        let boxes = [
            [0.0, 0.0, 10.0, 10.0],
            [5.0, 5.0, 15.0, 15.0],
            [90.0, 90.0, 100.0, 100.0],
            [8.0, 8.0, 12.0, 12.0],
        ];
        assert_eq!(head_layers(&boxes), vec![0, 1, 0, 2]);
        assert!(head_layers(&[]).is_empty());
    }

    #[test]
    fn an_arrow_fills_heads_with_the_line_colour_unless_it_has_its_own() {
        let red = Rgba {
            r: 255,
            g: 0,
            b: 0,
            a: 255,
        };
        let blue = Rgba {
            r: 0,
            g: 0,
            b: 255,
            a: 255,
        };
        let clear = Rgba {
            r: 0,
            g: 0,
            b: 0,
            a: 0,
        };
        let mut a = Arrow {
            angle: 30.0,
            len: 0.1,
            ends: 2,
            closed: true,
            fill: Vec::new(),
        };
        assert_eq!(a.fill_at(3, red, 0.5), Some(red));
        a.fill = vec![blue, clear];
        assert_eq!(a.fill_at(0, red, 0.5).map(|c| c.a), Some(128));
        assert_eq!(a.fill_at(1, red, 1.0), None);
        assert_eq!(a.slice(1, 2).fill, vec![clear]);
        assert_eq!(a.gather(&[1, 0], 2).fill, vec![clear, blue]);
    }
}

//! Read-only queries over a compiled scene (geometry, lint, pick, fonts,
//! elements, hit testing). Each answers from the recorded render walk, so they
//! agree with each other and with what is drawn.

use super::*;
use crate::geom::Part;

/// The device-px box of a label's text: from its first glyph's pen position
/// to the advance of its last glyph that is not white space, as tall as its
/// line box. A label set in a box (`vl_text_grob(width = )`, a plot title set
/// across its band) records that whole box, which can be far wider than the
/// words in it, so a lint rule comparing boxes would find the label where no
/// text is. Trailing white space does not widen the box (the shaper leaves it
/// out of a label's width too). Each line is set in its own direction, from
/// its first character of a strong bidi class, as the shaper sets it.
/// Right-to-left text ends at its left, so there the line starts at its
/// leftmost glyph that is not white space, and leading white space, at the
/// right, counts; the directional marks it starts with do not, as they have
/// no ink. `parts` is the label's recorded quad. `None` for anything that is
/// not a plain label with glyphs other than white space: text set along a
/// path, an empty or blank label, a degenerate box.
fn text_extent_bbox(node: &Node, parts: &[Part]) -> Option<(f64, f64, f64, f64)> {
    let Node::Text(TextNode {
        h,
        gid,
        gx,
        gy,
        gsize,
        gpath,
        gface,
        tpath,
        label,
        ..
    }) = node
    else {
        return None;
    };
    if tpath.is_some() {
        return None;
    }
    let n = gid
        .len()
        .min(gx.len())
        .min(gy.len())
        .min(gsize.len())
        .min(gpath.len())
        .min(gface.len());
    let runs = glyph_lines(&gy[..n], &gsize[..n]);
    // The label's lines that draw glyphs, one per run of glyphs; a label
    // wrapped into a box has more runs than lines, and then every run takes
    // the label's direction.
    let lines: Vec<&str> = crate::bidi::label_lines(label)
        .into_iter()
        .filter(|l| !l.is_empty())
        .collect();
    let per_line = lines.len() == runs.len();
    let (mut u0, mut u1) = (f64::INFINITY, f64::NEG_INFINITY);
    for (k, run) in runs.iter().enumerate() {
        let text = if per_line { lines[k] } else { label.as_str() };
        let rtl = crate::bidi::starts_right_to_left(text);
        // A right-to-left line's first characters are its rightmost glyphs.
        let mut marks = if rtl && (per_line || k == 0) {
            crate::bidi::leading_marks(text)
        } else {
            0
        };
        for i in run.clone().rev() {
            let space = crate::font::is_space_glyph_cached(&gpath[i], gface[i], gid[i]);
            if marks > 0 && space {
                marks -= 1;
                continue;
            }
            marks = 0;
            // White space at the end the text finishes at is left out.
            if !(rtl && space) {
                u0 = u0.min(gx[i]);
            }
            if rtl || !space {
                let adv =
                    crate::font::glyph_advance_cached(&gpath[i], gface[i], gid[i], gsize[i] as f32)
                        .unwrap_or(0.0);
                u1 = u1.max(gx[i] + adv);
            }
        }
    }
    if !(u0.is_finite() && u1.is_finite() && u1 > u0) {
        return None;
    }
    box_local_bbox(node, parts, (u0, 0.0, u1, *h))
}

/// The runs of a label's glyphs that sit on one line: a glyph whose baseline
/// is more than half its size from the one before starts a new line. Marks
/// and sub/superscripts shift a glyph by less.
fn glyph_lines(gy: &[f64], gsize: &[f64]) -> Vec<std::ops::Range<usize>> {
    let mut runs = Vec::new();
    let mut start = 0;
    for i in 1..gy.len() {
        if (gy[i] - gy[i - 1]).abs() > 0.5 * gsize[i].max(gsize[i - 1]) {
            runs.push(start..i);
            start = i;
        }
    }
    if start < gy.len() {
        runs.push(start..gy.len());
    }
    runs
}

/// The device-px box of a label's inked glyphs (see [`text_extent_bbox`] for
/// the frame).
fn text_ink_bbox(node: &Node, parts: &[Part]) -> Option<(f64, f64, f64, f64)> {
    box_local_bbox(node, parts, text_ink_local(node)?)
}

/// The ink box of a label's glyphs (and a `vl_tex()` label's rules) in the frame
/// of its recorded box: `u` from the box's left edge, `v` down from its top,
/// in local px. `None` when the label draws no ink or is set along a path.
fn text_ink_local(node: &Node) -> Option<(f64, f64, f64, f64)> {
    let Node::Text(TextNode {
        h,
        gid,
        gx,
        gy,
        gsize,
        gpath,
        gface,
        rules,
        tpath,
        ..
    }) = node
    else {
        return None;
    };
    if tpath.is_some() {
        return None;
    }
    let n = gid
        .len()
        .min(gx.len())
        .min(gy.len())
        .min(gsize.len())
        .min(gpath.len())
        .min(gface.len());
    let mut acc: Option<(f64, f64, f64, f64)> = None;
    let mut add = |a: (f64, f64, f64, f64)| {
        acc = Some(match acc {
            None => a,
            Some(b) => (b.0.min(a.0), b.1.min(a.1), b.2.max(a.2), b.3.max(a.3)),
        });
    };
    for i in 0..n {
        let Some(outline) =
            crate::font::glyph_outline_cached(&gpath[i], gface[i], gid[i], gsize[i] as f32)
        else {
            continue;
        };
        let b = outline.bounds();
        // The glyph's origin sits `gx` right of the box's left edge and `gy`
        // above its bottom; its outline's y runs up.
        let v = *h - gy[i];
        add((
            gx[i] + b.left() as f64,
            v - b.bottom() as f64,
            gx[i] + b.right() as f64,
            v - b.top() as f64,
        ));
    }
    for r in rules {
        add((r.x, *h - r.y - r.h, r.x + r.w, *h - r.y));
    }
    acc.filter(|a| a.0.is_finite() && a.1.is_finite() && a.2.is_finite() && a.3.is_finite())
}

/// `local`, a box in a label's own frame (`u` from its box's left edge, `v`
/// down from its top, in local px), in device px: mapped through the label's
/// recorded quad (which carries its anchor, rotation and viewport), then
/// bounded.
fn box_local_bbox(
    node: &Node,
    parts: &[Part],
    local: (f64, f64, f64, f64),
) -> Option<(f64, f64, f64, f64)> {
    let Node::Text(TextNode { w, h, .. }) = node else {
        return None;
    };
    let [Part::Fill { rings, .. }] = parts else {
        return None;
    };
    let q = rings.first().filter(|r| r.len() == 4)?;
    if !(*w > 0.0 && *h > 0.0) {
        return None;
    }
    let (ux, uy) = ((q[1].0 - q[0].0) / w, (q[1].1 - q[0].1) / w);
    let (vx, vy) = ((q[3].0 - q[0].0) / h, (q[3].1 - q[0].1) / h);
    let at = |u: f64, v: f64| (q[0].0 + u * ux + v * vx, q[0].1 + u * uy + v * vy);
    let (u0, v0, u1, v1) = local;
    let pts = [at(u0, v0), at(u1, v0), at(u1, v1), at(u0, v1)];
    let x0 = pts.iter().map(|p| p.0).fold(f64::INFINITY, f64::min);
    let y0 = pts.iter().map(|p| p.1).fold(f64::INFINITY, f64::min);
    let x1 = pts.iter().map(|p| p.0).fold(f64::NEG_INFINITY, f64::max);
    let y1 = pts.iter().map(|p| p.1).fold(f64::NEG_INFINITY, f64::max);
    Some((x0, y0, x1, y1)).filter(|b| b.0.is_finite() && b.1.is_finite())
}

/// Axis-aligned device-px bounding box `(min_x, min_y, max_x, max_y)` of a clip
/// shape (its local rect/path corners mapped through its own transform). Used by
/// `resolved_geometry` to draw the clip region in the debug overlay.
fn clip_shape_bbox(shape: &ClipShape) -> (f64, f64, f64, f64) {
    let (corners, t) = match shape {
        ClipShape::Rect { w, h, transform } => {
            (vec![(0.0, 0.0), (*w, 0.0), (*w, *h), (0.0, *h)], *transform)
        }
        ClipShape::Path {
            path, transform, ..
        } => {
            let b = path.bounds();
            (
                vec![
                    (b.left() as f64, b.top() as f64),
                    (b.right() as f64, b.top() as f64),
                    (b.right() as f64, b.bottom() as f64),
                    (b.left() as f64, b.bottom() as f64),
                ],
                *transform,
            )
        }
    };
    let map = |x: f64, y: f64| {
        (
            t.sx as f64 * x + t.kx as f64 * y + t.tx as f64,
            t.ky as f64 * x + t.sy as f64 * y + t.ty as f64,
        )
    };
    let (mut minx, mut miny, mut maxx, mut maxy) = (
        f64::INFINITY,
        f64::INFINITY,
        f64::NEG_INFINITY,
        f64::NEG_INFINITY,
    );
    for (x, y) in corners {
        let (dx, dy) = map(x, y);
        minx = minx.min(dx);
        miny = miny.min(dy);
        maxx = maxx.max(dx);
        maxy = maxy.max(dy);
    }
    (minx, miny, maxx, maxy)
}

/// Build the intersection clip `Mask` for a resolved clip chain (device px), or
/// `None` when there is no clip. Used by `hit_test`: the mask is built
/// **aliased** (no fractional edge coverage), so a pixel exactly on a clip
/// boundary is fully in or fully out. (Real rendering uses the raster
/// backend's own anti-aliased `mask_for`.)
fn build_clip_mask(w: u32, h: u32, chain: &[ClipShape]) -> Option<Mask> {
    if chain.is_empty() {
        return None;
    }
    let aa = false; // aliased: a pixel is either in the clip or out of it
    let mut m = Mask::new(w, h)?;
    if let Some(p) = rect_path(0.0, 0.0, w as f64, h as f64) {
        m.fill_path(&p, FillRule::Winding, aa, Transform::identity());
    }
    for shape in chain {
        match shape {
            ClipShape::Rect {
                w: rw,
                h: rh,
                transform,
            } => match rect_path(0.0, 0.0, *rw, *rh) {
                Some(r) => intersect_fit(&mut m, &r, FillRule::Winding, *transform),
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
    Some(m)
}

/// Intersect the (aliased) hit-test clip mask with a clip region, cut to the
/// page first when it reaches far past it, as the raster backend's own clip
/// masks are: tiny-skia's mask fill cannot take such geometry, so an uncut
/// far clip region would hide every element from `vl_hit_test()`.
fn intersect_fit(m: &mut Mask, path: &tiny_skia::Path, rule: FillRule, t: Transform) {
    match crate::render::fit::fitted_fill(path, t, m.width(), m.height()) {
        Some((p, t)) => m.intersect_path(&p, rule, false, t),
        None => m.clear(),
    }
}

/// Map a local-pixel axis-aligned bbox through a viewport's affine transform to a
/// device-pixel bbox (the min/max of the four mapped corners; handles rotation).
/// A short, stable name for a node kind, used by the linter and by
/// `vl_profile_render()`. Empty for structural markers (group/panel/subraster
/// brackets), which draw nothing.
/// `0xRRGGBBAA` as an f64. The lint table reports colours this way because the
/// value does not fit in a signed 32-bit integer -- red >= 128 sets the sign bit
/// -- and R has no unsigned integer type to receive it.
fn pack_rgba(c: Rgba) -> f64 {
    ((c.r as u32) << 24 | (c.g as u32) << 16 | (c.b as u32) << 8 | c.a as u32) as f64
}

fn node_kind(node: &Node) -> &'static str {
    match node {
        Node::Rect(_) | Node::Rects(_) => "rect",
        Node::RoundRect(_) => "roundrect",
        Node::Circle(_) | Node::Circles(_) => "circle",
        Node::Markers(_) => "points",
        Node::Hexagons(_) => "hexagon",
        Node::Sectors(_) => "sector",
        Node::Segments(_) => "segments",
        Node::Loop(_) => "loop",
        Node::Lines(_) => "lines",
        Node::Polygon(_) => "polygon",
        Node::Path(_) => "path",
        Node::Text(_) => "text",
        Node::Image(_) => "raster",
        _ => "",
    }
}

/// How many elements a node draws (1 for single-shape marks).
fn node_count(node: &Node) -> usize {
    match node {
        Node::Rects(RectsNode { x, .. })
        | Node::Circles(CirclesNode { x, .. })
        | Node::Markers(MarkersNode { x, .. })
        | Node::Hexagons(HexagonsNode { x, .. })
        | Node::Sectors(SectorsNode { x, .. })
        | Node::Loop(LoopNode { x, .. }) => x.len(),
        Node::Segments(SegmentsNode { x0, .. }) => x0.len(),
        _ => 1,
    }
}

/// How many elements a node contributes to the element table and the pick
/// table: a batched mark one per element (over the columns that define an
/// element), a single-shape keyable mark one when keyed, anything else none.
/// Element `i` here is element `i` of the recording.
fn elem_count(node: &Node) -> usize {
    let min = |v: &[usize]| v.iter().copied().min().unwrap_or(0);
    match node {
        Node::Rects(RectsNode { x, y, w, h, .. }) => min(&[x.len(), y.len(), w.len(), h.len()]),
        Node::Circles(CirclesNode { x, y, r, .. }) => min(&[x.len(), y.len(), r.len()]),
        Node::Markers(MarkersNode { x, y, size, .. }) => min(&[x.len(), y.len(), size.len()]),
        Node::Hexagons(HexagonsNode { x, y, .. }) => min(&[x.len(), y.len()]),
        Node::Sectors(SectorsNode {
            x,
            y,
            r0,
            r1,
            theta0,
            theta1,
            ..
        }) => min(&[
            x.len(),
            y.len(),
            r0.len(),
            r1.len(),
            theta0.len(),
            theta1.len(),
        ]),
        Node::Segments(SegmentsNode { x0, y0, x1, y1, .. }) => {
            min(&[x0.len(), y0.len(), x1.len(), y1.len()])
        }
        // Loops count only when keyed: a graph's unkeyed self-loops are not
        // marks a host addresses.
        Node::Loop(LoopNode {
            x,
            y,
            size,
            foot,
            angle,
            width,
            keys,
            ..
        }) if !keys.is_empty() => min(&[
            x.len(),
            y.len(),
            size.len(),
            foot.len(),
            angle.len(),
            width.len(),
        ]),
        Node::Text(TextNode { key, .. })
        | Node::RoundRect(RoundRectNode { key, .. })
        | Node::Path(PathNode { key, .. })
        | Node::Polygon(PolygonNode { key, .. })
        | Node::Lines(LinesNode { key, .. })
        | Node::Image(ImageNode { key, .. }) => usize::from(key.is_some()),
        _ => 0,
    }
}

/// The data key of element `i` of a node, if it has one.
fn elem_key(node: &Node, i: usize) -> Option<&str> {
    match node {
        Node::Rects(RectsNode { keys, .. })
        | Node::Circles(CirclesNode { keys, .. })
        | Node::Markers(MarkersNode { keys, .. })
        | Node::Hexagons(HexagonsNode { keys, .. })
        | Node::Sectors(SectorsNode { keys, .. })
        | Node::Segments(SegmentsNode { keys, .. })
        | Node::Loop(LoopNode { keys, .. }) => key_at(keys, i),
        Node::Text(TextNode { key, .. })
        | Node::RoundRect(RoundRectNode { key, .. })
        | Node::Path(PathNode { key, .. })
        | Node::Polygon(PolygonNode { key, .. })
        | Node::Lines(LinesNode { key, .. })
        | Node::Image(ImageNode { key, .. }) => key.as_deref(),
        _ => None,
    }
}

/// The `kind` the pick table (`vl_nearest()`, `vl_element_geometry()`) reports
/// for a keyable node; empty for a node that is never picked.
fn pick_kind(node: &Node) -> &'static str {
    match node {
        Node::Segments(_) => "segment",
        Node::Lines(_) => "line",
        Node::Polygon(_) => "polygon",
        Node::Path(_) => "path",
        Node::Circles(_) | Node::Markers(_) => "point",
        Node::Rects(_) => "rect",
        Node::Hexagons(_) => "hexagon",
        Node::Sectors(_) => "sector",
        Node::Text(_) => "text",
        Node::RoundRect(_) => "roundrect",
        Node::Loop(_) => "loop",
        Node::Image(_) => "raster",
        _ => "",
    }
}

/// The device-px bounds of a clip shape (a path clip is reduced to its bbox --
/// enough for "is this entirely clipped away", which is all the linter asks).
fn clip_bbox(c: &ClipShape) -> Option<(f64, f64, f64, f64)> {
    match c {
        ClipShape::Rect { w, h, transform } => {
            let vpx = Vp {
                transform: *transform,
                w: *w,
                h: *h,
                xscale: (0.0, 1.0),
                yscale: (0.0, 1.0),
                dpi: 96.0,
                origin: (0.0, 0.0),
                exact: crate::units::Affine::from_transform(*transform),
            };
            Some(dev_bbox(&vpx, 0.0, 0.0, *w, *h))
        }
        ClipShape::Path {
            path, transform, ..
        } => {
            let b = path.bounds();
            let vpx = Vp {
                transform: *transform,
                w: 1.0,
                h: 1.0,
                xscale: (0.0, 1.0),
                yscale: (0.0, 1.0),
                dpi: 96.0,
                origin: (0.0, 0.0),
                exact: crate::units::Affine::from_transform(*transform),
            };
            Some(dev_bbox(
                &vpx,
                b.left() as f64,
                b.top() as f64,
                b.right() as f64,
                b.bottom() as f64,
            ))
        }
    }
}

pub(super) fn dev_bbox(vp: &Vp, lx0: f64, ly0: f64, lx1: f64, ly1: f64) -> (f64, f64, f64, f64) {
    let t = vp.transform;
    let (sx, ky, kx, sy, tx, ty) = (
        t.sx as f64,
        t.ky as f64,
        t.kx as f64,
        t.sy as f64,
        t.tx as f64,
        t.ty as f64,
    );
    let corners = [(lx0, ly0), (lx1, ly0), (lx1, ly1), (lx0, ly1)];
    let mut dx0 = f64::INFINITY;
    let mut dy0 = f64::INFINITY;
    let mut dx1 = f64::NEG_INFINITY;
    let mut dy1 = f64::NEG_INFINITY;
    for (px, py) in corners {
        let dx = sx * px + kx * py + tx;
        let dy = ky * px + sy * py + ty;
        dx0 = dx0.min(dx);
        dy0 = dy0.min(dy);
        dx1 = dx1.max(dx);
        dy1 = dy1.max(dy);
    }
    (dx0, dy0, dx1, dy1)
}

impl Scene {
    /// Body of the `content_bbox` R method (see the `#[extendr]` impl in `ffi.rs`).
    pub(super) fn build_content_bbox(&self) -> extendr_api::Result<Vec<i32>> {
        let pm = self.cached_pixmap()?;
        let w = self.w_px as usize;
        let (mut minx, mut miny, mut maxx, mut maxy) = (usize::MAX, usize::MAX, 0usize, 0usize);
        let mut any = false;
        for (i, p) in pm.pixels().iter().enumerate() {
            if p.alpha() > 0 {
                let (x, y) = (i % w, i / w);
                any = true;
                minx = minx.min(x);
                miny = miny.min(y);
                maxx = maxx.max(x);
                maxy = maxy.max(y);
            }
        }
        Ok(if any {
            vec![minx as i32, miny as i32, maxx as i32, maxy as i32]
        } else {
            Vec::new()
        })
    }

    /// Body of the `resolved_geometry` R method (see the `#[extendr]` impl in `ffi.rs`).
    pub(super) fn build_resolved_geometry(&self) -> List {
        let resolved = self.resolve_all();
        let n = resolved.len();
        let mut id = Vec::with_capacity(n);
        let mut parent = Vec::with_capacity(n);
        let mut w_px = Vec::with_capacity(n);
        let mut h_px = Vec::with_capacity(n);
        let mut transform: Vec<Robj> = Vec::with_capacity(n);
        let mut has_layout = Vec::with_capacity(n);
        let mut xedges: Vec<Robj> = Vec::with_capacity(n);
        let mut yedges: Vec<Robj> = Vec::with_capacity(n);
        let mut xoff = Vec::with_capacity(n);
        let mut yoff = Vec::with_capacity(n);
        let mut has_clip = Vec::with_capacity(n);
        let mut clip: Vec<Robj> = Vec::with_capacity(n);
        for (i, rv) in resolved.iter().enumerate() {
            id.push(i as i32);
            parent.push(self.viewports[i].parent.map(|p| p as i32).unwrap_or(-1));
            let vp = &rv.vp;
            w_px.push(vp.w);
            h_px.push(vp.h);
            // A rebased viewport reports its unshifted transform, the
            // one that maps the local frame callers compute in.
            let t = if vp.origin == (0.0, 0.0) {
                crate::units::Affine::from_transform(vp.transform)
            } else {
                vp.exact
            };
            transform.push(Robj::from(vec![t.sx, t.ky, t.kx, t.sy, t.tx, t.ty]));
            match &self.viewports[i].layout {
                Some(layout) => {
                    let (xe, xo, ye, yo) = solve_layout(layout, vp.w, vp.h, self.dpi);
                    has_layout.push(1i32);
                    xedges.push(Robj::from(xe));
                    yedges.push(Robj::from(ye));
                    xoff.push(xo);
                    yoff.push(yo);
                }
                None => {
                    has_layout.push(0i32);
                    xedges.push(Robj::from(Vec::<f64>::new()));
                    yedges.push(Robj::from(Vec::<f64>::new()));
                    xoff.push(0.0);
                    yoff.push(0.0);
                }
            }
            match rv.clip_chain.last() {
                Some(shape) => {
                    let (x0, y0, x1, y1) = clip_shape_bbox(shape);
                    has_clip.push(1i32);
                    clip.push(Robj::from(vec![x0, y0, x1, y1]));
                }
                None => {
                    has_clip.push(0i32);
                    clip.push(Robj::from(Vec::<f64>::new()));
                }
            }
        }
        list!(
            id = id,
            parent = parent,
            w_px = w_px,
            h_px = h_px,
            transform = List::from_values(transform),
            has_layout = has_layout,
            xedges = List::from_values(xedges),
            yedges = List::from_values(yedges),
            xoff = xoff,
            yoff = yoff,
            has_clip = has_clip,
            clip = List::from_values(clip)
        )
    }

    /// Body of the `lint_table` R method (see the `#[extendr]` impl in `ffi.rs`).
    pub(super) fn build_lint_table(&self) -> List {
        let resolved = self.resolve_all();
        let rec = self.recording();
        let n = self.nodes.len();
        let (mut kind, mut name, mut id) = (
            Vec::with_capacity(n),
            Vec::with_capacity(n),
            Vec::with_capacity(n),
        );
        // The node's position in the draw order. Stable within one compile, and
        // shared with `element_table()` so the per-node and per-element views of
        // the same scene can be joined.
        let mut node_ix: Vec<i32> = Vec::with_capacity(n);
        let (mut x0, mut y0, mut x1, mut y1) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
        let (mut cx0, mut cy0, mut cx1, mut cy1) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
        // A label's inked glyphs, which is where two labels can actually
        // collide: the line box above reaches the font's ascent and descent
        // whatever the letters, so two lines of text set close together touch
        // with no glyph near the other. The node's box for anything else.
        let (mut ix0, mut iy0, mut ix1, mut iy1) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
        let (mut nelem, mut alpha, mut has_fill, mut has_col) =
            (Vec::new(), Vec::new(), Vec::new(), Vec::new());
        let (mut font_px, mut col_rgba, mut label) = (Vec::new(), Vec::new(), Vec::new());
        let mut notdef: Vec<i32> = Vec::new();
        // The fill as a colour, plus what kind of paint it is: a gradient or a
        // pattern has no single colour, and a rule that reasons about colour
        // (contrast, CVD confusion) must be able to tell that case apart from a
        // solid rather than silently reading a stop out of it.
        let (mut fill_rgba, mut fill_kind) = (Vec::new(), Vec::new());
        // Stroke width and viewport, in device px and viewport id respectively.
        let (mut lwd_px, mut vp_ix) = (Vec::new(), Vec::new());
        // The node's viewport extent in device px, which is NOT the clip box: an
        // unclipped viewport reports the whole page as its clip, so a mark
        // escaping its viewport is only visible by comparing against this.
        let (mut vx0, mut vy0, mut vx1, mut vy1) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
        // A batch with per-element colours: each distinct painting colour, group
        // alpha folded in, packed as in `fill`/`col` and joined by ";" ("" for
        // any other node). `fill`/`col` then hold the first of them.
        let (mut elem_fill, mut elem_col) = (Vec::new(), Vec::new());
        // For a batch with per-element fills: 1 when every element's fill is
        // opaque once the group alpha is folded in, else 0; -1 for any other
        // node. A batch covers what is under it only where it is opaque.
        let mut elem_opaque: Vec<i32> = Vec::new();

        let mut acc_stack: Vec<GparAcc> = Vec::new();
        for (i, (vp_id, node)) in self.nodes.iter().enumerate() {
            let k = node_kind(node);
            if k.is_empty() {
                continue; // structural marker, nothing drawn
            }
            let rv = &resolved[*vp_id];
            let vp = &rv.vp;
            let acc = match node.gp() {
                Some(g) => rv.gp_acc.apply(g),
                None => rv.gp_acc.clone(),
            };
            let mut gp = acc.resolve();
            // A batch reports its most opaque element's alpha (it is invisible
            // only if every element is) and its thinnest positive stroke width
            // (it has a hairline if any element is one).
            let mut node_alpha = acc.alpha;
            let mut node_lwd = gp.lwd_px(self.dpi) as f64;
            let (efill, ecol, eopaque) = match node.elem_style() {
                Some(st) => {
                    let n = node.styled_len();
                    if !st.alpha.is_empty() {
                        node_alpha = (0..n)
                            .map(|i| acc.alpha * st.alpha_at(i))
                            .fold(0.0, f64::max);
                    }
                    if !st.lwd.is_empty() {
                        let thinnest = (0..n)
                            .map(|i| match st.lwd.get(i).filter(|w| w.is_finite()) {
                                Some(&w) => w.max(0.0) * self.dpi / 96.0,
                                None => node_lwd,
                            })
                            .filter(|&w| w > 0.0)
                            .fold(f64::INFINITY, f64::min);
                        node_lwd = if thinnest.is_finite() { thinnest } else { 0.0 };
                    }
                    // Per-element opacities fade a shared solid colour element
                    // by element, so the shared colour stands in for each one.
                    let per_alpha = !st.alpha.is_empty();
                    let shared_fill = match &acc.fill {
                        Some(Paint::Solid(c)) if per_alpha => vec![*c; n],
                        _ => Vec::new(),
                    };
                    let shared_col = match acc.col {
                        Some(c) if per_alpha && acc.col_paint.is_none() => vec![c; n],
                        _ => Vec::new(),
                    };
                    let fill_src = if st.fill.is_empty() {
                        &shared_fill
                    } else {
                        &st.fill
                    };
                    let col_src = if st.col.is_empty() {
                        &shared_col
                    } else {
                        &st.col
                    };
                    // Each element's colour as painted: its own opacity and the
                    // group alpha folded in.
                    let painted = |v: &[Rgba]| -> Vec<Rgba> {
                        v.iter()
                            .take(n)
                            .enumerate()
                            .map(|(i, c)| c.with_alpha(acc.alpha * st.alpha_at(i)))
                            .collect()
                    };
                    let (efills, ecols) = (painted(fill_src), painted(col_src));
                    let opaque = if fill_src.is_empty() {
                        -1
                    } else {
                        i32::from(efills.iter().all(|c| c.a == 255))
                    };
                    let fills = painting_colours(&efills, 1.0);
                    let cols = painting_colours(&ecols, 1.0);
                    if !fill_src.is_empty() {
                        gp.fill = fills.first().map(|c| Paint::Solid(*c));
                    }
                    if !col_src.is_empty() {
                        gp.col = cols.first().copied();
                        gp.col_paint = None;
                    }
                    (joined_rgba(&fills), joined_rgba(&cols), opaque)
                }
                None => (String::new(), String::new(), -1),
            };
            // The union of the node's recorded element geometry; for a label,
            // the run of its text rather than the whole box it was set in.
            let parts = rec.get(i);
            let ink = parts
                .and_then(|els| els.first())
                .and_then(|p| text_ink_bbox(node, p));
            let bb = match parts
                .and_then(|els| els.first())
                .and_then(|p| text_extent_bbox(node, p))
                .or_else(|| {
                    parts.and_then(|els| els.iter().map(|p| parts_bbox(p)).fold(None, union_bbox))
                }) {
                Some(b) => b,
                None => continue, // nothing measurable (e.g. an empty batch)
            };
            // The innermost clip, in device px; the whole page when unclipped.
            let clip = rv
                .clip_chain
                .iter()
                .filter_map(clip_bbox)
                .fold(None::<(f64, f64, f64, f64)>, |a, c| match a {
                    None => Some(c),
                    Some(p) => Some((p.0.max(c.0), p.1.max(c.1), p.2.min(c.2), p.3.min(c.3))),
                })
                .unwrap_or((0.0, 0.0, self.w_px as f64, self.h_px as f64));

            let md = self.meta.get(i);
            kind.push(k.to_string());
            name.push(md.map(|m| m.name.clone()).unwrap_or_default());
            id.push(md.map(|m| m.id.clone()).unwrap_or_default());
            node_ix.push(i as i32);
            x0.push(bb.0);
            y0.push(bb.1);
            x1.push(bb.2);
            y1.push(bb.3);
            let ib = ink.unwrap_or(bb);
            ix0.push(ib.0);
            iy0.push(ib.1);
            ix1.push(ib.2);
            iy1.push(ib.3);
            cx0.push(clip.0);
            cy0.push(clip.1);
            cx1.push(clip.2);
            cy1.push(clip.3);
            nelem.push(node_count(node) as i32);
            alpha.push(node_alpha);
            has_fill.push(i32::from(gp.fill.is_some()));
            has_col.push(i32::from(gp.col.is_some_and(|c| c.a > 0)));
            // Text-only fields; 0 / "" elsewhere.
            match node {
                Node::Text(TextNode {
                    gsize,
                    label: l,
                    gid,
                    ..
                }) => {
                    font_px.push(gsize.iter().cloned().fold(0.0_f64, f64::max));
                    label.push(l.clone());
                    // Glyph 0 is `.notdef` by OpenType convention: the shaper
                    // found no font on this machine with the character and the
                    // renderer will draw a tofu box. Counted here because the
                    // shaped glyph stream is the only place that knows -- the
                    // label string looks perfectly fine.
                    notdef.push(gid.iter().filter(|&&g| g == 0).count() as i32);
                }
                _ => {
                    font_px.push(0.0);
                    label.push(String::new());
                    notdef.push(0);
                }
            }
            // Packed as f64, not i32: `0xRRGGBBAA` does not fit in a signed
            // 32-bit integer once red reaches 128, and the sign bit silently ate
            // the red channel of every light colour (`#EEEEEE` unpacked to -18).
            // A double holds all 32 bits exactly and R has no unsigned integer.
            let c = gp.col.unwrap_or(Rgba {
                r: 0,
                g: 0,
                b: 0,
                a: 0,
            });
            col_rgba.push(pack_rgba(c));
            let (fk, fc) = match &gp.fill {
                None => (
                    "none",
                    Rgba {
                        r: 0,
                        g: 0,
                        b: 0,
                        a: 0,
                    },
                ),
                Some(Paint::Solid(c)) => ("solid", *c),
                Some(Paint::Linear { .. }) => (
                    "linear",
                    Rgba {
                        r: 0,
                        g: 0,
                        b: 0,
                        a: 0,
                    },
                ),
                Some(Paint::Radial { .. }) => (
                    "radial",
                    Rgba {
                        r: 0,
                        g: 0,
                        b: 0,
                        a: 0,
                    },
                ),
                Some(Paint::Pattern(_)) => (
                    "pattern",
                    Rgba {
                        r: 0,
                        g: 0,
                        b: 0,
                        a: 0,
                    },
                ),
                Some(Paint::Hatch { col, .. }) => ("hatch", *col),
            };
            fill_kind.push(fk.to_string());
            fill_rgba.push(pack_rgba(fc));
            lwd_px.push(node_lwd);
            vp_ix.push(*vp_id as i32);
            let (ox, oy) = vp.origin;
            let vb = dev_bbox(vp, -ox, -oy, vp.w - ox, vp.h - oy);
            vx0.push(vb.0);
            vy0.push(vb.1);
            vx1.push(vb.2);
            vy1.push(vb.3);
            elem_fill.push(efill);
            elem_col.push(ecol);
            elem_opaque.push(eopaque);
            acc_stack.clear();
        }
        list!(
            kind = kind,
            name = name,
            id = id,
            node = node_ix,
            vp = vp_ix,
            x0 = x0,
            y0 = y0,
            x1 = x1,
            y1 = y1,
            clip_x0 = cx0,
            clip_y0 = cy0,
            clip_x1 = cx1,
            clip_y1 = cy1,
            ink_x0 = ix0,
            ink_y0 = iy0,
            ink_x1 = ix1,
            ink_y1 = iy1,
            n = nelem,
            alpha = alpha,
            has_fill = has_fill,
            has_col = has_col,
            font_px = font_px,
            col = col_rgba,
            label = label,
            notdef = notdef,
            fill = fill_rgba,
            fill_kind = fill_kind,
            lwd_px = lwd_px,
            vp_x0 = vx0,
            vp_y0 = vy0,
            vp_x1 = vx1,
            vp_y1 = vy1,
            elem_fill = elem_fill,
            elem_col = elem_col,
            elem_opaque = elem_opaque
        )
    }

    /// Body of the `node_index` R method (see the `#[extendr]` impl in `ffi.rs`).
    pub(super) fn build_node_index(&self) -> List {
        let mut kind = Vec::with_capacity(self.nodes.len());
        let mut name = Vec::with_capacity(self.nodes.len());
        let mut n = Vec::with_capacity(self.nodes.len());
        for (i, (_, node)) in self.nodes.iter().enumerate() {
            kind.push(node_kind(node).to_string());
            name.push(self.meta.get(i).map(|m| m.name.clone()).unwrap_or_default());
            n.push(node_count(node) as i32);
        }
        list!(kind = kind, name = name, n = n)
    }

    /// Body of the `pick_table` R method (see the `#[extendr]` impl in `ffi.rs`).
    pub(super) fn build_pick_table(&self, px: f64, py: f64) -> List {
        let rec = self.recording();
        let (mut key, mut kind) = (Vec::new(), Vec::new());
        let (mut dist, mut gn) = (Vec::new(), Vec::new());
        let (mut gx, mut gy) = (Vec::new(), Vec::new());
        // Per-vertex ring index (1-based within the element): one per recorded
        // ring or polyline. Without it the concatenated `gx`/`gy` are lossy: a
        // client cannot tell where one ring ends, and joining the runs invents
        // a phantom edge from each ring's last vertex to the next ring's first.
        let mut gring: Vec<i32> = Vec::new();
        // Per element: the fill rule its rings are filled (and picked) under,
        // "evenodd" or "nonzero"; "" for geometry with no interior (a stroke,
        // a round mark's centre). A client needs it to test containment across
        // a path's rings the way this does.
        let mut rule: Vec<String> = Vec::new();

        for (ni, (_, node)) in self.nodes.iter().enumerate() {
            let knd = pick_kind(node);
            if knd.is_empty() {
                continue;
            }
            for ei in 0..elem_count(node) {
                let Some(k) = elem_key(node, ei) else {
                    continue;
                };
                let parts = rec
                    .get(ni)
                    .and_then(|e| e.get(ei))
                    .map_or(&[][..], |p| &p[..]);
                // Nothing drawn (an `NA` position, a segment its caps consumed):
                // nothing to point at.
                if parts.is_empty() {
                    continue;
                }
                // How the geometry is reported depends on the kind: a rect (or
                // upright rounded rect) as two opposite corners of its box, a
                // round mark as its centre, everything else (a turned rounded
                // rect too, whose box is not its shape) as its rings / polylines.
                let turned =
                    matches!(node, Node::RoundRect(RoundRectNode { rot, .. }) if *rot != 0.0);
                let runs = match knd {
                    "roundrect" if turned => parts_runs(parts),
                    "rect" | "roundrect" | "raster" => match parts_bbox(parts) {
                        Some((x0, y0, x1, y1)) => vec![vec![(x0, y0), (x1, y1)]],
                        None => continue,
                    },
                    _ => parts_runs(parts),
                };
                key.push(k.to_string());
                kind.push(knd.to_string());
                dist.push(parts_dist(parts, px, py));
                rule.push(parts_rule(parts).unwrap_or_default().to_string());
                gn.push(runs.iter().map(Vec::len).sum::<usize>() as i32);
                for (r, run) in runs.iter().enumerate() {
                    for &(x, y) in run {
                        gx.push(x);
                        gy.push(y);
                        gring.push(r as i32 + 1);
                    }
                }
            }
        }
        list!(
            key = key,
            kind = kind,
            dist = dist,
            n = gn,
            x = gx,
            y = gy,
            ring = gring,
            rule = rule
        )
    }

    /// The spatial index over the keyed elements, built on first use from the
    /// recording and memoised until the scene is drawn into again. Items are
    /// exactly the pick table's rows, in the same (paint) order.
    pub(super) fn spatial(&self) -> Arc<SpatialIndex> {
        if let Some(s) = self.spatial_cache.borrow().as_ref() {
            return Arc::clone(s);
        }
        let rec = self.recording();
        let mut items = Vec::new();
        for (ni, (_, node)) in self.nodes.iter().enumerate() {
            if pick_kind(node).is_empty() {
                continue;
            }
            for ei in 0..elem_count(node) {
                if elem_key(node, ei).is_none() {
                    continue;
                }
                let parts = rec
                    .get(ni)
                    .and_then(|e| e.get(ei))
                    .map_or(&[][..], |p| &p[..]);
                if parts.is_empty() {
                    continue;
                }
                items.push(SpatialItem {
                    node: ni,
                    elem: ei,
                    bbox: parts_bbox(parts),
                });
            }
        }
        let s = Arc::new(SpatialIndex::build(rec, items));
        *self.spatial_cache.borrow_mut() = Some(Arc::clone(&s));
        s
    }

    /// `key` and `kind` columns for a list of spatial-index items.
    fn spatial_rows(
        &self,
        idx: &SpatialIndex,
        hits: impl Iterator<Item = usize>,
    ) -> (Vec<String>, Vec<String>) {
        let (mut key, mut kind) = (Vec::new(), Vec::new());
        for i in hits {
            let it = &idx.items()[i];
            let node = &self.nodes[it.node].1;
            key.push(elem_key(node, it.elem).unwrap_or_default().to_string());
            kind.push(pick_kind(node).to_string());
        }
        (key, kind)
    }

    /// Body of the `nearest_table` R method: the `n` keyed elements nearest
    /// device px `(px, py)` within `max_dist`, nearest first (ties in paint
    /// order) -- the pick table's rows sorted by `dist`, without building it.
    pub(super) fn build_nearest_table(&self, px: f64, py: f64, n: usize, max_dist: f64) -> List {
        let idx = self.spatial();
        let hits = idx.nearest(px, py, n, max_dist);
        let (key, kind) = self.spatial_rows(&idx, hits.iter().map(|h| h.0));
        let dist: Vec<f64> = hits.iter().map(|h| h.1).collect();
        list!(key = key, kind = kind, dist = dist)
    }

    /// Body of the `brush_table` / `lasso_table` R methods: the keyed elements
    /// meeting a rectangle (`xs`/`ys` its two corners) or a polygon, in paint
    /// order.
    pub(super) fn build_region_table(
        &self,
        xs: &[f64],
        ys: &[f64],
        rect: bool,
        mode: Region,
    ) -> List {
        let idx = self.spatial();
        let hits = if rect {
            if xs.len() < 2 || ys.len() < 2 {
                Vec::new()
            } else {
                idx.brush(xs[0], ys[0], xs[1], ys[1], mode)
            }
        } else {
            let poly: Vec<(f64, f64)> = xs.iter().copied().zip(ys.iter().copied()).collect();
            idx.lasso(&poly, mode)
        };
        let (key, kind) = self.spatial_rows(&idx, hits.into_iter());
        list!(key = key, kind = kind)
    }

    /// Body of the `font_table` R method (see the `#[extendr]` impl in `ffi.rs`).
    pub(super) fn build_font_table(&self) -> List {
        use std::collections::BTreeMap;
        let mut counts: BTreeMap<(String, u32), i32> = BTreeMap::new();
        for (_, node) in self.nodes.iter() {
            if let Node::Text(TextNode { gpath, gface, .. }) = node {
                for i in 0..gpath.len().min(gface.len()) {
                    *counts.entry((gpath[i].clone(), gface[i])).or_insert(0) += 1;
                }
            }
        }
        let mut path = Vec::with_capacity(counts.len());
        let mut index = Vec::with_capacity(counts.len());
        let mut glyphs = Vec::with_capacity(counts.len());
        for ((p, i), n) in counts {
            path.push(p);
            index.push(i as i32);
            glyphs.push(n);
        }
        list!(path = path, index = index, glyphs = glyphs)
    }

    /// Body of the `element_table` R method (see the `#[extendr]` impl in `ffi.rs`).
    pub(super) fn build_element_table(&self) -> List {
        let rec = self.recording();
        let mut key: Vec<String> = Vec::new();
        let mut panel: Vec<String> = Vec::new();
        // Grob name and kind per element, so a caller can select elements by the
        // grob they came from. Without these, a batched mark is only reachable
        // through `lint_table()`'s per-NODE union box -- which for a 2000-point
        // scatter is the whole panel, and useless as an obstacle.
        let mut name: Vec<String> = Vec::new();
        let mut kind: Vec<String> = Vec::new();
        let mut node_ix: Vec<i32> = Vec::new();
        let mut x0: Vec<f64> = Vec::new();
        let mut y0: Vec<f64> = Vec::new();
        let mut x1: Vec<f64> = Vec::new();
        let mut y1: Vec<f64> = Vec::new();
        let mut panel_stack: Vec<String> = Vec::new();
        for (ni, (_, node)) in self.nodes.iter().enumerate() {
            match node {
                Node::PanelStart { name: pn, .. } => {
                    panel_stack.push(pn.clone());
                    continue;
                }
                Node::PanelEnd => {
                    panel_stack.pop();
                    continue;
                }
                _ => {}
            }
            // Rows come from the node's structure, never from what happened to
            // be drawn: a batched mark has one row per element, always, and a
            // single-shape mark one row when keyed. `vl_scene_model()` zips these
            // against the R grob tree by position, so the count is the contract.
            // The box is the recorded geometry's; NA when the element drew
            // nothing (an `NA` position, a segment its caps consumed).
            let cnt = elem_count(node);
            if cnt == 0 {
                continue;
            }
            let cur_panel = panel_stack.last().cloned().unwrap_or_default();
            let cur_name = self
                .meta
                .get(ni)
                .map(|m| m.name.clone())
                .unwrap_or_default();
            let cur_kind = node_kind(node).to_string();
            let els = rec.get(ni);
            for ei in 0..cnt {
                let bb = els
                    .and_then(|e| e.get(ei))
                    .and_then(|p| parts_bbox(p))
                    .unwrap_or((f64::NAN, f64::NAN, f64::NAN, f64::NAN));
                key.push(elem_key(node, ei).unwrap_or("").to_string());
                panel.push(cur_panel.clone());
                name.push(cur_name.clone());
                kind.push(cur_kind.clone());
                node_ix.push(ni as i32);
                x0.push(bb.0);
                y0.push(bb.1);
                x1.push(bb.2);
                y1.push(bb.3);
            }
        }
        list!(
            key = key,
            panel = panel,
            name = name,
            kind = kind,
            node = node_ix,
            x0 = x0,
            y0 = y0,
            x1 = x1,
            y1 = y1
        )
    }

    /// Device-px boxes of what the marks and strokes of the scene ink, for
    /// `vl_empty_region()`, inside the search rectangle `rect` (`x0, y0, x1,
    /// y1`). A point (a batch of markers or circles) gives one box per element,
    /// its recorded disc grown by its stroke: half its width, times what a
    /// glyph's corner or a square cap can add. A line or segment gives boxes
    /// along each straight piece, clipped to `rect` and cut into runs at most
    /// `step` px long, grown by half the stroke width, plus the box of each
    /// mitred join's spike and, under square caps, a box round each end where
    /// the cap's corners reach. A line's node box spans its whole run, and even one
    /// piece's box spans the rectangle its diagonal crosses; short runs leave
    /// the room beside it free. Columns: `node` (index in draw order, as in
    /// `lint_table()`), `x0,y0,x1,y1` (y-down).
    pub(super) fn build_occupancy_table(&self, rect: &[f64], step: f64) -> List {
        let rec = self.recording();
        let resolved = self.resolve_all();
        let rect = match rect {
            [a, b, c, d] if [a, b, c, d].iter().all(|v| v.is_finite()) => (*a, *b, *c, *d),
            _ => (0.0, 0.0, self.w_px as f64, self.h_px as f64),
        };
        let mut node_ix: Vec<i32> = Vec::new();
        let (mut x0, mut y0, mut x1, mut y1) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
        for (ni, (vp_id, node)) in self.nodes.iter().enumerate() {
            let is_mark = matches!(node, Node::Markers(_) | Node::Circles(_));
            let is_stroke = matches!(node, Node::Lines(_) | Node::Segments(_));
            if !(is_mark || is_stroke) {
                continue;
            }
            let Some(els) = rec.get(ni) else { continue };
            let rv = &resolved[*vp_id];
            let acc = match node.gp() {
                Some(g) => rv.gp_acc.apply(g),
                None => rv.gp_acc.clone(),
            };
            let gp = acc.resolve();
            let mitre = matches!(gp.linejoin, crate::color::LineJoin::Mitre);
            let mut push = |b: (f64, f64, f64, f64)| {
                node_ix.push(ni as i32);
                x0.push(b.0);
                y0.push(b.1);
                x1.push(b.2);
                y1.push(b.3);
            };
            if is_mark {
                let node_lwd = gp.lwd_px(self.dpi) as f64;
                let st = node.elem_style();
                // A glyph's corner reaches past its disc by half the stroke
                // width times this: a mitred star's point (the sharpest, 36
                // degrees) up to the mitre limit, else a square or a square
                // cap's corner.
                let reach = if matches!(node, Node::Markers(_)) && mitre {
                    gp.linemitre.clamp(1.0, 1.0 / (18f64).to_radians().sin())
                } else {
                    1.0
                }
                .max(std::f64::consts::SQRT_2);
                for (ei, parts) in els.iter().enumerate() {
                    let Some(bb) = parts_bbox(parts) else {
                        continue;
                    };
                    let lwd = st
                        .and_then(|s| s.lwd.get(ei))
                        .filter(|w| w.is_finite())
                        .map(|w| w.max(0.0) * self.dpi / 96.0)
                        .unwrap_or(node_lwd);
                    let g = lwd.max(0.0) / 2.0 * reach;
                    push((bb.0 - g, bb.1 - g, bb.2 + g, bb.3 + g));
                }
            } else {
                let limit = mitre.then_some(gp.linemitre);
                let square = matches!(gp.lineend, crate::color::LineCap::Square);
                for parts in els.iter() {
                    for b in stroke_piece_boxes(parts, step, rect, limit, square) {
                        push(b);
                    }
                }
            }
        }
        list!(node = node_ix, x0 = x0, y0 = y0, x1 = x1, y1 = y1)
    }

    /// The topmost drawn node covering device pixel `(x, y)`, by its index in
    /// `nodes`, or `None`. Body of the `hit_test` R method (see the
    /// `#[extendr]` impl in `ffi.rs`).
    pub(super) fn build_hit_test(&self, x: i32, y: i32) -> Option<usize> {
        if x < 0 || y < 0 || x as u32 >= self.w_px || y as u32 >= self.h_px {
            return None;
        }
        let rec = self.recording();
        // The pixel's centre: what an aliased fill samples.
        let (px, py) = (x as f64 + 0.5, y as f64 + 0.5);
        let mut resolved: Option<Vec<ResolvedVp>> = None;
        let mut mask_cache: HashMap<usize, Option<Mask>> = HashMap::new();
        for (i, (vp_id, _)) in self.nodes.iter().enumerate().rev() {
            let Some(els) = rec.get(i) else { continue };
            if !els.iter().any(|p| parts_cover(p, px, py, 2.0)) {
                continue;
            }
            let rv = &resolved.get_or_insert_with(|| self.resolve_all())[*vp_id];
            let mask = mask_cache
                .entry(*vp_id)
                .or_insert_with(|| build_clip_mask(self.w_px, self.h_px, &rv.clip_chain));
            if let Some(m) = mask {
                if m.data()[y as usize * self.w_px as usize + x as usize] == 0 {
                    continue; // clipped away here
                }
            }
            return Some(i);
        }
        None
    }
}

/// Most runs one straight piece is cut into. A piece is clipped to the
/// search rectangle first, so this only bounds a degenerate `step`.
const MAX_RUNS: usize = 100_000;

/// The part of the segment `a`-`b` inside the box `r` (`x0, y0, x1, y1`), or
/// `None` when it misses the box (Liang-Barsky).
fn clip_segment(
    a: (f64, f64),
    b: (f64, f64),
    r: (f64, f64, f64, f64),
) -> Option<((f64, f64), (f64, f64))> {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let (mut t0, mut t1) = (0.0f64, 1.0f64);
    for (p, q) in [
        (-dx, a.0 - r.0),
        (dx, r.2 - a.0),
        (-dy, a.1 - r.1),
        (dy, r.3 - a.1),
    ] {
        if p == 0.0 {
            if q < 0.0 {
                return None;
            }
        } else {
            let t = q / p;
            if p < 0.0 {
                t0 = t0.max(t);
            } else {
                t1 = t1.min(t);
            }
        }
    }
    if t0 > t1 || t0.is_nan() || t1.is_nan() {
        return None;
    }
    Some((
        (a.0 + t0 * dx, a.1 + t0 * dy),
        (a.0 + t1 * dx, a.1 + t1 * dy),
    ))
}

/// The boxes along a recorded element's stroked pieces inside the box `rect`:
/// each pair of consecutive finite vertices, clipped to `rect` (grown by half
/// the stroke width), cut into equal runs at most `step` px long (no cut for
/// a `step` that is not a positive number), each run's box grown by half the
/// stroke width. A non-finite vertex is a break, so no run spans it. With a
/// mitre limit, each join whose mitre stays within it adds the box of its
/// spike: from the stroke's outer corners at the vertex to the tip, half the
/// width over the sine of half the join's angle out along the bisector. With
/// `square` caps, each end of a run of vertices adds a box half the width
/// times sqrt(2) round it, where a square cap's corners reach.
fn stroke_piece_boxes(
    parts: &[Part],
    step: f64,
    rect: (f64, f64, f64, f64),
    mitre_limit: Option<f64>,
    square: bool,
) -> Vec<(f64, f64, f64, f64)> {
    let inside =
        |b: &(f64, f64, f64, f64)| b.2 >= rect.0 && b.0 <= rect.2 && b.3 >= rect.1 && b.1 <= rect.3;
    let fin = |p: (f64, f64)| p.0.is_finite() && p.1.is_finite();
    let mut out = Vec::new();
    for p in parts {
        let Part::Stroke { pts, width } = p else {
            continue;
        };
        let hw = if width.is_finite() {
            width.max(0.0) / 2.0
        } else {
            0.0
        };
        let grown = (rect.0 - hw, rect.1 - hw, rect.2 + hw, rect.3 + hw);
        for w in pts.windows(2) {
            if !(fin(w[0]) && fin(w[1])) {
                continue;
            }
            let Some(((ax, ay), (bx, by))) = clip_segment(w[0], w[1], grown) else {
                continue;
            };
            let len = (bx - ax).hypot(by - ay);
            let runs = if step.is_finite() && step > 0.0 && len.is_finite() {
                ((len / step).ceil().min(MAX_RUNS as f64) as usize).max(1)
            } else {
                1
            };
            for r in 0..runs {
                let (f0, f1) = (r as f64 / runs as f64, (r + 1) as f64 / runs as f64);
                let (x0, y0) = (ax + f0 * (bx - ax), ay + f0 * (by - ay));
                let (x1, y1) = (ax + f1 * (bx - ax), ay + f1 * (by - ay));
                out.push((
                    x0.min(x1) - hw,
                    y0.min(y1) - hw,
                    x0.max(x1) + hw,
                    y0.max(y1) + hw,
                ));
            }
        }
        if square {
            let c = hw * std::f64::consts::SQRT_2;
            let n = pts.len();
            for i in 0..n {
                let v = pts[i];
                let start = i == 0 || !fin(pts[i - 1]);
                let end = i + 1 == n || !fin(pts[i + 1]);
                if !fin(v) || !(start || end) {
                    continue;
                }
                let b = (v.0 - c, v.1 - c, v.0 + c, v.1 + c);
                if inside(&b) {
                    out.push(b);
                }
            }
        }
        let Some(limit) = mitre_limit else { continue };
        for w in pts.windows(3) {
            let (a, v, b) = (w[0], w[1], w[2]);
            if !(fin(a) && fin(v) && fin(b)) {
                continue;
            }
            let (ux, uy, wx, wy) = (a.0 - v.0, a.1 - v.1, b.0 - v.0, b.1 - v.1);
            let (lu, lw) = (ux.hypot(uy), wx.hypot(wy));
            if !(lu > 0.0 && lw > 0.0) {
                continue;
            }
            let cos = ((ux * wx + uy * wy) / (lu * lw)).clamp(-1.0, 1.0);
            let sin_half = ((1.0 - cos) / 2.0).sqrt();
            let ratio = 1.0 / sin_half;
            // past the limit the join is bevelled, inside the stroke's boxes
            if !(ratio.is_finite() && ratio <= limit) {
                continue;
            }
            // the spike points away from both neighbours, along the bisector
            let (ux, uy, wx, wy) = (ux / lu, uy / lu, wx / lw, wy / lw);
            let (sx, sy) = (-(ux + wx), -(uy + wy));
            let sl = sx.hypot(sy);
            if sl.is_nan() || sl <= 1e-12 {
                continue; // a straight join has no spike
            }
            let (dx, dy) = (sx / sl, sy / sl);
            let e = hw * ratio;
            // each segment's outer corner at the vertex: its normal on the
            // spike's side
            let corner = |nx: f64, ny: f64| {
                let k = if nx * dx + ny * dy < 0.0 { -hw } else { hw };
                (v.0 + k * nx, v.1 + k * ny)
            };
            let pts3 = [
                (v.0 + e * dx, v.1 + e * dy),
                corner(-uy, ux),
                corner(-wy, wx),
            ];
            let bx = pts3.iter().fold(
                (
                    f64::INFINITY,
                    f64::INFINITY,
                    f64::NEG_INFINITY,
                    f64::NEG_INFINITY,
                ),
                |a, p| (a.0.min(p.0), a.1.min(p.1), a.2.max(p.0), a.3.max(p.1)),
            );
            if inside(&bx) {
                out.push(bx);
            }
        }
    }
    out
}

/// The distinct colours of a per-element colour vector that paint anything
/// once the group `alpha` is folded in, in first-appearance order.
fn painting_colours(v: &[Rgba], alpha: f64) -> Vec<Rgba> {
    let mut seen = std::collections::HashSet::new();
    v.iter()
        .map(|c| c.with_alpha(alpha))
        .filter(|c| c.a > 0 && seen.insert((c.r, c.g, c.b, c.a)))
        .collect()
}

/// Colours packed as in the lint table's `fill`/`col`, joined by ";".
fn joined_rgba(v: &[Rgba]) -> String {
    v.iter()
        .map(|&c| format!("{}", pack_rgba(c) as u64))
        .collect::<Vec<_>>()
        .join(";")
}

#[cfg(test)]
mod tests {
    use super::{clip_segment, glyph_lines, stroke_piece_boxes};
    use crate::geom::Part;

    const PAGE: (f64, f64, f64, f64) = (-1e3, -1e3, 1e3, 1e3);

    #[test]
    fn a_stroke_gives_boxes_along_each_piece_grown_by_half_its_width() {
        let parts = [Part::Stroke {
            pts: vec![
                (0.0, 0.0),
                (10.0, 20.0),
                (f64::NAN, 5.0),
                (30.0, 5.0),
                (40.0, 5.0),
            ],
            width: 2.0,
        }];
        assert_eq!(
            stroke_piece_boxes(&parts, 0.0, PAGE, None, false),
            vec![(-1.0, -1.0, 11.0, 21.0), (29.0, 4.0, 41.0, 6.0)]
        );
        // a step cuts each piece into equal runs no longer than it
        assert_eq!(
            stroke_piece_boxes(&parts, 12.0, PAGE, None, false),
            vec![
                (-1.0, -1.0, 6.0, 11.0),
                (4.0, 9.0, 11.0, 21.0),
                (29.0, 4.0, 41.0, 6.0)
            ]
        );
        let disc = [Part::Disc {
            cx: 0.0,
            cy: 0.0,
            r: 1.0,
        }];
        assert!(stroke_piece_boxes(&disc, 1.0, PAGE, None, false).is_empty());
    }

    #[test]
    fn a_stroke_is_cut_only_inside_the_search_rectangle() {
        // a line far longer than the rectangle is clipped to it before it is
        // cut, so its runs stay few
        let parts = [Part::Stroke {
            pts: vec![(-1e7, 5.0), (1e7, 5.0)],
            width: 2.0,
        }];
        let b = stroke_piece_boxes(&parts, 1.0, (0.0, 0.0, 10.0, 10.0), None, false);
        assert_eq!(b.len(), 12);
        assert!(b.iter().all(|r| r.0 >= -2.0 && r.2 <= 12.0));
        // one that misses it gives nothing
        let away = [Part::Stroke {
            pts: vec![(0.0, 50.0), (10.0, 50.0)],
            width: 2.0,
        }];
        assert!(stroke_piece_boxes(&away, 1.0, (0.0, 0.0, 10.0, 10.0), None, false).is_empty());
    }

    #[test]
    fn a_mitred_join_adds_a_box_round_its_spike() {
        // a right angle: the mitre reaches sqrt(2) half-widths from the corner
        let parts = [Part::Stroke {
            pts: vec![(0.0, 0.0), (10.0, 0.0), (10.0, 10.0)],
            width: 2.0,
        }];
        let plain = stroke_piece_boxes(&parts, 0.0, PAGE, None, false);
        let mitred = stroke_piece_boxes(&parts, 0.0, PAGE, Some(10.0), false);
        assert_eq!(mitred.len(), plain.len() + 1);
        // its box runs from the outer corners, (10, -1) and (11, 0), to the
        // tip, sqrt(2) half-widths out along the bisector at (11, -1)
        let spike = *mitred.last().unwrap();
        let near = |a: f64, b: f64| (a - b).abs() < 1e-9;
        assert!(near(spike.0, 10.0) && near(spike.1, -1.0));
        assert!(near(spike.2, 11.0) && near(spike.3, 0.0));
        // a limit below the join's ratio bevels it: no spike
        assert_eq!(
            stroke_piece_boxes(&parts, 0.0, PAGE, Some(1.2), false).len(),
            plain.len()
        );
    }

    #[test]
    fn square_caps_add_a_box_round_each_end() {
        let parts = [Part::Stroke {
            pts: vec![
                (0.0, 0.0),
                (10.0, 10.0),
                (f64::NAN, 0.0),
                (20.0, 0.0),
                (30.0, 0.0),
            ],
            width: 2.0,
        }];
        let plain = stroke_piece_boxes(&parts, 0.0, PAGE, None, false);
        let capped = stroke_piece_boxes(&parts, 0.0, PAGE, None, true);
        // four ends: both of each run either side of the break
        assert_eq!(capped.len(), plain.len() + 4);
        let c = std::f64::consts::SQRT_2;
        assert!((capped[plain.len()].0 + c).abs() < 1e-9);
    }

    #[test]
    fn a_segment_is_clipped_to_a_box() {
        let r = (0.0, 0.0, 10.0, 10.0);
        let c = clip_segment((-5.0, 5.0), (15.0, 5.0), r).unwrap();
        assert_eq!(c, ((0.0, 5.0), (10.0, 5.0)));
        assert!(clip_segment((-5.0, 20.0), (15.0, 20.0), r).is_none());
    }

    #[test]
    fn glyphs_split_into_lines_where_the_baseline_drops() {
        let gy = [10.0, 10.0, 8.0, 30.0, 30.0, 50.0];
        let gs = [16.0; 6];
        assert_eq!(glyph_lines(&gy, &gs), vec![0..3, 3..5, 5..6]);
        assert!(glyph_lines(&[], &[]).is_empty());
    }
}

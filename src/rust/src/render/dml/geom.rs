//! Device-px geometry for the DrawingML writer: paths baked into slide
//! space, and the clip regions and coverage tests they are cut against.

use super::*;

/// Curve flattening tolerance in device px, for the geometry that has to be
/// polygons (fill normalisation, clipping).
pub(super) const FLATTEN_TOL: f64 = 0.05;

pub(super) type Pt = (f64, f64);

/// One segment of a path baked into device px.
#[derive(Clone, Debug)]
pub(super) enum Seg {
    Move(Pt),
    Line(Pt),
    Quad(Pt, Pt),
    Cubic(Pt, Pt, Pt),
    Close,
}

/// A path in device px, the form every shape is written from.
#[derive(Clone, Debug, Default)]
pub(super) struct DevPath {
    pub segs: Vec<Seg>,
}

pub(super) fn map_pt(t: Transform, p: tiny_skia::Point) -> Pt {
    let (x, y) = (p.x as f64, p.y as f64);
    (
        t.sx as f64 * x + t.kx as f64 * y + t.tx as f64,
        t.ky as f64 * x + t.sy as f64 * y + t.ty as f64,
    )
}

impl DevPath {
    /// Bake `path` through `t` into device px.
    pub fn from_path(path: &Path, t: Transform) -> DevPath {
        use tiny_skia::PathSegment as S;
        let segs = path
            .segments()
            .map(|s| match s {
                S::MoveTo(p) => Seg::Move(map_pt(t, p)),
                S::LineTo(p) => Seg::Line(map_pt(t, p)),
                S::QuadTo(c, p) => Seg::Quad(map_pt(t, c), map_pt(t, p)),
                S::CubicTo(c1, c2, p) => Seg::Cubic(map_pt(t, c1), map_pt(t, c2), map_pt(t, p)),
                S::Close => Seg::Close,
            })
            .collect();
        DevPath { segs }
    }

    /// A closed polygon per ring.
    pub fn from_rings(rings: &[Vec<Pt>]) -> DevPath {
        let mut segs = Vec::new();
        for r in rings {
            if r.len() < 2 {
                continue;
            }
            segs.push(Seg::Move(r[0]));
            for p in &r[1..] {
                segs.push(Seg::Line(*p));
            }
            segs.push(Seg::Close);
        }
        DevPath { segs }
    }

    /// An open polyline per entry.
    pub fn from_polylines(lines: &[Vec<Pt>]) -> DevPath {
        let mut segs = Vec::new();
        for l in lines {
            if l.len() < 2 {
                continue;
            }
            segs.push(Seg::Move(l[0]));
            for p in &l[1..] {
                segs.push(Seg::Line(*p));
            }
        }
        DevPath { segs }
    }

    pub fn is_empty(&self) -> bool {
        !self
            .segs
            .iter()
            .any(|s| !matches!(s, Seg::Move(_) | Seg::Close))
    }

    pub(super) fn points(&self) -> impl Iterator<Item = Pt> + '_ {
        self.segs.iter().flat_map(|s| {
            let v: Vec<Pt> = match *s {
                Seg::Move(p) | Seg::Line(p) => vec![p],
                Seg::Quad(c, p) => vec![c, p],
                Seg::Cubic(c1, c2, p) => vec![c1, c2, p],
                Seg::Close => vec![],
            };
            v.into_iter()
        })
    }

    /// Bounds of every point, control points included (`[x0, y0, x1, y1]`).
    pub fn bounds(&self) -> Option<[f64; 4]> {
        let mut b: Option<[f64; 4]> = None;
        for (x, y) in self.points() {
            if !(x.is_finite() && y.is_finite()) {
                continue;
            }
            b = Some(match b {
                None => [x, y, x, y],
                Some([x0, y0, x1, y1]) => [x0.min(x), y0.min(y), x1.max(x), y1.max(y)],
            });
        }
        b
    }

    /// Each subpath flattened to points, with whether it was closed.
    pub fn flatten(&self) -> Vec<(Vec<Pt>, bool)> {
        let mut out: Vec<(Vec<Pt>, bool)> = Vec::new();
        let mut cur: Vec<Pt> = Vec::new();
        let flush = |cur: &mut Vec<Pt>, closed: bool, out: &mut Vec<(Vec<Pt>, bool)>| {
            if cur.len() >= 2 {
                out.push((std::mem::take(cur), closed));
            } else {
                cur.clear();
            }
        };
        let mut start: Option<Pt> = None;
        for s in &self.segs {
            match *s {
                Seg::Move(p) => {
                    flush(&mut cur, false, &mut out);
                    cur.push(p);
                    start = Some(p);
                }
                Seg::Line(p) => cur.push(p),
                Seg::Quad(c, p) => {
                    let a = *cur.last().unwrap_or(&c);
                    let n = curve_steps(&[a, c, p]);
                    for i in 1..=n {
                        let t = i as f64 / n as f64;
                        let mt = 1.0 - t;
                        cur.push((
                            mt * mt * a.0 + 2.0 * mt * t * c.0 + t * t * p.0,
                            mt * mt * a.1 + 2.0 * mt * t * c.1 + t * t * p.1,
                        ));
                    }
                }
                Seg::Cubic(c1, c2, p) => {
                    let a = *cur.last().unwrap_or(&c1);
                    let n = curve_steps(&[a, c1, c2, p]);
                    for i in 1..=n {
                        let t = i as f64 / n as f64;
                        let mt = 1.0 - t;
                        let (b0, b1, b2, b3) =
                            (mt * mt * mt, 3.0 * mt * mt * t, 3.0 * mt * t * t, t * t * t);
                        cur.push((
                            b0 * a.0 + b1 * c1.0 + b2 * c2.0 + b3 * p.0,
                            b0 * a.1 + b1 * c1.1 + b2 * c2.1 + b3 * p.1,
                        ));
                    }
                }
                Seg::Close => {
                    let st = start;
                    flush(&mut cur, true, &mut out);
                    // A segment after a close continues from the subpath start.
                    if let Some(p) = st {
                        cur.push(p);
                    }
                }
            }
        }
        flush(&mut cur, false, &mut out);
        out
    }

    /// The number of subpaths that draw something.
    pub(super) fn subpath_bounds(&self) -> Vec<[f64; 4]> {
        let mut out = Vec::new();
        let mut cur: Option<[f64; 4]> = None;
        let grow = |cur: &mut Option<[f64; 4]>, (x, y): Pt| {
            *cur = Some(match *cur {
                None => [x, y, x, y],
                Some([x0, y0, x1, y1]) => [x0.min(x), y0.min(y), x1.max(x), y1.max(y)],
            });
        };
        for s in &self.segs {
            match *s {
                Seg::Move(p) => {
                    if let Some(b) = cur.take() {
                        out.push(b);
                    }
                    grow(&mut cur, p);
                }
                Seg::Line(p) => grow(&mut cur, p),
                Seg::Quad(c, p) => {
                    grow(&mut cur, c);
                    grow(&mut cur, p);
                }
                Seg::Cubic(c1, c2, p) => {
                    grow(&mut cur, c1);
                    grow(&mut cur, c2);
                    grow(&mut cur, p);
                }
                Seg::Close => {}
            }
        }
        if let Some(b) = cur {
            out.push(b);
        }
        out
    }
}

/// Subdivision count keeping a curve within [`FLATTEN_TOL`] of its chords.
pub(super) fn curve_steps(ctrl: &[Pt]) -> usize {
    let (a, b) = (ctrl[0], ctrl[ctrl.len() - 1]);
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len = dx.hypot(dy);
    let dev = ctrl[1..ctrl.len() - 1]
        .iter()
        .map(|p| {
            if len > 0.0 {
                ((p.0 - a.0) * dy - (p.1 - a.1) * dx).abs() / len
            } else {
                (p.0 - a.0).hypot(p.1 - a.1)
            }
        })
        .fold(0.0, f64::max);
    let n = (dev / FLATTEN_TOL).sqrt().ceil();
    if n.is_finite() {
        (n as usize).clamp(1, 256)
    } else {
        1
    }
}

/// Whether any two of `boxes` overlap (sweep over x).
pub(super) fn any_overlap(boxes: &[[f64; 4]]) -> bool {
    let mut idx: Vec<usize> = (0..boxes.len()).collect();
    idx.sort_by(|&a, &b| boxes[a][0].total_cmp(&boxes[b][0]));
    let mut active: Vec<usize> = Vec::new();
    for &i in &idx {
        let b = boxes[i];
        active.retain(|&j| boxes[j][2] >= b[0]);
        if active
            .iter()
            .any(|&j| boxes[j][1] <= b[3] && b[1] <= boxes[j][3])
        {
            return true;
        }
        active.push(i);
    }
    false
}

/// Rewrite a fill so it means the same under either fill rule. DrawingML has no
/// fill-rule attribute, so a path whose subpaths overlap could come out with or
/// without holes depending on the application. Subpaths with disjoint bounds
/// cannot disagree and stay as they are (curves kept); overlapping ones are
/// resolved with `i_overlay` into outlines with explicit holes.
pub(super) fn normalize_fill(path: DevPath, rule: FillRule) -> DevPath {
    let boxes = path.subpath_bounds();
    if boxes.len() <= 1 || !any_overlap(&boxes) {
        return path;
    }
    use i_overlay::core::fill_rule::FillRule as IFill;
    use i_overlay::float::simplify::SimplifyShape;
    let rings: Vec<Vec<[f64; 2]>> = path
        .flatten()
        .into_iter()
        .filter(|(r, _)| r.len() >= 3)
        .map(|(r, _)| r.into_iter().map(|(x, y)| [x, y]).collect())
        .collect();
    let fr = match rule {
        FillRule::EvenOdd => IFill::EvenOdd,
        FillRule::Winding => IFill::NonZero,
    };
    let shapes = rings.simplify_shape(fr);
    let rings: Vec<Vec<Pt>> = shapes
        .into_iter()
        .flatten()
        .filter(|c| c.len() >= 3)
        .map(|c| c.into_iter().map(|p| (p[0], p[1])).collect())
        .collect();
    DevPath::from_rings(&rings)
}

/// The scale of `t` when it is a similarity (uniform scale, rotation,
/// translation, possibly a reflection), so lengths drawn under it scale by one
/// factor.
pub(super) fn uniform_scale(t: Transform) -> Option<f64> {
    let (sx, ky, kx, sy) = (t.sx as f64, t.ky as f64, t.kx as f64, t.sy as f64);
    let a = sx.hypot(ky);
    let b = kx.hypot(sy);
    let tol = 1e-6 * a.max(b);
    let orth = (sx * kx + ky * sy).abs() <= tol * a.max(b);
    if a > 0.0 && a.is_finite() && (a - b).abs() <= tol && orth {
        Some(a)
    } else {
        None
    }
}

/// Device-px bounds of several paths.
pub(super) fn bounds_of(paths: &[DevPath]) -> Option<[f64; 4]> {
    paths.iter().filter_map(|p| p.bounds()).reduce(|a, b| {
        [
            a[0].min(b[0]),
            a[1].min(b[1]),
            a[2].max(b[2]),
            a[3].max(b[3]),
        ]
    })
}

impl DmlBackend {
    /// The resolved region of a clip chain (`None`: no clip).
    pub(super) fn region(&mut self, clip: &Clip) -> Option<Rc<Region>> {
        if clip.shapes.is_empty() {
            return None;
        }
        if let Some(r) = self.regions.get(&clip.id) {
            return Some(Rc::clone(r));
        }
        let r = Rc::new(Region::new(clip, self.w, self.h));
        self.regions.insert(clip.id, Rc::clone(&r));
        Some(r)
    }

    /// Where geometry with device-px bounds `b` lies relative to the clip.
    pub(super) fn coverage(&mut self, b: Option<[f64; 4]>, clip: &Clip) -> Coverage {
        let Some(r) = self.region(clip) else {
            return Coverage::Inside;
        };
        let Some(b) = b else { return Coverage::Outside };
        r.coverage(b)
    }

    /// Cut a fill to the clip: DrawingML cannot clip, so the visible part of
    /// the geometry is computed here (curves inside the clip are kept; a cut
    /// shape's curves are flattened).
    pub(super) fn clip_area(&mut self, dp: DevPath, rule: FillRule, clip: &Clip) -> Clipped {
        let Some(r) = self.region(clip) else {
            return Clipped::Keep(dp);
        };
        match dp.bounds().map(|b| r.coverage(b)) {
            None | Some(Coverage::Outside) => Clipped::Drop,
            Some(Coverage::Inside) => Clipped::Keep(dp),
            Some(Coverage::Partial) => {
                use i_overlay::core::fill_rule::FillRule as IFill;
                use i_overlay::core::overlay_rule::OverlayRule;
                use i_overlay::float::single::SingleFloatOverlay;
                let subj: Vec<Vec<[f64; 2]>> = dp
                    .flatten()
                    .into_iter()
                    .filter(|(c, _)| c.len() >= 3)
                    .map(|(c, _)| c.into_iter().map(|(x, y)| [x, y]).collect())
                    .collect();
                let fr = match rule {
                    FillRule::EvenOdd => IFill::EvenOdd,
                    FillRule::Winding => IFill::NonZero,
                };
                let shapes = subj.overlay(&r.contours, OverlayRule::Intersect, fr);
                let rings: Vec<Vec<Pt>> = shapes
                    .into_iter()
                    .flatten()
                    .filter(|c| c.len() >= 3)
                    .map(|c| c.into_iter().map(|p| (p[0], p[1])).collect())
                    .collect();
                if rings.is_empty() {
                    Clipped::Drop
                } else {
                    Clipped::Cut(DevPath::from_rings(&rings))
                }
            }
        }
    }

    /// Cut a stroke's centreline to the clip. The pen keeps its width, so a
    /// round or square cap at a cut end reaches half a line width past the clip
    /// edge (a butt cap ends on it).
    pub(super) fn clip_line(&mut self, dp: DevPath, clip: &Clip) -> Clipped {
        let Some(r) = self.region(clip) else {
            return Clipped::Keep(dp);
        };
        match dp.bounds().map(|b| r.coverage(b)) {
            None | Some(Coverage::Outside) => Clipped::Drop,
            Some(Coverage::Inside) => Clipped::Keep(dp),
            Some(Coverage::Partial) => {
                use i_overlay::core::fill_rule::FillRule as IFill;
                use i_overlay::float::clip::FloatClip;
                use i_overlay::string::clip::ClipRule;
                let mut lines: Vec<Vec<[f64; 2]>> = Vec::new();
                for (mut pts, closed) in dp.flatten() {
                    if closed {
                        if let Some(&p) = pts.first() {
                            pts.push(p);
                        }
                    }
                    lines.push(pts.into_iter().map(|(x, y)| [x, y]).collect());
                }
                let rule = ClipRule {
                    invert: false,
                    boundary_included: true,
                };
                let mut out: Vec<Vec<Pt>> = Vec::new();
                for l in &lines {
                    for piece in l.clip_by(&r.contours, IFill::NonZero, rule) {
                        if piece.len() >= 2 {
                            out.push(piece.into_iter().map(|p| (p[0], p[1])).collect());
                        }
                    }
                }
                if out.is_empty() {
                    Clipped::Drop
                } else {
                    Clipped::Cut(DevPath::from_polylines(&out))
                }
            }
        }
    }

    /// Stroke `path` into a filled outline (local px), then bake it: the
    /// faithful route under a transform that would stretch the pen.
    pub(super) fn stroke_outline(
        &mut self,
        path: &Path,
        t: Transform,
        color: Rgba,
        st: &StrokeStyle,
        clip: &Clip,
    ) {
        let stroke = crate::render::raster::skia_stroke(st);
        let Some(outline) = path.stroke(&stroke, 1.0) else {
            return;
        };
        let paint = match &st.paint {
            Some(p) => p.clone(),
            None => ResolvedPaint::Solid(color),
        };
        self.vec_fill(&outline, t, &paint, FillRule::Winding, clip);
    }
}

/// `Some` when `paths` is one closed axis-aligned rectangle.
pub(super) fn rect_of(paths: &[DevPath]) -> Option<()> {
    let [p] = paths else { return None };
    let pts: Vec<Pt> = match p.segs.as_slice() {
        [Seg::Move(a), Seg::Line(b), Seg::Line(c), Seg::Line(d), Seg::Close] => {
            vec![*a, *b, *c, *d]
        }
        [Seg::Move(a), Seg::Line(b), Seg::Line(c), Seg::Line(d), Seg::Line(e), Seg::Close]
            if close(*a, *e) =>
        {
            vec![*a, *b, *c, *d]
        }
        _ => return None,
    };
    let eq = |u: f64, v: f64| (u - v).abs() <= 1e-6 * (1.0 + u.abs().max(v.abs()));
    let ok = |a: Pt, b: Pt| eq(a.0, b.0) || eq(a.1, b.1);
    let alternating = (eq(pts[0].0, pts[1].0)
        && eq(pts[1].1, pts[2].1)
        && eq(pts[2].0, pts[3].0)
        && eq(pts[3].1, pts[0].1))
        || (eq(pts[0].1, pts[1].1)
            && eq(pts[1].0, pts[2].0)
            && eq(pts[2].1, pts[3].1)
            && eq(pts[3].0, pts[0].0));
    (alternating && ok(pts[0], pts[1])).then_some(())
}

pub(super) fn close(a: Pt, b: Pt) -> bool {
    (a.0 - b.0).abs() < 1e-9 && (a.1 - b.1).abs() < 1e-9
}

/// Whether `p` is an axis-aligned ellipse as tiny-skia builds circles and ovals
/// (move to the east point, four or eight conic-approximating curves, close),
/// mapped by a transform that kept its axes: every on-curve point then lies on
/// the ellipse inscribed in the bounds.
pub(super) fn is_ellipse(p: &DevPath) -> bool {
    let Some(b) = p.bounds() else { return false };
    let segs = &p.segs;
    let curves = segs
        .iter()
        .filter(|s| matches!(s, Seg::Quad(..) | Seg::Cubic(..)))
        .count();
    let lines = segs.iter().filter(|s| matches!(s, Seg::Line(_))).count();
    let moves = segs.iter().filter(|s| matches!(s, Seg::Move(_))).count();
    if moves != 1
        || lines != 0
        || !(curves == 4 || curves == 8)
        || !matches!(segs.last(), Some(Seg::Close))
    {
        return false;
    }
    let (cx, cy) = ((b[0] + b[2]) / 2.0, (b[1] + b[3]) / 2.0);
    let (rx, ry) = ((b[2] - b[0]) / 2.0, (b[3] - b[1]) / 2.0);
    if !(rx > 0.0 && ry > 0.0) {
        return false;
    }
    // Control points of a quadratic arc lie outside the ellipse, so the bounds
    // above are slightly loose; measure on-curve points against the box spanned
    // by on-curve points only.
    let on: Vec<Pt> = segs
        .iter()
        .filter_map(|s| match *s {
            Seg::Move(a) | Seg::Quad(_, a) | Seg::Cubic(_, _, a) => Some(a),
            _ => None,
        })
        .collect();
    let (mut x0, mut y0, mut x1, mut y1) = (
        f64::INFINITY,
        f64::INFINITY,
        f64::NEG_INFINITY,
        f64::NEG_INFINITY,
    );
    for (x, y) in &on {
        x0 = x0.min(*x);
        y0 = y0.min(*y);
        x1 = x1.max(*x);
        y1 = y1.max(*y);
    }
    let _ = (cx, cy, rx, ry);
    let (cx, cy, rx, ry) = (
        (x0 + x1) / 2.0,
        (y0 + y1) / 2.0,
        (x1 - x0) / 2.0,
        (y1 - y0) / 2.0,
    );
    if !(rx > 0.0 && ry > 0.0) {
        return false;
    }
    // The control-point bounds must match the on-curve bounds for the
    // prstGeom box (which is the ellipse's own box) to be right: a quad arc's
    // control points overshoot, so the shape's xfrm would be too big. Accept
    // only when the overshoot is what a circle's eight-arc build produces
    // (1/cos(22.5 deg) at 45 degrees, never past the box on the axes).
    if (b[0] - x0).abs() > 1e-6 * (1.0 + rx) || (b[2] - x1).abs() > 1e-6 * (1.0 + rx) {
        return false;
    }
    if (b[1] - y0).abs() > 1e-6 * (1.0 + ry) || (b[3] - y1).abs() > 1e-6 * (1.0 + ry) {
        return false;
    }
    on.iter().all(|(x, y)| {
        let u = (x - cx) / rx;
        let v = (y - cy) / ry;
        ((u * u + v * v) - 1.0).abs() < 1e-3
    })
}

/// Bounds of a `w` x `h` box at `(x0, y0)` rotated `rot` degrees about its centre.
pub(super) fn rotated_bounds(x0: i64, y0: i64, w: i64, h: i64, rot: f64) -> Bounds {
    if rot == 0.0 {
        return [x0, y0, x0 + w, y0 + h];
    }
    let (s, c) = rot.to_radians().sin_cos();
    let (hw, hh) = (w as f64 / 2.0, h as f64 / 2.0);
    let ew = (hw * c).abs() + (hh * s).abs();
    let eh = (hw * s).abs() + (hh * c).abs();
    let (cx, cy) = (x0 as f64 + hw, y0 as f64 + hh);
    [
        (cx - ew).floor() as i64,
        (cy - eh).floor() as i64,
        (cx + ew).ceil() as i64,
        (cy + eh).ceil() as i64,
    ]
}

/// Device-px bounds of a clip chain (the intersection of its shapes' bounds).
pub(super) fn clip_bounds(clip: &Clip) -> Option<[f64; 4]> {
    let mut out: Option<[f64; 4]> = None;
    for s in clip.shapes {
        let b = match s {
            ClipShape::Rect { w, h, transform } => {
                let c = rect_corners(*w, *h, *transform);
                let xs = c.iter().map(|p| p.0);
                let ys = c.iter().map(|p| p.1);
                [
                    xs.clone().fold(f64::INFINITY, f64::min),
                    ys.clone().fold(f64::INFINITY, f64::min),
                    xs.fold(f64::NEG_INFINITY, f64::max),
                    ys.fold(f64::NEG_INFINITY, f64::max),
                ]
            }
            ClipShape::Path {
                path, transform, ..
            } => match DevPath::from_path(path, *transform).bounds() {
                Some(b) => b,
                None => [0.0, 0.0, 0.0, 0.0],
            },
        };
        out = Some(match out {
            None => b,
            Some(a) => [
                a[0].max(b[0]),
                a[1].max(b[1]),
                a[2].min(b[2]),
                a[3].min(b[3]),
            ],
        });
    }
    out
}

/// Where geometry lies relative to a clip region.
#[derive(Clone, Copy, PartialEq, Debug)]
pub(super) enum Coverage {
    Inside,
    Outside,
    Partial,
}

/// A fill or stroke after clipping.
pub(super) enum Clipped {
    /// Entirely inside: unchanged, curves and all.
    Keep(DevPath),
    /// Cut at the clip edge.
    Cut(DevPath),
    /// Entirely outside.
    Drop,
}

/// A clip chain resolved to device px: the intersection of its shapes, as
/// contours `i_overlay` can clip against, plus its bounds. `rect` marks a chain
/// of axis-aligned rectangles (a panel), whose region is exactly its bounds.
pub(super) struct Region {
    pub bbox: [f64; 4],
    pub rect: bool,
    pub contours: Vec<Vec<[f64; 2]>>,
}

impl Region {
    pub(super) fn new(clip: &Clip, w: u32, h: u32) -> Region {
        use i_overlay::core::fill_rule::FillRule as IFill;
        use i_overlay::core::overlay_rule::OverlayRule;
        use i_overlay::float::simplify::SimplifyShape;
        use i_overlay::float::single::SingleFloatOverlay;
        let axis = |t: &Transform| t.kx == 0.0 && t.ky == 0.0;
        let rect = clip
            .shapes
            .iter()
            .all(|s| matches!(s, ClipShape::Rect { transform, .. } if axis(transform)));
        let bbox = clip_bounds(clip).unwrap_or([0.0; 4]);
        if rect {
            let [x0, y0, x1, y1] = bbox;
            let contours = if x1 > x0 && y1 > y0 {
                vec![vec![[x0, y0], [x1, y0], [x1, y1], [x0, y1]]]
            } else {
                Vec::new()
            };
            return Region {
                bbox,
                rect: true,
                contours,
            };
        }
        // A region's rings in device px. One reaching far beyond the page is
        // cut to it first (in f64, see `fit`): `i_overlay` snaps to an integer
        // grid scaled to the input's extent, so at 1e20 px the page shrank to
        // nothing and everything under the clip was dropped.
        let rings_of = |path: &Path, t: Transform| -> Vec<Vec<[f64; 2]>> {
            let dp = match super::fit::fit_fill(path, t, w, h) {
                super::fit::Fit::Keep(p) => DevPath::from_path(p, t),
                super::fit::Fit::Clipped(dev) => DevPath::from_path(&dev, Transform::identity()),
                super::fit::Fit::Outline | super::fit::Fit::Skip => return Vec::new(),
            };
            dp.flatten()
                .into_iter()
                .filter(|(c, _)| c.len() >= 3)
                .map(|(c, _)| c.into_iter().map(|(x, y)| [x, y]).collect())
                .collect()
        };
        let mut acc: Option<Vec<Vec<[f64; 2]>>> = None;
        for shape in clip.shapes {
            let (rings, fr) = match shape {
                ClipShape::Rect {
                    w: rw,
                    h: rh,
                    transform,
                } => {
                    let c = rect_corners(*rw, *rh, *transform);
                    let near = c
                        .iter()
                        .all(|p| p.0.abs().max(p.1.abs()) <= super::fit::SAFE);
                    let mut pb = PathBuilder::new();
                    pb.move_to(0.0, 0.0);
                    pb.line_to(*rw as f32, 0.0);
                    pb.line_to(*rw as f32, *rh as f32);
                    pb.line_to(0.0, *rh as f32);
                    pb.close();
                    let rings = match (near, pb.finish()) {
                        (false, Some(p)) => rings_of(&p, *transform),
                        _ => vec![c.iter().map(|p| [p.0, p.1]).collect::<Vec<_>>()],
                    };
                    (rings, IFill::NonZero)
                }
                ClipShape::Path {
                    path,
                    evenodd,
                    transform,
                } => (
                    rings_of(path, *transform),
                    if *evenodd {
                        IFill::EvenOdd
                    } else {
                        IFill::NonZero
                    },
                ),
            };
            let clean: Vec<Vec<[f64; 2]>> =
                rings.simplify_shape(fr).into_iter().flatten().collect();
            acc = Some(match acc {
                None => clean,
                Some(a) => a
                    .overlay(&clean, OverlayRule::Intersect, IFill::NonZero)
                    .into_iter()
                    .flatten()
                    .collect(),
            });
        }
        Region {
            bbox,
            rect: false,
            contours: acc.unwrap_or_default(),
        }
    }

    /// Where a box lies relative to the region. Only a rectangular region can
    /// say "inside" from bounds alone; anything else that meets it is cut.
    pub(super) fn coverage(&self, b: [f64; 4]) -> Coverage {
        let [x0, y0, x1, y1] = self.bbox;
        let eps = 1e-6;
        if self.contours.is_empty()
            || b[2] < x0 - eps
            || b[0] > x1 + eps
            || b[3] < y0 - eps
            || b[1] > y1 + eps
        {
            return Coverage::Outside;
        }
        if self.rect && b[0] >= x0 - eps && b[1] >= y0 - eps && b[2] <= x1 + eps && b[3] <= y1 + eps
        {
            return Coverage::Inside;
        }
        Coverage::Partial
    }
}

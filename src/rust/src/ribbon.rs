//! Variable-width stroke expansion: the outline of a stroke whose width varies
//! along it.
//!
//! At constant width, `vl_stroke_to_path()` uses tiny-skia's own stroker -- the one
//! the rasterizer uses -- so the outline is exactly the region that would have
//! been inked. `tiny_skia::Stroke` carries a single scalar `width` and has no
//! width-profile hook, so a varying width cannot come from it, and this module
//! generates the geometry itself.
//!
//! # The construction
//!
//! The region a round nib of linearly varying radius sweeps along a segment
//! `a -> b` with half-widths `h_a`, `h_b` is exactly the convex hull of the two
//! end discs, whose boundary is the two **external tangent lines** plus two
//! arcs. So the whole stroke is
//!
//! ```text
//! U segments (tangent trapezoid)  U  U vertices (join)  U  caps
//! ```
//!
//! cleaned by one self-union. Every piece is small and locally verifiable, and
//! the hard topology -- self-intersection on a tight turn, the inner side of a
//! join, a taper that pinches the stroke in two -- is resolved by the union
//! rather than by case analysis.
//!
//! External tangents rather than perpendicular offsets is not pedantry. With
//! unequal end widths the boundary is not parallel to the centreline, so
//! offsetting a vertex along its normal makes the sides *chords* of the end
//! disc: a taper to zero comes out waisted, pinched inward by up to
//! `h * (1 - cos asin(h/L))`, which is badly visible exactly when `h` is
//! comparable to the final segment's length. Tapering to a point is the main
//! thing this feature is for, so the tangent construction is load-bearing.
//!
//! # Winding
//!
//! `FillRule::NonZero` over a bag of contours only unions them if they are all
//! wound the same way, so every contour goes through `push_ccw`. Getting that
//! wrong punches holes through the middle of the stroke. Holes in the *result*
//! come from topology and arrive wound opposite their outer contour, which is
//! what a path grob's `"winding"` rule wants.

use i_overlay::core::fill_rule::FillRule;
use i_overlay::float::simplify::SimplifyShape;

/// Coincident-point tolerance, in device px. Matches the dedupe threshold the
/// text-on-a-path parameterisation uses.
const EPS_PT: f64 = 1e-9;
/// Half-widths at or below this contribute no disc and no cap.
const EPS_H: f64 = 1e-9;
/// Slack on the "one disc contains the other" test, so `sqrt(1 - k*k)` is never
/// handed a negative.
const EPS_CONTAIN: f64 = 1e-12;
/// Contours below this area (px^2) are slivers, not shapes. `i_overlay`'s
/// `min_output_area` defaults to 0, and for f64 over the i32 engine its
/// `clean_result` is false, so this filtering is ours to do.
const MIN_AREA: f64 = 1e-6;

/// Line-end style. Codes are part of the R<->Rust ABI and must match
/// `.lineend_codes` in `R/paint.R`.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Cap {
    Round,
    Butt,
    Square,
}

impl Cap {
    pub fn from_code(code: i32) -> Cap {
        match code {
            1 => Cap::Butt,
            2 => Cap::Square,
            _ => Cap::Round,
        }
    }
}

/// Corner style. Codes must match `.linejoin_codes` in `R/paint.R`.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Join {
    Round,
    Miter,
    Bevel,
}

impl Join {
    pub fn from_code(code: i32) -> Join {
        match code {
            1 => Join::Miter,
            2 => Join::Bevel,
            _ => Join::Round,
        }
    }
}

/// The pen: how ends and corners are shaped, and how finely arcs are flattened.
#[derive(Clone, Debug)]
pub struct Nib {
    pub cap: Cap,
    pub join: Join,
    pub miter: f64,
    /// Points per full circle; `0` means auto (about one point per pixel of arc,
    /// the convention `curve_steps` follows for the constant-width path).
    pub arc: usize,
}

impl Default for Nib {
    fn default() -> Self {
        Nib {
            cap: Cap::Round,
            join: Join::Round,
            miter: 10.0,
            arc: 0,
        }
    }
}

type Pt = [f64; 2];
type Contour = Vec<Pt>;

/// Twice the signed area (the shoelace sum). Positive is counter-clockwise.
pub(crate) fn area2(c: &[Pt]) -> f64 {
    let n = c.len();
    let mut s = 0.0;
    for i in 0..n {
        let j = (i + 1) % n;
        s += c[i][0] * c[j][1] - c[j][0] * c[i][1];
    }
    s
}

/// Push a contour, normalised counter-clockwise, dropping slivers.
///
/// The normalisation is what makes the non-zero self-union a union rather than a
/// symmetric difference; see the module docs.
fn push_ccw(out: &mut Vec<Contour>, mut c: Contour) {
    if c.len() < 3 {
        return;
    }
    let a2 = area2(&c);
    if a2.abs() * 0.5 < MIN_AREA {
        return;
    }
    if a2 < 0.0 {
        c.reverse();
    }
    out.push(c);
}

/// A disc as an inscribed polygon. Inscribed rather than circumscribed, so it
/// under-covers the way the constant-width path's curve flattening does and the
/// two stay area-comparable.
fn disc(c: Pt, r: f64, arc: usize) -> Contour {
    let steps = if arc > 0 {
        arc.clamp(3, 4096)
    } else {
        ((2.0 * std::f64::consts::PI * r).ceil() as usize).clamp(8, 96)
    };
    (0..steps)
        .map(|i| {
            let t = 2.0 * std::f64::consts::PI * (i as f64) / (steps as f64);
            [c[0] + r * t.cos(), c[1] + r * t.sin()]
        })
        .collect()
}

/// One segment's tangent points: start-plus, end-plus, end-minus, start-minus.
struct Sweep {
    ap: Pt,
    bp: Pt,
    bm: Pt,
    am: Pt,
}

/// External-tangent quad for the sweep from `(a, ha)` to `(b, hb)`.
///
/// `None` when one end disc contains the other, in which case the discs alone
/// already cover the sweep.
fn sweep(a: Pt, b: Pt, ha: f64, hb: f64) -> Option<Sweep> {
    let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
    let l = (dx * dx + dy * dy).sqrt();
    let dh = hb - ha;
    if l <= dh.abs() + EPS_CONTAIN || l <= EPS_PT {
        return None;
    }
    let (ux, uy) = (dx / l, dy / l);
    let (nx, ny) = (-uy, ux);
    let k = dh / l;
    let c = (1.0 - k * k).max(0.0).sqrt();
    // `m` satisfies m.u == -k, so the line through a + ha*m and b + hb*m is
    // tangent to both discs: ((b + hb*m) - (a + ha*m)).m == L*(u.m) + dh == 0.
    let mp = [-k * ux + c * nx, -k * uy + c * ny];
    let mm = [-k * ux - c * nx, -k * uy - c * ny];
    Some(Sweep {
        ap: [a[0] + ha * mp[0], a[1] + ha * mp[1]],
        bp: [b[0] + hb * mp[0], b[1] + hb * mp[1]],
        bm: [b[0] + hb * mm[0], b[1] + hb * mm[1]],
        am: [a[0] + ha * mm[0], a[1] + ha * mm[1]],
    })
}

/// Shorter of the two segment lengths meeting at vertex `i`.
fn seg_len(p: &[Pt], i: usize, n: usize) -> f64 {
    let d = |a: Pt, b: Pt| ((b[0] - a[0]).powi(2) + (b[1] - a[1]).powi(2)).sqrt();
    let before = p[if i == 0 { n - 1 } else { i - 1 }];
    let after = p[(i + 1) % n];
    d(before, p[i]).min(d(p[i], after))
}

/// Unit direction of the segment `a -> b`, or `(0, 0)` for a degenerate segment.
fn unit_dir(a: Pt, b: Pt) -> (f64, f64) {
    let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
    let l = (dx * dx + dy * dy).sqrt();
    if l <= EPS_PT {
        return (0.0, 0.0);
    }
    (dx / l, dy / l)
}

/// Unit normal of the segment `a -> b`, or `(0, 0)` for a degenerate segment.
fn unit_normal(a: Pt, b: Pt) -> (f64, f64) {
    let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
    let l = (dx * dx + dy * dy).sqrt();
    if l <= EPS_PT {
        return (0.0, 0.0);
    }
    (-dy / l, dx / l)
}

/// Where the lines `p0 + t*d0` and `p1 + s*d1` meet, if they do.
fn line_meet(p0: Pt, d0: Pt, p1: Pt, d1: Pt) -> Option<Pt> {
    let den = d0[0] * d1[1] - d0[1] * d1[0];
    if den.abs() < 1e-12 {
        return None;
    }
    let t = ((p1[0] - p0[0]) * d1[1] - (p1[1] - p0[1]) * d1[0]) / den;
    Some([p0[0] + t * d0[0], p0[1] + t * d0[1]])
}

/// Contours (device px) covering the variable-width stroke of one polyline.
///
/// The contours may overlap; the caller unions them. Every contour is wound
/// counter-clockwise. `hw` holds the **half**-width at each vertex.
pub fn ribbon_contours(
    px: &[f64],
    py: &[f64],
    hw: &[f64],
    closed: bool,
    nib: &Nib,
) -> Vec<Contour> {
    // Dedupe coincident points, keeping the larger half-width: the disc there
    // still has to cover what both vertices asked for. A non-finite coordinate
    // is dropped, the way a drawn polyline breaks at one.
    let n0 = px.len().min(py.len()).min(hw.len());
    let mut p: Vec<Pt> = Vec::with_capacity(n0);
    let mut h: Vec<f64> = Vec::with_capacity(n0);
    for i in 0..n0 {
        let (x, y) = (px[i], py[i]);
        if !x.is_finite() || !y.is_finite() {
            continue;
        }
        let hi = if hw[i].is_finite() {
            hw[i].max(0.0)
        } else {
            0.0
        };
        let mut merged = false;
        if let (Some(&last), Some(lh)) = (p.last(), h.last_mut()) {
            if (x - last[0]).abs() < EPS_PT && (y - last[1]).abs() < EPS_PT {
                *lh = lh.max(hi);
                merged = true;
            }
        }
        if !merged {
            p.push([x, y]);
            h.push(hi);
        }
    }
    // On a ring, a repeated final point is the same vertex as the first.
    if closed && p.len() > 1 {
        let (f, l) = (p[0], p[p.len() - 1]);
        if (f[0] - l[0]).abs() < EPS_PT && (f[1] - l[1]).abs() < EPS_PT {
            let hl = h.pop().unwrap_or(0.0);
            p.pop();
            h[0] = h[0].max(hl);
        }
    }
    let n = p.len();
    if n < 2 || h.iter().all(|&v| v <= EPS_H) {
        return Vec::new();
    }

    let nseg = if closed { n } else { n - 1 };
    let mut out: Vec<Contour> = Vec::new();
    let mut sweeps: Vec<Option<Sweep>> = Vec::with_capacity(nseg);

    for i in 0..nseg {
        let j = (i + 1) % n;
        let mut s = sweep(p[i], p[j], h[i], h[j]);
        // A flat cap ends on the perpendicular chord through the end vertex. The
        // tangent chord is tilted and sits *inside* the end disc whenever the
        // width varies, so without this a tapering stroke would start short of
        // its own first vertex. At constant width the two coincide.
        if !closed && nib.cap != Cap::Round {
            if let Some(sw) = s.as_mut() {
                let (nx, ny) = unit_normal(p[i], p[j]);
                if i == 0 {
                    sw.ap = [p[i][0] + h[i] * nx, p[i][1] + h[i] * ny];
                    sw.am = [p[i][0] - h[i] * nx, p[i][1] - h[i] * ny];
                }
                if i == nseg - 1 {
                    sw.bp = [p[j][0] + h[j] * nx, p[j][1] + h[j] * ny];
                    sw.bm = [p[j][0] - h[j] * nx, p[j][1] - h[j] * ny];
                }
            }
        }
        if let Some(sw) = &s {
            push_ccw(&mut out, vec![sw.ap, sw.bp, sw.bm, sw.am]);
        }
        sweeps.push(s);
    }

    // Joins: every interior vertex of an open polyline, every vertex of a ring.
    let joins: Vec<usize> = if closed {
        (0..n).collect()
    } else if n > 2 {
        (1..n - 1).collect()
    } else {
        Vec::new()
    };
    for &i in &joins {
        if h[i] <= EPS_H {
            continue;
        }
        match nib.join {
            Join::Round => push_ccw(&mut out, disc(p[i], h[i], nib.arc)),
            Join::Bevel | Join::Miter => {
                let prev = if i == 0 { nseg - 1 } else { i - 1 };
                let (a, b) = (&sweeps[prev], &sweeps[i]);
                if let (Some(a), Some(b)) = (a, b) {
                    // Which side the corner opens on. `n = (-uy, ux)` is the left
                    // normal, so a left turn (cross > 0) puts the convex side on
                    // the minus side.
                    let (ux0, uy0) = unit_dir(p[if i == 0 { n - 1 } else { i - 1 }], p[i]);
                    let (ux1, uy1) = unit_dir(p[i], p[(i + 1) % n]);
                    let cross = ux0 * uy1 - uy0 * ux1;

                    // Sides to stitch, as (start-tangent, end-tangent) pairs.
                    // Only the convex side has a notch: on the concave side the
                    // two trapezoids' inner edges cross, so the union already
                    // covers it, and a triangle there would poke out through the
                    // outer boundary once the turn exceeds a right angle.
                    // A collinear vertex (a width change on a straight run) opens
                    // a notch on *both* sides, because the tangent tilt changes
                    // symmetrically.
                    let plus = (a.ap, a.bp, b.ap, b.bp);
                    let minus = (a.am, a.bm, b.am, b.bm);
                    let sides: &[(Pt, Pt, Pt, Pt)] = if cross.abs() <= EPS_PT {
                        &[plus, minus]
                    } else if cross < 0.0 {
                        &[plus]
                    } else {
                        &[minus]
                    };

                    // How far back along each segment the wedge reaches. A
                    // wedge with its apex exactly on the vertex would touch the
                    // two trapezoids edge-on rather than overlapping them, and
                    // edge-on contact does not survive the overlay's integer
                    // grid: it bridges the pieces with a zero-width spur instead
                    // of merging them. Reaching back inside both guarantees a
                    // positive-area overlap.
                    //
                    // How far back it must reach is set by the chords themselves.
                    // Each trapezoid ends on a tangent CHORD of this vertex's
                    // disc, and when the width varies that chord is TILTED --
                    // displaced from the vertex along the centreline by
                    // `h * sin(alpha)`, where `sin(alpha)` is the width gradient
                    // along the segment. Reaching back less than that lands
                    // between the chords, i.e. in the gap rather than inside the
                    // piece, so the tilt is a floor on `back`.
                    let tilt_prev = ((p[i][0] - a.bp[0]) * ux0 + (p[i][1] - a.bp[1]) * uy0).abs();
                    let tilt_next = ((b.ap[0] - p[i][0]) * ux1 + (b.ap[1] - p[i][1]) * uy1).abs();
                    let tilt = tilt_prev.max(tilt_next);
                    let back = (0.25 * h[i])
                        .max(1.5 * tilt)
                        .min(0.45 * seg_len(&p, i, n))
                        .max(EPS_H);
                    let cprev = [p[i][0] - back * ux0, p[i][1] - back * uy0];
                    let cnext = [p[i][0] + back * ux1, p[i][1] + back * uy1];

                    // Between the two tilted chords lies a lens containing the
                    // vertex that NEITHER trapezoid covers. The wedges below fill
                    // it on the convex side; on the concave side, relying on
                    // the two inner edges crossing is not enough: they only
                    // cross when the width is near constant. With a peaked profile --
                    // a wide corner between narrow neighbours -- the lens survives
                    // the union as a small hole at the apex (#49): a ~4px white
                    // pinhole in a 62px stroke, invisible to the area and spur
                    // assertions and obvious in a render.
                    //
                    // So fill the core explicitly when the chords are actually
                    // tilted: a quad straddling the centreline, reaching `back`
                    // into each trapezoid and out to 0.6 * h[i] either side. Near
                    // the vertex the stroke's own half-width is h[i], so 0.6 of it
                    // cannot bulge past the join on either side, and reaching
                    // `back` in gives a positive-area overlap with both pieces
                    // rather than edge-on contact. Skipped entirely at constant
                    // width, where the chords are perpendicular, the lens has no
                    // area, and the old output must stay byte-for-byte identical.
                    if tilt > EPS_PT {
                        let r = 0.6 * h[i];
                        push_ccw(
                            &mut out,
                            vec![
                                [cprev[0] - r * uy0, cprev[1] + r * ux0],
                                [cnext[0] - r * uy1, cnext[1] + r * ux1],
                                [cnext[0] + r * uy1, cnext[1] - r * ux1],
                                [cprev[0] + r * uy0, cprev[1] - r * ux0],
                            ],
                        );
                    }

                    for &(a0, a1, b0, b1) in sides {
                        // The bevel: closes the notch between the two
                        // trapezoids, as two overlapping triangles rather than
                        // one that merely touches.
                        push_ccw(&mut out, vec![a1, b0, cprev]);
                        push_ccw(&mut out, vec![a1, b0, cnext]);
                        if nib.join == Join::Miter {
                            let din = [a1[0] - a0[0], a1[1] - a0[1]];
                            let dout = [b1[0] - b0[0], b1[1] - b0[1]];
                            if let Some(apex) = line_meet(a0, din, b0, dout) {
                                let d = ((apex[0] - p[i][0]).powi(2) + (apex[1] - p[i][1]).powi(2))
                                    .sqrt();
                                if d / h[i] <= nib.miter {
                                    push_ccw(&mut out, vec![a1, apex, b0]);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Caps, only on an open polyline. `Butt` needs no contour of its own -- the
    // perpendicular override above already ended the terminal trapezoid exactly
    // on the end vertex.
    if !closed {
        for end in [0usize, n - 1] {
            if h[end] <= EPS_H {
                continue;
            }
            match nib.cap {
                Cap::Round => push_ccw(&mut out, disc(p[end], h[end], nib.arc)),
                Cap::Butt => {}
                Cap::Square => {
                    let other = if end == 0 { 1 } else { n - 2 };
                    let (dx, dy) = (p[end][0] - p[other][0], p[end][1] - p[other][1]);
                    let l = (dx * dx + dy * dy).sqrt();
                    if l <= EPS_PT {
                        continue;
                    }
                    let (ux, uy) = (dx / l, dy / l);
                    let (nx, ny) = (-uy, ux);
                    let hh = h[end];
                    let base = p[end];
                    let tip = [base[0] + hh * ux, base[1] + hh * uy];
                    push_ccw(
                        &mut out,
                        vec![
                            [base[0] + hh * nx, base[1] + hh * ny],
                            [tip[0] + hh * nx, tip[1] + hh * ny],
                            [tip[0] - hh * nx, tip[1] - hh * ny],
                            [base[0] - hh * nx, base[1] - hh * ny],
                        ],
                    );
                }
            }
        }
    }

    out
}

/// Clean outline of a whole multi-sub-path variable-width stroke.
///
/// `nper` gives the point count of each sub-path in `x`/`y`; `hw` is parallel to
/// them and holds half-widths in device px. Returns `(x, y, nper)` in the same
/// shape [`crate::booleans::path_op`] does.
pub fn variable_stroke(
    x: &[f64],
    y: &[f64],
    nper: &[i32],
    hw: &[f64],
    closed: bool,
    nib: &Nib,
) -> (Vec<f64>, Vec<f64>, Vec<i32>) {
    variable_stroke_each(x, y, nper, hw, &vec![closed; nper.len()], nib)
}

/// [`variable_stroke`] with each sub-path open or closed on its own:
/// `closed[i]` says whether sub-path `i` is a ring.
pub fn variable_stroke_each(
    x: &[f64],
    y: &[f64],
    nper: &[i32],
    hw: &[f64],
    closed: &[bool],
    nib: &Nib,
) -> (Vec<f64>, Vec<f64>, Vec<i32>) {
    let n = x.len().min(y.len()).min(hw.len());
    let mut contours: Vec<Contour> = Vec::new();
    let mut at = 0usize;
    for (i, &cnt) in nper.iter().enumerate() {
        let cnt = cnt.max(0) as usize;
        let hi = (at + cnt).min(n);
        if cnt >= 2 && at < hi {
            contours.extend(ribbon_contours(
                &x[at..hi],
                &y[at..hi],
                &hw[at..hi],
                closed.get(i).copied().unwrap_or(false),
                nib,
            ));
        }
        at += cnt;
    }
    let empty = (Vec::new(), Vec::new(), Vec::new());
    if contours.is_empty() {
        return empty;
    }
    let shapes = contours.simplify_shape(FillRule::NonZero);
    let (ox, oy, onper) = crate::booleans::flatten_shapes(shapes);
    if onper.is_empty() {
        return empty;
    }
    // Drop sliver contours the overlay leaves behind (see MIN_AREA).
    let (mut kx, mut ky, mut knper) = (Vec::new(), Vec::new(), Vec::new());
    let mut off = 0usize;
    for &len in &onper {
        let len = len as usize;
        let c: Contour = (0..len).map(|i| [ox[off + i], oy[off + i]]).collect();
        if area2(&c).abs() * 0.5 >= MIN_AREA {
            knper.push(len as i32);
            for pt in &c {
                kx.push(pt[0]);
                ky.push(pt[1]);
            }
        }
        off += len;
    }
    if knper.is_empty() {
        return empty;
    }
    (kx, ky, knper)
}

/// The dash pattern of a variable-width stroke in px, and its phase, or `None`
/// for a solid one. `nibs` is the line type's pattern in multiples of the line
/// width and `phase` its start in line widths, as grid scales a dash pattern
/// by the line width; a stroke whose half-widths `hw` vary along the polyline
/// `x`, `y` takes its mean full width, weighted by arc length.
pub fn dash_pattern(
    nibs: &[f32],
    phase: f64,
    x: &[f64],
    y: &[f64],
    hw: &[f64],
) -> Option<(Vec<f64>, f64)> {
    if nibs.is_empty() {
        return None;
    }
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
    let phase = phase * width;
    Some((pattern, if phase.is_finite() { phase } else { 0.0 }))
}

/// A stroke cut into its dashes: sub-paths for [`variable_stroke_each`],
/// whether each is a ring (`closed`: a ring left whole), and whether a
/// subpath was left solid because its pattern would cut it into more than
/// [`MAX_DASHES`] pieces.
pub struct Dashed {
    pub x: Vec<f64>,
    pub y: Vec<f64>,
    pub hw: Vec<f64>,
    pub nper: Vec<i32>,
    pub closed: Vec<bool>,
    pub too_fine: bool,
}

/// The dashes of every subpath of a stroke, or `None` when the stroke is not
/// dashed (no pattern). A closed subpath is cut round its whole ring, back to
/// its first vertex; a dash that runs across that vertex is one piece, which
/// turns there as at any other corner. Each subpath takes its own mean width
/// for the pattern, as one dashed line does. A subpath that cannot be cut is
/// kept whole (a ring stays a ring), and the others are still cut: a
/// degenerate one (no length, no width) and one whose pattern is too fine
/// (`too_fine`).
#[allow(clippy::too_many_arguments)]
pub fn dash_subpaths(
    x: &[f64],
    y: &[f64],
    nper: &[i32],
    hw: &[f64],
    closed: bool,
    nibs: &[f32],
    phase: f64,
    nib: &Nib,
) -> Option<Dashed> {
    if nibs.is_empty() {
        return None;
    }
    let n = x.len().min(y.len()).min(hw.len());
    let dots = nib.cap != Cap::Butt;
    let mut out = Dashed {
        x: Vec::new(),
        y: Vec::new(),
        hw: Vec::new(),
        nper: Vec::new(),
        closed: Vec::new(),
        too_fine: false,
    };
    let mut at = 0usize;
    for &cnt in nper {
        let cnt = cnt.max(0) as usize;
        if at + cnt > n {
            break;
        }
        if cnt == 0 {
            // an empty subpath draws nothing and has no first vertex
            continue;
        }
        let (mut sx, mut sy, mut shw) = (
            x[at..at + cnt].to_vec(),
            y[at..at + cnt].to_vec(),
            hw[at..at + cnt].to_vec(),
        );
        at += cnt;
        if closed && cnt >= 2 {
            sx.push(sx[0]);
            sy.push(sy[0]);
            shw.push(shw[0]);
        }
        let split = match dash_pattern(nibs, phase, &sx, &sy, &shw) {
            Some((pattern, ph)) => {
                let s = dash_split(&sx, &sy, &shw, &pattern, ph, dots);
                out.too_fine |= s.is_none();
                s
            }
            None => None,
        };
        let ring = closed && cnt >= 2;
        let seam = [sx[0], sy[0]];
        let (px, py, phw, pn, pc) = match split {
            Some((px, py, phw, pn)) if ring => join_seam(px, py, phw, pn, seam),
            Some((px, py, phw, pn)) => {
                let k = pn.len();
                (px, py, phw, pn, vec![false; k])
            }
            None => {
                let m = sx.len() as i32;
                (sx, sy, shw, vec![m], vec![ring])
            }
        };
        out.x.extend(px);
        out.y.extend(py);
        out.hw.extend(phw);
        out.nper.extend(pn);
        out.closed.extend(pc);
    }
    Some(out)
}

/// The dashes of a ring (as [`dash_split`] cuts it from its first vertex,
/// round to that vertex again) with the dash that runs across that vertex
/// made one piece: the last piece, when it ends on the vertex, continues
/// into the first, when that starts on it, so the vertex is a join inside
/// the dash rather than two caps. A ring whose only piece runs all the way
/// round is the whole ring. Returns the pieces and whether each is a ring.
#[allow(clippy::type_complexity)]
fn join_seam(
    mut x: Vec<f64>,
    mut y: Vec<f64>,
    mut hw: Vec<f64>,
    mut nper: Vec<i32>,
    seam: Pt,
) -> (Vec<f64>, Vec<f64>, Vec<f64>, Vec<i32>, Vec<bool>) {
    let k = nper.len();
    let m = x.len();
    let on_seam = |i: usize| (x[i] - seam[0]).abs() < EPS_PT && (y[i] - seam[1]).abs() < EPS_PT;
    if k == 0 || m < 2 {
        return (x, y, hw, nper, vec![false; k]);
    }
    let first = nper[0] as usize;
    let last = nper[k - 1] as usize;
    // the first piece starts on the ring's first vertex and the last ends on
    // it, at its last point
    if first < 2 || !on_seam(0) || !on_seam(m - 1) {
        return (x, y, hw, nper, vec![false; k]);
    }
    if k == 1 {
        // one piece from the vertex round to it again: the whole ring
        return (x, y, hw, nper, vec![true]);
    }
    if last < 2 {
        return (x, y, hw, nper, vec![false; k]);
    }
    // move the first piece, less its first point (the vertex the last piece
    // ends on), to the end of the last
    let (hx, hy, hh): (Vec<f64>, Vec<f64>, Vec<f64>) = (
        x.drain(..first).skip(1).collect(),
        y.drain(..first).skip(1).collect(),
        hw.drain(..first).skip(1).collect(),
    );
    x.extend(hx);
    y.extend(hy);
    hw.extend(hh);
    nper.remove(0);
    let k = nper.len();
    nper[k - 1] += first as i32 - 1;
    (x, y, hw, nper, vec![false; k])
}

/// Most dash pieces one polyline is cut into; a pattern finer than that (a
/// dash a fraction of a pixel long on a long line) is drawn solid instead.
pub const MAX_DASHES: usize = 100_000;

/// Half the length of the stub a zero-length dash is drawn as, in px: long
/// enough to give the stub a direction for its caps, far too short to see.
const DOT_HALF: f64 = 1e-4;

/// The "on" pieces of an open polyline under a dash pattern, measured in arc
/// length, as `(x, y, hw, nper)` sub-paths for [`variable_stroke`].
///
/// `dash` alternates on and off lengths in px, starting with "on" (an even
/// count, as `normalize_dash` returns it); `phase` shifts the pattern's start
/// along the line. A cut falls inside a segment, where the half-width is
/// interpolated linearly, so each piece tapers exactly as the whole stroke
/// does. The vertices inside a piece are kept, so a piece that runs round a
/// corner keeps its join. A zero-length dash (`lty = "03"`) is a dot: with
/// `dots`, the round or square cap it would have, a stub too short to see
/// along the line under the caps; without (butt caps), nothing. An empty or
/// degenerate pattern returns the line whole; one that would cut the line into
/// more than `MAX_DASHES` pieces returns `None`.
#[allow(clippy::type_complexity)]
pub fn dash_split(
    x: &[f64],
    y: &[f64],
    hw: &[f64],
    dash: &[f64],
    phase: f64,
    dots: bool,
) -> Option<(Vec<f64>, Vec<f64>, Vec<f64>, Vec<i32>)> {
    let n = x.len().min(y.len()).min(hw.len());
    let whole = || {
        (
            x[..n].to_vec(),
            y[..n].to_vec(),
            hw[..n].to_vec(),
            vec![n as i32],
        )
    };
    let period: f64 = dash.iter().sum();
    let valid = dash.len() >= 2
        && dash.len().is_multiple_of(2)
        && dash.iter().all(|d| d.is_finite() && *d >= 0.0)
        && period.is_finite()
        && period > 0.0;
    if n < 2 || !valid {
        return Some(whole());
    }
    let total: f64 = (1..n)
        .map(|i| (x[i] - x[i - 1]).hypot(y[i] - y[i - 1]))
        .sum();
    if !total.is_finite() {
        return Some(whole());
    }
    // one piece per "on" element of every period the line spans
    let pieces = (total / period).ceil() * (dash.len() / 2) as f64 + 1.0;
    if pieces > MAX_DASHES as f64 {
        return None;
    }
    // Where the pattern stands at the start of the line: element `k`, with
    // `rem` px of it left.
    let mut k = 0usize;
    let mut rem = {
        let mut off = if phase.is_finite() {
            phase.rem_euclid(period)
        } else {
            0.0
        };
        while off >= dash[k] && off > 0.0 {
            off -= dash[k];
            k = (k + 1) % dash.len();
        }
        dash[k] - off
    };
    let (mut ox, mut oy, mut ohw, mut nper) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
    let mut count = 0i32;
    macro_rules! push {
        ($px:expr, $py:expr, $ph:expr) => {{
            ox.push($px);
            oy.push($py);
            ohw.push($ph);
            count += 1;
        }};
    }
    if k.is_multiple_of(2) {
        push!(x[0], y[0], hw[0]);
    }
    for i in 1..n {
        let (ax, ay, ah) = (x[i - 1], y[i - 1], hw[i - 1]);
        let (bx, by, bh) = (x[i], y[i], hw[i]);
        let len = (bx - ax).hypot(by - ay);
        let mut t = 0.0;
        // An element ending exactly at the vertex is cut at the start of the
        // next segment instead, so the line's last point never opens a piece
        // of zero length. On the last segment "exactly" allows for the
        // rounding of the pattern, which is scaled in f32 (about 1e-7 of a
        // period) and summed along the line: a line a whole number of periods
        // long ends where its next dash would start, and the constant-width
        // dasher draws no dash there.
        let end = if i + 1 == n { len - 1e-6 * period } else { len };
        while t + rem < end {
            t += rem;
            let f = if len > 0.0 { t / len } else { 0.0 };
            let (cx, cy, ch) = (ax + f * (bx - ax), ay + f * (by - ay), ah + f * (bh - ah));
            if k.is_multiple_of(2) {
                // an "on" element ends here: close its piece
                push!(cx, cy, ch);
                let m = ox.len();
                if count == 2 && (ox[m - 1] - ox[m - 2]).hypot(oy[m - 1] - oy[m - 2]) < EPS_PT {
                    if dots && len > 0.0 {
                        let (ux, uy) = ((bx - ax) / len, (by - ay) / len);
                        ox[m - 2] -= DOT_HALF * ux;
                        oy[m - 2] -= DOT_HALF * uy;
                        ox[m - 1] += DOT_HALF * ux;
                        oy[m - 1] += DOT_HALF * uy;
                        nper.push(count);
                    } else {
                        ox.truncate(m - 2);
                        oy.truncate(m - 2);
                        ohw.truncate(m - 2);
                    }
                } else {
                    nper.push(count);
                }
                count = 0;
            } else {
                push!(cx, cy, ch);
            }
            k = (k + 1) % dash.len();
            rem = dash[k];
        }
        rem -= len - t;
        if k.is_multiple_of(2) {
            push!(bx, by, bh);
        }
    }
    if k.is_multiple_of(2) && count >= 2 {
        nper.push(count);
    } else if count > 0 {
        let keep = ox.len() - count as usize;
        ox.truncate(keep);
        oy.truncate(keep);
        ohw.truncate(keep);
    }
    Some((ox, oy, ohw, nper))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Net area of a flat `(x, y, nper)` result.
    ///
    /// Signed, then absolute at the end: holes come back wound opposite their
    /// outer contour, so they must subtract. Summing `|area|` per contour would
    /// make a ring's hole *add* to its area.
    fn total_area(x: &[f64], y: &[f64], nper: &[i32]) -> f64 {
        let mut at = 0usize;
        let mut t = 0.0;
        for &len in nper {
            let len = len as usize;
            let c: Vec<Pt> = (0..len).map(|i| [x[at + i], y[at + i]]).collect();
            t += area2(&c) * 0.5;
            at += len;
        }
        t.abs()
    }

    fn horiz(l: f64, ha: f64, hb: f64, nib: &Nib) -> (Vec<f64>, Vec<f64>, Vec<i32>) {
        variable_stroke(&[0.0, l], &[0.0, 0.0], &[2], &[ha, hb], false, nib)
    }

    fn butt_bevel() -> Nib {
        Nib {
            cap: Cap::Butt,
            join: Join::Bevel,
            miter: 10.0,
            arc: 0,
        }
    }

    #[test]
    fn constant_width_is_a_rectangle() {
        let (x, y, n) = horiz(20.0, 3.0, 3.0, &butt_bevel());
        assert_eq!(n.len(), 1);
        let a = total_area(&x, &y, &n);
        assert!((a - 120.0).abs() < 1e-6, "area {a}");
        let (lo, hi) = (
            y.iter().cloned().fold(f64::INFINITY, f64::min),
            y.iter().cloned().fold(f64::NEG_INFINITY, f64::max),
        );
        assert!((lo + 3.0).abs() < 1e-9 && (hi - 3.0).abs() < 1e-9);
    }

    #[test]
    fn taper_to_a_point_reaches_the_endpoint() {
        // The tangent construction puts the tip exactly at the endpoint. A
        // perpendicular-offset implementation lands short of it, so this test is
        // what pins the construction.
        let (l, h) = (20.0, 4.0);
        let (x, y, n) = horiz(l, h, 0.0, &butt_bevel());
        let max_x = x.iter().cloned().fold(f64::NEG_INFINITY, f64::max);
        assert!((max_x - l).abs() < 1e-6, "tip at {max_x}, want {l}");
        // A butt cap ends on the perpendicular chord, so this is the clean
        // triangle: base 2h at the start, apex at the far vertex.
        let want = h * l;
        let got = total_area(&x, &y, &n);
        assert!((got - want).abs() / want < 0.005, "area {got}, want {want}");
    }

    #[test]
    fn steep_taper_is_not_pinched() {
        // h comparable to L is where perpendicular offsets waist the needle.
        let (x, y, n) = horiz(6.0, 5.0, 0.0, &butt_bevel());
        assert!(!n.is_empty());
        let at_start: Vec<f64> = x
            .iter()
            .zip(y.iter())
            .filter(|(px, _)| px.abs() < 1e-9)
            .map(|(_, py)| *py)
            .collect();
        assert_eq!(at_start.len(), 2, "want both sides at x = 0");
        let w = (at_start[0] - at_start[1]).abs();
        assert!(
            (w - 10.0).abs() < 1e-9,
            "width at the butt end is {w}, want 10"
        );
    }

    #[test]
    fn no_point_escapes_the_true_hull() {
        let n = 20usize;
        let px: Vec<f64> = (0..n).map(|i| i as f64 * 5.0).collect();
        let py: Vec<f64> = (0..n).map(|i| (i as f64 * 0.4).sin() * 8.0).collect();
        let hw: Vec<f64> = (0..n).map(|i| 6.0 * (1.0 - i as f64 / n as f64)).collect();
        let (x, y, nper) = variable_stroke(&px, &py, &[n as i32], &hw, false, &Nib::default());
        assert!(!nper.is_empty());
        for (ox, oy) in x.iter().zip(y.iter()) {
            // Distance to the swept region: minimise |q - c(t)| - h(t) over the
            // whole segment. Sampling only the perpendicular projection would
            // under-estimate coverage, because the envelope touches each disc at
            // a point rotated back from the normal by asin(k).
            let mut best = f64::INFINITY;
            for i in 0..n - 1 {
                let (ax, ay, bx, by) = (px[i], py[i], px[i + 1], py[i + 1]);
                for k in 0..=200 {
                    let t = k as f64 / 200.0;
                    let (cx, cy) = (ax + t * (bx - ax), ay + t * (by - ay));
                    let d = ((ox - cx).powi(2) + (oy - cy).powi(2)).sqrt();
                    let h = hw[i] + t * (hw[i + 1] - hw[i]);
                    best = best.min(d - h);
                }
            }
            // Tolerance covers the sampling step and the inscribed-disc chord.
            assert!(best <= 0.05, "point escapes the swept region by {best}");
        }
    }

    #[test]
    fn the_tangent_line_touches_both_end_discs() {
        // This is what pins the construction. A tangent line is at distance
        // exactly h_a from a and h_b from b. The perpendicular-offset line
        // through a + h_a*n and b + h_b*n is not: when the width varies it is
        // tilted, so its distance from a is h_a/sqrt(1 + k^2) < h_a -- it cuts
        // into the end disc, which is what waists a taper.
        let (a, b) = ([0.0, 0.0], [20.0, 0.0]);
        let (ha, hb) = (4.0, 1.0);
        let sw = sweep(a, b, ha, hb).expect("segment is longer than the width step");

        // Distance from a point to the line through u and v.
        let dist = |q: Pt, u: Pt, v: Pt| {
            let (dx, dy) = (v[0] - u[0], v[1] - u[1]);
            let l = (dx * dx + dy * dy).sqrt();
            ((q[0] - u[0]) * dy - (q[1] - u[1]) * dx).abs() / l
        };

        for (u, v) in [(sw.ap, sw.bp), (sw.am, sw.bm)] {
            assert!(
                (dist(a, u, v) - ha).abs() < 1e-12,
                "start: {}",
                dist(a, u, v)
            );
            assert!((dist(b, u, v) - hb).abs() < 1e-12, "end: {}", dist(b, u, v));
        }

        // And the perpendicular construction genuinely differs, so the test is
        // not vacuous.
        let k = (hb - ha) / 20.0;
        let perp = ha / (1.0 + k * k).sqrt();
        assert!(perp < ha - 1e-6, "perpendicular offset should undershoot");
    }

    #[test]
    fn zero_length_segment_is_dropped() {
        let plain = horiz(20.0, 3.0, 3.0, &butt_bevel());
        let dup = variable_stroke(
            &[0.0, 10.0, 10.0, 20.0],
            &[0.0, 0.0, 0.0, 0.0],
            &[4],
            &[3.0, 3.0, 3.0, 3.0],
            false,
            &butt_bevel(),
        );
        let (a, b) = (
            total_area(&plain.0, &plain.1, &plain.2),
            total_area(&dup.0, &dup.1, &dup.2),
        );
        assert!((a - b).abs() < 1e-9, "{a} vs {b}");
    }

    #[test]
    fn single_point_polyline_is_empty() {
        let (x, y, n) = variable_stroke(&[1.0], &[1.0], &[1], &[4.0], false, &Nib::default());
        assert!(x.is_empty() && y.is_empty() && n.is_empty());
    }

    #[test]
    fn concave_turn_makes_one_solid() {
        // A sharp V with a half-width close to the leg length: the union must
        // close it into a single solid, with no hole and no double-counting.
        let (x, y, n) = variable_stroke(
            &[0.0, 10.0, 20.0],
            &[0.0, 2.0, 0.0],
            &[3],
            &[6.0, 6.0, 6.0],
            false,
            &Nib::default(),
        );
        assert_eq!(n.len(), 1, "want one contour, got {}", n.len());
        assert!(total_area(&x, &y, &n) > 0.0);
    }

    #[test]
    fn closed_ring_has_a_hole() {
        let (x, y, n) = variable_stroke(
            &[0.0, 40.0, 40.0, 0.0],
            &[0.0, 0.0, 40.0, 40.0],
            &[4],
            &[2.0, 2.0, 2.0, 2.0],
            true,
            &butt_bevel(),
        );
        assert_eq!(n.len(), 2, "want an outer contour and a hole");
        // The two contours are wound oppositely, which is what "winding" wants.
        let mut signs = Vec::new();
        let mut at = 0usize;
        for &len in &n {
            let len = len as usize;
            let c: Vec<Pt> = (0..len).map(|i| [x[at + i], y[at + i]]).collect();
            signs.push(area2(&c).signum());
            at += len;
        }
        assert!(signs[0] * signs[1] < 0.0, "contours wound the same way");
        // Ring area ~ perimeter * 2h.
        let a = total_area(&x, &y, &n);
        let want = 160.0 * 4.0;
        assert!((a - want).abs() / want < 0.05, "area {a}, want ~{want}");
    }

    #[test]
    fn zero_in_the_middle_splits_the_stroke() {
        let (x, y, n) = variable_stroke(
            &[0.0, 30.0, 60.0],
            &[0.0, 0.0, 0.0],
            &[3],
            &[5.0, 0.0, 5.0],
            false,
            &butt_bevel(),
        );
        assert_eq!(n.len(), 2, "a pinch to zero splits the ribbon");
        assert!(total_area(&x, &y, &n) > 0.0);
    }

    #[test]
    fn orientation_of_the_input_does_not_matter() {
        let px = [0.0, 10.0, 22.0, 30.0];
        let py = [0.0, 9.0, -4.0, 3.0];
        let hw = [5.0, 4.0, 3.0, 1.0];
        let fwd = variable_stroke(&px, &py, &[4], &hw, false, &Nib::default());
        let rpx: Vec<f64> = px.iter().rev().cloned().collect();
        let rpy: Vec<f64> = py.iter().rev().cloned().collect();
        let rhw: Vec<f64> = hw.iter().rev().cloned().collect();
        let rev = variable_stroke(&rpx, &rpy, &[4], &rhw, false, &Nib::default());
        let (a, b) = (
            total_area(&fwd.0, &fwd.1, &fwd.2),
            total_area(&rev.0, &rev.1, &rev.2),
        );
        assert!((a - b).abs() < 1e-9, "{a} vs {b}");
    }

    #[test]
    fn bad_widths_are_clamped() {
        let (x, y, n) = variable_stroke(
            &[0.0, 10.0, 20.0, 30.0],
            &[0.0, 0.0, 0.0, 0.0],
            &[4],
            &[4.0, -1.0, f64::NAN, f64::INFINITY],
            false,
            &Nib::default(),
        );
        assert!(x.iter().all(|v| v.is_finite()));
        assert!(y.iter().all(|v| v.is_finite()));
        let _ = total_area(&x, &y, &n);
    }

    #[test]
    fn caps_change_the_extent() {
        let mk = |cap| {
            let nib = Nib {
                cap,
                join: Join::Bevel,
                miter: 10.0,
                arc: 0,
            };
            horiz(20.0, 3.0, 3.0, &nib)
        };
        let (bx, by, bn) = mk(Cap::Butt);
        let (rx, ry, rn) = mk(Cap::Round);
        let (sx, sy, sn) = mk(Cap::Square);
        let min_x = |v: &Vec<f64>| v.iter().cloned().fold(f64::INFINITY, f64::min);
        assert!(min_x(&bx).abs() < 1e-9, "butt should start at 0");
        assert!((min_x(&sx) + 3.0).abs() < 1e-9, "square should reach -3");
        assert!(min_x(&rx) < -2.9, "round should reach about -3");
        let (a, b, c) = (
            total_area(&bx, &by, &bn),
            total_area(&rx, &ry, &rn),
            total_area(&sx, &sy, &sn),
        );
        assert!(a < b && b < c, "butt {a} < round {b} < square {c}");
    }

    #[test]
    fn mitre_limit_falls_back_to_bevel() {
        let go = |join, miter| {
            let nib = Nib {
                cap: Cap::Butt,
                join,
                miter,
                arc: 0,
            };
            let r = variable_stroke(
                &[0.0, 20.0, 22.0],
                &[0.0, 0.0, 14.0],
                &[3],
                &[4.0, 4.0, 4.0],
                false,
                &nib,
            );
            total_area(&r.0, &r.1, &r.2)
        };
        let bevel = go(Join::Bevel, 10.0);
        let tight = go(Join::Miter, 1.0);
        let loose = go(Join::Miter, 10.0);
        assert!(
            (tight - bevel).abs() < 1e-9,
            "tight mitre {tight} != bevel {bevel}"
        );
        assert!(
            loose > bevel + 1e-6,
            "loose mitre {loose} should exceed bevel {bevel}"
        );
    }

    #[test]
    fn joins_leave_no_notch() {
        // A taper along a finely subdivided straight line: the tangent tilt
        // changes at every vertex, so without the stitch triangles a hairline
        // notch opens at each one. Area must match the analytic integral of 2h.
        let n = 60usize;
        let l = 120.0;
        let px: Vec<f64> = (0..n).map(|i| l * i as f64 / (n - 1) as f64).collect();
        let py = vec![0.0; n];
        let hw: Vec<f64> = (0..n)
            .map(|i| 1.0 + 7.0 * (i as f64 / (n - 1) as f64))
            .collect();
        let nib = Nib {
            cap: Cap::Butt,
            join: Join::Bevel,
            miter: 10.0,
            arc: 0,
        };
        let (x, y, nper) = variable_stroke(&px, &py, &[n as i32], &hw, false, &nib);
        assert_eq!(nper.len(), 1, "a notch would split or hole the ribbon");
        let got = total_area(&x, &y, &nper);
        let want = l * (1.0 + 8.0); // trapezoid: L * (h_a + h_b)
        assert!((got - want).abs() / want < 0.005, "area {got}, want {want}");
    }

    #[test]
    fn a_tapered_join_leaves_no_spur() {
        // The join wedge must not have its apex exactly on both trapezoids'
        // end chords, touching them edge-on. Edge-on contact does not survive
        // the overlay's integer grid -- the union would bridge the pieces with
        // a zero-width spur running from the outer corner all the way in to the
        // centreline vertex and back. No area or contour-count assertion sees
        // that, so it is pinned here.
        //
        // The invariant: with a positive half-width everywhere, no boundary point
        // may come near the centreline.
        for join in [Join::Bevel, Join::Miter] {
            let nib = Nib {
                cap: Cap::Butt,
                join,
                miter: 10.0,
                arc: 0,
            };
            let p = [[38.4, 326.4], [307.2, 192.0], [115.2, 46.1]];
            let hw = [30.0, 18.35, 9.0];
            let (x, y, nper) = variable_stroke(
                &[p[0][0], p[1][0], p[2][0]],
                &[p[0][1], p[1][1], p[2][1]],
                &[3],
                &hw,
                false,
                &nib,
            );
            assert_eq!(nper.len(), 1, "{join:?}: want one contour");
            let mut nearest = f64::INFINITY;
            for (ox, oy) in x.iter().zip(y.iter()) {
                let d = ((ox - p[1][0]).powi(2) + (oy - p[1][1]).powi(2)).sqrt();
                nearest = nearest.min(d);
            }
            assert!(
                nearest > 0.5 * hw[1],
                "{join:?}: boundary reaches {nearest:.2} from the corner vertex, \
                 within half its {} half-width -- that is the spur",
                hw[1]
            );
            // A duplicated vertex is the other signature of the same bug.
            for w in x.windows(2).zip(y.windows(2)) {
                let (xs, ys) = w;
                assert!(
                    (xs[0] - xs[1]).abs() > 1e-9 || (ys[0] - ys[1]).abs() > 1e-9,
                    "{join:?}: duplicated boundary vertex"
                );
            }
        }
    }

    #[test]
    fn a_peaked_taper_leaves_no_pinhole_at_the_join() {
        // #49: the wedge reaches back `0.25 * h[i]` along the
        // CENTRELINE, scaled by the half-width at the vertex. With a peaked
        // profile -- wide at the corner, narrow on both sides -- the trapezoid
        // end chords are strongly tilted, and that reach-back landed outside the
        // narrow neighbours, so the wedge failed to overlap them and the union
        // left a small unfilled island at the apex. A ~4px white pinhole in a
        // 62px stroke; invisible to area and spur assertions, obvious in a render.
        //
        // A hole shows up as a second contour, which is the cheap oracle here.
        for join in [Join::Bevel, Join::Miter] {
            let nib = Nib {
                cap: Cap::Butt,
                join,
                miter: 10.0,
                arc: 0,
            };
            let px = [90.0, 450.0, 810.0];
            let py = [450.0, 120.0, 450.0];
            let hw = [9.4, 43.7, 9.4]; // the lwd 20 / profile .3,1.4,.3 case
            let (_x, _y, nper) = variable_stroke(&px, &py, &[3], &hw, false, &nib);
            assert_eq!(
                nper.len(),
                1,
                "{join:?}: {} contours -- an extra one is a hole at the join",
                nper.len()
            );
        }
    }

    #[test]
    fn output_is_well_formed() {
        let n = 500usize;
        let px: Vec<f64> = (0..n).map(|i| i as f64 * 0.8).collect();
        let py: Vec<f64> = (0..n).map(|i| (i as f64 * 0.05).sin() * 30.0).collect();
        let hw: Vec<f64> = (0..n)
            .map(|i| 0.5 + 5.0 * (1.0 - i as f64 / n as f64))
            .collect();
        let (x, y, nper) = variable_stroke(&px, &py, &[n as i32], &hw, false, &Nib::default());
        assert!(!nper.is_empty());
        assert!(nper.iter().all(|&l| l >= 3));
        assert_eq!(x.len(), y.len());
        assert_eq!(x.len(), nper.iter().map(|&l| l as usize).sum::<usize>());
        assert!(x.iter().chain(y.iter()).all(|v| v.is_finite()));
    }

    #[test]
    fn code_tables_match_the_r_side() {
        assert_eq!(Cap::from_code(0), Cap::Round);
        assert_eq!(Cap::from_code(1), Cap::Butt);
        assert_eq!(Cap::from_code(2), Cap::Square);
        assert_eq!(Join::from_code(0), Join::Round);
        assert_eq!(Join::from_code(1), Join::Miter);
        assert_eq!(Join::from_code(2), Join::Bevel);
    }

    /// The pieces of a `dash_split` result, each as its points and half-widths.
    fn pieces(r: &(Vec<f64>, Vec<f64>, Vec<f64>, Vec<i32>)) -> Vec<Vec<[f64; 3]>> {
        let mut at = 0usize;
        let mut out = Vec::new();
        for &c in &r.3 {
            let c = c as usize;
            out.push((at..at + c).map(|i| [r.0[i], r.1[i], r.2[i]]).collect());
            at += c;
        }
        out
    }

    #[test]
    fn dash_split_cuts_a_line_into_its_dashes_by_arc_length() {
        let r = dash_split(
            &[0.0, 100.0],
            &[0.0, 0.0],
            &[1.0, 1.0],
            &[10.0, 10.0],
            0.0,
            true,
        )
        .unwrap();
        let p = pieces(&r);
        assert_eq!(p.len(), 5);
        for (i, d) in p.iter().enumerate() {
            assert_eq!(d.len(), 2);
            assert!((d[0][0] - 20.0 * i as f64).abs() < 1e-9);
            assert!((d[1][0] - (20.0 * i as f64 + 10.0)).abs() < 1e-9);
        }
    }

    #[test]
    fn dash_split_interpolates_the_half_width_at_each_cut() {
        let r = dash_split(
            &[0.0, 100.0],
            &[0.0, 0.0],
            &[0.0, 10.0],
            &[25.0, 25.0],
            0.0,
            true,
        )
        .unwrap();
        let p = pieces(&r);
        assert_eq!(p.len(), 2);
        assert!((p[0][0][2] - 0.0).abs() < 1e-9);
        assert!((p[0][1][2] - 2.5).abs() < 1e-9);
        assert!((p[1][0][2] - 5.0).abs() < 1e-9);
        assert!((p[1][1][2] - 7.5).abs() < 1e-9);
    }

    #[test]
    fn dash_split_keeps_a_corner_inside_a_dash() {
        // an L of two 10 px legs under a 15 px dash: the first dash runs round
        // the corner, keeping the corner vertex for its join
        let r = dash_split(
            &[0.0, 10.0, 10.0],
            &[0.0, 0.0, 10.0],
            &[1.0, 1.0, 1.0],
            &[15.0, 100.0],
            0.0,
            true,
        )
        .unwrap();
        let p = pieces(&r);
        assert_eq!(p.len(), 1);
        assert_eq!(p[0].len(), 3);
        assert!((p[0][1][0] - 10.0).abs() < 1e-9 && p[0][1][1].abs() < 1e-9);
        assert!((p[0][2][1] - 5.0).abs() < 1e-9);
    }

    #[test]
    fn dash_split_phase_shifts_the_pattern() {
        // a phase of 15 starts half way into the first gap
        let r = dash_split(
            &[0.0, 40.0],
            &[0.0, 0.0],
            &[1.0, 1.0],
            &[10.0, 10.0],
            15.0,
            true,
        )
        .unwrap();
        let p = pieces(&r);
        assert_eq!(p.len(), 2);
        assert!((p[0][0][0] - 5.0).abs() < 1e-9 && (p[0][1][0] - 15.0).abs() < 1e-9);
        assert!((p[1][0][0] - 25.0).abs() < 1e-9 && (p[1][1][0] - 35.0).abs() < 1e-9);
    }

    #[test]
    fn dash_split_returns_the_line_whole_for_no_pattern() {
        for dash in [&[][..], &[0.0, 0.0][..], &[1.0][..], &[f64::NAN, 1.0][..]] {
            let r = dash_split(
                &[0.0, 5.0, 9.0],
                &[0.0, 1.0, 0.0],
                &[1.0, 2.0, 1.0],
                dash,
                0.0,
                true,
            )
            .unwrap();
            assert_eq!(r.3, vec![3]);
            assert_eq!(r.0, vec![0.0, 5.0, 9.0]);
        }
        // a pattern far finer than a pixel is refused rather than cut into
        // millions of pieces
        let r = dash_split(
            &[0.0, 1e6],
            &[0.0, 0.0],
            &[1.0, 1.0],
            &[0.001, 0.001],
            0.0,
            true,
        );
        assert!(r.is_none());
    }

    #[test]
    fn dashed_variable_stroke_has_one_outline_per_dash() {
        let (x, y, hw, nper) = dash_split(
            &[0.0, 100.0],
            &[0.0, 0.0],
            &[0.5, 3.0],
            &[10.0, 10.0],
            0.0,
            true,
        )
        .unwrap();
        let nib = Nib {
            cap: Cap::Butt,
            ..Nib::default()
        };
        let (_, _, onper) = variable_stroke(&x, &y, &nper, &hw, false, &nib);
        assert_eq!(onper.len(), 5);
    }

    #[test]
    fn dash_split_counts_pieces_against_the_limit() {
        // 80,000 dashes of a two-element pattern are within the limit
        let len = 80_000.0 * 2.0;
        let r = dash_split(
            &[0.0, len],
            &[0.0, 0.0],
            &[1.0, 1.0],
            &[1.0, 1.0],
            0.0,
            true,
        );
        assert_eq!(r.unwrap().3.len(), 80_000);
        // 120,000 are not
        let len = 120_000.0 * 2.0;
        let r = dash_split(
            &[0.0, len],
            &[0.0, 0.0],
            &[1.0, 1.0],
            &[1.0, 1.0],
            0.0,
            true,
        );
        assert!(r.is_none());
    }

    #[test]
    fn dash_split_opens_no_dash_at_the_end_of_a_line_a_whole_number_of_periods_long() {
        // 0.3 px periods summed ten times fall short of 3.0 by a rounding
        // error; the dot that would start at the end is not drawn, as the
        // constant-width dasher does not draw it
        for (len, dash) in [(3.0, [0.0, 0.3]), (30.0, [1.0, 2.0]), (0.7, [0.05, 0.02])] {
            let r = dash_split(&[0.0, len], &[0.0, 0.0], &[1.0, 1.0], &dash, 0.0, true).unwrap();
            let p = pieces(&r);
            let period = dash[0] + dash[1];
            assert_eq!(p.len(), (len / period).round() as usize, "{len} {dash:?}");
            assert!(p.iter().all(|d| d[0][0] < len - period / 2.0));
        }
    }

    #[test]
    fn dash_subpaths_keeps_a_subpath_it_cannot_cut_and_cuts_the_rest() {
        // a degenerate subpath (two coincident points), then a 100 px line
        let d = dash_subpaths(
            &[5.0, 5.0, 0.0, 100.0],
            &[5.0, 5.0, 0.0, 0.0],
            &[2, 2],
            &[1.0, 1.0, 1.0, 1.0],
            false,
            &[5.0, 5.0],
            0.0,
            &Nib::default(),
        )
        .unwrap();
        assert!(!d.too_fine);
        assert_eq!(d.nper[0], 2);
        assert_eq!(d.nper.len(), 1 + 5);
        // a pattern too fine for one subpath leaves it solid and says so
        let d = dash_subpaths(
            &[0.0, 1e6, 0.0, 100.0],
            &[0.0, 0.0, 5.0, 5.0],
            &[2, 2],
            &[0.0005, 0.0005, 1.0, 1.0],
            false,
            &[1.0, 1.0],
            0.0,
            &Nib::default(),
        )
        .unwrap();
        assert!(d.too_fine);
        assert_eq!(d.nper[0], 2);
        assert!(d.nper.len() > 2);
    }

    #[test]
    fn dash_subpaths_joins_the_dash_across_a_ring_s_first_vertex() {
        // a 40 x 40 square, 160 px round: eight periods of 10 on, 10 off,
        // shifted by half a dash so the first vertex is in the middle of one
        let sq = |closed: bool, phase: f64, nibs: &[f32]| {
            dash_subpaths(
                &[0.0, 40.0, 40.0, 0.0],
                &[0.0, 0.0, 40.0, 40.0],
                &[4],
                &[0.5; 4],
                closed,
                nibs,
                phase,
                &Nib::default(),
            )
            .unwrap()
        };
        let d = sq(true, 5.0, &[10.0, 10.0]);
        assert_eq!(d.nper.len(), 8);
        assert!(d.closed.iter().all(|c| !c));
        // the last piece runs from 5 px before the first vertex to 5 px after
        // it, turning there
        let k = d.x.len();
        let m = *d.nper.last().unwrap() as usize;
        let last: Vec<Pt> = (k - m..k).map(|i| [d.x[i], d.y[i]]).collect();
        assert_eq!(last.len(), 3);
        assert!((last[0][0] - 0.0).abs() < 1e-9 && (last[0][1] - 5.0).abs() < 1e-9);
        assert!(last[1][0].abs() < 1e-9 && last[1][1].abs() < 1e-9);
        assert!((last[2][0] - 5.0).abs() < 1e-9 && last[2][1].abs() < 1e-9);
        // a ring off at its first vertex keeps its pieces apart
        let d = sq(true, 15.0, &[10.0, 10.0]);
        assert_eq!(d.nper.len(), 8);
        // a ring the pattern cannot cut stays a ring
        let d = sq(true, 0.0, &[1e-9, 1e-9]);
        assert!(d.too_fine);
        assert_eq!(d.closed, vec![true]);
        // and its outline has its hole, as an uncut ring's does
        let nib = Nib::default();
        let (_, _, n) = variable_stroke_each(&d.x, &d.y, &d.nper, &d.hw, &d.closed, &nib);
        assert_eq!(n.len(), 2);
    }

    #[test]
    fn dash_subpaths_skips_an_empty_subpath() {
        for closed in [false, true] {
            let d = dash_subpaths(
                &[0.0, 30.0, 30.0, 50.0, 80.0, 80.0],
                &[0.0, 0.0, 30.0, 50.0, 50.0, 80.0],
                &[3, 0, 3],
                &[1.0; 6],
                closed,
                &[5.0, 5.0],
                0.0,
                &Nib::default(),
            )
            .unwrap();
            assert!(d.nper.iter().all(|&c| c >= 2));
            assert_eq!(d.nper.len(), d.closed.len());
            assert_eq!(d.nper.iter().sum::<i32>() as usize, d.x.len());
        }
    }

    #[test]
    fn dash_split_draws_a_zero_length_dash_as_a_dot_or_nothing() {
        // `lty = "03"`: a zero-length dash every 3 px
        let dots = dash_split(
            &[0.0, 10.0],
            &[0.0, 0.0],
            &[1.0, 1.0],
            &[0.0, 3.0],
            0.0,
            true,
        )
        .unwrap();
        let p = pieces(&dots);
        assert_eq!(p.len(), 4);
        for (i, d) in p.iter().enumerate() {
            assert_eq!(d.len(), 2);
            let mid = (d[0][0] + d[1][0]) / 2.0;
            assert!((mid - 3.0 * i as f64).abs() < 1e-9);
            assert!(d[1][0] > d[0][0]);
        }
        let nib = Nib::default();
        let (_, _, onper) = variable_stroke(&dots.0, &dots.1, &dots.3, &dots.2, false, &nib);
        assert_eq!(onper.len(), 4);
        let none = dash_split(
            &[0.0, 10.0],
            &[0.0, 0.0],
            &[1.0, 1.0],
            &[0.0, 3.0],
            0.0,
            false,
        )
        .unwrap();
        assert!(none.3.is_empty() && none.0.is_empty());
    }
}

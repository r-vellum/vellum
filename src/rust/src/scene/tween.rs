//! Non-reactive keyframe animation: interpolate ("tween") between compiled
//! keyframe scenes and render the in-between frames in parallel, streaming them
//! into an encoder.
//!
//! R compiles `K` keyframe scenes (per-state stats recomputed, but scales trained
//! once and **frozen**, so nothing retrains between frames — the non-reactive
//! guardrail) and a per-frame schedule: for frame `k`, keyframe pair
//! `(seg[k], seg[k]+1)` at eased fraction `frac[k]`. This one entry point does the
//! rest: tween the node lists, rasterize each frame, and encode.
//!
//! This is a **child module of `scene`**, so it reaches `Scene`/`Node` and the
//! private `render_to`/`want_bitmap_text` directly, with no visibility widening.
//! The interpolation: unit geometry lerps its resolved value on a matching base
//! code (mismatched bases snap; a line, polygon or path whose vertex count
//! changes morphs, see `morph_pair`); colours lerp in Oklab (reusing `oklab.rs`);
//! bounded gpar numerics lerp; discrete fields snap at `t >= 0.5`.
//!
//! The fraction is not one number but a [`Fracs`] — one per property class
//! (position, colour, size, alpha) — so an animation can ease each aesthetic on
//! its own curve. All four equal is the single-curve case.

use crate::scene::xml_escape;
use std::borrow::Cow;
use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::fs::File;
use std::io::{BufWriter, Write};
use std::path::Path;

use color_quant::NeuQuant;
use extendr_api::prelude::*;
use rayon::prelude::*;
use tiny_skia::Pixmap;

use super::{
    CircleNode, CirclesNode, ElemStyle, HexagonsNode, ImageNode, LinesNode, LoopNode, MarkersNode,
    MaskDef, Node, PathNode, PolygonNode, RectNode, RectsNode, RoundRectNode, Scene, SectorsNode,
    SegmentsNode, TextNode,
};
use crate::color::{Inh, Paint, PartialGpar, Rgba};
use crate::oklab::{oklab_to_rgba, rgba_to_oklab};
use crate::render::{png_pixel_dims, save_png, straight_rgba, RasterBackend};

// --- per-aesthetic fractions -------------------------------------------------

/// The eased interpolation fraction for one frame, **per property class**.
///
/// A single curve for the whole scene is the special case where all four are
/// equal, which is what an animation with one `ease_aes()` sends and what keeps
/// its output byte-identical. Splitting them lets position arrive on, say,
/// `cubic-in-out` while colour crossfades `linear`.
///
/// The classes, and what picks each:
///
/// * `pos` — coordinate-space geometry: x/y, widths/heights, angles, path
///   vertices, text rotation. Also the **tie-breaker for everything discrete**:
///   the `t >= 0.5` snap of `lty`/`lineend`/`label`/…, and the fallback for a
///   structural or variant mismatch. Note that this is a real choice, not a
///   neutral one — an eased curve crosses 0.5 at a different *frame* than a
///   linear one, so the class driving a snap decides which frame it flips on.
/// * `col` — anything that resolves to a colour: `fill`, `col`, the stroke
///   paint, and the per-element colour vectors of a styled batch.
/// * `size` — extents that read as thickness rather than place: `lwd`, marker
///   `size`, circle radius, hex size, corner radius, `linemitre`.
/// * `alpha` — opacity, including the **enter/exit fade**: a keyed element
///   appearing or leaving fades on this curve, so `ease_aes(alpha =)` retimes
///   entrances as well as explicit alpha changes.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Fracs {
    pub pos: f64,
    pub col: f64,
    pub size: f64,
    pub alpha: f64,
}

// --- scalar / colour interpolation ------------------------------------------

#[inline]
fn lerp(a: f64, b: f64, t: f64) -> f64 {
    a + (b - a) * t
}

/// Interpolate two colours perceptually in Oklab (rectangular L,a,b), alpha
/// lerped linearly — the same space the gradient path uses, so animation and
/// gradients agree.
fn lerp_rgba(a: Rgba, b: Rgba, t: f64) -> Rgba {
    // The Oklab round trip can move a colour by a rounding step, so a colour
    // both keyframes share is kept as it is rather than drifting mid-tween.
    if a == b {
        return a;
    }
    let tf = t as f32;
    let (la, aa) = rgba_to_oklab(a);
    let (lb, ab) = rgba_to_oklab(b);
    let lab = [
        la[0] + (lb[0] - la[0]) * tf,
        la[1] + (lb[1] - la[1]) * tf,
        la[2] + (lb[2] - la[2]) * tf,
    ];
    oklab_to_rgba(lab, aa + (ab - aa) * tf)
}

/// Lerp two parallel scalar vectors element-wise; a length mismatch (a changed
/// element set) snaps to the near side rather than morphing.
fn lerp_vec(a: &[f64], b: &[f64], t: f64) -> Vec<f64> {
    if a.len() != b.len() {
        return snap_slice(a, b, t).to_vec();
    }
    a.iter().zip(b).map(|(x, y)| lerp(*x, *y, t)).collect()
}

fn lerp_rgba_vec(a: &[Rgba], b: &[Rgba], t: f64) -> Vec<Rgba> {
    if a.len() != b.len() {
        return snap_slice(a, b, t).to_vec();
    }
    a.iter().zip(b).map(|(x, y)| lerp_rgba(*x, *y, t)).collect()
}

/// A per-element style between two keyframes. Colours lerp as
/// `lerp_rgba_vec` takes them (on `fr.col`), widths on `fr.size`, opacities on
/// `fr.alpha`, and line types snap with the near side (on `fr.pos`). A
/// keyframe that gives a colour or width once in its gpar (`agp`/`bgp`)
/// rather than per element counts as that value on every element, so a single
/// value blends into per-element ones instead of snapping at the midpoint. A
/// keyframe without per-element opacities counts as opaque on every element:
/// its gpar alpha multiplies in through the gpar tween.
fn lerp_style(
    a: &ElemStyle,
    agp: &PartialGpar,
    b: &ElemStyle,
    bgp: &PartialGpar,
    fr: &Fracs,
) -> ElemStyle {
    const CLEAR: Rgba = Rgba {
        r: 0,
        g: 0,
        b: 0,
        a: 0,
    };
    let fill_of = |g: &PartialGpar| match &g.fill {
        Inh::Set(Some(Paint::Solid(c))) => Some(*c),
        Inh::Set(None) => Some(CLEAR),
        _ => None,
    };
    let col_of = |g: &PartialGpar| match g.col {
        Inh::Set(Some(c)) => Some(c),
        Inh::Set(None) => Some(CLEAR),
        Inh::Inherit => None,
    };
    let lwd_of = |g: &PartialGpar| match g.lwd {
        Inh::Set(w) => Some(w),
        Inh::Inherit => None,
    };
    fn widen<T: Clone>(v: &[T], c: Option<T>, n: usize) -> Vec<T> {
        match c {
            Some(c) if v.is_empty() && n > 0 => vec![c; n],
            _ => v.to_vec(),
        }
    }
    let colours = |av: &[Rgba], ac: Option<Rgba>, bv: &[Rgba], bc: Option<Rgba>| {
        let av = widen(av, ac, bv.len());
        let bv = widen(bv, bc, av.len());
        lerp_rgba_vec(&av, &bv, fr.col)
    };
    let lwd = {
        let av = widen(&a.lwd, lwd_of(agp), b.lwd.len());
        let bv = widen(&b.lwd, lwd_of(bgp), av.len());
        lerp_vec_size(&av, &bv, fr.size)
    };
    let alpha = {
        let av = widen(&a.alpha, Some(1.0), b.alpha.len());
        let bv = widen(&b.alpha, Some(1.0), av.len());
        let mut v = lerp_vec(&av, &bv, fr.alpha);
        v.iter_mut().for_each(|x| *x = unit(*x));
        v
    };
    ElemStyle {
        fill: colours(&a.fill, fill_of(agp), &b.fill, fill_of(bgp)),
        col: colours(&a.col, col_of(agp), &b.col, col_of(bgp)),
        lwd,
        lty: snap_slice(&a.lty, &b.lty, fr.pos).to_vec(),
        alpha,
    }
}

/// Easing curves such as `back` and `elastic` overshoot, driving the fraction
/// outside `[0, 1]`. Position may overshoot (that is the point of the curve), but
/// a size, radius or stroke width below 0 or an opacity outside `[0, 1]` has no
/// meaning, so those classes are clamped after the lerp.
#[inline]
fn nonneg(v: f64) -> f64 {
    v.max(0.0)
}

#[inline]
fn unit(v: f64) -> f64 {
    v.clamp(0.0, 1.0)
}

/// A size-class lerp (radius, marker size, extent): never below 0.
#[inline]
fn lerp_size(a: f64, b: f64, t: f64) -> f64 {
    nonneg(lerp(a, b, t))
}

fn lerp_vec_size(a: &[f64], b: &[f64], t: f64) -> Vec<f64> {
    let mut v = lerp_vec(a, b, t);
    v.iter_mut().for_each(|x| *x = nonneg(*x));
    v
}

fn map_inh(v: Inh<f64>, f: fn(f64) -> f64) -> Inh<f64> {
    match v {
        Inh::Set(x) => Inh::Set(f(x)),
        Inh::Inherit => Inh::Inherit,
    }
}

#[inline]
fn snap_slice<'a, T>(a: &'a [T], b: &'a [T], t: f64) -> &'a [T] {
    if t < 0.5 {
        a
    } else {
        b
    }
}

// --- gpar interpolation -----------------------------------------------------

fn lerp_col_inh(a: &Inh<Option<Rgba>>, b: &Inh<Option<Rgba>>, t: f64) -> Inh<Option<Rgba>> {
    match (a, b) {
        // Both an explicit solid colour -> perceptual lerp.
        (Inh::Set(Some(x)), Inh::Set(Some(y))) => Inh::Set(Some(lerp_rgba(*x, *y, t))),
        // Inherit or "no paint" (None) on either side has no colour to blend
        // (that is enter/exit, handled via alpha) -> snap.
        _ => *snap(a, b, t),
    }
}

fn lerp_paint_inh(a: &Inh<Option<Paint>>, b: &Inh<Option<Paint>>, t: f64) -> Inh<Option<Paint>> {
    match (a, b) {
        (Inh::Set(Some(Paint::Solid(x))), Inh::Set(Some(Paint::Solid(y)))) => {
            Inh::Set(Some(Paint::Solid(lerp_rgba(*x, *y, t))))
        }
        // A gradient or pattern doesn't lerp continuously -> snap.
        _ => snap(a, b, t).clone(),
    }
}

fn lerp_f64_inh(a: &Inh<f64>, b: &Inh<f64>, t: f64) -> Inh<f64> {
    match (a, b) {
        (Inh::Set(x), Inh::Set(y)) => Inh::Set(lerp(*x, *y, t)),
        _ => *snap(a, b, t),
    }
}

#[inline]
fn snap<'a, T>(a: &'a T, b: &'a T, t: f64) -> &'a T {
    if t < 0.5 {
        a
    } else {
        b
    }
}

/// Tween two graphical-parameter sets: colours in Oklab, bounded numerics
/// linearly; discrete stroke style (lty/lineend/linejoin) snaps with the near
/// side.
///
/// This is where the per-class fractions do most of their work: paints move on
/// `fr.col`, stroke width and mitre on `fr.size`, opacity on `fr.alpha`, and the
/// discrete near-side pick on `fr.pos`.
fn lerp_gpar(a: &PartialGpar, b: &PartialGpar, fr: &Fracs) -> PartialGpar {
    // Discrete style has no aesthetic class of its own; it rides the positional
    // curve, like every other `t >= 0.5` snap.
    let base = snap(a, b, fr.pos);
    PartialGpar {
        fill: lerp_paint_inh(&a.fill, &b.fill, fr.col),
        col: lerp_col_inh(&a.col, &b.col, fr.col),
        lwd: map_inh(lerp_f64_inh(&a.lwd, &b.lwd, fr.size), nonneg),
        alpha: map_inh(lerp_f64_inh(&a.alpha, &b.alpha, fr.alpha), unit),
        linemitre: map_inh(lerp_f64_inh(&a.linemitre, &b.linemitre, fr.size), nonneg),
        lty: base.lty.clone(),
        lineend: base.lineend,
        linejoin: base.linejoin,
        // Discrete render-quality flags: snap with the near side like lty.
        antialias: base.antialias,
        crisp: base.crisp,
        // A stroke paint interpolates like a fill paint; the dash phase is a
        // continuous quantity, so it tweens (which is what animates marching ants).
        // The phase is a distance *along* the path, so it moves with position.
        col_paint: lerp_paint_inh(&a.col_paint, &b.col_paint, fr.col),
        dash_phase: lerp_f64_inh(&a.dash_phase, &b.dash_phase, fr.pos),
    }
}

// --- node interpolation -----------------------------------------------------

/// Interpolate one node against its counterpart in the other keyframe. Unit
/// vectors and discrete fields are carried from `a` (identical across keyframes
/// under the frozen-scale, stable-element-set scope); geometry values, per-element
/// colours, and gpar interpolate. Structural nodes and any variant mismatch snap.
///
/// Coordinate geometry is the common case, so `t` below is bound to the
/// positional fraction; the fields that belong to another class (radii and
/// marker sizes on `size`, per-element colour vectors on `col`) name theirs
/// explicitly, and `gp` splits four ways inside `lerp_gpar`.
fn lerp_node(a: &Node, b: &Node, fr: &Fracs) -> Node {
    let t = fr.pos;
    // Two nodes whose element or vertex counts differ cannot be lerped
    // element-wise: the per-element units, styles and keys would come from one
    // side and the geometry from the other. A line, polygon or path is morphed
    // instead (both resampled onto a common set of vertices); anything
    // else shows one keyframe's node whole, switching at the positional
    // midpoint, so the final frame is `b` exactly.
    if !same_shape(a, b) {
        if t > 0.0 && t < 1.0 {
            if let Some((a2, b2)) = morph_pair(a, b) {
                return lerp_node(&a2, &b2, fr);
            }
        }
        return snap(a, b, t).clone();
    }
    match (a, b) {
        (Node::Rect(a), Node::Rect(b)) => Node::Rect(a.lerp(b, fr)),
        (Node::RoundRect(a), Node::RoundRect(b)) => Node::RoundRect(a.lerp(b, fr)),
        (Node::Circle(a), Node::Circle(b)) => Node::Circle(a.lerp(b, fr)),
        (Node::Lines(a), Node::Lines(b)) => Node::Lines(a.lerp(b, fr)),
        (Node::Polygon(a), Node::Polygon(b)) => Node::Polygon(a.lerp(b, fr)),
        (Node::Rects(a), Node::Rects(b)) => Node::Rects(a.lerp(b, fr)),
        (Node::Circles(a), Node::Circles(b)) => Node::Circles(a.lerp(b, fr)),
        (Node::Markers(a), Node::Markers(b)) => Node::Markers(a.lerp(b, fr)),
        (Node::Hexagons(a), Node::Hexagons(b)) => Node::Hexagons(a.lerp(b, fr)),
        (Node::Sectors(a), Node::Sectors(b)) => Node::Sectors(a.lerp(b, fr)),
        (Node::Segments(a), Node::Segments(b)) => Node::Segments(a.lerp(b, fr)),
        (Node::Loop(a), Node::Loop(b)) => Node::Loop(a.lerp(b, fr)),
        (Node::Path(a), Node::Path(b)) => Node::Path(a.lerp(b, fr)),
        (Node::Text(a), Node::Text(b)) => Node::Text(a.lerp(b, fr)),
        // Structural nodes (image/group/subraster/panel) and any variant mismatch
        // carry through unchanged from the near side.
        _ => snap(a, b, t).clone(),
    }
}

/// Interpolation of one node variant against the same variant in the other
/// keyframe, under the rules `lerp_node` describes.
trait Lerp {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self;
}

impl Lerp for RectNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let RectNode {
            x: ax,
            y: ay,
            w: aw,
            h: ah,
            xu,
            yu,
            wu,
            hu,
            gp: agp,
        } = self;
        let RectNode {
            x: bx,
            y: by,
            w: bw,
            h: bh,
            gp: bgp,
            ..
        } = b;
        RectNode {
            x: lerp(*ax, *bx, t),
            y: lerp(*ay, *by, t),
            w: lerp(*aw, *bw, t),
            h: lerp(*ah, *bh, t),
            xu: *xu,
            yu: *yu,
            wu: *wu,
            hu: *hu,
            gp: lerp_gpar(agp, bgp, fr),
        }
    }
}

impl Lerp for RoundRectNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let RoundRectNode {
            x: ax,
            y: ay,
            w: aw,
            h: ah,
            r: ar,
            rot: arot,
            xu,
            yu,
            wu,
            hu,
            ru,
            sketch,
            key,
            gp: agp,
        } = self;
        let RoundRectNode {
            x: bx,
            y: by,
            w: bw,
            h: bh,
            r: br,
            rot: brot,
            gp: bgp,
            ..
        } = b;
        RoundRectNode {
            x: lerp(*ax, *bx, t),
            y: lerp(*ay, *by, t),
            w: lerp(*aw, *bw, t),
            h: lerp(*ah, *bh, t),
            r: lerp_size(*ar, *br, fr.size),
            rot: lerp(*arot, *brot, t),
            xu: *xu,
            yu: *yu,
            wu: *wu,
            hu: *hu,
            ru: *ru,
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            key: key.clone(),
        }
    }
}

impl Lerp for CircleNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let CircleNode {
            x: ax,
            y: ay,
            r: ar,
            xu,
            yu,
            ru,
            sketch,
            gp: agp,
        } = self;
        let CircleNode {
            x: bx,
            y: by,
            r: br,
            gp: bgp,
            ..
        } = b;
        CircleNode {
            x: lerp(*ax, *bx, t),
            y: lerp(*ay, *by, t),
            r: lerp_size(*ar, *br, fr.size),
            xu: *xu,
            yu: *yu,
            ru: *ru,
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
        }
    }
}

impl Lerp for LinesNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let LinesNode {
            x: ax,
            y: ay,
            xu,
            yu,
            scap,
            ecap,
            off,
            arrow,
            sketch,
            hw: ahw,
            gp: agp,
            key,
        } = self;
        let LinesNode {
            x: bx,
            y: by,
            hw: bhw,
            gp: bgp,
            ..
        } = b;
        LinesNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            xu: xu.clone(),
            yu: yu.clone(),
            scap: *scap,
            ecap: *ecap,
            off: *off,
            arrow: arrow.clone(),
            sketch: sketch.clone(),
            // A stroke width is a size, so the profile rides `frac_size` rather
            // than the position fraction (#45). Tweening between a profiled and
            // an unprofiled frame would change the KIND of mark mid-flight, so
            // that case snaps to the near keyframe rather than inventing a ribbon.
            hw: match (ahw, bhw) {
                (Some(a2), Some(b2)) => Some(lerp_vec_size(a2, b2, fr.size)),
                _ => snap(ahw, bhw, t).clone(),
            },
            gp: lerp_gpar(agp, bgp, fr),
            key: key.clone(),
        }
    }
}

impl Lerp for PolygonNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let PolygonNode {
            x: ax,
            y: ay,
            xu,
            yu,
            sketch,
            gp: agp,
            key,
        } = self;
        let PolygonNode {
            x: bx,
            y: by,
            gp: bgp,
            ..
        } = b;
        PolygonNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            xu: xu.clone(),
            yu: yu.clone(),
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            key: key.clone(),
        }
    }
}

impl Lerp for RectsNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let RectsNode {
            x: ax,
            y: ay,
            w: aw,
            h: ah,
            xu,
            yu,
            wu,
            hu,
            sketch,
            gp: agp,
            keys,
            style: astyle,
        } = self;
        let RectsNode {
            x: bx,
            y: by,
            w: bw,
            h: bh,
            gp: bgp,
            style: bstyle,
            ..
        } = b;
        RectsNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            w: lerp_vec(aw, bw, t),
            h: lerp_vec(ah, bh, t),
            xu: xu.clone(),
            yu: yu.clone(),
            wu: wu.clone(),
            hu: hu.clone(),
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            keys: keys.clone(),
            style: lerp_style(astyle, agp, bstyle, bgp, fr),
        }
    }
}

impl Lerp for CirclesNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let CirclesNode {
            x: ax,
            y: ay,
            r: ar,
            xu,
            yu,
            ru,
            sketch,
            gp: agp,
            keys,
            style: astyle,
        } = self;
        let CirclesNode {
            x: bx,
            y: by,
            r: br,
            gp: bgp,
            style: bstyle,
            ..
        } = b;
        CirclesNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            r: lerp_vec_size(ar, br, fr.size),
            xu: xu.clone(),
            yu: yu.clone(),
            ru: ru.clone(),
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            keys: keys.clone(),
            style: lerp_style(astyle, agp, bstyle, bgp, fr),
        }
    }
}

impl Lerp for MarkersNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let MarkersNode {
            x: ax,
            y: ay,
            size: asz,
            xu,
            yu,
            su,
            shape,
            sketch,
            gp: agp,
            keys,
            style: astyle,
        } = self;
        let MarkersNode {
            x: bx,
            y: by,
            size: bsz,
            gp: bgp,
            style: bstyle,
            ..
        } = b;
        MarkersNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            size: lerp_vec_size(asz, bsz, fr.size),
            xu: xu.clone(),
            yu: yu.clone(),
            su: su.clone(),
            shape: shape.clone(),
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            keys: keys.clone(),
            style: lerp_style(astyle, agp, bstyle, bgp, fr),
        }
    }
}

impl Lerp for HexagonsNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let HexagonsNode {
            x: ax,
            y: ay,
            size: asz,
            w: aw,
            h: ah,
            xu,
            yu,
            su,
            wu,
            hu,
            flat,
            gp: agp,
            keys,
            style: astyle,
        } = self;
        let HexagonsNode {
            x: bx,
            y: by,
            size: bsz,
            w: bw,
            h: bh,
            gp: bgp,
            style: bstyle,
            ..
        } = b;
        HexagonsNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            size: lerp_vec_size(asz, bsz, fr.size),
            // A hexagon's w/h are its own corner-to-corner extent (the non-regular
            // form of `size`), not a position in the panel -- so they size, not move.
            w: lerp_vec_size(aw, bw, fr.size),
            h: lerp_vec_size(ah, bh, fr.size),
            xu: xu.clone(),
            yu: yu.clone(),
            su: su.clone(),
            wu: wu.clone(),
            hu: hu.clone(),
            flat: *flat,
            gp: lerp_gpar(agp, bgp, fr),
            keys: keys.clone(),
            style: lerp_style(astyle, agp, bstyle, bgp, fr),
        }
    }
}

impl Lerp for SectorsNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let SectorsNode {
            x: ax,
            y: ay,
            r0: ar0,
            r1: ar1,
            theta0: at0,
            theta1: at1,
            xu,
            yu,
            r0u,
            r1u,
            arrow,
            sketch,
            gp: agp,
            keys,
            style: astyle,
        } = self;
        let SectorsNode {
            x: bx,
            y: by,
            r0: br0,
            r1: br1,
            theta0: bt0,
            theta1: bt1,
            gp: bgp,
            style: bstyle,
            ..
        } = b;
        SectorsNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            r0: lerp_vec(ar0, br0, t),
            r1: lerp_vec(ar1, br1, t),
            theta0: lerp_vec(at0, bt0, t),
            theta1: lerp_vec(at1, bt1, t),
            xu: xu.clone(),
            yu: yu.clone(),
            r0u: r0u.clone(),
            r1u: r1u.clone(),
            arrow: arrow.clone(),
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            keys: keys.clone(),
            style: lerp_style(astyle, agp, bstyle, bgp, fr),
        }
    }
}

impl Lerp for SegmentsNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let SegmentsNode {
            x0: ax0,
            y0: ay0,
            x1: ax1,
            y1: ay1,
            x0u,
            y0u,
            x1u,
            y1u,
            scap,
            ecap,
            scapu,
            ecapu,
            off,
            offu,
            arrow,
            sketch,
            gp: agp,
            keys,
            style: astyle,
        } = self;
        let SegmentsNode {
            x0: bx0,
            y0: by0,
            x1: bx1,
            y1: by1,
            gp: bgp,
            style: bstyle,
            ..
        } = b;
        SegmentsNode {
            style: lerp_style(astyle, agp, bstyle, bgp, fr),
            x0: lerp_vec(ax0, bx0, t),
            y0: lerp_vec(ay0, by0, t),
            x1: lerp_vec(ax1, bx1, t),
            y1: lerp_vec(ay1, by1, t),
            x0u: x0u.clone(),
            y0u: y0u.clone(),
            x1u: x1u.clone(),
            y1u: y1u.clone(),
            scap: scap.clone(),
            ecap: ecap.clone(),
            scapu: scapu.clone(),
            ecapu: ecapu.clone(),
            off: off.clone(),
            offu: offu.clone(),
            arrow: arrow.clone(),
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            keys: keys.clone(),
        }
    }
}

impl Lerp for LoopNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let LoopNode {
            x: ax,
            y: ay,
            xu,
            yu,
            size: asz,
            su,
            foot: af,
            fu,
            angle: aang,
            width: aw,
            arrow,
            gp: agp,
            style: astyle,
            keys,
        } = self;
        let LoopNode {
            x: bx,
            y: by,
            size: bsz,
            foot: bf,
            angle: bang,
            width: bw,
            gp: bgp,
            style: bstyle,
            ..
        } = b;
        LoopNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            xu: xu.clone(),
            yu: yu.clone(),
            size: lerp_vec_size(asz, bsz, fr.size),
            su: su.clone(),
            // `foot` is the node radius the loop attaches at and `width` its
            // lateral petal scale: both are extents of the loop, like `size`.
            foot: lerp_vec_size(af, bf, fr.size),
            fu: fu.clone(),
            // The bulge direction is an angle in the panel -- positional.
            angle: lerp_vec(aang, bang, t),
            width: lerp_vec_size(aw, bw, fr.size),
            arrow: arrow.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            style: lerp_style(astyle, agp, bstyle, bgp, fr),
            keys: keys.clone(),
        }
    }
}

impl Lerp for PathNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let PathNode {
            x: ax,
            y: ay,
            xu,
            yu,
            nper,
            evenodd,
            sketch,
            gp: agp,
            key,
        } = self;
        let PathNode {
            x: bx,
            y: by,
            gp: bgp,
            ..
        } = b;
        PathNode {
            x: lerp_vec(ax, bx, t),
            y: lerp_vec(ay, by, t),
            xu: xu.clone(),
            yu: yu.clone(),
            nper: nper.clone(),
            evenodd: *evenodd,
            sketch: sketch.clone(),
            gp: lerp_gpar(agp, bgp, fr),
            key: key.clone(),
        }
    }
}

impl Lerp for TextNode {
    fn lerp(&self, b: &Self, fr: &Fracs) -> Self {
        let t = fr.pos;
        let TextNode {
            x: ax,
            y: ay,
            rot: arot,
            gp: agp,
            ..
        } = self;
        let TextNode {
            x: bx,
            y: by,
            rot: brot,
            gp: bgp,
            ..
        } = b;
        // Position and rotation tween. Everything else -- the string, its
        // glyph layout and extent, font, halo, baseline path -- is layout,
        // not a continuous quantity: take it whole from the near keyframe, so
        // a changed label switches at the positional midpoint and the last
        // keyframe's text is what the final frame shows.
        let TextNode {
            xu,
            yu,
            hjust,
            vjust,
            w,
            h,
            gid,
            gx,
            gy,
            gsize,
            gpath,
            gface,
            gcol,
            rules,
            gtext,
            spans,
            halo,
            label,
            family,
            primary,
            face,
            size,
            lineheight,
            tpath,
            key,
            ..
        } = snap(self, b, t);
        TextNode {
            halo: *halo,
            x: lerp(*ax, *bx, t),
            y: lerp(*ay, *by, t),
            xu: *xu,
            yu: *yu,
            rot: lerp(*arot, *brot, t),
            hjust: *hjust,
            vjust: *vjust,
            w: *w,
            h: *h,
            gid: gid.clone(),
            gx: gx.clone(),
            gy: gy.clone(),
            gsize: gsize.clone(),
            gpath: gpath.clone(),
            gface: gface.clone(),
            gcol: gcol.clone(),
            rules: rules.clone(),
            gtext: gtext.clone(),
            spans: spans.clone(),
            label: label.clone(),
            family: family.clone(),
            primary: primary.clone(),
            face: face.clone(),
            size: *size,
            lineheight: *lineheight,
            tpath: tpath.clone(),
            key: key.clone(),
            gp: lerp_gpar(agp, bgp, fr),
        }
    }
}

/// Whether two nodes of one variant have the same element count (a batch) or
/// vertex count (a line, polygon or path, plus the same sub-path split), so they
/// can be lerped element by element. A variant mismatch also counts as a
/// different shape. Single-element nodes and text always match: text layout is
/// taken from the near side inside `lerp_node`.
fn same_shape(a: &Node, b: &Node) -> bool {
    match (a, b) {
        (Node::Lines(LinesNode { x: ax, .. }), Node::Lines(LinesNode { x: bx, .. }))
        | (Node::Polygon(PolygonNode { x: ax, .. }), Node::Polygon(PolygonNode { x: bx, .. }))
        | (Node::Rects(RectsNode { x: ax, .. }), Node::Rects(RectsNode { x: bx, .. }))
        | (Node::Circles(CirclesNode { x: ax, .. }), Node::Circles(CirclesNode { x: bx, .. }))
        | (Node::Markers(MarkersNode { x: ax, .. }), Node::Markers(MarkersNode { x: bx, .. }))
        | (
            Node::Hexagons(HexagonsNode { x: ax, .. }),
            Node::Hexagons(HexagonsNode { x: bx, .. }),
        )
        | (Node::Sectors(SectorsNode { x: ax, .. }), Node::Sectors(SectorsNode { x: bx, .. }))
        | (Node::Loop(LoopNode { x: ax, .. }), Node::Loop(LoopNode { x: bx, .. }))
        | (
            Node::Segments(SegmentsNode { x0: ax, .. }),
            Node::Segments(SegmentsNode { x0: bx, .. }),
        ) => ax.len() == bx.len(),
        (
            Node::Path(PathNode {
                x: ax, nper: an, ..
            }),
            Node::Path(PathNode {
                x: bx, nper: bn, ..
            }),
        ) => ax.len() == bx.len() && an == bn,
        _ => std::mem::discriminant(a) == std::mem::discriminant(b),
    }
}

/// Whether two nodes tween rather than switch: the same shape, or a line,
/// polygon or path pair that [`morph_pair`] can bring to one.
fn tweenable(a: &Node, b: &Node) -> bool {
    same_shape(a, b) || morph_pair(a, b).is_some()
}

// --- morphing lines, polygons and paths --------------------------------------
//
// A line whose number of points changes between keyframes (a series gaining a
// year, a polygon simplified differently) is morphed rather than switched: both
// are put on one common parameterisation by arc length -- every vertex of
// either shape, at its fraction of the way along its own outline -- and each is
// evaluated at all of those fractions. Each shape keeps every one of its own
// vertices (the extra ones fall on its edges), so the morph starts and ends on
// the keyframes' exact outlines. A ring (polygon, path sub-path) is first
// turned to run the same way round as the other and to start at the vertex
// nearest the other's start, so it does not twist. Arc length is measured with
// x and y each scaled by their joint range, so neither axis's units dominate.

/// The single unit all of `v` share, if any.
fn uniform_unit(v: &[crate::units::Unit]) -> Option<crate::units::Unit> {
    let u = *v.first()?;
    v.iter()
        .all(|w| w.kind == u.kind && w.off_mm == u.off_mm)
        .then_some(u)
}

fn same_unit(a: crate::units::Unit, b: crate::units::Unit) -> bool {
    a.kind == b.kind && a.off_mm == b.off_mm
}

/// Both shapes' units, when each is uniform and they agree.
fn morph_units(
    axu: &[crate::units::Unit],
    ayu: &[crate::units::Unit],
    bxu: &[crate::units::Unit],
    byu: &[crate::units::Unit],
) -> Option<(crate::units::Unit, crate::units::Unit)> {
    let (ux, uy) = (uniform_unit(axu)?, uniform_unit(ayu)?);
    (same_unit(ux, uniform_unit(bxu)?) && same_unit(uy, uniform_unit(byu)?)).then_some((ux, uy))
}

/// Cumulative arc length fraction of each vertex (and, for a ring, of the
/// closing edge's end, `1.0`, appended), with x and y scaled by `sx`, `sy`.
/// `None` for a degenerate (zero-length) outline.
// The negated comparison is meant: it is also true for NaN.
#[allow(clippy::neg_cmp_op_on_partial_ord)]
fn arc_fracs(x: &[f64], y: &[f64], sx: f64, sy: f64, closed: bool) -> Option<Vec<f64>> {
    let n = x.len();
    let mut c = Vec::with_capacity(n + 1);
    c.push(0.0);
    let seg = |i: usize, j: usize| ((x[j] - x[i]) / sx).hypot((y[j] - y[i]) / sy);
    for i in 1..n {
        c.push(c[i - 1] + seg(i - 1, i));
    }
    if closed {
        c.push(c[n - 1] + seg(n - 1, 0));
    }
    let total = *c.last()?;
    if !(total > 0.0) || !total.is_finite() {
        return None;
    }
    Some(c.iter().map(|v| v / total).collect())
}

/// The point at arc fraction `u` along the outline (`fr` from [`arc_fracs`]).
fn point_at(x: &[f64], y: &[f64], fr: &[f64], u: f64) -> (f64, f64) {
    let n = x.len();
    // The edge [k, k+1] holding `u` (k+1 wraps to 0 on a ring's closing edge).
    let k = match fr.partition_point(|&v| v <= u) {
        0 => 0,
        p => (p - 1).min(fr.len() - 2),
    };
    let (i, j) = (k, (k + 1) % n);
    let span = fr[k + 1] - fr[k];
    let w = if span > 0.0 {
        ((u - fr[k]) / span).clamp(0.0, 1.0)
    } else {
        0.0
    };
    (lerp(x[i], x[j], w), lerp(y[i], y[j], w))
}

/// Twice the signed area of a ring (positive anticlockwise).
fn ring_area2(x: &[f64], y: &[f64]) -> f64 {
    let n = x.len();
    (0..n)
        .map(|i| {
            let j = (i + 1) % n;
            x[i] * y[j] - x[j] * y[i]
        })
        .sum()
}

/// Ring `b` turned to run the same way round as ring `a` and rotated to start
/// at its vertex nearest `a`'s first.
fn align_ring(
    ax: &[f64],
    ay: &[f64],
    bx: &[f64],
    by: &[f64],
    sx: f64,
    sy: f64,
) -> (Vec<f64>, Vec<f64>) {
    let (mut x, mut y) = (bx.to_vec(), by.to_vec());
    if ring_area2(ax, ay).signum() * ring_area2(&x, &y).signum() < 0.0 {
        x.reverse();
        y.reverse();
    }
    let d = |i: usize| ((x[i] - ax[0]) / sx).hypot((y[i] - ay[0]) / sy);
    let start = (0..x.len())
        .min_by(|&i, &j| d(i).partial_cmp(&d(j)).unwrap_or(std::cmp::Ordering::Equal))
        .unwrap_or(0);
    x.rotate_left(start);
    y.rotate_left(start);
    (x, y)
}

/// Two outlines on one common set of arc fractions (see the section comment):
/// `(ax', ay', bx', by')`, or `None` when either is degenerate.
#[allow(clippy::type_complexity)]
fn morph_outline(
    ax: &[f64],
    ay: &[f64],
    bx: &[f64],
    by: &[f64],
    sx: f64,
    sy: f64,
    closed: bool,
) -> Option<(Vec<f64>, Vec<f64>, Vec<f64>, Vec<f64>)> {
    if ax.len() < 2 || bx.len() < 2 {
        return None;
    }
    let (bx, by) = if closed {
        align_ring(ax, ay, bx, by, sx, sy)
    } else {
        (bx.to_vec(), by.to_vec())
    };
    let fa = arc_fracs(ax, ay, sx, sy, closed)?;
    let fb = arc_fracs(&bx, &by, sx, sy, closed)?;
    // Every vertex's fraction, merged; a ring's closing `1.0` is its start again.
    let ka = if closed { fa.len() - 1 } else { fa.len() };
    let kb = if closed { fb.len() - 1 } else { fb.len() };
    let mut us: Vec<f64> = fa[..ka].iter().chain(&fb[..kb]).copied().collect();
    us.sort_by(|p, q| p.partial_cmp(q).unwrap_or(std::cmp::Ordering::Equal));
    us.dedup_by(|p, q| (*p - *q).abs() < 1e-12);
    let eval = |x: &[f64], y: &[f64], f: &[f64]| -> (Vec<f64>, Vec<f64>) {
        us.iter().map(|&u| point_at(x, y, f, u)).unzip()
    };
    let (ax2, ay2) = eval(ax, ay, &fa);
    let (bx2, by2) = eval(&bx, &by, &fb);
    Some((ax2, ay2, bx2, by2))
}

/// The joint x and y ranges of two point sets, as the scales arc length is
/// measured in (1 for a zero range).
fn joint_scale(ax: &[f64], ay: &[f64], bx: &[f64], by: &[f64]) -> Option<(f64, f64)> {
    let range = |a: &[f64], b: &[f64]| -> Option<f64> {
        let (mut lo, mut hi) = (f64::INFINITY, f64::NEG_INFINITY);
        for &v in a.iter().chain(b) {
            if !v.is_finite() {
                return None;
            }
            lo = lo.min(v);
            hi = hi.max(v);
        }
        let r = hi - lo;
        Some(if r > 0.0 { r } else { 1.0 })
    };
    Some((range(ax, bx)?, range(ay, by)?))
}

/// A unit vector for `n` vertices: per-vertex when the original was, else the
/// original (recycled) one.
fn units_for(
    orig: &[crate::units::Unit],
    u: crate::units::Unit,
    n_orig: usize,
    n: usize,
) -> Vec<crate::units::Unit> {
    if orig.len() == n_orig && n_orig != 1 {
        vec![u; n]
    } else {
        orig.to_vec()
    }
}

/// Two lines, polygons or paths of one kind whose vertex counts differ,
/// brought to a common vertex count so `lerp_node` can morph them (see the
/// section comment). `None` for any other pair, or one that cannot be morphed:
/// mixed or mismatched units, non-finite coordinates (a broken line), a
/// stroke-width profile, paths with different numbers of sub-paths, or a
/// degenerate outline.
fn morph_pair(a: &Node, b: &Node) -> Option<(Node, Node)> {
    match (a, b) {
        (
            Node::Lines(LinesNode {
                x: ax,
                y: ay,
                xu: axu,
                yu: ayu,
                hw: ahw,
                ..
            }),
            Node::Lines(LinesNode {
                x: bx,
                y: by,
                xu: bxu,
                yu: byu,
                hw: bhw,
                ..
            }),
        ) if ax.len() != bx.len() && ahw.is_none() && bhw.is_none() => {
            let (ux, uy) = morph_units(axu, ayu, bxu, byu)?;
            let (sx, sy) = joint_scale(ax, ay, bx, by)?;
            let (ax2, ay2, bx2, by2) = morph_outline(ax, ay, bx, by, sx, sy, false)?;
            let n = ax2.len();
            let mut a2 = a.clone();
            let mut b2 = b.clone();
            if let Node::Lines(LinesNode { x, y, xu, yu, .. }) = &mut a2 {
                *xu = units_for(xu, ux, x.len(), n);
                *yu = units_for(yu, uy, x.len(), n);
                *x = ax2;
                *y = ay2;
            }
            if let Node::Lines(LinesNode { x, y, xu, yu, .. }) = &mut b2 {
                *xu = units_for(xu, ux, x.len(), n);
                *yu = units_for(yu, uy, x.len(), n);
                *x = bx2;
                *y = by2;
            }
            Some((a2, b2))
        }
        (
            Node::Polygon(PolygonNode {
                x: ax,
                y: ay,
                xu: axu,
                yu: ayu,
                ..
            }),
            Node::Polygon(PolygonNode {
                x: bx,
                y: by,
                xu: bxu,
                yu: byu,
                ..
            }),
        ) if ax.len() != bx.len() => {
            let (ux, uy) = morph_units(axu, ayu, bxu, byu)?;
            let (sx, sy) = joint_scale(ax, ay, bx, by)?;
            let (ax2, ay2, bx2, by2) = morph_outline(ax, ay, bx, by, sx, sy, true)?;
            let n = ax2.len();
            let mut a2 = a.clone();
            let mut b2 = b.clone();
            if let Node::Polygon(PolygonNode { x, y, xu, yu, .. }) = &mut a2 {
                *xu = units_for(xu, ux, x.len(), n);
                *yu = units_for(yu, uy, x.len(), n);
                *x = ax2;
                *y = ay2;
            }
            if let Node::Polygon(PolygonNode { x, y, xu, yu, .. }) = &mut b2 {
                *xu = units_for(xu, ux, x.len(), n);
                *yu = units_for(yu, uy, x.len(), n);
                *x = bx2;
                *y = by2;
            }
            Some((a2, b2))
        }
        (
            Node::Path(PathNode {
                x: ax,
                y: ay,
                xu: axu,
                yu: ayu,
                nper: an,
                ..
            }),
            Node::Path(PathNode {
                x: bx,
                y: by,
                xu: bxu,
                yu: byu,
                nper: bn,
                ..
            }),
        ) if an.len() == bn.len()
            && !an.is_empty()
            && (ax.len() != bx.len() || an != bn)
            && an.iter().sum::<usize>() == ax.len()
            && bn.iter().sum::<usize>() == bx.len() =>
        {
            let (ux, uy) = morph_units(axu, ayu, bxu, byu)?;
            let (sx, sy) = joint_scale(ax, ay, bx, by)?;
            let (mut xa, mut ya, mut xb, mut yb) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
            let mut nper = Vec::with_capacity(an.len());
            let (mut oa, mut ob) = (0usize, 0usize);
            for (&ka, &kb) in an.iter().zip(bn) {
                let (p, q, r, t) = morph_outline(
                    &ax[oa..oa + ka],
                    &ay[oa..oa + ka],
                    &bx[ob..ob + kb],
                    &by[ob..ob + kb],
                    sx,
                    sy,
                    true,
                )?;
                nper.push(p.len());
                xa.extend(p);
                ya.extend(q);
                xb.extend(r);
                yb.extend(t);
                oa += ka;
                ob += kb;
            }
            let n = xa.len();
            let mut a2 = a.clone();
            let mut b2 = b.clone();
            if let Node::Path(PathNode {
                x,
                y,
                xu,
                yu,
                nper: np,
                ..
            }) = &mut a2
            {
                *xu = units_for(xu, ux, x.len(), n);
                *yu = units_for(yu, uy, x.len(), n);
                *x = xa;
                *y = ya;
                *np = nper.clone();
            }
            if let Node::Path(PathNode {
                x,
                y,
                xu,
                yu,
                nper: np,
                ..
            }) = &mut b2
            {
                *xu = units_for(xu, ux, x.len(), n);
                *yu = units_for(yu, uy, x.len(), n);
                *x = xb;
                *y = yb;
                *np = nper;
            }
            Some((a2, b2))
        }
        _ => None,
    }
}

// --- enter / exit (per-element, keyed) --------------------------------------

/// Multiply a gpar's alpha by `factor` (an inherited alpha is treated as 1.0),
/// for fading an entering (0 -> target) or exiting (target -> 0) element.
fn fade_gp(gp: &PartialGpar, factor: f64) -> PartialGpar {
    let base = match gp.alpha {
        Inh::Set(a) => a,
        Inh::Inherit => 1.0,
    };
    let mut g = gp.clone();
    g.alpha = Inh::Set(unit(base * factor));
    g
}

/// A whole node with its alpha scaled by `factor`: an entering or leaving
/// single-element node (a keyed line, polygon, path, rounded rect or label).
fn fade_node(n: &Node, factor: f64) -> Node {
    let mut n = n.clone();
    if let Some(gp) = n.gp_mut() {
        *gp = fade_gp(gp, factor);
    }
    n
}

#[inline]
fn gather<T: Clone>(v: &[T], idx: &[usize]) -> Vec<T> {
    idx.iter().map(|&i| v[i].clone()).collect()
}

/// `v` restricted to the elements `idx` when it is per-element (`n` long);
/// left as is when empty or recycled.
fn gather_per<T: Clone>(v: &[T], idx: &[usize], n: usize) -> Vec<T> {
    if v.len() == n {
        gather(v, idx)
    } else {
        v.to_vec()
    }
}

/// The elements `idx` of a keyed batch (markers, circles, rects, hexagons,
/// sectors, segments or loops) as a batch of their own, every per-element field
/// gathered and the shared fields kept. Any other node comes back whole.
fn batch_select(n: &Node, idx: &[usize]) -> Node {
    match n {
        Node::Markers(MarkersNode {
            x,
            y,
            size,
            xu,
            yu,
            su,
            shape,
            sketch,
            gp,
            keys,
            style,
        }) => Node::Markers(MarkersNode {
            x: gather(x, idx),
            y: gather(y, idx),
            size: gather(size, idx),
            xu: gather(xu, idx),
            yu: gather(yu, idx),
            su: gather(su, idx),
            shape: gather(shape, idx),
            sketch: sketch.clone(),
            gp: gp.clone(),
            keys: gather(keys, idx),
            style: style.gather(idx, x.len()),
        }),
        Node::Circles(CirclesNode {
            x,
            y,
            r,
            xu,
            yu,
            ru,
            sketch,
            gp,
            keys,
            style,
        }) => Node::Circles(CirclesNode {
            x: gather(x, idx),
            y: gather(y, idx),
            r: gather(r, idx),
            xu: gather(xu, idx),
            yu: gather(yu, idx),
            ru: gather(ru, idx),
            sketch: sketch.clone(),
            gp: gp.clone(),
            keys: gather(keys, idx),
            style: style.gather(idx, x.len()),
        }),
        Node::Rects(RectsNode {
            x,
            y,
            w,
            h,
            xu,
            yu,
            wu,
            hu,
            sketch,
            gp,
            keys,
            style,
        }) => Node::Rects(RectsNode {
            x: gather(x, idx),
            y: gather(y, idx),
            w: gather(w, idx),
            h: gather(h, idx),
            xu: gather(xu, idx),
            yu: gather(yu, idx),
            wu: gather(wu, idx),
            hu: gather(hu, idx),
            sketch: sketch.clone(),
            gp: gp.clone(),
            keys: gather(keys, idx),
            style: style.gather(idx, x.len()),
        }),
        Node::Hexagons(HexagonsNode {
            x,
            y,
            size,
            w,
            h,
            xu,
            yu,
            su,
            wu,
            hu,
            flat,
            gp,
            keys,
            style,
        }) => {
            let m = x.len();
            Node::Hexagons(HexagonsNode {
                x: gather(x, idx),
                y: gather(y, idx),
                size: gather_per(size, idx, m),
                w: gather_per(w, idx, m),
                h: gather_per(h, idx, m),
                xu: gather_per(xu, idx, m),
                yu: gather_per(yu, idx, m),
                su: gather_per(su, idx, m),
                wu: gather_per(wu, idx, m),
                hu: gather_per(hu, idx, m),
                flat: *flat,
                gp: gp.clone(),
                keys: gather_per(keys, idx, m),
                style: style.gather(idx, m),
            })
        }
        Node::Sectors(SectorsNode {
            x,
            y,
            r0,
            r1,
            theta0,
            theta1,
            xu,
            yu,
            r0u,
            r1u,
            arrow,
            sketch,
            gp,
            keys,
            style,
        }) => {
            let m = x.len();
            Node::Sectors(SectorsNode {
                x: gather(x, idx),
                y: gather(y, idx),
                r0: gather_per(r0, idx, m),
                r1: gather_per(r1, idx, m),
                theta0: gather_per(theta0, idx, m),
                theta1: gather_per(theta1, idx, m),
                xu: gather_per(xu, idx, m),
                yu: gather_per(yu, idx, m),
                r0u: gather_per(r0u, idx, m),
                r1u: gather_per(r1u, idx, m),
                arrow: arrow.as_ref().map(|a| a.gather(idx, m)),
                sketch: sketch.clone(),
                gp: gp.clone(),
                keys: gather_per(keys, idx, m),
                style: style.gather(idx, m),
            })
        }
        Node::Segments(SegmentsNode {
            x0,
            y0,
            x1,
            y1,
            x0u,
            y0u,
            x1u,
            y1u,
            scap,
            ecap,
            scapu,
            ecapu,
            off,
            offu,
            arrow,
            sketch,
            gp,
            keys,
            style,
        }) => {
            let m = x0.len();
            Node::Segments(SegmentsNode {
                x0: gather(x0, idx),
                y0: gather(y0, idx),
                x1: gather(x1, idx),
                y1: gather(y1, idx),
                x0u: gather_per(x0u, idx, m),
                y0u: gather_per(y0u, idx, m),
                x1u: gather_per(x1u, idx, m),
                y1u: gather_per(y1u, idx, m),
                scap: gather_per(scap, idx, m),
                ecap: gather_per(ecap, idx, m),
                scapu: gather_per(scapu, idx, m),
                ecapu: gather_per(ecapu, idx, m),
                off: gather_per(off, idx, m),
                offu: gather_per(offu, idx, m),
                arrow: arrow.as_ref().map(|a| a.gather(idx, m)),
                sketch: sketch.clone(),
                gp: gp.clone(),
                keys: gather_per(keys, idx, m),
                style: style.gather(idx, m),
            })
        }
        Node::Loop(LoopNode {
            x,
            y,
            xu,
            yu,
            size,
            su,
            foot,
            fu,
            angle,
            width,
            arrow,
            gp,
            keys,
            style,
        }) => {
            let m = x.len();
            Node::Loop(LoopNode {
                x: gather(x, idx),
                y: gather(y, idx),
                xu: gather_per(xu, idx, m),
                yu: gather_per(yu, idx, m),
                size: gather_per(size, idx, m),
                su: gather_per(su, idx, m),
                foot: gather_per(foot, idx, m),
                fu: gather_per(fu, idx, m),
                angle: gather_per(angle, idx, m),
                width: gather_per(width, idx, m),
                arrow: arrow.as_ref().map(|a| a.gather(idx, m)),
                gp: gp.clone(),
                keys: gather_per(keys, idx, m),
                style: style.gather(idx, m),
            })
        }
        _ => n.clone(),
    }
}

/// The elements `idx` of a keyed batch as a batch of their own, alpha scaled
/// by `fade`: the leaving (`1 - alpha`) or entering (`alpha`) part of a node.
fn batch_take(n: &Node, idx: &[usize], fade: f64) -> Node {
    fade_node(&batch_select(n, idx), fade)
}

/// Matched elements of two keyed batches of one variant, tweened: `pairs` are
/// `(element of a, element of b)`. The two batches may be different nodes -- a
/// point whose colour group changes moves from one colour's batch to another's
/// -- so the shared gpar lerps too (the colour crossfades along the move).
/// Units, shapes and keys come from `a`.
fn batch_pair(a: &Node, b: &Node, pairs: &[(usize, usize)], fr: &Fracs) -> Node {
    let ia: Vec<usize> = pairs.iter().map(|p| p.0).collect();
    let ib: Vec<usize> = pairs.iter().map(|p| p.1).collect();
    lerp_node(&batch_select(a, &ia), &batch_select(b, &ib), fr)
}

// --- identity: pairing two keyframes ----------------------------------------
//
// Marks tween by *identity*, not by where they sit in the node list. Every
// element carrying a data key is matched to the element with the same key in
// the other keyframe, wherever it is drawn: in another node, at another index,
// with another style. A grammar layer therefore makes its keys unique per layer
// (vellumplot prefixes the layer) and stable across states (a `data_id`, or a
// group-plus-occurrence default).
//
// * Keyed batch elements (markers, circles, rects, hexagons, sectors,
//   segments, loops) match across ALL nodes. The
//   matched elements of one node pair tween as one batch whose gpar lerps
//   between the two nodes' (a point changing colour group slides and recolours);
//   an element with no partner fades out (leaving) or in (entering) on the alpha
//   fraction.
// * Keyed single-element nodes (lines, polygons, paths, rounded rects, labels,
//   images) match by their key and tween through `lerp_node` (a vertex-count change
//   morphs); unmatched ones fade.
// * Paint order follows `a` up to the positional midpoint and `b` from there on
//   (`Plan::order_b`).
// * Unkeyed nodes (axes, grid, legend, unkeyed marks) pair in order within their
//   class -- same viewport, variant and role. A class with the same number of
//   nodes in both keyframes pairs one to one, as before; a class whose count
//   differs cannot be matched, so its nodes switch whole at the midpoint.
//
// Two keyframes whose nodes line up one to one with identical keys (the common
// case: same groups, same rows) skip all of this and tween node by node.

/// How a node is keyed, for identity matching.
enum Keys<'a> {
    None,
    /// A batch with per-element keys (markers, circles, rects, hexagons,
    /// sectors, segments, loops).
    Batch(&'a [String]),
    /// A single-element node with a key.
    One(&'a str),
}

fn node_keys(n: &Node) -> Keys<'_> {
    match n {
        Node::Markers(MarkersNode { keys, .. })
        | Node::Circles(CirclesNode { keys, .. })
        | Node::Rects(RectsNode { keys, .. })
        | Node::Hexagons(HexagonsNode { keys, .. })
        | Node::Sectors(SectorsNode { keys, .. })
        | Node::Segments(SegmentsNode { keys, .. })
        | Node::Loop(LoopNode { keys, .. })
            if keys.iter().any(|k| !k.is_empty()) =>
        {
            Keys::Batch(keys)
        }
        Node::RoundRect(RoundRectNode { key, .. })
        | Node::Lines(LinesNode { key, .. })
        | Node::Polygon(PolygonNode { key, .. })
        | Node::Path(PathNode { key, .. })
        | Node::Text(TextNode { key, .. })
        | Node::Image(ImageNode { key, .. }) => match key.as_deref() {
            Some(k) if !k.is_empty() => Keys::One(k),
            _ => Keys::None,
        },
        _ => Keys::None,
    }
}

/// Whether two nodes carry the same keys (both unkeyed counts as the same).
fn same_keys(a: &Node, b: &Node) -> bool {
    match (node_keys(a), node_keys(b)) {
        (Keys::None, Keys::None) => true,
        (Keys::Batch(x), Keys::Batch(y)) => x == y,
        (Keys::One(x), Keys::One(y)) => x == y,
        _ => false,
    }
}

/// Whether two keyframes line up node for node with identical keys, so the
/// index-wise tween is the identity tween (and byte-identical to it).
fn scenes_aligned(a: &Scene, b: &Scene) -> bool {
    a.nodes.len() == b.nodes.len()
        && a.viewports.len() == b.viewports.len()
        && a.nodes
            .iter()
            .zip(&b.nodes)
            .all(|((_, x), (_, y))| same_keys(x, y))
}

/// Whether two keyframes can be tweened at all: they must share a viewport tree
/// (under frozen scales they always do). Keyframes that do not are cut at the
/// positional midpoint instead.
pub(crate) fn scenes_pair(a: &Scene, b: &Scene) -> bool {
    a.viewports.len() == b.viewports.len()
}

/// One step of a frame, in paint order. Indices are into `a.nodes` or
/// `b.nodes` as named.
enum Op {
    /// A node pair tweened whole (`lerp_node`; a shape change snaps).
    Pair(usize, usize),
    /// An unkeyed node of `a` with no counterpart: shown until the midpoint.
    OnlyA(usize),
    /// An unkeyed node of `b` with no counterpart: shown from the midpoint.
    OnlyB(usize),
    /// A keyed single-element node of `a` leaving (fades out).
    FadeA(usize),
    /// A keyed single-element node of `b` entering (fades in).
    FadeB(usize),
    /// Matched elements `(of a[.0], of b[.1])`, tweened as one batch.
    Batch(usize, usize, Vec<(usize, usize)>),
    /// Elements of batch `a[.0]` with no partner, fading out.
    Exit(usize, Vec<usize>),
    /// Elements of batch `b[.0]` with no partner, fading in.
    Enter(usize, Vec<usize>),
}

impl Op {
    /// The node the output takes its viewport and metadata from.
    fn source(&self) -> (bool, usize) {
        match self {
            Op::Pair(i, _) | Op::OnlyA(i) | Op::FadeA(i) | Op::Batch(i, _, _) | Op::Exit(i, _) => {
                (false, *i)
            }
            Op::OnlyB(j) | Op::FadeB(j) | Op::Enter(j, _) => (true, *j),
        }
    }
}

impl Op {
    /// The node of `b` this op draws into, if any.
    fn b_node(&self) -> Option<usize> {
        match self {
            Op::Pair(_, j) | Op::Batch(_, j, _) | Op::OnlyB(j) | Op::FadeB(j) | Op::Enter(j, _) => {
                Some(*j)
            }
            Op::OnlyA(_) | Op::FadeA(_) | Op::Exit(_, _) => None,
        }
    }
}

/// How one keyframe pair tweens: the frame recipe plus what it reports.
pub(crate) struct Plan {
    /// In `a`'s paint order.
    ops: Vec<Op>,
    /// The same ops in `b`'s paint order, used from the positional midpoint on;
    /// `None` when the two orders agree.
    order_b: Option<Vec<usize>>,
    /// Nodes (or node pairs) that switch whole at the midpoint.
    snapped: usize,
    /// Keyed elements with no partner in the next / previous keyframe.
    exited: usize,
    entered: usize,
}

/// The class an unkeyed node pairs within: viewport, variant, role.
fn class_of(s: &Scene, i: usize) -> (usize, std::mem::Discriminant<Node>, &str) {
    let (vp, n) = &s.nodes[i];
    (
        *vp,
        std::mem::discriminant(n),
        s.meta.get(i).map_or("", |m| m.role.as_str()),
    )
}

/// Match two keyframes by identity (see the section comment). `None` when they
/// do not share a viewport tree and cannot be tweened at all.
pub(crate) fn plan_pair(a: &Scene, b: &Scene) -> Option<Plan> {
    if !scenes_pair(a, b) {
        return None;
    }
    if scenes_aligned(a, b) {
        let ops: Vec<Op> = (0..a.nodes.len()).map(|i| Op::Pair(i, i)).collect();
        let snapped = a
            .nodes
            .iter()
            .zip(&b.nodes)
            .filter(|((_, x), (_, y))| !tweenable(x, y))
            .count();
        return Some(Plan {
            ops,
            order_b: None,
            snapped,
            exited: 0,
            entered: 0,
        });
    }

    // Every keyed element of `b`, by key: (node, element). The first wins.
    let mut bmap: HashMap<&str, (usize, usize)> = HashMap::new();
    let mut used: Vec<Vec<bool>> = Vec::with_capacity(b.nodes.len());
    for (j, (_, n)) in b.nodes.iter().enumerate() {
        match node_keys(n) {
            Keys::Batch(ks) => {
                for (e, k) in ks.iter().enumerate() {
                    if !k.is_empty() {
                        bmap.entry(k.as_str()).or_insert((j, e));
                    }
                }
                used.push(vec![false; ks.len()]);
            }
            Keys::One(k) => {
                bmap.entry(k).or_insert((j, 0));
                used.push(vec![false]);
            }
            Keys::None => used.push(Vec::new()),
        }
    }

    // Unkeyed nodes, per class, in order.
    type Class<'s> = (usize, std::mem::Discriminant<Node>, &'s str);
    let mut a_cls: HashMap<Class<'_>, Vec<usize>> = HashMap::new();
    let mut b_cls: HashMap<Class<'_>, Vec<usize>> = HashMap::new();
    for i in 0..a.nodes.len() {
        if matches!(node_keys(&a.nodes[i].1), Keys::None) {
            a_cls.entry(class_of(a, i)).or_default().push(i);
        }
    }
    for j in 0..b.nodes.len() {
        if matches!(node_keys(&b.nodes[j].1), Keys::None) {
            b_cls.entry(class_of(b, j)).or_default().push(j);
        }
    }
    // The partner of each unkeyed node of `a` (classes of equal size pair in order).
    let mut a_partner: Vec<Option<usize>> = vec![None; a.nodes.len()];
    let mut b_paired = vec![false; b.nodes.len()];
    for (c, ia) in &a_cls {
        if let Some(jb) = b_cls.get(c) {
            if ia.len() == jb.len() {
                for (&i, &j) in ia.iter().zip(jb) {
                    a_partner[i] = Some(j);
                    b_paired[j] = true;
                }
            }
        }
    }

    let disc = |n: &Node| std::mem::discriminant(n);
    let mut ops: Vec<Op> = Vec::new();
    // For each node of `b`, the last op index it was matched at (its anchor).
    let mut b_at: Vec<Option<usize>> = vec![None; b.nodes.len()];
    let (mut snapped, mut exited) = (0usize, 0usize);
    for (i, (_, na)) in a.nodes.iter().enumerate() {
        match node_keys(na) {
            Keys::None => match a_partner[i] {
                Some(j) => {
                    if !tweenable(na, &b.nodes[j].1) {
                        snapped += 1;
                    }
                    b_at[j] = Some(ops.len());
                    ops.push(Op::Pair(i, j));
                }
                None => {
                    snapped += 1;
                    ops.push(Op::OnlyA(i));
                }
            },
            Keys::One(k) => match bmap.get(k) {
                Some(&(j, 0))
                    if !used[j][0]
                        && matches!(node_keys(&b.nodes[j].1), Keys::One(_))
                        && disc(na) == disc(&b.nodes[j].1) =>
                {
                    used[j][0] = true;
                    if !tweenable(na, &b.nodes[j].1) {
                        snapped += 1;
                    }
                    b_at[j] = Some(ops.len());
                    ops.push(Op::Pair(i, j));
                }
                _ => {
                    exited += 1;
                    ops.push(Op::FadeA(i));
                }
            },
            Keys::Batch(ks) => {
                // Matched elements grouped by the `b` node they land in, in order
                // of first appearance; the rest leave.
                let mut groups: Vec<(usize, Vec<(usize, usize)>)> = Vec::new();
                let mut gi: HashMap<usize, usize> = HashMap::new();
                let mut gone = Vec::new();
                for (e, k) in ks.iter().enumerate() {
                    let hit = if k.is_empty() {
                        None
                    } else {
                        bmap.get(k.as_str()).copied()
                    };
                    match hit {
                        Some((j, f))
                            if !used[j][f]
                                && matches!(node_keys(&b.nodes[j].1), Keys::Batch(_))
                                && disc(na) == disc(&b.nodes[j].1) =>
                        {
                            used[j][f] = true;
                            let g = *gi.entry(j).or_insert_with(|| {
                                groups.push((j, Vec::new()));
                                groups.len() - 1
                            });
                            groups[g].1.push((e, f));
                        }
                        _ => gone.push(e),
                    }
                }
                for (j, pairs) in groups {
                    b_at[j] = Some(ops.len());
                    ops.push(Op::Batch(i, j, pairs));
                }
                if !gone.is_empty() {
                    exited += gone.len();
                    ops.push(Op::Exit(i, gone));
                }
            }
        }
    }

    // What only `b` has, each placed after the last op of an earlier-or-same `b`
    // node that was matched, so it keeps its place in `b`'s paint order.
    let mut late: Vec<(usize, Op)> = Vec::new(); // (insert after op index + 1, op)
    let mut anchor = 0usize; // 0 = before everything
    let mut entered = 0usize;
    for (j, (_, nb)) in b.nodes.iter().enumerate() {
        if let Some(p) = b_at[j] {
            anchor = anchor.max(p + 1);
        }
        match node_keys(nb) {
            Keys::None => {
                if !b_paired[j] {
                    snapped += 1;
                    late.push((anchor, Op::OnlyB(j)));
                }
            }
            Keys::One(_) => {
                if !used[j][0] {
                    entered += 1;
                    late.push((anchor, Op::FadeB(j)));
                }
            }
            Keys::Batch(_) => {
                let new: Vec<usize> = (0..used[j].len()).filter(|&f| !used[j][f]).collect();
                if !new.is_empty() {
                    entered += new.len();
                    late.push((anchor, Op::Enter(j, new)));
                }
            }
        }
    }
    if !late.is_empty() {
        // `late` is already in anchor order (anchors never decrease).
        let mut merged = Vec::with_capacity(ops.len() + late.len());
        let mut late = late.into_iter().peekable();
        for (k, op) in ops.into_iter().enumerate() {
            while late.peek().is_some_and(|(at, _)| *at <= k) {
                merged.push(late.next().unwrap().1);
            }
            merged.push(op);
        }
        merged.extend(late.map(|(_, op)| op));
        ops = merged;
    }
    let order_b = paint_order_b(&ops);
    Some(Plan {
        ops,
        order_b,
        snapped,
        exited,
        entered,
    })
}

/// The ops (given in `a`'s paint order) in `b`'s paint order: by the `b` node
/// each draws into, ties kept in `a`'s order; an op only `a` has (a leaving
/// mark) stays right after the op it follows in `a`. `None` when that is the
/// order the ops are already in.
fn paint_order_b(ops: &[Op]) -> Option<Vec<usize>> {
    let mut prev: i64 = -1;
    let mut rank: Vec<(i64, u8, usize)> = Vec::with_capacity(ops.len());
    for (k, op) in ops.iter().enumerate() {
        match op.b_node() {
            Some(j) => {
                prev = j as i64;
                rank.push((prev, 0, k));
            }
            None => rank.push((prev, 1, k)),
        }
    }
    let mut order: Vec<usize> = (0..ops.len()).collect();
    order.sort_by_key(|&k| rank[k]);
    if order.iter().enumerate().all(|(i, &k)| i == k) {
        None
    } else {
        Some(order)
    }
}

/// Build one frame from a plan.
fn apply_plan(plan: &Plan, a: &Scene, b: &Scene, fr: &Fracs) -> Scene {
    let t = fr.pos;
    // Metadata is parallel to the nodes when present at all.
    let with_meta = a.meta.len() == a.nodes.len() && b.meta.len() == b.nodes.len();
    let mut nodes = Vec::with_capacity(plan.ops.len());
    let mut meta = Vec::new();
    // Paint order: `a`'s until the positional midpoint, then `b`'s, so marks
    // that overlap swap their stacking halfway through the move -- with the
    // other discrete switches -- rather than popping at the next keyframe.
    // A batch's elements follow the same rule.
    let late = t >= 0.5;
    let order: Vec<usize> = match (&plan.order_b, late) {
        (Some(o), true) => o.clone(),
        _ => (0..plan.ops.len()).collect(),
    };
    for &k in &order {
        let op = &plan.ops[k];
        let node = match op {
            Op::Pair(i, j) => lerp_node(&a.nodes[*i].1, &b.nodes[*j].1, fr),
            Op::OnlyA(i) if t < 0.5 => a.nodes[*i].1.clone(),
            Op::OnlyB(j) if t >= 0.5 => b.nodes[*j].1.clone(),
            Op::OnlyA(_) | Op::OnlyB(_) => continue,
            Op::FadeA(i) => fade_node(&a.nodes[*i].1, 1.0 - fr.alpha),
            Op::FadeB(j) => fade_node(&b.nodes[*j].1, fr.alpha),
            Op::Batch(i, j, pairs) if late && !pairs.windows(2).all(|w| w[0].1 < w[1].1) => {
                let mut p = pairs.clone();
                p.sort_by_key(|q| q.1);
                batch_pair(&a.nodes[*i].1, &b.nodes[*j].1, &p, fr)
            }
            Op::Batch(i, j, pairs) => batch_pair(&a.nodes[*i].1, &b.nodes[*j].1, pairs, fr),
            Op::Exit(i, els) => batch_take(&a.nodes[*i].1, els, 1.0 - fr.alpha),
            Op::Enter(j, els) => batch_take(&b.nodes[*j].1, els, fr.alpha),
        };
        let (from_b, k) = op.source();
        let s = if from_b { b } else { a };
        nodes.push((s.nodes[k].0, node));
        if with_meta {
            meta.push(s.meta[k].clone());
        }
    }
    let mut sc = frame_scene(a, nodes, meta, tween_masks(&a.masks, &b.masks, fr));
    // A plan exists only for keyframes that share their viewport tree, so the
    // viewports pair by index; their gpar tweens like a grob's.
    for (vp, vb) in sc.viewports.iter_mut().zip(&b.viewports) {
        vp.gp = lerp_gpar(&vp.gp, &vb.gp, fr);
    }
    sc
}
// --- per-frame scene assembly + render --------------------------------------

/// Tween the viewport masks between keyframes. Masks are the clip/reveal
/// geometry attached to a viewport; interpolating them lets a `transition_reveal`
/// grow a clip rectangle so the plot wipes into view. Structurally parallel masks
/// (same count, same node counts) tween element-wise; anything else snaps to the
/// near keyframe's.
fn tween_masks(a: &[MaskDef], b: &[MaskDef], fr: &Fracs) -> Vec<MaskDef> {
    if a.len() != b.len() {
        return snap_slice(a, b, fr.pos).to_vec();
    }
    a.iter()
        .zip(b.iter())
        .map(|(ma, mb)| {
            let nodes = if ma.nodes.len() == mb.nodes.len() {
                ma.nodes
                    .iter()
                    .zip(mb.nodes.iter())
                    .map(|((vp, na), (_, nb))| (*vp, lerp_node(na, nb, fr)))
                    .collect()
            } else {
                snap(ma, mb, fr.pos).nodes.clone()
            };
            MaskDef {
                kind: ma.kind,
                nodes,
            }
        })
        .collect()
}

/// Build the tweened scene for one frame from keyframes `a` and `b`, matched by
/// [`plan_pair`] (computed once per keyframe pair, see [`plans_for`]).
///
/// Keyframes that do not pair at all (different viewport trees, so no plan)
/// cannot be matched, so the frame shows one keyframe whole: `a` before the
/// positional midpoint, `b` from it on.
///
/// `text` is the frame's per-frame text variant, if any (see [`patch_text`]).
/// It is applied here, before the repaint boundaries are settled, so a boundary
/// holding a replaced label is never served the keyframe's cached raster.
fn tween_scene(
    a: &Scene,
    b: &Scene,
    plan: Option<&Plan>,
    fr: &Fracs,
    text: Option<&TextVariant>,
) -> Scene {
    let (mut sc, paired) = match plan {
        Some(p) => (apply_plan(p, a, b, fr), true),
        None => {
            let s = snap(a, b, fr.pos);
            let sc = frame_scene(s, s.nodes.clone(), s.meta.clone(), s.masks.clone());
            (sc, false)
        }
    };
    let patched = text.map_or_else(Vec::new, |v| patch_text(&mut sc.nodes, v));
    settle_boundaries(&mut sc, a, b, paired, &patched);
    sc
}

/// The repaint boundaries (`vl_viewport(cache = TRUE)`) of a node list, as
/// `(start, end, nid)`: the indices of each `SubrasterStart` and its matching
/// `SubrasterEnd`. An unclosed start is left out.
fn boundary_spans(nodes: &[(usize, Node)]) -> Vec<(usize, usize, f64)> {
    let mut open = Vec::new();
    let mut spans = Vec::new();
    for (i, (_, node)) in nodes.iter().enumerate() {
        match node {
            Node::SubrasterStart { nid } => open.push((i, *nid)),
            Node::SubrasterEnd => {
                if let Some((s, nid)) = open.pop() {
                    spans.push((s, i, nid));
                }
            }
            _ => {}
        }
    }
    spans
}

/// Make a tweened frame's repaint boundaries safe to cache.
///
/// The sub-raster cache keys a boundary on its `nid`, R's identity token for
/// the subtree's content. A frame copies a keyframe's `SubrasterStart` while
/// the nodes inside are interpolated, so its content no longer matches the
/// `nid` it carries, and a cached keyframe raster would be composited in its
/// place. A boundary whose `nid` both keyframes share holds the same content in
/// both, so it stays, with the keyframe's nodes copied in verbatim (an
/// interpolated colour can come back off by a rounding step, which would make
/// the frame differ from the cached raster). Every other boundary is dropped,
/// and its subtree draws inline. Paired keyframes share their viewport tree,
/// so the copied nodes' viewport ids hold in the frame.
///
/// An unpaired frame (`paired` false) is a copy of one keyframe whole, so its
/// boundaries hold exactly the content their `nid` names. In either case a
/// boundary holding a node of `patched` (text swapped for a per-frame variant)
/// no longer does, and is dropped.
fn settle_boundaries(sc: &mut Scene, a: &Scene, b: &Scene, paired: bool, patched: &[usize]) {
    let spans = boundary_spans(&sc.nodes);
    if spans.is_empty() {
        return;
    }
    let shared: HashMap<u64, (usize, usize)> = {
        let in_b: HashSet<u64> = boundary_spans(&b.nodes)
            .into_iter()
            .map(|(_, _, nid)| nid.to_bits())
            .collect();
        boundary_spans(&a.nodes)
            .into_iter()
            .filter(|(_, _, nid)| in_b.contains(&nid.to_bits()))
            .map(|(s, e, nid)| (nid.to_bits(), (s, e)))
            .collect()
    };
    let mut drop = vec![false; sc.nodes.len()];
    for (s, e, nid) in spans {
        if patched.iter().any(|&i| s < i && i < e) {
            drop[s] = true;
            drop[e] = true;
            continue;
        }
        if !paired {
            continue;
        }
        match shared.get(&nid.to_bits()) {
            Some(&(sa, ea)) if ea - sa == e - s => {
                sc.nodes[s..=e].clone_from_slice(&a.nodes[sa..=ea]);
            }
            _ => {
                drop[s] = true;
                drop[e] = true;
            }
        }
    }
    if !drop.iter().any(|&d| d) {
        return;
    }
    // Metadata is parallel to the nodes when present at all.
    if sc.meta.len() == drop.len() {
        retain_unmarked(&mut sc.meta, &drop);
    }
    retain_unmarked(&mut sc.nodes, &drop);
}

/// Remove the entries of `v` whose index is marked in `drop`.
fn retain_unmarked<T>(v: &mut Vec<T>, drop: &[bool]) {
    let mut i = 0;
    v.retain(|_| {
        i += 1;
        !drop[i - 1]
    });
}

/// The plan of every keyframe pair `(k, k + 1)` the schedule uses, computed
/// once per pair rather than once per frame.
fn plans_for(kf: &[Scene], seg: &[i32]) -> Vec<Option<Plan>> {
    let mut want = vec![false; kf.len().saturating_sub(1)];
    for &s in seg {
        want[s as usize] = true;
    }
    want.iter()
        .enumerate()
        .map(|(k, &w)| {
            if w {
                plan_pair(&kf[k], &kf[k + 1])
            } else {
                None
            }
        })
        .collect()
}
/// A fresh frame scene with `base`'s page, viewports and document-level fields
/// and the given drawn content. Caches start empty.
fn frame_scene(
    base: &Scene,
    nodes: Vec<(usize, Node)>,
    meta: Vec<super::NodeMeta>,
    masks: Vec<MaskDef>,
) -> Scene {
    Scene {
        w_px: base.w_px,
        h_px: base.h_px,
        dpi: base.dpi,
        bg: base.bg,
        viewports: base.viewports.clone(),
        current: base.current,
        nodes,
        masks,
        mask_target: base.mask_target.clone(),
        meta,
        cur_meta: base.cur_meta.clone(),
        raster_cache: RefCell::new(None),
        raster_warnings: RefCell::new(Vec::new()),
        geom_cache: RefCell::new(None),
        spatial_cache: RefCell::new(None),
        text_glyphs: base.text_glyphs,
        a11y_title: base.a11y_title.clone(),
        a11y_desc: base.a11y_desc.clone(),
        a11y_prefix: base.a11y_prefix.clone(),
        opts: base.opts,
    }
}

/// Per-frame text: the keyed text nodes of one variant scene, by key. A frame
/// that uses the variant takes each matching text node's string and glyph
/// layout from it (see `patch_text`).
type TextVariant = HashMap<String, Node>;

/// The keyed text nodes of each variant scene.
fn text_variants_of(scenes: &[Scene]) -> Vec<TextVariant> {
    scenes
        .iter()
        .map(|sc| {
            let mut m = TextVariant::new();
            for (_, n) in &sc.nodes {
                if let Node::Text(TextNode { key: Some(k), .. }) = n {
                    m.entry(k.clone()).or_insert_with(|| n.clone());
                }
            }
            m
        })
        .collect()
}

/// Swap the content of a frame's keyed text nodes for the variant's: the
/// string, its glyph layout and extent, font and size come from the variant,
/// while the position, rotation, justification, colour and halo stay as the
/// tween left them. This is how a label that changes on every frame (a
/// `{frame_time}` title) is drawn without a keyframe per frame: the R caller
/// shapes each distinct string once, in a small scene keyed like the node it
/// replaces. Returns the indices of the nodes it replaced.
fn patch_text(nodes: &mut [(usize, Node)], variant: &TextVariant) -> Vec<usize> {
    let mut patched = Vec::new();
    if variant.is_empty() {
        return patched;
    }
    for (i, (_, n)) in nodes.iter_mut().enumerate() {
        let Node::Text(TextNode {
            key: Some(k),
            w,
            h,
            gid,
            gx,
            gy,
            gsize,
            gpath,
            gface,
            gcol,
            rules,
            gtext,
            spans,
            label,
            family,
            primary,
            face,
            size,
            lineheight,
            ..
        }) = n
        else {
            continue;
        };
        let Some(Node::Text(TextNode {
            w: vw,
            h: vh,
            gid: vgid,
            gx: vgx,
            gy: vgy,
            gsize: vgsize,
            gpath: vgpath,
            gface: vgface,
            gcol: vgcol,
            rules: vrules,
            gtext: vgtext,
            spans: vspans,
            label: vlabel,
            family: vfamily,
            primary: vprimary,
            face: vface,
            size: vsize,
            lineheight: vlineheight,
            ..
        })) = variant.get(k.as_str())
        else {
            continue;
        };
        *w = *vw;
        *h = *vh;
        *gid = vgid.clone();
        *gx = vgx.clone();
        *gy = vgy.clone();
        *gsize = vgsize.clone();
        *gpath = vgpath.clone();
        *gface = vgface.clone();
        *gcol = vgcol.clone();
        *rules = vrules.clone();
        *gtext = vgtext.clone();
        *spans = vspans.clone();
        *label = vlabel.clone();
        *family = vfamily.clone();
        *primary = vprimary.clone();
        *face = vface.clone();
        *size = *vsize;
        *lineheight = *vlineheight;
        patched.push(i);
    }
    patched
}

/// The text variant frame `frame` uses, if any (`text_frame` is 1-based, 0 =
/// none, and empty when the animation has no per-frame text).
fn frame_variant<'a>(
    texts: &'a [TextVariant],
    text_frame: &[i32],
    frame: usize,
) -> Option<&'a TextVariant> {
    let v = *text_frame.get(frame)?;
    if v < 1 {
        return None;
    }
    texts.get(v as usize - 1)
}

/// Build a single animated SVG from the frame schedule.
///
/// Every frame is emitted in full, as a `<g>` shown for its slice of the
/// timeline by a CSS step animation. That is *not* the smallest possible
/// encoding — attribute-level SMIL would emit the scene once and animate the
/// values that change — but it is the one that is always correct, because it
/// makes no assumption that a node's SVG representation has the same shape in
/// every frame.
///
/// The size trade-off is real and worth stating plainly (measured on a scatter
/// animation, 30 frames, gzipped):
///
/// | marks | animated SVG (gz) | GIF  |
/// |-------|-------------------|------|
/// |    20 |             20 KB | 61 KB |
/// |   200 |             80 KB | 296 KB |
/// |  2000 |            720 KB | 124 KB |
///
/// So it wins on line art -- an explanatory animation of a few moving marks --
/// and loses on dense scatter, where a raster format is the right answer. It is
/// resolution-independent either way, which no raster format is.
fn animated_svg(
    kf: &[Scene],
    seg: &[i32],
    frac: &[Fracs],
    delay_num: i32,
    delay_den: i32,
    texts: &[TextVariant],
    text_frame: &[i32],
) -> String {
    let n = seg.len();
    let dur = (delay_num.max(0) as f64 / delay_den.max(1) as f64) * n as f64;
    let (w, h) = (kf[0].w_px, kf[0].h_px);

    // Sequential, unlike the raster path: the SVG backend holds a non-`Send`
    // glyph-outline cache. It is also much the cheaper of the two -- emitting
    // markup rather than rasterising -- so there is little to win here.
    let plans = plans_for(kf, seg);
    let bodies: Vec<String> = (0..n)
        .map(|frame| {
            let s = seg[frame] as usize;
            let mut sc = tween_scene(
                &kf[s],
                &kf[s + 1],
                plans[s].as_ref(),
                &frac[frame],
                frame_variant(texts, text_frame, frame),
            );
            // The title/desc belong to the document, not to each of its frames:
            // repeating them would have a screen reader announce the figure once
            // per frame.
            sc.clear_a11y();
            clear_keys(&mut sc);
            // Every frame is a separate render with its own id counters, but they
            // all end up in ONE document, so the ids need a per-frame namespace.
            svg_body(&sc.svg_string(false, &format!("f{frame}-")))
        })
        .collect();
    // Every frame's `<defs>` (gradients, patterns, clip paths, masks, filters)
    // move into one document-level `<defs>`, each distinct definition once: a
    // colour bar's 256-stop gradient or a panel's clip path is the same in every
    // frame, and would otherwise be written out in full per frame.
    let mut shared = SharedDefs::default();
    let bodies: Vec<String> = bodies
        .into_iter()
        .enumerate()
        .map(|(frame, b)| {
            let prefix = format!("{}-f{frame}-", crate::render::ID_TOKEN);
            hoist_defs(b, &prefix, &mut shared)
        })
        .collect();

    let mut out = String::with_capacity(bodies.iter().map(|b| b.len()).sum::<usize>() + 4096);
    out.push_str(&format!(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{w}\" height=\"{h}\" \
         viewBox=\"0 0 {w} {h}\" role=\"img\">"
    ));
    if !kf[0].a11y_title.is_empty() {
        out.push_str(&format!("<title>{}</title>", xml_escape(&kf[0].a11y_title)));
    }
    if !kf[0].a11y_desc.is_empty() {
        out.push_str(&format!("<desc>{}</desc>", xml_escape(&kf[0].a11y_desc)));
    }
    // One frame visible at a time. `steps(1, end)` with a per-frame negative
    // delay is the standard sprite-sheet trick: every frame runs the same
    // animation, offset so exactly one is in its visible window at any moment.
    //
    // The class and keyframes names carry the document's id prefix (`C` below
    // stands in for it until the document is finished): an HTML page holding two
    // animated SVGs -- or two widgets, which inline the SVG -- shares one CSS
    // namespace, so unprefixed names let the later document's timing drive both.
    //
    // Under `prefers-reduced-motion` one still frame is shown instead (`vs`): the
    // last frame when the timeline ends on the final keyframe (a reveal,
    // `transition_time()`, a non-looping `transition_states()` -- the complete
    // picture), otherwise the first (a loop, whose first frame is its first state).
    let still = still_frame(kf.len(), seg, frac);
    // The visible window, rounded UP to the 6 decimals written: rounded to
    // nearest it could fall a hair short of the next frame's start, leaving a
    // sub-nanosecond gap with no frame visible that a seek to a round time can
    // land in (a blank flash). Rounded up, adjacent frames overlap by as much
    // instead, and the later one paints over the earlier.
    let pct = (100.0 / n as f64 * 1e6).ceil() / 1e6;
    out.push_str(&format!(
        "<style>\
         .{C}vf{{visibility:hidden;animation:{C}vc {dur}s steps(1,end) infinite}}\
         @keyframes {C}vc{{0%{{visibility:visible}}{pct:.6}%{{visibility:hidden}}}}\
         @media (prefers-reduced-motion:reduce){{.{C}vf{{animation:none}}.{C}vs{{visibility:visible}}}}\
         </style>",
        C = CSS_TOKEN
    ));
    if !shared.defs.is_empty() {
        out.push_str("<defs>");
        out.push_str(&shared.defs);
        out.push_str("</defs>");
    }
    for (i, body) in bodies.iter().enumerate() {
        // A negative delay starts each frame that far into the cycle, so frame `i`
        // is in its visible window once the cycle has `dur - i*dur/n` still to run
        // -- i.e. at wall time `i*dur/n`. Offsetting by `i` rather than `n - i`
        // would run the frames backwards (0, n-1, n-2, ...).
        let delay = -(((n - i) % n) as f64) * dur / n as f64;
        let class = if i == still {
            format!("{CSS_TOKEN}vf {CSS_TOKEN}vs")
        } else {
            format!("{CSS_TOKEN}vf")
        };
        out.push_str(&format!(
            "<g class=\"{class}\" style=\"animation-delay:{delay:.4}s\">{body}</g>"
        ));
    }
    out.push_str("</svg>");
    // One prefix for the whole document (the frames left the token in place):
    // the ids get it as is, the CSS names a CSS-identifier-safe form of it.
    let prefix = crate::render::doc_id_prefix(&out, &kf[0].a11y_prefix);
    let out = out.replace(CSS_TOKEN, &format!("{}-", css_ident(&prefix)));
    crate::render::resolve_ids(out, &prefix)
}

/// The document-level `<defs>` of an animated SVG: each distinct definition
/// once, by content (its own id blanked, its references already pointing at
/// shared ids).
#[derive(Default)]
struct SharedDefs {
    defs: String,
    by_content: HashMap<String, String>,
}

/// The top-level elements of a run of sibling XML elements (the content of a
/// `<defs>`), or `None` when it does not split cleanly. Attribute values and
/// text are escaped by the writer, so a raw `<`/`>` only ever delimits a tag.
fn split_elements(s: &str) -> Option<Vec<&str>> {
    let mut out = Vec::new();
    let (mut depth, mut start, mut i) = (0usize, 0usize, 0usize);
    let b = s.as_bytes();
    while i < b.len() {
        if b[i] != b'<' {
            if depth == 0 && !b[i].is_ascii_whitespace() {
                return None;
            }
            i += 1;
            continue;
        }
        let j = i + s[i..].find('>')?;
        if depth == 0 {
            start = i;
        }
        if b[i + 1] == b'/' {
            depth = depth.checked_sub(1)?;
            if depth == 0 {
                out.push(&s[start..=j]);
            }
        } else if b[j - 1] == b'/' {
            if depth == 0 {
                out.push(&s[start..=j]);
            }
        } else if matches!(b[i + 1], b'?' | b'!') {
            return None;
        } else {
            depth += 1;
        }
        i = j + 1;
    }
    (depth == 0).then_some(out)
}

/// `s` with every reference to an id in `map` -- a `url(#id)` (clip paths,
/// masks, paints, filters) or an `href="#id"` (the `<use>` of a text glyph) --
/// pointed at the mapped id.
fn remap_urls(s: &str, map: &HashMap<String, String>) -> String {
    if map.is_empty() {
        return s.to_string();
    }
    const REFS: [(&str, char); 2] = [("url(#", ')'), ("href=\"#", '"')];
    let mut out = String::with_capacity(s.len());
    let mut rest = s;
    loop {
        let next = REFS
            .iter()
            .filter_map(|&(open, close)| rest.find(open).map(|k| (k, open.len(), close)))
            .min_by_key(|&(k, _, _)| k);
        let Some((k, len, close)) = next else {
            break;
        };
        let (head, tail) = rest.split_at(k + len);
        out.push_str(head);
        match tail.find(close) {
            Some(e) => {
                let id = &tail[..e];
                out.push_str(map.get(id).map_or(id, |v| v.as_str()));
                rest = &tail[e..];
            }
            None => {
                rest = tail;
                break;
            }
        }
    }
    out.push_str(rest);
    out
}

/// Move one frame's `<defs>` into `shared`, keeping one copy of each distinct
/// definition across the whole animation, and point the frame's references at
/// the shared ids. Definitions are compared after their own references are
/// remapped, so a clip path nested in an already-shared one matches too. Only
/// ids carrying this frame's prefix are touched; a frame whose `<defs>` does
/// not parse is left as it was.
fn hoist_defs(body: String, frame_prefix: &str, shared: &mut SharedDefs) -> String {
    let Some(open) = body.find("<defs>") else {
        return body;
    };
    let Some(close) = body[open..].find("</defs>").map(|c| open + c) else {
        return body;
    };
    let inner = &body[open + 6..close];
    let Some(elems) = split_elements(inner) else {
        return body;
    };
    let mut map: HashMap<String, String> = HashMap::new();
    let mut kept: Vec<String> = Vec::new();
    for el in elems {
        let own = el
            .split_once('>')
            .and_then(|(tag, _)| tag.split_once(" id=\"").map(|(_, r)| r))
            .and_then(|r| r.split_once('"'))
            .map(|(id, _)| id.to_string());
        let el = remap_urls(el, &map);
        let Some(own) = own.filter(|id| id.starts_with(frame_prefix)) else {
            kept.push(el);
            continue;
        };
        let key = el.replacen(&format!(" id=\"{own}\""), " id=\"\"", 1);
        match shared.by_content.get(&key) {
            Some(canon) => {
                map.insert(own, canon.clone());
            }
            None => {
                kept.push(el);
                shared.by_content.insert(key, own);
            }
        }
    }
    // A kept definition may reference one defined after it that turned out
    // to be shared: point it there too.
    for el in kept {
        shared.defs.push_str(&remap_urls(&el, &map));
    }
    let mut out = String::with_capacity(body.len());
    out.push_str(&body[..open]);
    out.push_str(&remap_urls(&body[close + 7..], &map));
    out
}

/// Drop every data key from a frame. An animated SVG is a picture, not an
/// interactive scene: the keys the tween matched marks by would otherwise put a
/// `data-key` on every element of every frame.
fn clear_keys(sc: &mut Scene) {
    for (_, n) in sc.nodes.iter_mut() {
        match n {
            Node::Rects(RectsNode { keys, .. })
            | Node::Circles(CirclesNode { keys, .. })
            | Node::Markers(MarkersNode { keys, .. })
            | Node::Hexagons(HexagonsNode { keys, .. })
            | Node::Sectors(SectorsNode { keys, .. })
            | Node::Segments(SegmentsNode { keys, .. })
            | Node::Loop(LoopNode { keys, .. }) => keys.clear(),
            Node::RoundRect(RoundRectNode { key, .. })
            | Node::Lines(LinesNode { key, .. })
            | Node::Polygon(PolygonNode { key, .. })
            | Node::Path(PathNode { key, .. })
            | Node::Text(TextNode { key, .. })
            | Node::Image(ImageNode { key, .. }) => *key = None,
            _ => {}
        }
    }
}
/// Stands in for the CSS-name prefix while the animated SVG is assembled: two
/// id tokens, which no id contains (every id token is followed by `-`).
const CSS_TOKEN: &str = "\0\0";

/// The frame shown, alone, under `prefers-reduced-motion`: the last when it is
/// the final keyframe exactly, else the first.
fn still_frame(k: usize, seg: &[i32], frac: &[Fracs]) -> usize {
    let n = seg.len();
    match (seg.last(), frac.last()) {
        (Some(&s), Some(f)) if s as usize + 2 == k && f.pos >= 1.0 => n - 1,
        _ => 0,
    }
}

/// `p` as a CSS identifier: characters outside `[A-Za-z0-9_-]` become `_`, and
/// a leading digit or dash gets a `v` in front.
fn css_ident(p: &str) -> String {
    let mut s: String = p
        .chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || c == '_' || c == '-' {
                c
            } else {
                '_'
            }
        })
        .collect();
    if !s.starts_with(|c: char| c.is_ascii_alphabetic() || c == '_') {
        s.insert(0, 'v');
    }
    s
}

/// The inner content of an SVG document -- everything between the opening `<svg …>`
/// tag and the closing `</svg>`.
fn svg_body(doc: &str) -> String {
    let start = match doc
        .find("<svg")
        .and_then(|i| doc[i..].find('>').map(|j| i + j + 1))
    {
        Some(i) => i,
        None => return String::new(),
    };
    let end = doc.rfind("</svg>").unwrap_or(doc.len());
    if end <= start {
        return String::new();
    }
    doc[start..end].to_string()
}

fn render_frame(s: &Scene) -> Pixmap {
    let mut b = RasterBackend::new(s.w_px, s.h_px, s.bg);
    b.set_bitmap_text(s.want_bitmap_text());
    let _warnings = s.render_to(&mut b);
    b.into_pixmap()
}

// --- streaming encoders -----------------------------------------------------

/// Where rendered frames are written, chosen by `format`. Each variant consumes
/// frames **in order as they are produced**, so peak memory stays bounded by one
/// render chunk rather than all `N` frames.
/// Encoder result: `Ok`, or a human-readable message surfaced to R as an error.
type EncResult<T> = std::result::Result<T, String>;

enum Sink {
    /// One PNG per frame: `<dir>/frame00001.png`, ...
    Frames { dir: String, next: usize, dpi: f64 },
    /// A single animated PNG at `path`, frames appended to an open writer.
    Apng {
        writer: png::Writer<BufWriter<File>>,
    },
    /// A single animated GIF at `path`. Each frame is quantised to a local 256
    /// colour palette by the pure-Rust `color_quant` (NeuQuant) — no C library.
    /// `speed` is the NeuQuant sample factor (1 = best quality, 30 = fastest);
    /// `dither` applies Floyd–Steinberg error diffusion to hide the banding a
    /// nearest-colour remap leaves on antialiased/gradient content.
    Gif {
        encoder: gif::Encoder<BufWriter<File>>,
        w: u16,
        h: u16,
        delay_cs: u16,
        speed: i32,
        dither: bool,
    },
}

impl Sink {
    fn consume(&mut self, pm: &Pixmap) -> EncResult<()> {
        match self {
            Sink::Frames { dir, next, dpi } => {
                let path = Path::new(dir).join(format!("frame{:05}.png", *next + 1));
                *next += 1;
                save_png(pm, *dpi, &path)
                    .map_err(|e| format!("failed to write {}: {e}", path.display()))
            }
            Sink::Apng { writer } => writer
                .write_image_data(&straight_rgba(pm))
                .map_err(|e| format!("APNG frame write failed: {e}")),
            Sink::Gif {
                encoder,
                w,
                h,
                delay_cs,
                speed,
                dither,
            } => {
                let mut frame = gif_frame(&straight_rgba(pm), *w, *h, *speed, *dither);
                frame.delay = *delay_cs;
                encoder
                    .write_frame(&frame)
                    .map_err(|e| format!("GIF frame write failed: {e}"))
            }
        }
    }

    fn finish(self) -> EncResult<()> {
        match self {
            Sink::Frames { .. } => Ok(()),
            Sink::Apng { writer } => finish_apng(writer),
            Sink::Gif { encoder, .. } => finish_gif(encoder),
        }
    }
}

/// Write the APNG's end chunk and flush it to disk. `finish()` flushes the
/// `BufWriter` itself and returns its error, unlike a drop, which would lose a
/// failed final write and leave a truncated file behind a successful call.
fn finish_apng<W: Write>(writer: png::Writer<BufWriter<W>>) -> EncResult<()> {
    writer
        .finish()
        .map_err(|e| format!("APNG finalise failed: {e}"))
}

/// Write the GIF trailer and flush it to disk. The encoder would write the
/// trailer on drop and the `BufWriter` would flush on drop, but both drops
/// ignore a failed write (a full disk), so the call would report success for a
/// truncated file.
fn finish_gif<W: Write>(encoder: gif::Encoder<BufWriter<W>>) -> EncResult<()> {
    encoder
        .into_inner()
        .map_err(|e| format!("GIF finalise failed: {e}"))?
        .into_inner()
        .map(drop)
        .map_err(|e| format!("GIF finalise failed: {}", e.error()))
}

/// Open an APNG writer for `n` frames of `w`x`h` at `dpi`, looping forever, each
/// shown for `delay_num/delay_den` seconds.
fn open_apng(
    path: &str,
    w: u32,
    h: u32,
    dpi: f64,
    n: u32,
    delay_num: u16,
    delay_den: u16,
) -> EncResult<png::Writer<BufWriter<File>>> {
    let file = File::create(path).map_err(|e| format!("cannot create {path}: {e}"))?;
    let mut enc = png::Encoder::new(BufWriter::new(file), w, h);
    enc.set_color(png::ColorType::Rgba);
    enc.set_depth(png::BitDepth::Eight);
    enc.set_pixel_dims(png_pixel_dims(dpi));
    enc.set_animated(n, 0)
        .map_err(|e| format!("APNG header failed: {e}"))?;
    enc.set_frame_delay(delay_num, delay_den)
        .map_err(|e| format!("APNG delay failed: {e}"))?;
    enc.write_header()
        .map_err(|e| format!("APNG header write failed: {e}"))
}

/// Encode one straight-RGBA frame to a GIF `Frame`.
///
/// A frame with ≤256 distinct colours (a flat plot) keeps them exactly — no
/// quantisation loss. Otherwise it is reduced to a 256-colour NeuQuant palette at
/// sample factor `speed` (1 = best), then remapped: with `dither`, via
/// Floyd–Steinberg error diffusion (much cleaner on antialiased edges and
/// gradients); without, nearest-colour like the crate default.
fn gif_frame(rgba: &[u8], w: u16, h: u16, speed: i32, dither: bool) -> gif::Frame<'static> {
    let speed = speed.clamp(1, 30);
    // Exact palette when the frame fits in 256 colours (and lossless either way).
    if !dither || fits_256_colours(rgba) {
        let mut buf = rgba.to_vec();
        return gif::Frame::from_rgba_speed(w, h, &mut buf, speed);
    }
    fs_dither_frame(rgba, w, h, speed)
}

/// Whether the straight-RGBA buffer uses at most 256 distinct colours.
fn fits_256_colours(rgba: &[u8]) -> bool {
    let mut seen = HashSet::with_capacity(257);
    for px in rgba.as_chunks::<4>().0 {
        seen.insert([px[0], px[1], px[2], px[3]]);
        if seen.len() > 256 {
            return false;
        }
    }
    true
}

/// NeuQuant palette + Floyd–Steinberg dithered remap of one opaque frame.
fn fs_dither_frame(rgba: &[u8], w: u16, h: u16, speed: i32) -> gif::Frame<'static> {
    let nq = NeuQuant::new(speed, 256, rgba);
    let palette = nq.color_map_rgb(); // 256 RGB triples
    let (wi, hi) = (w as usize, h as usize);

    // Working buffer of RGB with accumulated diffusion error (f32 to avoid
    // truncation as error spreads).
    let mut work: Vec<[f32; 3]> = rgba
        .as_chunks::<4>()
        .0
        .iter()
        .map(|p| [p[0] as f32, p[1] as f32, p[2] as f32])
        .collect();
    let mut out = vec![0u8; wi * hi];

    for y in 0..hi {
        for x in 0..wi {
            let i = y * wi + x;
            let old = work[i];
            let r = old[0].round().clamp(0.0, 255.0) as u8;
            let g = old[1].round().clamp(0.0, 255.0) as u8;
            let b = old[2].round().clamp(0.0, 255.0) as u8;
            let idx = nq.index_of(&[r, g, b, 255]);
            out[i] = idx as u8;
            let err = [
                old[0] - palette[idx * 3] as f32,
                old[1] - palette[idx * 3 + 1] as f32,
                old[2] - palette[idx * 3 + 2] as f32,
            ];
            let mut diffuse = |xx: usize, yy: usize, f: f32| {
                let j = yy * wi + xx;
                work[j][0] += err[0] * f;
                work[j][1] += err[1] * f;
                work[j][2] += err[2] * f;
            };
            if x + 1 < wi {
                diffuse(x + 1, y, 7.0 / 16.0);
            }
            if y + 1 < hi {
                if x > 0 {
                    diffuse(x - 1, y + 1, 3.0 / 16.0);
                }
                diffuse(x, y + 1, 5.0 / 16.0);
                if x + 1 < wi {
                    diffuse(x + 1, y + 1, 1.0 / 16.0);
                }
            }
        }
    }

    gif::Frame {
        width: w,
        height: h,
        buffer: Cow::Owned(out),
        palette: Some(palette),
        ..Default::default()
    }
}

/// Open a looping GIF encoder for `w`x`h` frames.
fn open_gif(path: &str, w: u16, h: u16) -> EncResult<gif::Encoder<BufWriter<File>>> {
    let file = File::create(path).map_err(|e| format!("cannot create {path}: {e}"))?;
    let mut enc = gif::Encoder::new(BufWriter::new(file), w, h, &[])
        .map_err(|e| format!("GIF header failed: {e}"))?;
    enc.set_repeat(gif::Repeat::Infinite)
        .map_err(|e| format!("GIF repeat failed: {e}"))?;
    Ok(enc)
}

// --- the batch entry point --------------------------------------------------

/// Render a keyframe animation to `path`.
///
/// * `keyframes` — a list of compiled `Scene` external pointers (the `K` states).
/// * `seg` — per frame, the 0-based index of the frame's **left** keyframe (the
///   right one is `seg + 1`).
/// * `frac` — per frame, the eased interpolation fraction in `[0, 1]`, applied to
///   **positional** geometry (and to every discrete `t >= 0.5` snap).
/// * `frac_col`, `frac_size`, `frac_alpha` — the same schedule for the colour,
///   size and opacity classes, each the same length as `frac`. Pass `frac` for
///   all three to ease everything on one curve (the default, and byte-identical
///   to a single-fraction tween); pass a differently-eased vector to have, say,
///   position arrive on a cubic curve while colour crossfades linearly. The
///   alpha schedule also drives the enter/exit fade of keyed elements.
/// * `format` — `"frames"` (a PNG per frame into directory `path`), `"apng"` (a
///   single animated PNG at `path`), or `"gif"` (a looping animated GIF).
/// * `delay_num`/`delay_den` — per-frame delay as a fraction of a second (e.g.
///   `1`/`25` for 25 fps); rounded to centiseconds for GIF.
/// * `gif_speed` — GIF only: NeuQuant palette sample factor, 1 (best) to 30
///   (fastest). Ignored by the other formats.
/// * `gif_dither` — GIF only: apply Floyd–Steinberg dithering.
///
/// * `text_variants`, `text_frame` — per-frame text: a list of compiled scenes
///   holding keyed text nodes, and per frame the 1-based variant whose text
///   replaces the frame's same-keyed text nodes (0 = none). An empty
///   `text_frame` means no per-frame text.
/// * `threads` — how many threads rasterise frames, at least 1 (default 1).
///   `vl_render_animation()` passes `options(vellum.threads)` or `.cores()`.
///
/// Returns any renderer degradation warnings (currently none for the raster path).
///
/// @keywords internal
#[extendr]
// An R entry point: one parameter per argument of the R caller.
#[allow(clippy::too_many_arguments)]
fn render_animation(
    keyframes: List,
    seg: &[i32],
    frac: &[f64],
    format: &str,
    path: &str,
    delay_num: i32,
    delay_den: i32,
    gif_speed: i32,
    gif_dither: bool,
    frac_col: &[f64],
    frac_size: &[f64],
    frac_alpha: &[f64],
    text_variants: List,
    text_frame: &[i32],
    #[extendr(default = "1L")] threads: i32,
) -> crate::Fallible<Vec<String>> {
    crate::fallible(|| {
        let k = keyframes.len();
        if k < 2 {
            return Err(crate::r_error(
                "render_animation() needs at least 2 keyframes",
            ));
        }
        if seg.len() != frac.len() {
            return Err(crate::r_error(
                "render_animation(): seg and frac must have the same length",
            ));
        }
        let n = seg.len();
        if n == 0 {
            return Err(crate::r_error("render_animation(): no frames scheduled"));
        }
        // The three per-aesthetic schedules are parallel to `frac` (the positional
        // one). The R wrapper defaults each to `frac`, so a single-curve animation
        // sends four identical vectors and every class lerps on the same `t` --
        // byte-identical to the pre-split behaviour.
        for (name, v) in [
            ("frac_col", frac_col),
            ("frac_size", frac_size),
            ("frac_alpha", frac_alpha),
        ] {
            if v.len() != n {
                return Err(crate::r_error(format!(
                    "render_animation(): {name} must have the same length as frac ({n}), got {}",
                    v.len()
                )));
            }
        }
        let frac: Vec<Fracs> = (0..n)
            .map(|i| Fracs {
                pos: frac[i],
                col: frac_col[i],
                size: frac_size[i],
                alpha: frac_alpha[i],
            })
            .collect();
        let frac = &frac[..];

        // Per-frame text (empty `text_frame` = none): variant scenes whose keyed
        // text nodes replace the same-keyed nodes of the frames that name them.
        let variant_scenes: Vec<Scene> = text_variants
            .values()
            .map(|robj| {
                let ep = <ExternalPtr<Scene>>::try_from(robj).map_err(|_| {
                    crate::r_error(
                        "render_animation(): text_variants must be compiled vellum scenes",
                    )
                })?;
                Ok((*ep).clone())
            })
            .collect::<extendr_api::Result<_>>()?;
        if !text_frame.is_empty() {
            if text_frame.len() != n {
                return Err(crate::r_error(format!(
                    "render_animation(): text_frame must have one entry per frame ({n}), got {}",
                    text_frame.len()
                )));
            }
            if let Some(&bad) = text_frame
                .iter()
                .find(|&&v| v < 0 || v as usize > variant_scenes.len())
            {
                return Err(crate::r_error(format!(
                    "render_animation(): text_frame entry {bad} is not a text variant (0..{})",
                    variant_scenes.len()
                )));
            }
        }
        let texts = text_variants_of(&variant_scenes);

        // Own the keyframe scenes (clone out of the external pointers) so the tween
        // can read them freely and they outlive the R call cleanly.
        let kf: Vec<Scene> = keyframes
            .values()
            .map(|robj| {
                let ep = <ExternalPtr<Scene>>::try_from(robj).map_err(|_| {
                    crate::r_error("render_animation(): keyframes must be compiled vellum scenes")
                })?;
                Ok((*ep).clone())
            })
            .collect::<extendr_api::Result<_>>()?;

        for (i, &s) in seg.iter().enumerate() {
            // A negative i32 cast to usize wraps to usize::MAX, and `s + 1` back to 0.
            if s < 0 || s as usize + 1 >= k {
                return Err(crate::r_error(format!(
                    "render_animation(): frame {i} references keyframe pair ({s},{}) but only {k} keyframes were given",
                    s + 1
                )));
            }
        }

        let (w, h) = (kf[0].w_px, kf[0].h_px);
        // Every frame is drawn at its left keyframe's size, but the output is sized
        // from the first: a later keyframe of another size fed the GIF encoder a frame
        // of the wrong length (a panic in the dither and the frame builder).
        if let Some((i, s)) = kf
            .iter()
            .enumerate()
            .find(|(_, s)| (s.w_px, s.h_px) != (w, h))
        {
            return Err(crate::r_error(format!(
                "render_animation(): all keyframes must have the same pixel size; keyframe 1 is \
                 {w} x {h} px but keyframe {} is {} x {} px",
                i + 1,
                s.w_px,
                s.h_px
            )));
        }
        if format != "svg" {
            // Checked here, before any worker starts: a worker cannot report an
            // error back to R.
            super::ffi::check_raster_area(w, h)?;
        }

        // Animated SVG takes its own path: it needs the tweened *scenes*, not
        // rasterised pixmaps, so it cannot go through `Sink`.
        if format == "svg" {
            let body = animated_svg(&kf, seg, frac, delay_num, delay_den, &texts, text_frame);
            if let Err(e) = std::fs::write(path, body) {
                return Err(crate::r_error(format!("failed to write {path}: {e}")));
            }
            return Ok(Vec::new());
        }

        // Sink first, so a bad path fails before any rendering work.
        let mut sink = match format {
            "frames" => {
                std::fs::create_dir_all(path)
                    .map_err(|e| crate::r_error(format!("cannot create frame directory {path}: {e}")))?;
                Sink::Frames { dir: path.to_string(), next: 0, dpi: kf[0].dpi }
            }
            "apng" => {
                let dn = delay_num.clamp(0, u16::MAX as i32) as u16;
                let dd = delay_den.clamp(1, u16::MAX as i32) as u16;
                let writer = open_apng(path, w, h, kf[0].dpi, n as u32, dn, dd)
                    .map_err(crate::r_error)?;
                Sink::Apng { writer }
            }
            "gif" => {
                if w > u16::MAX as u32 || h > u16::MAX as u32 {
                    return Err(crate::r_error("render_animation(): GIF dimensions must be <= 65535 px"));
                }
                // GIF frame delay is in centiseconds (1/100 s).
                let delay_cs = ((delay_num.max(0) as f64 / delay_den.max(1) as f64) * 100.0)
                    .round()
                    .clamp(1.0, u16::MAX as f64) as u16;
                let encoder = open_gif(path, w as u16, h as u16).map_err(crate::r_error)?;
                Sink::Gif {
                    encoder,
                    w: w as u16,
                    h: h as u16,
                    delay_cs,
                    speed: gif_speed,
                    dither: gif_dither,
                }
            }
            other => {
                return Err(crate::r_error(format!(
                    "render_animation(): unknown format {other:?} (use \"frames\", \"apng\", \"gif\", or \"svg\")"
                )))
            }
        };

        // A pool of the threads R asked for, rather than rayon's global pool (one
        // thread per logical core): `R CMD check` and `options(mc.cores)` limit
        // the cores a package may use. The pool lives for this call only, so the
        // per-thread caches its workers fill (glyphs, sub-rasters, each up to
        // page-sized pixmaps) are freed with it rather than kept for the process.
        // Every error after this point is returned, not raised in place, so the
        // pool is dropped and its threads told to exit before R sees the error.
        let threads = threads.max(1) as usize;
        let pool = rayon::ThreadPoolBuilder::new()
            .num_threads(threads)
            .build()
            .map_err(|e| {
                crate::r_error(format!(
                    "render_animation(): cannot start {threads} threads: {e}"
                ))
            })?;

        // Chunk the frames so at most one chunk of pixmaps is resident: tween each
        // chunk's frames (cheap, sequential), rasterize them across the pool, then
        // feed the encoder in order. Two frames per thread keep every thread busy
        // while a slow frame finishes; more would only hold more page-sized
        // pixmaps waiting for the encoder.
        let plans = plans_for(&kf, seg);
        let chunk = threads * 2;
        for start in (0..n).step_by(chunk) {
            let end = (start + chunk).min(n);
            let scenes: Vec<Scene> = (start..end)
                .map(|frame| {
                    let s = seg[frame] as usize;
                    tween_scene(
                        &kf[s],
                        &kf[s + 1],
                        plans[s].as_ref(),
                        &frac[frame],
                        frame_variant(&texts, text_frame, frame),
                    )
                })
                .collect();
            if let Sink::Gif {
                encoder,
                w,
                h,
                delay_cs,
                speed,
                dither,
            } = &mut sink
            {
                // A GIF frame's palette quantisation and dither cost far more than
                // its rasterisation (NeuQuant + Floyd-Steinberg over every pixel), so
                // they run on the workers too, each frame independently; only the
                // LZW write stays sequential, in frame order.
                let (w, h, speed, dither) = (*w, *h, *speed, *dither);
                let frames: Vec<gif::Frame<'static>> = pool.install(|| {
                    scenes
                        .into_par_iter()
                        .map(|s| gif_frame(&straight_rgba(&render_frame(&s)), w, h, speed, dither))
                        .collect()
                });
                for mut frame in frames {
                    frame.delay = *delay_cs;
                    encoder
                        .write_frame(&frame)
                        .map_err(|e| crate::r_error(format!("GIF frame write failed: {e}")))?;
                }
                continue;
            }
            let pixmaps: Vec<Pixmap> =
                pool.install(|| scenes.into_par_iter().map(|s| render_frame(&s)).collect());
            for pm in &pixmaps {
                sink.consume(pm).map_err(crate::r_error)?;
            }
        }
        sink.finish().map_err(crate::r_error)?;

        Ok(Vec::new())
    })
}

/// How each adjacent keyframe pair will tween, for a caller that wants to warn
/// before rendering. One entry per pair `(i, i + 1)`:
///
/// * `paired` -- the keyframes can be matched (`FALSE`: they do not share a
///   viewport tree, so the frames cut from one to the next at the midpoint);
/// * `nodes_a`, `nodes_b` -- the two node counts;
/// * `snapped` -- for a paired segment, how many nodes (or node pairs) still
///   switch whole at the midpoint: a matched pair whose variant or vertex count
///   differs, or an unkeyed node with no counterpart; `NA` for an unpaired one;
/// * `exited`, `entered` -- keyed elements with no partner, which fade out or
///   in; `NA` for an unpaired segment.
///
/// @keywords internal
#[extendr]
fn tween_pairing(keyframes: List) -> crate::Fallible<List> {
    crate::fallible(|| {
        let kf: Vec<ExternalPtr<Scene>> = keyframes
            .values()
            .map(|robj| {
                <ExternalPtr<Scene>>::try_from(robj).map_err(|_| {
                    crate::r_error("tween_pairing(): keyframes must be compiled vellum scenes")
                })
            })
            .collect::<extendr_api::Result<_>>()?;
        let m = kf.len().saturating_sub(1);
        let (mut paired, mut na, mut nb) = (
            Vec::with_capacity(m),
            Vec::with_capacity(m),
            Vec::with_capacity(m),
        );
        let (mut snapped, mut exited, mut entered) = (
            Vec::with_capacity(m),
            Vec::with_capacity(m),
            Vec::with_capacity(m),
        );
        let na_or = |v: Option<usize>| v.map(|x| Rint::from(x as i32)).unwrap_or(Rint::na());
        for w in kf.windows(2) {
            let (a, b): (&Scene, &Scene) = (&w[0], &w[1]);
            let plan = plan_pair(a, b);
            paired.push(plan.is_some());
            na.push(a.nodes.len() as i32);
            nb.push(b.nodes.len() as i32);
            snapped.push(na_or(plan.as_ref().map(|p| p.snapped)));
            exited.push(na_or(plan.as_ref().map(|p| p.exited)));
            entered.push(na_or(plan.as_ref().map(|p| p.entered)));
        }
        Ok(list!(
            paired = paired,
            nodes_a = na,
            nodes_b = nb,
            snapped = Integers::from_values(snapped),
            exited = Integers::from_values(exited),
            entered = Integers::from_values(entered)
        ))
    })
}
/// The tweened scene of one frame between keyframes `a` and `b`, at fraction
/// `frac` (position) and `frac_col` / `frac_size` / `frac_alpha` (the other
/// property classes), with the keyed text of `text_variant` (a compiled scene,
/// or `NULL`) swapped in -- exactly the frame `render_animation` would draw for
/// that schedule entry. For rendering one frame on its own (`vl_render_frame()`)
/// and for inspecting a mid-transition frame (`$element_table()`, `$pixel()`).
///
/// @keywords internal
#[extendr]
fn tween_frame(
    a: Robj,
    b: Robj,
    frac: f64,
    frac_col: f64,
    frac_size: f64,
    frac_alpha: f64,
    text_variant: Robj,
) -> crate::Fallible<Scene> {
    crate::fallible(|| {
        let get = |r: Robj| {
            <ExternalPtr<Scene>>::try_from(r).map_err(|_| {
                crate::r_error("tween_frame(): keyframes must be compiled vellum scenes")
            })
        };
        let (a, b) = (get(a)?, get(b)?);
        let (a, b): (&Scene, &Scene) = (&a, &b);
        let plan = plan_pair(a, b);
        let fr = Fracs {
            pos: frac,
            col: frac_col,
            size: frac_size,
            alpha: frac_alpha,
        };
        let variant = if text_variant.is_null() {
            None
        } else {
            let v = get(text_variant)?;
            let v: &Scene = &v;
            text_variants_of(std::slice::from_ref(v)).into_iter().next()
        };
        Ok(tween_scene(a, b, plan.as_ref(), &fr, variant.as_ref()))
    })
}
extendr_module! {
    mod tween;
    fn render_animation;
    fn tween_pairing;
    fn tween_frame;
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fr(pos: f64) -> Fracs {
        Fracs {
            pos,
            col: pos,
            size: pos,
            alpha: pos,
        }
    }

    fn gp(alpha: f64, lwd: f64) -> PartialGpar {
        PartialGpar {
            fill: Inh::Inherit,
            col: Inh::Inherit,
            lwd: Inh::Set(lwd),
            alpha: Inh::Set(alpha),
            lty: Inh::Inherit,
            lineend: Inh::Inherit,
            linejoin: Inh::Inherit,
            linemitre: Inh::Inherit,
            antialias: Inh::Inherit,
            crisp: Inh::Inherit,
            col_paint: Inh::Inherit,
            dash_phase: Inh::Inherit,
        }
    }

    #[test]
    fn overshoot_clamps_size_and_alpha() {
        // back-in-out dips below 0 and elastic rises above 1.
        assert_eq!(lerp_size(1.0, 5.0, -0.5), 0.0);
        assert_eq!(
            lerp_vec_size(&[1.0, 2.0], &[3.0, 6.0], -1.0),
            vec![0.0, 0.0]
        );
        let (a, b) = (gp(0.2, 1.0), gp(1.0, 4.0));
        let g = lerp_gpar(&a, &b, &fr(1.3));
        assert!(matches!(g.alpha, Inh::Set(x) if x == 1.0));
        let g = lerp_gpar(&a, &b, &fr(-0.6));
        assert!(matches!(g.alpha, Inh::Set(x) if x == 0.0));
        assert!(matches!(g.lwd, Inh::Set(x) if x == 0.0));
        assert!(matches!(fade_gp(&b, 1.4).alpha, Inh::Set(x) if x == 1.0));
        assert!(matches!(fade_gp(&b, -0.2).alpha, Inh::Set(x) if x == 0.0));
    }

    #[test]
    fn still_frame_holds_the_final_keyframe_only_when_reached() {
        // A non-looping schedule over 3 keyframes that ends at (seg 1, frac 1).
        let seg = [0, 0, 1, 1];
        assert_eq!(
            still_frame(3, &seg, &[fr(0.0), fr(0.5), fr(0.5), fr(1.0)]),
            3
        );
        // A loop stops short of its end: hold the first frame.
        assert_eq!(
            still_frame(3, &seg, &[fr(0.0), fr(0.5), fr(0.0), fr(0.5)]),
            0
        );
        // Ending on an earlier keyframe pair is not the end either.
        assert_eq!(
            still_frame(4, &seg, &[fr(0.0), fr(0.5), fr(0.5), fr(1.0)]),
            0
        );
    }

    fn text_node(label: &str, key: Option<&str>, x: f64, w: f64) -> Node {
        use crate::units::Unit;
        Node::Text(TextNode {
            x,
            y: 0.5,
            xu: Unit::from_code_off(0, 0.0),
            yu: Unit::from_code_off(0, 0.0),
            rot: 0.0,
            hjust: 0.0,
            vjust: 0.5,
            w,
            h: 10.0,
            gid: vec![1; label.len()],
            gx: (0..label.len()).map(|i| i as f64).collect(),
            gy: vec![0.0; label.len()],
            gsize: vec![12.0; label.len()],
            gpath: vec![String::new(); label.len()],
            gface: vec![0; label.len()],
            gcol: Vec::new(),
            rules: Vec::new(),
            gtext: String::new(),
            spans: Vec::new(),
            halo: None,
            label: label.to_string(),
            family: "sans".to_string(),
            primary: String::new(),
            face: "plain".to_string(),
            size: 12.0,
            lineheight: crate::render::LINEHEIGHT,
            tpath: None,
            key: key.map(|k| k.to_string()),
            gp: gp(1.0, 1.0),
        })
    }

    #[test]
    fn patch_text_swaps_the_string_but_keeps_the_tweened_position() {
        let mut nodes = vec![
            (0, text_node("1952", Some("vp:title"), 0.3, 40.0)),
            (0, text_node("axis", None, 0.1, 30.0)),
        ];
        let mut v = TextVariant::new();
        v.insert(
            "vp:title".to_string(),
            text_node("1954.5", Some("vp:title"), 0.9, 60.0),
        );
        patch_text(&mut nodes, &v);
        match &nodes[0].1 {
            Node::Text(TextNode {
                label, x, w, gid, ..
            }) => {
                assert_eq!(label, "1954.5");
                assert_eq!(*x, 0.3); // position from the tween, not the variant
                assert_eq!(*w, 60.0); // extent from the variant's layout
                assert_eq!(gid.len(), 6);
            }
            _ => unreachable!(),
        }
        match &nodes[1].1 {
            Node::Text(TextNode { label, .. }) => assert_eq!(label, "axis"), // unkeyed: untouched
            _ => unreachable!(),
        }
        assert!(frame_variant(&[v], &[0, 1], 0).is_none());
    }

    #[test]
    fn morph_outline_keeps_every_vertex_of_both_shapes() {
        let (ax, ay) = (vec![0.0, 1.0, 2.0], vec![0.0, 1.0, 0.0]);
        let (bx, by) = (vec![0.0, 0.5, 1.0, 1.5, 2.0], vec![0.0, 1.0, 0.0, 1.0, 0.0]);
        let (ax2, ay2, bx2, by2) = morph_outline(&ax, &ay, &bx, &by, 2.0, 1.0, false).unwrap();
        assert_eq!(ax2.len(), bx2.len());
        let has = |xs: &[f64], ys: &[f64], x: f64, y: f64| {
            xs.iter()
                .zip(ys)
                .any(|(p, q)| (p - x).abs() < 1e-9 && (q - y).abs() < 1e-9)
        };
        for i in 0..3 {
            assert!(has(&ax2, &ay2, ax[i], ay[i]));
        }
        for i in 0..5 {
            assert!(has(&bx2, &by2, bx[i], by[i]));
        }
        // Ends meet ends.
        assert_eq!((ax2[0], bx2[0]), (0.0, 0.0));
        assert_eq!((*ax2.last().unwrap(), *bx2.last().unwrap()), (2.0, 2.0));
        // A degenerate outline cannot be morphed.
        assert!(morph_outline(&[1.0, 1.0], &[1.0, 1.0], &bx, &by, 1.0, 1.0, false).is_none());
    }

    #[test]
    fn align_ring_matches_direction_and_start() {
        // a anticlockwise from (0,0); b clockwise, starting elsewhere.
        let (ax, ay) = (vec![0.0, 1.0, 1.0, 0.0], vec![0.0, 0.0, 1.0, 1.0]);
        let (bx, by) = (vec![1.0, 1.0, 0.0, 0.0, 0.5], vec![1.0, 0.0, 0.0, 1.0, 1.0]);
        let (x, y) = align_ring(&ax, &ay, &bx, &by, 1.0, 1.0);
        assert_eq!((x[0], y[0]), (0.0, 0.0));
        assert!(ring_area2(&x, &y) > 0.0);
    }

    #[test]
    fn hoist_defs_shares_identical_definitions_across_frames() {
        let t = crate::render::ID_TOKEN;
        let frame = |f: usize, stop: &str| {
            format!(
                "<defs><clipPath id=\"{t}-f{f}-c0\"><path d=\"M0 0\"/></clipPath>\
                 <clipPath id=\"{t}-f{f}-c1\" clip-path=\"url(#{t}-f{f}-c0)\"><path d=\"M1 1\"/></clipPath>\
                 <linearGradient id=\"{t}-f{f}-g0\"><stop offset=\"{stop}\"/></linearGradient></defs>\
                 <rect clip-path=\"url(#{t}-f{f}-c1)\" fill=\"url(#{t}-f{f}-g0)\"/>"
            )
        };
        let mut sh = SharedDefs::default();
        let b0 = hoist_defs(frame(0, "0"), &format!("{t}-f0-"), &mut sh);
        let b1 = hoist_defs(frame(1, "0"), &format!("{t}-f1-"), &mut sh);
        let b2 = hoist_defs(frame(2, "1"), &format!("{t}-f2-"), &mut sh);
        // No frame keeps a <defs>; frame 1 reuses all of frame 0's (the nested
        // clip matches once its parent reference is remapped), frame 2 only the
        // clips, its gradient differs.
        assert!(!b0.contains("<defs>") && !b1.contains("<defs>") && !b2.contains("<defs>"));
        assert_eq!(b1, b0);
        assert!(b2.contains(&format!("url(#{t}-f0-c1)")));
        assert!(b2.contains(&format!("url(#{t}-f2-g0)")));
        assert_eq!(sh.defs.matches("<clipPath").count(), 2);
        assert_eq!(sh.defs.matches("<linearGradient").count(), 2);
        // A body with no defs, or defs that do not split, is left alone.
        let raw = "<rect/>".to_string();
        assert_eq!(hoist_defs(raw.clone(), "x", &mut sh), raw);
        let odd = "<defs>text<a/></defs><rect/>".to_string();
        assert_eq!(hoist_defs(odd.clone(), "x", &mut sh), odd);
    }

    #[test]
    fn split_elements_and_remap_urls() {
        assert_eq!(
            split_elements("<a x=\"1\"><b/></a><c/> <d></d>").unwrap(),
            vec!["<a x=\"1\"><b/></a>", "<c/>", "<d></d>"]
        );
        assert!(split_elements("<a>").is_none());
        let m: HashMap<String, String> = [("p1".to_string(), "p0".to_string())].into();
        let got = remap_urls("url(#p1) url(#p10) url(#p1", &m);
        assert_eq!(got, "url(#p0) url(#p10) url(#p1");
        let got = remap_urls("<use href=\"#p1\"/><use href=\"#p10\"/> url(#p1)", &m);
        assert_eq!(got, "<use href=\"#p0\"/><use href=\"#p10\"/> url(#p0)");
    }

    #[test]
    fn css_ident_is_always_a_valid_identifier() {
        assert_eq!(css_ident("vl0a1b2c3d"), "vl0a1b2c3d");
        assert_eq!(css_ident("my fig.1"), "my_fig_1");
        assert_eq!(css_ident("1st"), "v1st");
        assert_eq!(css_ident("-x"), "v-x");
    }

    /// A disk that holds `room` bytes: writes past that fail with "no space".
    struct SmallDisk {
        room: usize,
        written: Vec<u8>,
    }

    impl Write for SmallDisk {
        fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
            if self.written.len() + buf.len() > self.room {
                return Err(std::io::Error::other("no space left on device"));
            }
            self.written.extend_from_slice(buf);
            Ok(buf.len())
        }

        fn flush(&mut self) -> std::io::Result<()> {
            Ok(())
        }
    }

    fn small_disk(room: usize) -> BufWriter<SmallDisk> {
        BufWriter::new(SmallDisk {
            room,
            written: Vec::new(),
        })
    }

    #[test]
    fn a_gif_whose_last_bytes_do_not_fit_on_disk_reports_the_failure() {
        let rgba = [255u8, 0, 0, 255].repeat(4);
        let gif_bytes = |room: usize| {
            let mut enc = gif::Encoder::new(small_disk(room), 2, 2, &[]).unwrap();
            enc.write_frame(&gif_frame(&rgba, 2, 2, 10, false)).unwrap();
            finish_gif(enc)
        };
        // Every byte is still in the BufWriter when the encoder finishes, so
        // the failure only shows when the trailer is flushed.
        let err = gif_bytes(10).unwrap_err();
        assert!(err.contains("no space left on device"), "{err}");
        assert!(gif_bytes(1 << 16).is_ok());
    }

    #[test]
    fn an_apng_whose_last_bytes_do_not_fit_on_disk_reports_the_failure() {
        let apng_bytes = |room: usize| {
            let mut enc = png::Encoder::new(small_disk(room), 2, 2);
            enc.set_color(png::ColorType::Rgba);
            enc.set_depth(png::BitDepth::Eight);
            enc.set_animated(1, 0).unwrap();
            let mut writer = enc.write_header().unwrap();
            writer.write_image_data(&[0u8; 16]).unwrap();
            finish_apng(writer)
        };
        let err = apng_bytes(10).unwrap_err();
        assert!(err.contains("no space left on device"), "{err}");
        assert!(apng_bytes(1 << 16).is_ok());
    }
}

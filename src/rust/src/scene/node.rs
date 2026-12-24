//! The primitives a scene holds (`Node`) and the per-node metadata carried
//! alongside them.

use super::*;
use crate::color::Inh;

/// A baseline for text set along a curve.
///
/// The points resolve exactly like any other coordinate pair, and arc length is
/// measured on the *resolved device-px* polyline. That is why this lives here
/// rather than on the R side: a viewport's pixel extent is not known until
/// render time, so glyph advances (points) and path length (npc/native) cannot
/// be put in the same space any earlier.
#[derive(Clone, Debug)]
pub(super) struct TextPath {
    pub(super) px: Vec<f64>,
    pub(super) py: Vec<f64>,
    /// Per-vertex units, like every other multi-point primitive. A scalar unit
    /// would quietly misplace a path whose points came from mixed units.
    pub(super) pxu: Vec<Unit>,
    pub(super) pyu: Vec<Unit>,
    /// Baseline shift perpendicular to the path, in points (+ = left of travel).
    pub(super) offset: f64,
}

/// Per-element style over a batch's shared gpar. Each field is empty (the
/// shared `gp` applies to every element) or holds one value per element. The
/// walk draws a styled batch as runs of consecutive elements that share a
/// style, each run under the shared gpar with the run's values set over it, so
/// the batch keeps its paint order and every fast path a plain batch takes.
/// A new per-element property is one more field here, compared in
/// [`ElemStyle::same`] and set in [`ElemStyle::gpar_at`].
#[derive(Clone, Debug, Default)]
pub(super) struct ElemStyle {
    /// Fill colours. A fully transparent one fills nothing.
    pub(super) fill: Vec<Rgba>,
    /// Stroke colours. A fully transparent one strokes nothing.
    pub(super) col: Vec<Rgba>,
    /// Line widths in R `lwd` units. A non-finite one keeps the shared width.
    pub(super) lwd: Vec<f64>,
    /// Line types.
    pub(super) lty: Vec<Lty>,
    /// Opacities, multiplied into the shared and inherited alpha. A
    /// non-finite one keeps the shared alpha alone.
    pub(super) alpha: Vec<f64>,
}

impl ElemStyle {
    /// Decode the `estyle` list the R compile methods send: `NULL`, or a list
    /// with optional `fill`/`col` (flat RGBA integer quads), `lwd`/`alpha`
    /// (doubles) and `lty` (a list of encoded line types, as `gp$lty` is
    /// encoded).
    pub(super) fn from_robj(obj: &Robj) -> ElemStyle {
        if !obj.is_list() {
            return ElemStyle::default();
        }
        let field = |name: &str| obj.dollar(name).unwrap_or_else(|_| ().into());
        let quads = |o: Robj| o.as_integer_slice().map(rgba_quads).unwrap_or_default();
        let reals = |o: Robj| o.as_real_slice().map(<[f64]>::to_vec).unwrap_or_default();
        let lty = match field("lty").as_list() {
            Some(l) => l
                .values()
                .map(|v| crate::color::lty_from_robj(&v).unwrap_or(Lty::Solid))
                .collect(),
            None => Vec::new(),
        };
        ElemStyle {
            fill: quads(field("fill")),
            col: quads(field("col")),
            lwd: reals(field("lwd")),
            lty,
            alpha: reals(field("alpha")),
        }
    }

    pub(super) fn is_empty(&self) -> bool {
        self.fill.is_empty()
            && self.col.is_empty()
            && self.lwd.is_empty()
            && self.lty.is_empty()
            && self.alpha.is_empty()
    }

    /// The shortest per-element field, bounding how many elements are drawn
    /// (`usize::MAX` when there is none).
    pub(super) fn len(&self) -> usize {
        [
            self.fill.len(),
            self.col.len(),
            self.lwd.len(),
            self.lty.len(),
            self.alpha.len(),
        ]
        .into_iter()
        .filter(|&l| l > 0)
        .min()
        .unwrap_or(usize::MAX)
    }

    /// Whether the elements differ in stroke width or line type, which a
    /// backend's one-pen batch path cannot draw.
    pub(super) fn varies_pen(&self) -> bool {
        !self.lwd.is_empty() || !self.lty.is_empty()
    }

    /// Whether elements `i` and `j` share every per-element value.
    pub(super) fn same(&self, i: usize, j: usize) -> bool {
        let eq = |v: &[Rgba]| v.is_empty() || v[i] == v[j];
        let num = |v: &[f64]| v.is_empty() || v[i].to_bits() == v[j].to_bits();
        eq(&self.fill)
            && eq(&self.col)
            && num(&self.lwd)
            && num(&self.alpha)
            && (self.lty.is_empty() || self.lty[i] == self.lty[j])
    }

    /// The shared gpar `gp` with element `i`'s values set over it. A colour
    /// given per element replaces the shared paint, gradient or not.
    pub(super) fn gpar_at(&self, gp: &PartialGpar, i: usize) -> PartialGpar {
        let solid = |c: Rgba| if c.a == 0 { None } else { Some(c) };
        let mut g = gp.clone();
        if let Some(&c) = self.fill.get(i) {
            g.fill = Inh::Set(solid(c).map(Paint::Solid));
        }
        if let Some(&c) = self.col.get(i) {
            g.col = Inh::Set(solid(c));
            g.col_paint = Inh::Set(None);
        }
        if let Some(&w) = self.lwd.get(i).filter(|w| w.is_finite()) {
            g.lwd = Inh::Set(w.max(0.0));
        }
        if let Some(l) = self.lty.get(i) {
            g.lty = Inh::Set(l.clone());
        }
        if let Some(&a) = self.alpha.get(i).filter(|a| a.is_finite()) {
            // The constructors move a per-element alpha out of `gp`, so a shared
            // one here is a tween's enter/exit fade, which multiplies.
            let shared = match gp.alpha {
                Inh::Set(v) => v,
                Inh::Inherit => 1.0,
            };
            g.alpha = Inh::Set(a.clamp(0.0, 1.0) * shared);
        }
        g
    }

    /// A style id for each of the first `n` elements: equal ids for elements
    /// that share every per-element value ([`ElemStyle::same`]), numbered in
    /// order of first appearance.
    pub(super) fn style_ids(&self, n: usize) -> Vec<u32> {
        let rgba = |v: &[Rgba], i: usize| {
            v.get(i).map_or(0u64, |c| {
                u64::from_be_bytes([0, 0, 0, 1, c.r, c.g, c.b, c.a])
            })
        };
        let num = |v: &[f64], i: usize| v.get(i).map_or(0u64, |x| x.to_bits());
        let mut ltys: Vec<&Lty> = Vec::new();
        let mut seen: HashMap<[u64; 5], u32> = HashMap::new();
        (0..n)
            .map(|i| {
                let lty = self.lty.get(i).map_or(0u64, |l| {
                    let k = ltys.iter().position(|&m| m == l).unwrap_or_else(|| {
                        ltys.push(l);
                        ltys.len() - 1
                    });
                    k as u64 + 1
                });
                let key = [
                    rgba(&self.fill, i),
                    rgba(&self.col, i),
                    num(&self.lwd, i),
                    num(&self.alpha, i),
                    lty,
                ];
                let next = seen.len() as u32;
                *seen.entry(key).or_insert(next)
            })
            .collect()
    }

    /// Element `i`'s own opacity, 1 when it has none (the shared alpha then
    /// lives in the gpar).
    pub(super) fn alpha_at(&self, i: usize) -> f64 {
        match self.alpha.get(i) {
            Some(&a) if a.is_finite() => a.clamp(0.0, 1.0),
            _ => 1.0,
        }
    }

    /// The elements `idx` of a batch of `n`.
    pub(super) fn gather(&self, idx: &[usize], n: usize) -> ElemStyle {
        fn g<T: Clone>(v: &[T], idx: &[usize], n: usize) -> Vec<T> {
            if v.len() == n {
                idx.iter().map(|&i| v[i].clone()).collect()
            } else {
                v.to_vec()
            }
        }
        ElemStyle {
            fill: g(&self.fill, idx, n),
            col: g(&self.col, idx, n),
            lwd: g(&self.lwd, idx, n),
            lty: g(&self.lty, idx, n),
            alpha: g(&self.alpha, idx, n),
        }
    }
}

/// A flat RGBA integer stream (`[r, g, b, a, r, g, b, a, ...]`) as colours.
pub(super) fn rgba_quads(v: &[i32]) -> Vec<Rgba> {
    v.as_chunks::<4>()
        .0
        .iter()
        .map(|c| Rgba {
            r: c[0].clamp(0, 255) as u8,
            g: c[1].clamp(0, 255) as u8,
            b: c[2].clamp(0, 255) as u8,
            a: c[3].clamp(0, 255) as u8,
        })
        .collect()
}

/// Elements `s..e` of a per-element vector; an empty one stays empty.
fn slice_per<T: Clone>(v: &[T], s: usize, e: usize) -> Vec<T> {
    if v.len() >= e {
        v[s..e].to_vec()
    } else {
        v.to_vec()
    }
}

// --- primitives -------------------------------------------------------------

#[derive(Clone, Debug)]
pub(super) enum Node {
    Rect(RectNode),
    RoundRect(RoundRectNode),
    Lines(LinesNode),
    Polygon(PolygonNode),
    Circle(CircleNode),
    Text(TextNode),
    /// A batch of rectangles sharing one gpar (one FFI call, one resolve).
    Rects(RectsNode),
    /// A batch of circles sharing one gpar (also serves `points`). Markers with a
    /// solid/no fill take a fast path (one path, per-element transform).
    Circles(CirclesNode),
    /// A batch of point markers with per-element `shape` codes (0 circle, 1 square,
    /// 2 triangle, 3 diamond, 4 plus, 5 cross, 6 triangle_down, 7 star); `size` is
    /// the marker radius.
    Markers(MarkersNode),
    /// A batch of hexagons (for hex-binning): `flat` the orientation. Geometry
    /// comes from one of two paths: if `w`
    /// (and `h`) are empty, each hex is *regular* with circumradius `size`; if they
    /// are non-empty they give the per-hex **full** width/height (corner-to-corner
    /// along each axis), resolved per-axis so the hex can be non-regular (`size` is
    /// then ignored).
    Hexagons(HexagonsNode),
    /// A batch of annular sectors: centre `(x,y)`, inner/outer radius `r0`/`r1`,
    /// angles `theta0`/`theta1` in radians (0 at 3 o'clock, CCW). `r0=0` ⇒ pie
    /// slice; `r0=r1` ⇒ an unfilled arc outline.
    Sectors(SectorsNode),
    /// A batch of disjoint line segments `(x0,y0)->(x1,y1)`, stroked in one pass.
    Segments(SegmentsNode),
    /// A batch of igraph-style self-loops: a cubic-Bézier teardrop per element,
    /// leaving/re-entering the vertex `(x,y)`, sized by an absolute `size` (and
    /// `foot` = the node radius the feet attach at), bulging along `angle` (rad),
    /// with an optional arrowhead tangent to the returning foot. All lengths are
    /// resolved to device px at render, so the loop tracks an mm node at any size.
    Loop(LoopNode),
    /// A general path: `nper` gives the point count of each closed sub-path
    /// (consecutive runs of `x`/`y`), filled by the winding or even-odd rule.
    Path(PathNode),
    /// A straight-RGBA image (`iw` x `ih`, top-left) filling a `w` x `h` cell
    /// centred at `(x, y)`. Carries no gpar (handled in the walk's pre-pass).
    Image(ImageNode),
    /// Opens an isolated compositing layer (paired with `GroupEnd`), optionally
    /// modulated by mask `mask` (an index into `Scene::masks`), composited at group
    /// opacity `alpha` (1.0 = opaque) and blend mode `blend`. The mask/opacity/blend
    /// are attached at the start because PDF must install them before the content.
    GroupStart {
        mask: Option<usize>,
        alpha: f32,
        blend: BlendKind,
        effect: GroupEffect,
    },
    /// Closes the layer and composites it.
    GroupEnd,
    /// Opens a repaint boundary (paired with `SubrasterEnd`): the raster backend
    /// caches the enclosed subtree's rasterisation keyed on `nid` (a per-subtree
    /// content-identity token from R) plus the boundary's resolved transform/clip
    /// and page size/dpi, and reuses it on later renders when unchanged. Vector
    /// backends ignore it and render the subtree inline (staying vector).
    SubrasterStart {
        nid: f64,
    },
    /// Closes the repaint boundary; the captured layer is memoised and composited.
    SubrasterEnd,
    /// Opens a named panel group (paired with `PanelEnd`): the SVG backend wraps the
    /// enclosed nodes in `<g data-vellum-panel="name">` so a host can target the
    /// panel (e.g. for pan/zoom); raster/PDF ignore it. Emitted for named viewports.
    /// When `pannable`, the SVG backend instead emits an outer clipped
    /// `<g data-vellum-panel>` around an inner `<g data-vellum-pan>` (hoisting the
    /// panel's clip to the outer, untransformed group) so a host can set a
    /// `transform` on the inner group and pan/zoom the marks while the clip stays put.
    PanelStart {
        name: String,
        pannable: bool,
    },
    /// Closes the named panel group.
    PanelEnd,
}

/// The fields of [`Node::Rect`].
#[derive(Clone, Debug)]
pub(super) struct RectNode {
    pub(super) x: f64,
    pub(super) y: f64,
    pub(super) w: f64,
    pub(super) h: f64,
    pub(super) xu: Unit,
    pub(super) yu: Unit,
    pub(super) wu: Unit,
    pub(super) hu: Unit,
    pub(super) gp: PartialGpar,
}

/// The fields of [`Node::RoundRect`].
#[derive(Clone, Debug)]
pub(super) struct RoundRectNode {
    pub(super) x: f64,
    pub(super) y: f64,
    pub(super) w: f64,
    pub(super) h: f64,
    pub(super) r: f64,
    /// Rotation about the box's centre, degrees counter-clockwise.
    pub(super) rot: f64,
    pub(super) xu: Unit,
    pub(super) yu: Unit,
    pub(super) wu: Unit,
    pub(super) hu: Unit,
    pub(super) ru: Unit,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) key: Option<String>,
    pub(super) gp: PartialGpar,
}

/// The fields of [`Node::Lines`].
#[derive(Clone, Debug)]
pub(super) struct LinesNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    /// Optional whole-path end caps (absolute-length units): trim the first/
    /// last vertex inward by this device length, resolved at render. `None` =
    /// untouched. See `Segments` for the per-element form.
    pub(super) scap: Option<(f64, Unit)>,
    pub(super) ecap: Option<(f64, Unit)>,
    /// Optional signed perpendicular offset (absolute unit): rigidly translate
    /// the whole polyline sideways by this device length along the normal of
    /// its overall (chord) direction. `None` = untouched.
    pub(super) off: Option<(f64, Unit)>,
    pub(super) arrow: Option<Arrow>,
    /// Optional hand-drawn (sketch) rendering; `None` = crisp. See `sketch.rs`.
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    /// Optional per-vertex width MULTIPLIER of the resolved `lwd`, one per
    /// vertex. `None` = a uniform stroke (the byte-identical path). `Some`
    /// makes this a variable-width stroke: the draw arm builds the ribbon
    /// with `ribbon::variable_stroke` and FILLS it, because no backend can
    /// stroke one path at several widths. Mutually exclusive with `sketch`
    /// (rejected in R).
    ///
    /// A multiplier rather than an absolute half-width because `lwd` may be
    /// INHERITED from the enclosing gpar stack: only the resolved `Gpar` in
    /// the draw arm knows the width this profile is scaling.
    pub(super) hw: Option<Vec<f64>>,
    pub(super) gp: PartialGpar,
    /// Optional data key for this single element (interactivity): emitted as
    /// `data-key` in SVG. `None` = none. See `Rects.keys` for the batched form.
    pub(super) key: Option<String>,
}

/// The fields of [`Node::Polygon`].
#[derive(Clone, Debug)]
pub(super) struct PolygonNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) gp: PartialGpar,
    /// Optional data key (see `Lines.key`).
    pub(super) key: Option<String>,
}

/// The fields of [`Node::Circle`].
#[derive(Clone, Debug)]
pub(super) struct CircleNode {
    pub(super) x: f64,
    pub(super) y: f64,
    pub(super) r: f64,
    pub(super) xu: Unit,
    pub(super) yu: Unit,
    pub(super) ru: Unit,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) gp: PartialGpar,
}

/// The fields of [`Node::Text`].
#[derive(Clone, Debug)]
pub(super) struct TextNode {
    pub(super) x: f64,
    pub(super) y: f64,
    pub(super) xu: Unit,
    pub(super) yu: Unit,
    pub(super) rot: f64,
    pub(super) hjust: f64,
    pub(super) vjust: f64,
    pub(super) w: f64,
    pub(super) h: f64,
    pub(super) gid: Vec<u32>,
    pub(super) gx: Vec<f64>,
    pub(super) gy: Vec<f64>,
    pub(super) gsize: Vec<f64>,
    pub(super) gpath: Vec<String>,
    pub(super) gface: Vec<u32>,
    /// Per-glyph fill colour. **Empty** means "use the shared `gp` colour" — the
    /// plain single-style path leaves this empty so its rendering is unchanged.
    /// A rich (multi-run) label fills it with one `Rgba` per glyph.
    pub(super) gcol: Vec<Rgba>,
    /// Filled rectangles drawn with the label (a `vl_tex()` label's fraction
    /// bars and radical overbars), in the glyph frame. Empty for every
    /// other label.
    pub(super) rules: Vec<crate::render::TextRule>,
    /// Text for PDF extraction, one character per glyph, when it differs
    /// from `label` (a `vl_tex()` label keeps its TeX source in `label`
    /// for queries and lint). Empty means "use `label`".
    pub(super) gtext: String,
    /// Styled runs of a `vl_md()` label (see `TextSpan`), for backends that
    /// write native rich text. Empty for every other label.
    pub(super) spans: Vec<crate::render::TextSpan>,
    /// Optional halo (shadowtext): `(colour, width_px)`. The glyph outlines are
    /// stroked in this colour *under* the fill, so a label stays legible over
    /// busy marks or map imagery. `None` (the default) leaves every backend's
    /// text path byte-for-byte as it was.
    pub(super) halo: Option<(Rgba, f64)>,
    /// Source string + font descriptor, for vector backends that emit real
    /// `<text>` / embedded glyphs rather than filled outlines.
    pub(super) label: String,
    pub(super) family: String,
    /// See `TextRun::primary`.
    pub(super) primary: String,
    pub(super) face: String,
    pub(super) size: f64,
    /// Line pitch as a multiple of `size` (the gp's `lineheight`); see
    /// `TextRun::lineheight`.
    pub(super) lineheight: f64,
    /// Optional baseline path. `None` (every ordinary label) places the glyph
    /// run at `(x, y)` exactly as before. `Some` walks the polyline by arc
    /// length and places each glyph at its pen position along it, rotated to
    /// the local tangent — see `TextPath`.
    pub(super) tpath: Option<TextPath>,
    /// Optional data key (see `Lines.key`). A vectorised text grob compiles to
    /// one node per label, so this is genuinely per-label.
    pub(super) key: Option<String>,
    pub(super) gp: PartialGpar,
}

/// The fields of [`Node::Rects`].
#[derive(Clone, Debug)]
pub(super) struct RectsNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) w: Vec<f64>,
    pub(super) h: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    pub(super) wu: Vec<Unit>,
    pub(super) hu: Vec<Unit>,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) gp: PartialGpar,
    /// Optional per-element data keys (interactivity): empty = none, else
    /// length `n`. Emitted as `data-key` on each rect in the SVG backend;
    /// ignored by raster/PDF.
    pub(super) keys: Vec<String>,
    /// Per-element colours over `gp` (see [`ElemStyle`]).
    pub(super) style: ElemStyle,
}

/// The fields of [`Node::Circles`].
#[derive(Clone, Debug)]
pub(super) struct CirclesNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) r: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    pub(super) ru: Vec<Unit>,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) gp: PartialGpar,
    /// Per-element data keys (see `Rects.keys`). Non-empty forces the
    /// per-element emission path (the batched `draw_circles` fast path can't
    /// tag individual elements).
    pub(super) keys: Vec<String>,
    /// Per-element colours over `gp` (see [`ElemStyle`]).
    pub(super) style: ElemStyle,
}

/// The fields of [`Node::Markers`].
#[derive(Clone, Debug)]
pub(super) struct MarkersNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) size: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    pub(super) su: Vec<Unit>,
    pub(super) shape: Vec<u32>,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) gp: PartialGpar,
    /// Per-element data keys (see `Rects.keys`).
    pub(super) keys: Vec<String>,
    /// Per-element colours over `gp` (see [`ElemStyle`]).
    pub(super) style: ElemStyle,
}

/// The fields of [`Node::Hexagons`].
#[derive(Clone, Debug)]
pub(super) struct HexagonsNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) size: Vec<f64>,
    pub(super) w: Vec<f64>,
    pub(super) h: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    pub(super) su: Vec<Unit>,
    pub(super) wu: Vec<Unit>,
    pub(super) hu: Vec<Unit>,
    pub(super) flat: bool,
    pub(super) gp: PartialGpar,
    /// Per-element data keys (see `Rects.keys`).
    pub(super) keys: Vec<String>,
    /// Per-element style over `gp` (see [`ElemStyle`]): the binned-count
    /// fill colour, typically.
    pub(super) style: ElemStyle,
}

/// The fields of [`Node::Sectors`].
#[derive(Clone, Debug)]
pub(super) struct SectorsNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) r0: Vec<f64>,
    pub(super) r1: Vec<f64>,
    pub(super) theta0: Vec<f64>,
    pub(super) theta1: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    pub(super) r0u: Vec<Unit>,
    pub(super) r1u: Vec<Unit>,
    /// Optional arrowhead on the outer arc's end(s) — for directed self-loops
    /// (an open arc, `r0 == r1`, with an absolute mm radius at a native
    /// centre). Placed tangent to the arc. `None` = no head (unchanged).
    pub(super) arrow: Option<Arrow>,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) gp: PartialGpar,
    /// Per-element data keys (see `Rects.keys`).
    pub(super) keys: Vec<String>,
    /// Per-element style over `gp` (see [`ElemStyle`]).
    pub(super) style: ElemStyle,
}

/// The fields of [`Node::Segments`].
#[derive(Clone, Debug)]
pub(super) struct SegmentsNode {
    pub(super) x0: Vec<f64>,
    pub(super) y0: Vec<f64>,
    pub(super) x1: Vec<f64>,
    pub(super) y1: Vec<f64>,
    pub(super) x0u: Vec<Unit>,
    pub(super) y0u: Vec<Unit>,
    pub(super) x1u: Vec<Unit>,
    pub(super) y1u: Vec<Unit>,
    /// Optional per-element start/end caps (absolute-length units): shorten
    /// the drawn segment inward from each end by this device length, resolved
    /// at render. Empty = no caps (the batch is unchanged). Recycled on the R
    /// side to the element count, so `scap.len()` is either 0 or `n`.
    pub(super) scap: Vec<f64>,
    pub(super) ecap: Vec<f64>,
    pub(super) scapu: Vec<Unit>,
    pub(super) ecapu: Vec<Unit>,
    /// Optional per-element signed perpendicular offset (absolute unit): shift
    /// both endpoints sideways by this device length along the segment's left
    /// normal, applied *before* the caps/arrow. Empty = none; else length `n`.
    pub(super) off: Vec<f64>,
    pub(super) offu: Vec<Unit>,
    pub(super) arrow: Option<Arrow>,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) gp: PartialGpar,
    /// Per-element data keys (see `Rects.keys`). Non-empty forces per-segment
    /// emission (the batch is otherwise stroked as one combined path).
    pub(super) keys: Vec<String>,
    /// Per-segment stroke style over `gp` (see [`ElemStyle`]). Empty: the
    /// batch is stroked as one combined path. Otherwise each segment is
    /// stroked on its own, which is what varying the pen costs.
    pub(super) style: ElemStyle,
}

/// The fields of [`Node::Loop`].
#[derive(Clone, Debug)]
pub(super) struct LoopNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    pub(super) size: Vec<f64>,
    pub(super) su: Vec<Unit>,
    pub(super) foot: Vec<f64>,
    pub(super) fu: Vec<Unit>,
    pub(super) angle: Vec<f64>,
    /// Lateral petal scale (dimensionless, per element): multiplies the
    /// teardrop's half-width so a loop can be narrowed without shortening it.
    pub(super) width: Vec<f64>,
    pub(super) arrow: Option<Arrow>,
    pub(super) gp: PartialGpar,
    /// Per-element style over `gp` (see [`ElemStyle`]).
    pub(super) style: ElemStyle,
    /// Per-element data keys (see `Rects.keys`).
    pub(super) keys: Vec<String>,
}

/// The fields of [`Node::Path`].
#[derive(Clone, Debug)]
pub(super) struct PathNode {
    pub(super) x: Vec<f64>,
    pub(super) y: Vec<f64>,
    pub(super) xu: Vec<Unit>,
    pub(super) yu: Vec<Unit>,
    pub(super) nper: Vec<usize>,
    pub(super) evenodd: bool,
    pub(super) sketch: Option<crate::sketch::SketchOpts>,
    pub(super) gp: PartialGpar,
    /// Optional data key (see `Lines.key`) — e.g. one sf feature's polygon.
    pub(super) key: Option<String>,
}

/// The fields of [`Node::Image`].
#[derive(Clone, Debug)]
pub(super) struct ImageNode {
    pub(super) rgba: Vec<u8>,
    pub(super) iw: u32,
    pub(super) ih: u32,
    pub(super) x: f64,
    pub(super) y: f64,
    pub(super) w: f64,
    pub(super) h: f64,
    pub(super) xu: Unit,
    pub(super) yu: Unit,
    pub(super) wu: Unit,
    pub(super) hu: Unit,
    pub(super) interpolate: bool,
    /// Optional data key (see `Lines.key`).
    pub(super) key: Option<String>,
}

impl Node {
    /// The per-element style of a batch that has one, else `None`.
    pub(super) fn elem_style(&self) -> Option<&ElemStyle> {
        match self {
            Node::Rects(RectsNode { style, .. })
            | Node::Circles(CirclesNode { style, .. })
            | Node::Markers(MarkersNode { style, .. })
            | Node::Hexagons(HexagonsNode { style, .. })
            | Node::Sectors(SectorsNode { style, .. })
            | Node::Segments(SegmentsNode { style, .. })
            | Node::Loop(LoopNode { style, .. })
                if !style.is_empty() =>
            {
                Some(style)
            }
            _ => None,
        }
    }

    /// How many elements a styled batch draws: the shortest of its
    /// per-element vectors.
    pub(super) fn styled_len(&self) -> usize {
        let min = |v: &[usize]| v.iter().copied().min().unwrap_or(0);
        match self {
            Node::Rects(RectsNode {
                x,
                y,
                w,
                h,
                xu,
                yu,
                wu,
                hu,
                style,
                ..
            }) => min(&[
                x.len(),
                y.len(),
                w.len(),
                h.len(),
                xu.len(),
                yu.len(),
                wu.len(),
                hu.len(),
                style.len(),
            ]),
            Node::Circles(CirclesNode {
                x,
                y,
                r,
                xu,
                yu,
                ru,
                style,
                ..
            }) => min(&[
                x.len(),
                y.len(),
                r.len(),
                xu.len(),
                yu.len(),
                ru.len(),
                style.len(),
            ]),
            Node::Markers(MarkersNode {
                x,
                y,
                size,
                xu,
                yu,
                su,
                shape,
                style,
                ..
            }) => min(&[
                x.len(),
                y.len(),
                size.len(),
                xu.len(),
                yu.len(),
                su.len(),
                shape.len(),
                style.len(),
            ]),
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
                style,
                ..
            }) => {
                // `w`/`h` are empty for the regular (size-driven) path.
                let ext = if w.is_empty() {
                    [size.len(), su.len(), size.len(), su.len()]
                } else {
                    [w.len(), h.len(), wu.len(), hu.len()]
                };
                min(&[x.len(), y.len(), xu.len(), yu.len(), style.len()]).min(min(&ext))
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
                style,
                ..
            }) => min(&[
                x.len(),
                y.len(),
                r0.len(),
                r1.len(),
                theta0.len(),
                theta1.len(),
                xu.len(),
                yu.len(),
                r0u.len(),
                r1u.len(),
                style.len(),
            ]),
            Node::Segments(SegmentsNode {
                x0,
                y0,
                x1,
                y1,
                x0u,
                y0u,
                x1u,
                y1u,
                style,
                ..
            }) => min(&[
                x0.len(),
                y0.len(),
                x1.len(),
                y1.len(),
                x0u.len(),
                y0u.len(),
                x1u.len(),
                y1u.len(),
                style.len(),
            ]),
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
                style,
                ..
            }) => min(&[
                x.len(),
                y.len(),
                xu.len(),
                yu.len(),
                size.len(),
                su.len(),
                foot.len(),
                fu.len(),
                angle.len(),
                width.len(),
                style.len(),
            ]),
            _ => 0,
        }
    }

    /// Elements `s..e` of a rects, circles, markers, hexagons, sectors or loop
    /// batch, as a batch of their own without a per-element style. Any other
    /// node comes back whole. A hand-drawn batch seeds each element by its
    /// index, so the slice's seed moves on by `s` and every element keeps the
    /// wobble it has in the whole batch.
    pub(super) fn batch_slice(&self, s: usize, e: usize) -> Node {
        let sl = |v: &[f64]| slice_per(v, s, e);
        let su_ = |v: &[Unit]| slice_per(v, s, e);
        let sketch_from = |sk: &Option<crate::sketch::SketchOpts>| {
            sk.clone().map(|mut o| {
                o.seed = o.seed.wrapping_add(s as u64);
                o
            })
        };
        match self {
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
                ..
            }) => Node::Rects(RectsNode {
                x: sl(x),
                y: sl(y),
                w: sl(w),
                h: sl(h),
                xu: su_(xu),
                yu: su_(yu),
                wu: su_(wu),
                hu: su_(hu),
                sketch: sketch_from(sketch),
                gp: gp.clone(),
                keys: slice_per(keys, s, e),
                style: ElemStyle::default(),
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
                ..
            }) => Node::Circles(CirclesNode {
                x: sl(x),
                y: sl(y),
                r: sl(r),
                xu: su_(xu),
                yu: su_(yu),
                ru: su_(ru),
                sketch: sketch_from(sketch),
                gp: gp.clone(),
                keys: slice_per(keys, s, e),
                style: ElemStyle::default(),
            }),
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
                ..
            }) => Node::Markers(MarkersNode {
                x: sl(x),
                y: sl(y),
                size: sl(size),
                xu: su_(xu),
                yu: su_(yu),
                su: su_(su),
                shape: slice_per(shape, s, e),
                sketch: sketch_from(sketch),
                gp: gp.clone(),
                keys: slice_per(keys, s, e),
                style: ElemStyle::default(),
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
                ..
            }) => Node::Hexagons(HexagonsNode {
                x: sl(x),
                y: sl(y),
                size: sl(size),
                w: sl(w),
                h: sl(h),
                xu: su_(xu),
                yu: su_(yu),
                su: su_(su),
                wu: su_(wu),
                hu: su_(hu),
                flat: *flat,
                gp: gp.clone(),
                keys: slice_per(keys, s, e),
                style: ElemStyle::default(),
            }),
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
                ..
            }) => Node::Sectors(SectorsNode {
                x: sl(x),
                y: sl(y),
                r0: sl(r0),
                r1: sl(r1),
                theta0: sl(theta0),
                theta1: sl(theta1),
                xu: su_(xu),
                yu: su_(yu),
                r0u: su_(r0u),
                r1u: su_(r1u),
                arrow: arrow.as_ref().map(|a| a.slice(s, e)),
                sketch: sketch_from(sketch),
                gp: gp.clone(),
                keys: slice_per(keys, s, e),
                style: ElemStyle::default(),
            }),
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
                ..
            }) => Node::Loop(LoopNode {
                x: sl(x),
                y: sl(y),
                xu: su_(xu),
                yu: su_(yu),
                size: sl(size),
                su: su_(su),
                foot: sl(foot),
                fu: su_(fu),
                angle: sl(angle),
                width: sl(width),
                arrow: arrow.as_ref().map(|a| a.slice(s, e)),
                gp: gp.clone(),
                keys: slice_per(keys, s, e),
                style: ElemStyle::default(),
            }),
            _ => self.clone(),
        }
    }

    /// This node's own graphical parameters, or `None` for a structural node
    /// (image/group/subraster/panel marker) that carries none. Returning `Option`
    /// — rather than an `unreachable!()` — lets the walk skip an unhandled
    /// structural node defensively instead of panicking, and keeps the match
    /// exhaustive so a new variant must be classified at compile time.
    pub(super) fn gp(&self) -> Option<&PartialGpar> {
        match self {
            Node::Rect(RectNode { gp, .. })
            | Node::RoundRect(RoundRectNode { gp, .. })
            | Node::Lines(LinesNode { gp, .. })
            | Node::Polygon(PolygonNode { gp, .. })
            | Node::Circle(CircleNode { gp, .. })
            | Node::Rects(RectsNode { gp, .. })
            | Node::Circles(CirclesNode { gp, .. })
            | Node::Markers(MarkersNode { gp, .. })
            | Node::Hexagons(HexagonsNode { gp, .. })
            | Node::Sectors(SectorsNode { gp, .. })
            | Node::Segments(SegmentsNode { gp, .. })
            | Node::Loop(LoopNode { gp, .. })
            | Node::Path(PathNode { gp, .. })
            | Node::Text(TextNode { gp, .. }) => Some(gp),
            Node::Image(_)
            | Node::GroupStart { .. }
            | Node::GroupEnd
            | Node::SubrasterStart { .. }
            | Node::SubrasterEnd
            | Node::PanelStart { .. }
            | Node::PanelEnd => None,
        }
    }

    /// Mutable access to the node's own gpar (see [`Node::gp`]): the animation
    /// tween fades an entering or leaving element through it.
    pub(super) fn gp_mut(&mut self) -> Option<&mut PartialGpar> {
        match self {
            Node::Rect(RectNode { gp, .. })
            | Node::RoundRect(RoundRectNode { gp, .. })
            | Node::Lines(LinesNode { gp, .. })
            | Node::Polygon(PolygonNode { gp, .. })
            | Node::Circle(CircleNode { gp, .. })
            | Node::Rects(RectsNode { gp, .. })
            | Node::Circles(CirclesNode { gp, .. })
            | Node::Markers(MarkersNode { gp, .. })
            | Node::Hexagons(HexagonsNode { gp, .. })
            | Node::Sectors(SectorsNode { gp, .. })
            | Node::Segments(SegmentsNode { gp, .. })
            | Node::Loop(LoopNode { gp, .. })
            | Node::Path(PathNode { gp, .. })
            | Node::Text(TextNode { gp, .. }) => Some(gp),
            _ => None,
        }
    }

    /// Whether this node carries an interactivity data key on any element: the
    /// same notion as a non-NA `key` in `vl_scene_model()$elements`, which is what
    /// the widget counts to decide raster mode. Structural nodes and images are
    /// never keyed. A batch counts as keyed if any of its elements is.
    pub(super) fn is_keyed(&self) -> bool {
        match self {
            Node::RoundRect(RoundRectNode { key, .. })
            | Node::Lines(LinesNode { key, .. })
            | Node::Polygon(PolygonNode { key, .. })
            | Node::Text(TextNode { key, .. })
            | Node::Path(PathNode { key, .. })
            | Node::Image(ImageNode { key, .. }) => key.as_deref().is_some_and(|k| !k.is_empty()),
            Node::Rects(RectsNode { keys, .. })
            | Node::Circles(CirclesNode { keys, .. })
            | Node::Markers(MarkersNode { keys, .. })
            | Node::Hexagons(HexagonsNode { keys, .. })
            | Node::Sectors(SectorsNode { keys, .. })
            | Node::Segments(SegmentsNode { keys, .. })
            | Node::Loop(LoopNode { keys, .. }) => keys.iter().any(|k| !k.is_empty()),
            Node::Rect(_)
            | Node::Circle(_)
            | Node::GroupStart { .. }
            | Node::GroupEnd
            | Node::SubrasterStart { .. }
            | Node::SubrasterEnd
            | Node::PanelStart { .. }
            | Node::PanelEnd => false,
        }
    }
}

/// Which nodes a render walk draws (the split render). `All` is every
/// render's default; `Keyed` draws only the mark layer (keyed marks); `Unkeyed`
/// draws everything else (axes, gridlines, legends, unkeyed annotations).
/// Structural nodes (groups, masks, clips, panels) are kept in every layer, so a
/// mark keeps its clip, mask, opacity and blend group. Composited `Keyed` over
/// `Unkeyed` reproduces `All` whenever no unkeyed node paints over a keyed one
/// and no keyed mark blends with an unkeyed backdrop.
///
/// `UnkeyedBelow` / `UnkeyedAbove` partition `Unkeyed` by paint order
/// relative to the mark layer, so `UnkeyedBelow`, `Keyed`, `UnkeyedAbove`
/// stacked bottom to top also reproduce an annotation drawn over the marks. An
/// unkeyed node is "above" when a mark was painted before it within its
/// innermost named panel (a mark in a nested panel counts for every enclosing
/// panel); outside every named panel, any earlier mark counts. So an unkeyed
/// node interleaved between two keyed batches is above, while a later facet's
/// gridlines stay below that facet's own marks.
///
/// `KeyedFlagged` draws only the marks the display list (version 2)
/// flags: those a client cannot draw from the list (masks, blend modes,
/// effects, hatches, patterns, repeating gradients, gradient strokes, text),
/// grouped into runs in paint order (`render::assign_runs`); `LayerFilter::run`
/// picks one run (0 = all of them).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Layer {
    All,
    Unkeyed,
    Keyed,
    UnkeyedBelow,
    UnkeyedAbove,
    KeyedFlagged,
}

impl Layer {
    /// Codes match `.layer_code()` in R: 0 all, 1 unkeyed, 2 keyed,
    /// 3 unkeyed_below, 4 unkeyed_above, 5 keyed_flagged.
    pub fn from_code(c: i32) -> Layer {
        match c {
            1 => Layer::Unkeyed,
            2 => Layer::Keyed,
            3 => Layer::UnkeyedBelow,
            4 => Layer::UnkeyedAbove,
            5 => Layer::KeyedFlagged,
            _ => Layer::All,
        }
    }

    /// Whether this layer is an overlay drawn on a transparent page (no page
    /// background): the mark layer and the furniture above it.
    pub fn is_overlay(self) -> bool {
        matches!(
            self,
            Layer::Keyed | Layer::UnkeyedAbove | Layer::KeyedFlagged
        )
    }

    /// Whether the layer needs the per-node paint-order split.
    pub fn needs_order(self) -> bool {
        matches!(self, Layer::UnkeyedBelow | Layer::UnkeyedAbove)
    }
}

/// A [`Layer`] plus the optional panel restriction of the mark layer: when
/// `panels` is `Some`, a keyed node counts as a mark only if its innermost named
/// panel is listed (so a keyed legend swatch can stay with the furniture). The
/// layers stay exact complements either way. `above` (filled by
/// `Scene::with_paint_order` for the below/above layers) is parallel to the
/// top-level node list: whether a mark precedes the node in its panel.
/// `flagged` (filled by `Scene::with_flagged_runs` for `KeyedFlagged`) maps a
/// top-level node to its flagged run, and `run` restricts that layer to one
/// run (0 = every run).
#[derive(Clone, Debug)]
pub struct LayerFilter {
    pub layer: Layer,
    pub panels: Option<Vec<String>>,
    pub above: Vec<bool>,
    pub flagged: Option<std::collections::HashMap<u32, u32>>,
    pub run: u32,
}

impl LayerFilter {
    pub fn all() -> Self {
        LayerFilter {
            layer: Layer::All,
            panels: None,
            above: Vec::new(),
            flagged: None,
            run: 0,
        }
    }

    pub fn is_all(&self) -> bool {
        self.layer == Layer::All
    }

    /// Whether a drawing node inside innermost named panel `panel` is a mark
    /// (belongs to the keyed layer).
    pub(super) fn is_mark(&self, node: &Node, panel: &str) -> bool {
        node.is_keyed()
            && self
                .panels
                .as_ref()
                .is_none_or(|ps| ps.iter().any(|p| p == panel))
    }

    /// Whether drawing node `i`, inside innermost named panel `panel` (empty
    /// when outside every panel), belongs to this layer.
    pub(super) fn keeps(&self, i: usize, node: &Node, panel: &str) -> bool {
        match self.layer {
            Layer::All => true,
            Layer::Keyed => self.is_mark(node, panel),
            Layer::KeyedFlagged => {
                self.is_mark(node, panel)
                    && self
                        .flagged
                        .as_ref()
                        .and_then(|f| f.get(&(i as u32)))
                        .is_some_and(|&r| self.run == 0 || r == self.run)
            }
            Layer::Unkeyed => !self.is_mark(node, panel),
            Layer::UnkeyedBelow | Layer::UnkeyedAbove => {
                !self.is_mark(node, panel)
                    && self.above.get(i).copied().unwrap_or(false)
                        == (self.layer == Layer::UnkeyedAbove)
            }
        }
    }
}

/// A mask attached to a viewport: the grob content to rasterize plus how its
/// pixels modulate coverage. Filled while the mask grob is compiled.
#[derive(Clone, Debug)]
pub(super) struct MaskDef {
    pub(super) kind: MaskKind,
    pub(super) nodes: Vec<(usize, Node)>,
}

/// Per-node semantic metadata (Feature: per-element identity). Carried alongside
/// each drawn node and emitted by vector backends (SVG `data-*`/`role`) for
/// interactivity, accessibility, and testing. Empty fields are omitted.
#[derive(Clone, Default, Debug)]
pub struct NodeMeta {
    pub id: String,
    pub role: String,
    pub name: String,
}

impl NodeMeta {
    pub fn is_empty(&self) -> bool {
        self.id.is_empty() && self.role.is_empty() && self.name.is_empty()
    }
    /// Pre-formatted SVG attributes (`data-vellum-*` + ARIA `role`) for this node.
    pub fn svg_attrs(&self) -> String {
        let mut s = String::new();
        if !self.id.is_empty() {
            s.push_str(&format!("data-vellum-id=\"{}\"", xml_escape(&self.id)));
        }
        if !self.name.is_empty() {
            if !s.is_empty() {
                s.push(' ');
            }
            s.push_str(&format!("data-vellum-name=\"{}\"", xml_escape(&self.name)));
        }
        if !self.role.is_empty() {
            if !s.is_empty() {
                s.push(' ');
            }
            s.push_str(&format!("role=\"{}\"", xml_escape(&self.role)));
        }
        s
    }
}

/// An arrowhead spec attached to a `Lines`/`Segments`/`Sectors`/`Loop` node.
/// `len` is in inches (an absolute length, resolved to px via dpi); `ends` is a
/// bitmask (1 = start, 2 = end); `closed` fills a triangular head, else strokes
/// a two-barb "V".
#[derive(Clone, Debug)]
pub(super) struct Arrow {
    pub(super) angle: f64,
    pub(super) len: f64,
    pub(super) ends: u8,
    pub(super) closed: bool,
    /// The fill of closed heads. Empty fills each head with its line's colour;
    /// otherwise one colour for every head or one per element, before the
    /// line's opacity. A fully transparent one leaves the head hollow.
    pub(super) fill: Vec<Rgba>,
}

impl Arrow {
    /// The fill of element `i`'s closed heads: its line colour `col` when the
    /// arrow has no fill of its own, else its fill under the line's `alpha`,
    /// or `None` (hollow) when that is fully transparent.
    pub(super) fn fill_at(&self, i: usize, col: Rgba, alpha: f64) -> Option<Rgba> {
        let f = match self.fill.len() {
            0 => return Some(col),
            1 => self.fill[0],
            n => self.fill[i.min(n - 1)],
        };
        Some(f.with_alpha(alpha)).filter(|c| c.a > 0)
    }

    /// Whether the arrow has a fill of its own, which draws each element's
    /// heads on their own, in element order, as grid does.
    pub(super) fn own_fill(&self) -> bool {
        !self.fill.is_empty()
    }

    /// The arrow of elements `s..e` of its batch.
    pub(super) fn slice(&self, s: usize, e: usize) -> Arrow {
        Arrow {
            fill: if self.fill.len() > 1 {
                slice_per(&self.fill, s, e)
            } else {
                self.fill.clone()
            },
            ..self.clone()
        }
    }

    /// The arrow of elements `idx` of a batch of `n`.
    pub(super) fn gather(&self, idx: &[usize], n: usize) -> Arrow {
        Arrow {
            fill: if self.fill.len() == n && n > 1 {
                idx.iter().map(|&i| self.fill[i]).collect()
            } else {
                self.fill.clone()
            },
            ..self.clone()
        }
    }
}

/// The per-element data key at index `i`, or `None` when the batch carries no
/// keys (or `i` is out of range, or the key is empty). Used by the render loop to
/// tag each drawn element with `data-key` in the SVG backend.
pub(super) fn key_at(keys: &[String], i: usize) -> Option<&str> {
    match keys.get(i) {
        Some(k) if !k.is_empty() => Some(k.as_str()),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const RED: Rgba = Rgba {
        r: 255,
        g: 0,
        b: 0,
        a: 255,
    };
    const BLUE: Rgba = Rgba {
        r: 0,
        g: 0,
        b: 255,
        a: 255,
    };
    const CLEAR: Rgba = Rgba {
        r: 0,
        g: 0,
        b: 0,
        a: 0,
    };

    #[test]
    fn style_ids_number_distinct_styles_in_order_of_appearance() {
        let st = ElemStyle {
            col: vec![BLUE, RED, BLUE, RED],
            alpha: vec![0.5, 0.5, 0.5, 1.0],
            lty: vec![Lty::Solid, Lty::Solid, Lty::Solid, Lty::Solid],
            ..Default::default()
        };
        assert_eq!(st.style_ids(4), vec![0, 1, 0, 2]);
        let dashed = ElemStyle {
            lty: vec![
                Lty::Dash(vec![4.0, 4.0]),
                Lty::Solid,
                Lty::Dash(vec![4.0, 4.0]),
            ],
            ..Default::default()
        };
        assert_eq!(dashed.style_ids(3), vec![0, 1, 0]);
    }

    #[test]
    fn elements_share_a_style_only_when_every_field_matches() {
        let st = ElemStyle {
            fill: vec![RED, BLUE, RED],
            col: vec![BLUE, BLUE, RED],
            ..Default::default()
        };
        assert!(!st.same(0, 1));
        assert!(!st.same(0, 2));
        let fill_only = ElemStyle {
            fill: vec![RED, BLUE, RED],
            ..Default::default()
        };
        assert!(fill_only.same(0, 2));
        assert_eq!(fill_only.len(), 3);
        assert_eq!(ElemStyle::default().len(), usize::MAX);
    }

    #[test]
    fn an_element_colour_replaces_the_shared_paint() {
        let st = ElemStyle {
            fill: vec![RED, CLEAR],
            col: vec![BLUE, BLUE],
            ..Default::default()
        };
        let gp = PartialGpar::inherit_all();
        let g0 = st.gpar_at(&gp, 0);
        assert!(matches!(g0.fill, Inh::Set(Some(Paint::Solid(c))) if c == RED));
        assert!(matches!(g0.col, Inh::Set(Some(c)) if c == BLUE));
        assert!(matches!(g0.col_paint, Inh::Set(None)));
        // a transparent colour paints nothing
        assert!(matches!(st.gpar_at(&gp, 1).fill, Inh::Set(None)));
        // the shared alpha is left for the walk to fold in
        assert!(matches!(g0.alpha, Inh::Inherit));
    }

    #[test]
    fn a_batch_slice_keeps_its_elements_and_drops_the_style() {
        let n = Node::Circles(CirclesNode {
            x: vec![1.0, 2.0, 3.0],
            y: vec![4.0, 5.0, 6.0],
            r: vec![1.0; 3],
            xu: vec![Unit::from_code_off(0, 0.0); 3],
            yu: vec![Unit::from_code_off(0, 0.0); 3],
            ru: vec![Unit::from_code_off(0, 0.0); 3],
            sketch: None,
            gp: PartialGpar::inherit_all(),
            keys: vec!["a".into(), "b".into(), "c".into()],
            style: ElemStyle {
                fill: vec![RED, BLUE, BLUE],
                ..Default::default()
            },
        });
        assert_eq!(n.styled_len(), 3);
        let Node::Circles(CirclesNode { x, keys, style, .. }) = n.batch_slice(1, 3) else {
            panic!("a slice of circles is circles");
        };
        assert_eq!(x, vec![2.0, 3.0]);
        assert_eq!(keys, vec!["b".to_string(), "c".to_string()]);
        assert!(style.is_empty());
    }

    #[test]
    fn element_widths_line_types_and_opacities_set_over_the_shared_gpar() {
        let st = ElemStyle {
            lwd: vec![2.0, f64::NAN],
            lty: vec![Lty::Blank, Lty::Solid],
            alpha: vec![0.5, f64::NAN],
            ..Default::default()
        };
        assert!(st.varies_pen());
        assert!(!st.same(0, 1));
        let mut gp = PartialGpar::inherit_all();
        gp.lwd = Inh::Set(3.0);
        let g0 = st.gpar_at(&gp, 0);
        assert!(matches!(g0.lwd, Inh::Set(w) if w == 2.0));
        assert!(matches!(g0.lty, Inh::Set(Lty::Blank)));
        assert!(matches!(g0.alpha, Inh::Set(a) if a == 0.5));
        // a missing width or opacity keeps the shared one
        let g1 = st.gpar_at(&gp, 1);
        assert!(matches!(g1.lwd, Inh::Set(w) if w == 3.0));
        assert!(matches!(g1.alpha, Inh::Inherit));
        // a shared alpha (a tween's fade) multiplies an element's own
        gp.alpha = Inh::Set(0.5);
        assert!(matches!(st.gpar_at(&gp, 0).alpha, Inh::Set(a) if a == 0.25));
        assert_eq!(st.alpha_at(0), 0.5);
        assert_eq!(st.alpha_at(1), 1.0);
    }

    #[test]
    fn a_hand_drawn_slice_keeps_each_elements_seed() {
        let sk = crate::sketch::SketchOpts::default();
        let seed = sk.seed;
        let n = Node::Rects(RectsNode {
            x: vec![1.0; 3],
            y: vec![1.0; 3],
            w: vec![1.0; 3],
            h: vec![1.0; 3],
            xu: vec![Unit::from_code_off(0, 0.0); 3],
            yu: vec![Unit::from_code_off(0, 0.0); 3],
            wu: vec![Unit::from_code_off(0, 0.0); 3],
            hu: vec![Unit::from_code_off(0, 0.0); 3],
            sketch: Some(sk),
            gp: PartialGpar::inherit_all(),
            keys: vec![],
            style: ElemStyle::default(),
        });
        let Node::Rects(RectsNode {
            sketch: Some(o), ..
        }) = n.batch_slice(2, 3)
        else {
            panic!("a slice of rects is rects");
        };
        assert_eq!(o.seed, seed.wrapping_add(2));
    }
}

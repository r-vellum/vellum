//! The scene graph and its rasterization to a tiny-skia pixmap.
//!
//! The scene holds a **tree of viewports** (an arena) and a flat list of
//! primitives, each tagged with the viewport it was drawn into. A layout pass
//! ([`Scene::resolve_all`]) walks the tree top-down, computing each viewport's
//! affine transform (placement + rotation), its size, its accumulated graphical
//! parameters, and its clip mask — then rendering draws each primitive in its
//! viewport's local pixels through that transform and clip.
//!
//! The `Scene` is held in Rust and exposed to R as an external-pointer object.
use std::cell::{Ref, RefCell};
use std::collections::HashMap;
use std::sync::Arc;

use extendr_api::prelude::*;
use tiny_skia::{FillRule, Mask, PathBuilder, Pixmap, Transform};

use crate::render::{
    hexagon_path, hexagon_path_xy, push_circle_precise, push_far_poly, rect_path, roundrect_path,
    roundrect_ring_in, sector_path, sector_path_in, xml_escape, BlendKind, Clip, ClipShape, FarWin,
    GroupEffect, MaskContent, MaskKind, MaskLayer, PdfBackend, RasterBackend, RenderBackend,
    ResolvedPaint, Shadow, StrokeStyle, SvgBackend, TextRun,
};
use crate::render::{
    pptx_package, resolve_media, write_media_files, DmlBackend, ExtentBackend, RegionBackend,
    SlidePart, EMU_PER_INCH,
};

use crate::cache::TwoGenCache;
use crate::color::{opt_color, Gpar, GparAcc, Lty, Paint, PartialGpar, Rgba};
use crate::geom::{
    parts_bbox, parts_cover, parts_dist, parts_rule, parts_runs, union_bbox, RecordBackend,
    Recording,
};
use crate::spatial::{Item as SpatialItem, Region, SpatialIndex};
use crate::units::{rotation_about, Affine, Unit, UnitKind, Vp, PRECISE_PX};

mod dlist;
mod draw;
mod layout;
mod marks;
mod node;
mod paint;
mod query;
mod shapes;
mod subraster;

use layout::*;
use marks::*;
use node::*;
use paint::*;
use shapes::*;
use subraster::*;

pub use draw::{set_profiling, take_node_times};
pub use ffi::get_scene_metadata;
pub use node::NodeMeta;
pub use subraster::{clear_subraster_cache, subraster_stats};

// Non-reactive keyframe animation: interpolate between compiled scenes and render
// the tweened frames in parallel. A child module, so it can reach this module's
// private `Scene`/`Node` internals directly (see scene/tween.rs).
mod tween;

/// A drawing scene held in the Rust backend. Internal: the public R API is the
/// S7 layer (`vl_scene()`, grobs, `vl_render()`), which compiles to this object.
/// @keywords internal
#[extendr]
#[derive(Clone, Debug)]
pub struct Scene {
    w_px: u32,
    h_px: u32,
    dpi: f64,
    bg: Rgba,
    viewports: Vec<ViewportNode>,
    current: usize,
    nodes: Vec<(usize, Node)>,
    /// Mask definitions, referenced by index from `Node::GroupEnd`.
    masks: Vec<MaskDef>,
    /// Stack of mask indices currently being filled (nested mask compilation);
    /// while non-empty, new primitives are routed to the top mask's content.
    mask_target: Vec<usize>,
    /// Semantic metadata for each entry in `nodes` (parallel). Set by `set_meta`
    /// before compiling each grob; emitted by vector backends as `data-*`/`role`.
    meta: Vec<NodeMeta>,
    cur_meta: NodeMeta,
    /// Lazy full-page raster memo (see `cached_pixmap`). The R side keys a
    /// compiled `Scene` on an object-identity token plus the render options and
    /// reuses it across renders, so this memo makes a repeated rasterisation (a
    /// `vl_display()` redraw at the same size, an animation frame replayed) free.
    /// The drawn content does not change after compilation, but the render
    /// options do: `set_render_opts` drops this memo (with `geom_cache` and
    /// `spatial_cache`) when the simplification tolerance or glyph-bitmap mode
    /// changes. The CVD simulation is applied to a copy on output, so it never
    /// touches the memo. `emit_node` drops it too, so a scene drawn into after
    /// a render is rasterised again. INVARIANT: any other method that changes
    /// what is drawn (`nodes`/`viewports`/`masks`, or an input to the walk)
    /// after compilation must clear this cache first.
    raster_cache: RefCell<Option<Pixmap>>,
    /// The degradation warnings the rasterisation that filled `raster_cache`
    /// raised, returned again with every later read of the memo, so each
    /// render reports them.
    raster_warnings: RefCell<Vec<String>>,
    /// Lazy memo of the recorded element geometry every query reads (see
    /// `recording` and `geom.rs`). Same invariant as `raster_cache`, and
    /// dropped with it by `emit_node`, so a scene drawn into after a query
    /// is re-recorded rather than answering from stale geometry.
    geom_cache: RefCell<Option<Arc<Recording>>>,
    /// Lazy memo of the uniform-grid spatial index over the keyed elements
    /// (`spatial.rs`), built from `geom_cache`'s recording for `vl_nearest()`,
    /// `vl_brush()` and `vl_lasso()`. Dropped with it, by `emit_node`.
    spatial_cache: RefCell<Option<Arc<crate::spatial::SpatialIndex>>>,
    /// Total glyphs across all text nodes, accumulated at compile. Drives the
    /// glyph-bitmap fast path's per-render threshold (see `raster_with_warnings`).
    text_glyphs: usize,
    /// Scene-level accessibility: an accessible name (`a11y_title`) and long
    /// description (`a11y_desc`), plus an id prefix to uniquify the emitted
    /// `<title>`/`<desc>` ids. Empty => no a11y markup (output unchanged). Set from
    /// R via `set_a11y`; consumed by the SVG (`role="img"`) and PDF (tagged) paths.
    a11y_title: String,
    a11y_desc: String,
    a11y_prefix: String,
    /// The R options that shape this scene's output (see [`RenderOpts`]). Set
    /// from R through `set_render_opts` and copied into every tweened frame, so
    /// a frame rasterised on a worker thread draws exactly as the main thread
    /// would.
    opts: RenderOpts,
}

/// The render options R resolves from `getOption()` for one render, carried on
/// the `Scene` rather than in thread-locals: an animation rasterises its frames
/// on rayon workers, which never see a value set on the R thread.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct RenderOpts {
    /// Douglas-Peucker tolerance in device px for polyline/polygon
    /// simplification (`options(vellum.simplify)`). `0` disables it.
    pub simplify_tol: f32,
    /// Glyph-bitmap mode (`options(vellum.glyph_bitmap)`): 0 = off (always
    /// exact outline fill), 1 = auto (sprites above [`GLYPH_BITMAP_MIN`]
    /// glyphs), 2 = on.
    pub glyph_bitmap: i32,
    /// Colour-vision-deficiency simulation applied to the finished raster
    /// (`vl_render(cvd = )`). A post-pass over the pixmap, so it never changes
    /// the memoised raster and is not part of any cache key.
    pub cvd: Option<crate::cvd::Cvd>,
}

impl Default for RenderOpts {
    /// A scene that R never configured draws every vertex, picks glyph
    /// bitmaps by size and simulates nothing.
    fn default() -> Self {
        RenderOpts {
            simplify_tol: 0.0,
            glyph_bitmap: 1,
            cvd: None,
        }
    }
}

impl RenderOpts {
    /// The options that change the drawn pixels, as one comparable value.
    /// `cvd` is left out: it is applied to the finished raster, after the walk.
    pub(super) fn fingerprint(&self) -> u64 {
        ((self.simplify_tol.to_bits() as u64) << 8) | (self.glyph_bitmap as u8 as u64)
    }
}

// Declared after `Scene` on purpose: extendr collects the struct's doc comment
// when `#[extendr] struct Scene` expands and attaches it to the R wrappers when
// the `#[extendr] impl` in `ffi.rs` expands, so the struct must come first.
mod ffi;

/// Enable the glyph-bitmap fast path once a render draws at least this many
/// glyphs (auto mode): the per-glyph sprite cache pays off for dense text and is
/// pointless for a handful of labels. Mirrors the marker-sprite `SPRITE_MIN`.
const GLYPH_BITMAP_MIN: usize = 2_000;

/// Serialize several scenes as the pages of one PDF.
///
/// Pages may differ in size -- krilla sets the box per page -- which is what
/// makes this useful for a report rather than only for facet-by-page.
///
/// Returns `(warnings, bytes)`; `bytes` is empty when a path was given and the
/// file was written instead.
pub(crate) fn pdf_pages(
    scenes: List,
    path: Option<&str>,
) -> extendr_api::Result<(Vec<String>, Vec<u8>)> {
    if scenes.is_empty() {
        return Err(crate::r_error("a PDF needs at least one page"));
    }
    let mut doc = krilla::Document::new();
    let mut warnings: Vec<String> = Vec::new();
    let mut groups: Vec<krilla::tagging::TagGroup> = Vec::new();
    for robj in scenes.values() {
        let ep = <ExternalPtr<Scene>>::try_from(robj)
            .map_err(|_| crate::r_error("pages must be compiled vellum scenes"))?;
        let (warns, group) = ep.add_pdf_page(&mut doc)?;
        for w in warns {
            // The same degradation usually recurs on every page; the user needs
            // to hear it once.
            if !warnings.contains(&w) {
                warnings.push(w);
            }
        }
        if let Some(g) = group {
            groups.push(g);
        }
    }
    // One tree for the whole document, with each tagged page a top-level figure.
    if !groups.is_empty() {
        let mut tree = krilla::tagging::TagTree::new();
        for g in groups {
            tree.push(g);
        }
        doc.set_tag_tree(tree);
    }
    let bytes = doc
        .finish()
        .map_err(|e| crate::r_error(format!("failed to serialize PDF: {e}")))?;
    match path {
        Some(p) => {
            std::fs::write(p, bytes)
                .map_err(|e| crate::r_error(format!("failed to write PDF: {e}")))?;
            Ok((warnings, Vec::new()))
        }
        None => Ok((warnings, bytes)),
    }
}

/// Several scenes as the slides of one `.pptx`, returned as bytes with the
/// degradation warnings (de-duplicated across slides). A presentation has one
/// slide size, so it takes the largest page; a smaller page is centred.
pub(crate) fn pptx_pages(
    scenes: List,
    outline_text: bool,
    title: &str,
) -> extendr_api::Result<(Vec<String>, Vec<u8>)> {
    if scenes.is_empty() {
        return Err(crate::r_error("a presentation needs at least one slide"));
    }
    let eps: Vec<ExternalPtr<Scene>> = scenes
        .values()
        .map(|r| {
            <ExternalPtr<Scene>>::try_from(r)
                .map_err(|_| crate::r_error("slides must be compiled vellum scenes"))
        })
        .collect::<extendr_api::Result<_>>()?;
    let emu = |px: u32, dpi: f64| (px as f64 * EMU_PER_INCH / dpi).round() as i64;
    let sizes: Vec<(i64, i64)> = eps
        .iter()
        .map(|s| (emu(s.w_px, s.dpi), emu(s.h_px, s.dpi)))
        .collect();
    // PowerPoint's slide size range: 1 to 56 inches each way.
    let (min, max) = (914_400i64, 51_206_400i64);
    let cx = sizes.iter().map(|s| s.0).max().unwrap_or(min).max(min);
    let cy = sizes.iter().map(|s| s.1).max().unwrap_or(min).max(min);
    if cx > max || cy > max {
        return Err(crate::r_error(
            "a PowerPoint slide is at most 56 inches on a side",
        ));
    }
    let mut warnings: Vec<String> = Vec::new();
    let mut slides = Vec::with_capacity(eps.len());
    for (s, (w, h)) in eps.iter().zip(sizes) {
        let (xml, media, warns) = s.dml_parts((cx - w) / 2, (cy - h) / 2, outline_text)?;
        for w in warns {
            if !warnings.contains(&w) {
                warnings.push(w);
            }
        }
        slides.push(SlidePart { xml, media });
    }
    let title = if title.is_empty() {
        eps[0].a11y_title.as_str()
    } else {
        title
    };
    Ok((warnings, pptx_package(&slides, cx, cy, title)))
}

// Non-exported helpers on `Scene`. extendr exports every method of an
// `#[extendr] impl` block, so anything with a non-FFI signature lives here.
impl Scene {
    /// The scene as a DrawingML fragment placed `(left, top)` EMU from the
    /// slide corner: `(xml with media tokens, PNGs, warnings)`.
    pub(crate) fn dml_parts(
        &self,
        left: i64,
        top: i64,
        outline_text: bool,
    ) -> extendr_api::Result<(String, Vec<Vec<u8>>, Vec<String>)> {
        // A group DrawingML cannot express (a mask, blend mode, effect or
        // group opacity) is drawn through rasters that can be page-sized (a
        // group covering the page, a blur or shadow, the mirror kept for a
        // blend mode), so it is held to the same pixel cap as PNG output.
        if self.nodes.iter().any(|(_, n)| {
            matches!(n, Node::GroupStart { mask, alpha, blend, effect }
                if mask.is_some() || *alpha < 1.0 || *blend != BlendKind::Normal || !effect.is_none())
        }) {
            ffi::check_raster_area(self.w_px, self.h_px)?;
        }
        let mut b = DmlBackend::new(
            self.w_px,
            self.h_px,
            self.dpi,
            self.bg,
            left,
            top,
            outline_text,
        );
        b.set_a11y(&self.a11y_title, &self.a11y_desc);
        // A blended group composites onto what lies beneath it, so the backend
        // keeps a raster of the page when the scene has one.
        if self.nodes.iter().any(
            |(_, n)| matches!(n, Node::GroupStart { blend, .. } if *blend != BlendKind::Normal),
        ) {
            b.enable_mirror(self.bg);
        }
        b.set_raster_cap(ffi::MAX_RASTER_PX);
        let warnings = self.render_to(&mut b);
        if b.raster_refused() {
            ffi::check_raster_area(self.w_px, self.h_px)?;
        }
        let (xml, media, _) = b.finish();
        Ok((xml, media, warnings))
    }

    /// Serialize the scene as a PDF document, returning `(bytes, warnings)`.
    /// Shared by `render_pdf` (writes a file) and `render_pdf_raw` (returns the
    /// bytes to R), so the two can never drift.
    /// Drop the document-level accessibility strings.
    ///
    /// Used when a scene becomes one *frame* of an animation: the title and
    /// description belong to the document, and repeating them per frame would
    /// have a screen reader announce the figure once for every frame.
    pub(crate) fn clear_a11y(&mut self) {
        self.a11y_title.clear();
        self.a11y_desc.clear();
    }

    /// `render_svg_string` for internal callers (the animated-SVG builder).
    ///
    /// `id_prefix` namespaces the generated `<defs>` ids; the animated-SVG builder
    /// passes a per-frame value because all frames share one document.
    pub(crate) fn svg_string(&self, outline_text: bool, id_prefix: &str) -> String {
        let mut b = SvgBackend::new(self.w_px, self.h_px, self.bg, outline_text);
        b.set_a11y(&self.a11y_title, &self.a11y_desc, &self.a11y_prefix);
        b.set_id_prefix(id_prefix);
        let _warnings = self.render_to(&mut b);
        b.into_string()
    }

    fn pdf_bytes(&self) -> extendr_api::Result<(Vec<u8>, Vec<String>)> {
        let mut doc = krilla::Document::new();
        let (warnings, group) = self.add_pdf_page(&mut doc)?;
        if let Some(g) = group {
            let mut tree = krilla::tagging::TagTree::new();
            tree.push(g);
            doc.set_tag_tree(tree);
        }
        match doc.finish() {
            Ok(bytes) => Ok((bytes, warnings)),
            Err(e) => Err(crate::r_error(format!("failed to serialize PDF: {e}"))),
        }
    }

    /// Draw this scene as one more page of `doc`.
    ///
    /// Returns the page's degradation warnings and, if it has any tagged
    /// content, the structure group to put in the document's tag tree.
    ///
    /// It returns the group rather than setting the tree itself because a
    /// document has exactly ONE tag tree: a per-page `set_tag_tree` would have
    /// each page discard the previous page's, orphaning its content
    /// identifiers -- which krilla rejects outright when the document is
    /// serialised. The caller assembles all the pages' groups into one tree.
    ///
    /// Split out of `pdf_bytes` so a multi-page document is the *same* code per
    /// page: a second page-drawing path would drift from the first, and the
    /// tagging in particular is easy to get subtly wrong twice.
    fn add_pdf_page(
        &self,
        doc: &mut krilla::Document,
    ) -> extendr_api::Result<(Vec<String>, Option<krilla::tagging::TagGroup>)> {
        let scale = 72.0 / self.dpi as f32;
        let w_pt = self.w_px as f32 * scale;
        let h_pt = self.h_px as f32 * scale;
        let settings = match krilla::page::PageSettings::from_wh(w_pt, h_pt) {
            Some(s) => s,
            None => return Err(crate::r_error("invalid PDF page size")),
        };
        let mut page = doc.start_page_with(settings);
        let mut surface = page.surface();
        // One root transform maps device pixels -> PDF points.
        surface.push_transform(&krilla::geom::Transform::from_scale(scale, scale));
        // Accessibility: when the scene is described, bracket all drawn content
        // with a tagged marker so it can be attached to a Figure (with Alt text)
        // in the structure tree below — a tagged PDF (WCAG 1.1.1). Absent => an
        // ordinary, untagged PDF (unchanged).
        let alt = if !self.a11y_desc.is_empty() {
            self.a11y_desc.as_str()
        } else {
            self.a11y_title.as_str()
        };
        // Per-mark tagging and a single whole-content span are mutually
        // exclusive: PDF does not allow one tagged content span inside another,
        // and krilla aborts rather than emitting an invalid stream.
        //
        // So when any node carries *meaningful* metadata, the marks own the
        // tagging and the root Figure is built from them. When none does — either
        // no metadata at all, or only decorative nodes (artifacts) — the whole page
        // is one Figure and the marks are its visual content. A decorative node
        // must not count here: an all-decorative chart (every mark tagged
        // `role = "presentation"`) is exactly the one-Figure case, not a per-mark
        // one. This keeps every existing metadata-free scene byte-for-byte
        // unchanged.
        let per_mark = self
            .meta
            .iter()
            .any(|m| !m.is_empty() && !crate::render::is_decorative(m));
        let tag_id = if alt.is_empty() || per_mark {
            None
        } else {
            Some(surface.start_tagged(krilla::tagging::ContentTag::Other))
        };
        // The walk is guarded against the geometry krilla cannot take (see
        // `render::pdf::drawable`), but a panic inside krilla must still never
        // reach the `Surface` / `Page` destructors: they assert that every push
        // was popped, and a panic in a destructor while unwinding aborts the R
        // process. So catch it here, leak the half-built page rather
        // than run those destructors, and keep unwinding with a clear message:
        // the extendr wrapper of every PDF entry point catches it and raises an
        // ordinary R error, after the Rust frames between have been dropped
        // normally (no longjmp over them).
        let drawn = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
            let mut b = PdfBackend::new(&mut surface, scale, self.w_px, self.h_px);
            // With the whole-content span open, per-node tagging stands down (no
            // nested spans); the decorative marks draw as the figure's content.
            b.set_outer_tagged(tag_id.is_some());
            b.fill_background(self.w_px, self.h_px, self.bg);
            let w = self.render_to(&mut b);
            (w, b.take_tagged())
        }));
        let (warnings, marks) = match drawn {
            Ok(v) => v,
            Err(payload) => {
                std::mem::forget(surface);
                std::mem::forget(page);
                std::panic::resume_unwind(Box::new(format!(
                    "PDF rendering failed: {}",
                    crate::render::panic_message(payload.as_ref())
                )));
            }
        };
        if tag_id.is_some() {
            surface.end_tagged();
        }
        surface.pop();
        surface.finish();
        page.finish();
        // Build the structure tree.
        //
        // Two levels: the figure as a whole (carrying the scene's `vl_describe()`
        // text), and one entry per named/roled mark inside it. Draw order IS
        // reading order for a graphic -- it is the order the author put the
        // marks in -- so the children go in unchanged.
        //
        // A scene with neither a description nor any marked-up node gets no tree
        // at all, and its PDF is byte-for-byte what it was before tagging
        // existed.
        let group = if tag_id.is_some() || !marks.is_empty() {
            let root_alt = if alt.is_empty() { "figure" } else { alt };
            let mut figure = krilla::tagging::TagGroup::new(krilla::tagging::Tag::Figure(Some(
                root_alt.to_string(),
            )));
            if let Some(id) = tag_id {
                figure.push(id);
            }
            for (id, meta) in marks {
                let mut g = krilla::tagging::TagGroup::new(crate::render::pdf_tag(&meta));
                g.push(id);
                figure.push(g);
            }
            Some(figure)
        } else {
            None
        };
        Ok((warnings, group))
    }
}

impl Scene {
    /// Append a primitive to the current draw target: the mask being filled (if
    /// any), else the drawn scene. Tagged with the current viewport.
    fn emit_node(&mut self, node: Node) {
        *self.raster_cache.get_mut() = None;
        *self.geom_cache.get_mut() = None;
        *self.spatial_cache.get_mut() = None;
        let vp = self.current;
        match self.mask_target.last() {
            Some(&mi) => self.masks[mi].nodes.push((vp, node)),
            None => {
                self.nodes.push((vp, node));
                self.meta.push(self.cur_meta.clone());
            }
        }
    }
}

//! The DrawingML backend: a scene as editable PowerPoint shapes.
//!
//! The output is one `<p:grpSp>` holding a `p:sp` per path (`a:custGeom`), a
//! text box per label, a `p:pic` per raster and a nested `p:grpSp` per panel,
//! which officer's `ph_with()` or the standalone `.pptx` writer places on a
//! slide. Point marks are the exception: a layer of them is merged into a few
//! multi-path shapes (see `DmlBackend::flush_points`).
//!
//! DrawingML's `a:xfrm` carries only an offset, an extent, a rotation and flips:
//! there is no general affine transform. So, as the SVG backend does for solid
//! fills, every path is baked into slide coordinates (EMU, 914400 per inch) and
//! written relative to its own bounding box: `a:off`/`a:ext` are the box, and the
//! `a:path` coordinate space is the box size, so one path unit is one EMU.
//!
//! Text is native (an editable `a:t` run in a box sized to vellum's measured
//! extents, aligned from `hjust`/`vjust` so a substituted font grows away from
//! the anchor). A `vl_md()` label writes one run per styled span. Labels text
//! runs cannot express -- `vl_tex()` labels and math in `vl_md()`, halos, text set on
//! a path -- become glyph outlines, as in SVG.

use super::*;
use crate::font::font_family_name;

mod geom;
mod group;
mod media;
mod shape;
#[cfg(test)]
mod tests;
mod text;

use geom::*;
pub(super) use media::fnv64;
use media::*;
pub use media::{resolve_media, write_media_files};
use shape::*;

/// EMU per inch: DrawingML's length unit.
pub const EMU_PER_INCH: f64 = 914_400.0;

/// Marks a media reference in the fragment until the caller decides what it
/// resolves to (a file path for officer, a relationship id for a package).
/// R strings cannot hold NUL, so no label or name contains it.
pub(crate) const MEDIA_TOKEN: char = '\0';

/// The namespaces a stand-alone fragment declares on its root group.
pub(crate) const DML_NS: &str =
    "xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" \
     xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" \
     xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\"";

/// `RRGGBB` for an sRGB colour.
fn hex(c: Rgba) -> String {
    format!("{:02X}{:02X}{:02X}", c.r, c.g, c.b)
}

/// `<a:srgbClr>` with an `a:alpha` child when the colour is translucent.
/// `mul` scales the alpha (group opacity folded into a lone child).
fn srgb(c: Rgba, mul: f32) -> String {
    let a = (c.a as f64 / 255.0) * mul as f64;
    if a >= 1.0 {
        format!("<a:srgbClr val=\"{}\"/>", hex(c))
    } else {
        format!(
            "<a:srgbClr val=\"{}\"><a:alpha val=\"{}\"/></a:srgbClr>",
            hex(c),
            (a.max(0.0) * 100_000.0).round() as i64
        )
    }
}

fn solid_fill(c: Rgba, mul: f32) -> String {
    format!("<a:solidFill>{}</a:solidFill>", srgb(c, mul))
}

/// The most point marks merged into one shape: enough that a large layer
/// becomes a few dozen shapes, few enough that each stays quick to select,
/// edit and draw in applications that redraw a shape whole.
const MAX_MARKS: usize = 1000;

/// The largest device-px coordinate written: far inside DrawingML's
/// coordinate range (about 2.7e13 EMU) at any resolution, and far enough off
/// the page that clamping a long line's end leaves its visible part straight.
const MAX_PX: f64 = 1.0e8;

fn clamp_px(v: f64) -> f64 {
    if v.is_nan() {
        0.0
    } else {
        v.clamp(-MAX_PX, MAX_PX)
    }
}

/// Escape text for DrawingML XML: drop the characters XML 1.0 cannot carry
/// (C0 controls other than tab, newline and carriage return, U+FFFE, U+FFFF),
/// then escape markup. A label holding a stray control character would
/// otherwise make the whole slide unreadable.
pub(crate) fn dml_escape(s: &str) -> String {
    let clean: String = s
        .chars()
        .filter(|&c| {
            !(c < ' ' && c != '\t' && c != '\n' && c != '\r') && c != '\u{FFFE}' && c != '\u{FFFF}'
        })
        .collect();
    xml_escape(&clean).into_owned()
}

/// Bounds in EMU (`[x0, y0, x1, y1]`).
type Bounds = [i64; 4];

fn union(a: Option<Bounds>, b: Bounds) -> Bounds {
    match a {
        None => b,
        Some(a) => [
            a[0].min(b[0]),
            a[1].min(b[1]),
            a[2].max(b[2]),
            a[3].max(b[3]),
        ],
    }
}

/// An open output frame: the root group or a panel group.
struct Frame {
    body: String,
    bbox: Option<Bounds>,
    name: String,
    /// The bounds of each shape written into this frame, nested groups'
    /// shapes included, so a group whose opacity could be folded into its
    /// children can check they do not overlap.
    items: Vec<Bounds>,
    /// Some shape in the frame overlaps itself (a fill under its own outline,
    /// glyphs that touch): folding an opacity into it would double it there.
    self_overlap: bool,
}

impl Frame {
    fn new(name: &str) -> Frame {
        Frame {
            body: String::new(),
            bbox: None,
            name: name.to_string(),
            items: Vec::new(),
            self_overlap: false,
        }
    }
}

/// What a `begin_group` turned into, so `end_group` can close it.
enum GroupKind {
    /// A plain compositing group means nothing in DrawingML: its children are
    /// written straight into the enclosing frame.
    Plain,
    /// The group that opened the active capture (see [`Capture`]).
    Capture,
    /// A group with only an opacity, nested in a shadow capture: its shapes
    /// get their own frame and the opacity is folded into them when it closes.
    Fold(f32),
}

/// A group DrawingML cannot express, being drawn through the raster backend.
///
/// An *exclusive* capture (a mask, a blend mode, a blur or shadow) takes every
/// draw until the group closes and becomes a picture of the region it covers.
/// A *shadow* capture is for group opacity alone: the shapes are written as
/// usual into their own frame while the capture draws them too, and when the
/// group closes, opacity over non-overlapping shapes is folded into their
/// colours (exactly what the group would composite to) and the capture is
/// thrown away; only when shapes overlap does the picture replace them.
struct Capture {
    /// Draws into the region the group can reach (see `region.rs`).
    rb: RegionBackend,
    /// Open groups inside the capture, the opening one included.
    depth: usize,
    exclusive: bool,
    /// For a blend mode: colour comes from the mirror, coverage from `rb`.
    blend: bool,
    alpha: f32,
    /// A shadow capture that met something folding cannot express.
    failed: bool,
    reason: &'static str,
}

/// The DrawingML backend. Coordinates are written in EMU, offset by
/// `(left, top)` so the fragment lands at its place on the slide.
pub struct DmlBackend {
    w: u32,
    h: u32,
    /// EMU per device px.
    k: f64,
    left: i64,
    top: i64,
    outline_text: bool,
    frames: Vec<Frame>,
    groups: Vec<GroupKind>,
    next_id: u32,
    /// Encoded PNGs in first-use order, referenced as `MEDIA_TOKEN k MEDIA_TOKEN`.
    media: Vec<Vec<u8>>,
    media_index: HashMap<u64, usize>,
    warnings: Vec<String>,
    /// Alt text for the root group (the scene's description, else its title).
    descr: String,
    /// Each viewport's clip region, resolved once (keyed like the SVG
    /// backend's `<clipPath>` cache, by the clip's viewport id).
    regions: HashMap<usize, Rc<Region>>,
    capture: Option<Capture>,
    /// The region the walk measured for the next compositing group, set just
    /// before its `begin_group`; `None` inside means the whole page.
    next_extent: Option<Option<RasterRegion>>,
    /// The most pixels a page-sized raster may have (`set_raster_cap`).
    raster_cap: u64,
    /// A raster was left out because the page is over `raster_cap`.
    raster_refused: bool,
    /// A full-page raster of everything drawn so far, kept only when the scene
    /// has a blend mode: a blended group's pixels depend on what lies beneath.
    mirror: Option<RasterBackend>,
    /// Point marks held back to be merged into a few shapes.
    points: Vec<PendingMark>,
    /// The next shapes paint a point marker: set by `begin_marker`, cleared
    /// when the walk moves to another element or node (`set_element_key`).
    marker_armed: bool,
    /// Inside a `draw_circles` batch.
    in_circles: bool,
}

/// A point mark's shape, held back so a layer of points can be written as a
/// few multi-path shapes instead of one `p:sp` per point.
struct PendingMark {
    name: String,
    paths: Vec<DevPath>,
    fill: String,
    ln: String,
    filled: bool,
    /// What the mark can paint, in device px: its geometry grown by the
    /// reach of its outline.
    reach: [f64; 4],
}

impl DmlBackend {
    /// A backend for a `w` x `h` px page at `dpi`, placed `(left, top)` EMU from
    /// the slide's top-left corner. `outline_text` writes every label as glyph
    /// outlines (pixel-faithful, not editable as text).
    pub fn new(
        w: u32,
        h: u32,
        dpi: f64,
        bg: Rgba,
        left: i64,
        top: i64,
        outline_text: bool,
    ) -> Self {
        let dpi = if dpi > 0.0 && dpi.is_finite() {
            dpi
        } else {
            96.0
        };
        let mut b = DmlBackend {
            w,
            h,
            k: EMU_PER_INCH / dpi,
            left,
            top,
            outline_text,
            frames: vec![Frame::new("vellum")],
            groups: Vec::new(),
            next_id: 2,
            media: Vec::new(),
            media_index: HashMap::new(),
            warnings: Vec::new(),
            descr: String::new(),
            regions: HashMap::new(),
            capture: None,
            next_extent: None,
            raster_cap: u64::MAX,
            raster_refused: false,
            mirror: None,
            points: Vec::new(),
            marker_armed: false,
            in_circles: false,
        };
        if bg.a > 0 {
            if let Some(p) = rect_path(0.0, 0.0, w as f64, h as f64) {
                let dp = DevPath::from_path(&p, Transform::identity());
                let fill = solid_fill(bg, 1.0);
                b.emit_geom("Background", &[dp], &fill, "", true, 0.0);
            }
        }
        b
    }

    /// Refuse page-sized rasters over `px` pixels: a raster under a clip a
    /// picture crop cannot express is drawn on a page-sized pixmap, and a
    /// failed allocation aborts R. A refused one is left out and reported by
    /// [`Self::raster_refused`], for the caller to raise an error.
    pub fn set_raster_cap(&mut self, px: u64) {
        self.raster_cap = px;
    }

    /// Whether a raster was left out for being over the cap.
    pub fn raster_refused(&self) -> bool {
        self.raster_refused
    }

    /// Record a degradation warning once.
    pub(super) fn warn(&mut self, msg: &str) {
        if !self.warnings.iter().any(|w| w == msg) {
            self.warnings.push(msg.to_string());
        }
    }

    fn id(&mut self) -> u32 {
        let id = self.next_id;
        self.next_id += 1;
        id
    }

    /// Device px to slide EMU. Coordinates are clamped to [`MAX_PX`], so a
    /// point far off the page (an unclipped mark at 1e12) cannot overflow
    /// DrawingML's coordinate range.
    fn ex(&self, x: f64) -> i64 {
        self.left + (clamp_px(x) * self.k).round() as i64
    }
    fn ey(&self, y: f64) -> i64 {
        self.top + (clamp_px(y) * self.k).round() as i64
    }
    /// A device-px length in EMU.
    fn len(&self, v: f64) -> i64 {
        (clamp_px(v) * self.k).round() as i64
    }

    /// Whether device-px bounds lie wholly outside the page grown by one page
    /// size on each side: such geometry cannot be seen and is dropped.
    fn off_page(&self, b: [f64; 4]) -> bool {
        let (w, h) = (self.w as f64, self.h as f64);
        !(b.iter().all(|v| v.is_finite() || v.is_nan()))
            || b[2] < -w
            || b[0] > 2.0 * w
            || b[3] < -h
            || b[1] > 2.0 * h
    }

    fn out(&mut self) -> &mut Frame {
        self.frames.last_mut().expect("root frame")
    }

    /// Append a finished element covering `b` to the current frame.
    fn push(&mut self, xml: &str, b: Bounds) {
        self.flush_points();
        let f = self.out();
        f.body.push_str(xml);
        f.bbox = Some(union(f.bbox, b));
        f.items.push(b);
    }

    /// Append a closed frame's output (`xml`, covering `b`) to the current
    /// frame, carrying its shapes' bounds and overlap flag up.
    fn splice(&mut self, xml: &str, b: Bounds, items: Vec<Bounds>, self_overlap: bool) {
        self.flush_points();
        let f = self.out();
        f.body.push_str(xml);
        f.bbox = Some(union(f.bbox, b));
        f.items.extend(items);
        f.self_overlap |= self_overlap;
    }

    /// The EMU box of device-px bounds (at least 1 EMU each way, so the path
    /// coordinate space never divides by zero).
    fn emu_box(&self, b: [f64; 4]) -> (i64, i64, i64, i64) {
        let (x0, y0) = (self.ex(b[0]), self.ey(b[1]));
        let (x1, y1) = (self.ex(b[2]), self.ey(b[3]));
        (x0, y0, (x1 - x0).max(1), (y1 - y0).max(1))
    }

    /// Pop the innermost frame into its parent: a named `p:grpSp`, or, when it
    /// holds a single element and `unwrap` is set, that element itself.
    fn close_frame(&mut self, unwrap: bool) {
        self.flush_points();
        let f = self.frames.pop().expect("frame");
        let Some(b) = f.bbox else { return };
        let single = f.body.matches("<p:cNvPr ").count() == 1;
        if unwrap && single {
            self.splice(&f.body, b, f.items, f.self_overlap);
            return;
        }
        let id = self.id();
        let xml = format!(
            "<p:grpSp><p:nvGrpSpPr><p:cNvPr id=\"{id}\" name=\"{name}\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>\
             <p:grpSpPr><a:xfrm><a:off x=\"{x}\" y=\"{y}\"/><a:ext cx=\"{w}\" cy=\"{h}\"/>\
             <a:chOff x=\"{x}\" y=\"{y}\"/><a:chExt cx=\"{w}\" cy=\"{h}\"/></a:xfrm></p:grpSpPr>{body}</p:grpSp>",
            name = dml_escape(&truncate(&f.name, 200)),
            x = b[0],
            y = b[1],
            w = (b[2] - b[0]).max(1),
            h = (b[3] - b[1]).max(1),
            body = f.body,
        );
        self.splice(&xml, b, f.items, f.self_overlap);
    }

    /// The finished fragment (one root `p:grpSp`), with media still tokenised,
    /// the encoded PNGs it references, and the degradation warnings.
    pub fn finish(mut self) -> (String, Vec<Vec<u8>>, Vec<String>) {
        self.flush_points();
        while self.frames.len() > 1 {
            self.close_frame(false);
        }
        let root = self.frames.pop().expect("root frame");
        let (w, h) = (
            self.len(self.w as f64).max(1),
            self.len(self.h as f64).max(1),
        );
        let (x, y) = (self.left, self.top);
        let xml = format!(
            "<p:grpSp {DML_NS}><p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"{name}\"{descr}/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>\
             <p:grpSpPr><a:xfrm><a:off x=\"{x}\" y=\"{y}\"/><a:ext cx=\"{w}\" cy=\"{h}\"/>\
             <a:chOff x=\"{x}\" y=\"{y}\"/><a:chExt cx=\"{w}\" cy=\"{h}\"/></a:xfrm></p:grpSpPr>{body}</p:grpSp>",
            name = dml_escape(&root.name),
            descr = if self.descr.is_empty() {
                String::new()
            } else {
                format!(" descr=\"{}\"", dml_escape(&self.descr))
            },
            body = root.body,
        );
        (xml, self.media, self.warnings)
    }

    /// Keep a raster mirror of the page (call before drawing, with the page
    /// background), so blended groups can be drawn over what lies beneath.
    pub fn enable_mirror(&mut self, bg: Rgba) {
        self.mirror = Some(RasterBackend::new(self.w, self.h, bg));
    }

    /// Name the root group after the scene's title and give it the scene's
    /// description (else its title) as alt text. officer renames the root to
    /// the placeholder label, but keeps the alt text.
    pub fn set_a11y(&mut self, title: &str, desc: &str) {
        if !title.is_empty() {
            self.frames[0].name = title.to_string();
        }
        self.descr = if desc.is_empty() { title } else { desc }.to_string();
    }
}

fn truncate(s: &str, n: usize) -> String {
    let s = s.replace('\n', " ");
    if s.chars().count() <= n {
        s
    } else {
        s.chars().take(n).collect::<String>() + "..."
    }
}

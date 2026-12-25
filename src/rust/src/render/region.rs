//! Rasters of part of a page.
//!
//! The PowerPoint writer draws what DrawingML cannot express (a mask, a blend
//! mode, group opacity over overlapping shapes) through the raster backend and
//! places the result as a picture. Such a group usually covers a small part of
//! the page, so it is drawn into a raster of just the region it can reach:
//! [`ExtentBackend`] measures that region from the group's content before
//! anything is allocated, and [`RegionBackend`] draws into it.
//!
//! A region raster holds the pixels of the matching part of a page-sized
//! one, to within rounding. Its drawing is the page's shifted by a whole
//! number of pixels, and the measured region contains every pixel the content
//! can touch, so nothing falls outside it. tiny-skia computes coverage from
//! `f32` coordinates relative to the raster, so the shifted coordinates can
//! round differently in their last bit, and an edge that lands on a coverage
//! step can move by one: a few edge pixels may differ by one anti-aliasing
//! step (16/255 in a channel), and no more. That is accepted for the memory
//! and time a page-sized raster per group costs.
//!
//! The region is not cut to the content's clip. A path crossing the edge of
//! the raster is cut there by tiny-skia's edge clipper, whose arithmetic
//! depends on where that edge lies; a region cut to the clip puts edges
//! through shapes the page raster does not cut, and moves their border pixels
//! by up to a quarter of full coverage. Unclipped, a shape crosses the
//! region's edge only where it also crosses the page's.
//!
//! Groups with a blur or a shadow are measured as the whole page: a blur
//! clamps at the raster's edges and caps its radius by the raster's size, so
//! a smaller raster would blur differently.

use super::raster::{pen_reach, skia_stroke};
use super::*;

/// A rectangle of device pixels: its top-left corner and size.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct RasterRegion {
    pub x: i32,
    pub y: i32,
    pub w: u32,
    pub h: u32,
}

impl RasterRegion {
    /// The whole `w` x `h` page.
    pub fn page(w: u32, h: u32) -> Self {
        RasterRegion { x: 0, y: 0, w, h }
    }

    /// The pixels a device-px box `[x0, y0, x1, y1]` touches, within the
    /// `w` x `h` page. An empty or missing box is one pixel at the corner,
    /// since a raster cannot be empty.
    pub fn covering(b: Option<[f64; 4]>, w: u32, h: u32) -> Self {
        let clamp = |v: f64, hi: u32| -> i64 {
            if v.is_nan() {
                0
            } else {
                v.clamp(0.0, hi as f64) as i64
            }
        };
        if let Some(b) = b {
            let (x0, y0) = (clamp(b[0].floor(), w), clamp(b[1].floor(), h));
            let (x1, y1) = (clamp(b[2].ceil(), w), clamp(b[3].ceil(), h));
            if x1 > x0 && y1 > y0 {
                return RasterRegion {
                    x: x0 as i32,
                    y: y0 as i32,
                    w: (x1 - x0) as u32,
                    h: (y1 - y0) as u32,
                };
            }
        }
        RasterRegion {
            x: 0,
            y: 0,
            w: 1,
            h: 1,
        }
    }

    fn is_origin(&self) -> bool {
        self.x == 0 && self.y == 0
    }
}

/// Copy a region-sized mask into a transparent `w` x `h` page-sized one. Where
/// the region ends the group's content is transparent too, so the mask's
/// value there does not matter.
pub fn mask_to_page(m: MaskLayer, region: RasterRegion, w: u32, h: u32) -> MaskLayer {
    if region == RasterRegion::page(w, h) {
        return m;
    }
    let mut page = Pixmap::new(w.max(1), h.max(1)).expect("non-zero mask dimensions");
    page.draw_pixmap(
        region.x,
        region.y,
        m.pixmap.as_ref(),
        &tiny_skia::PixmapPaint {
            blend_mode: tiny_skia::BlendMode::Source,
            ..Default::default()
        },
        Transform::identity(),
        None,
    );
    MaskLayer {
        pixmap: page,
        kind: m.kind,
    }
}

/// The raster backend drawing into a [`RasterRegion`] of the page: every transform
/// and clip is moved by the region's offset, so the pixels land where they
/// would on the page, less the offset (to within one anti-aliasing step; see
/// the module notes).
pub struct RegionBackend {
    rb: RasterBackend,
    region: RasterRegion,
    /// Each clip moved by the offset, by clip id.
    clips: HashMap<usize, Vec<ClipShape>>,
}

impl RegionBackend {
    pub fn new(region: RasterRegion, bg: Rgba) -> Self {
        RegionBackend {
            rb: RasterBackend::new(region.w, region.h, bg),
            region,
            clips: HashMap::new(),
        }
    }

    pub fn region(&self) -> RasterRegion {
        self.region
    }

    pub fn into_pixmap(self) -> Pixmap {
        self.rb.into_pixmap()
    }

    fn shift(&self, t: Transform) -> Transform {
        if self.region.is_origin() {
            t
        } else {
            t.post_translate(-(self.region.x as f32), -(self.region.y as f32))
        }
    }

    /// Run `f` on the inner backend with `clip` moved by the offset.
    fn with_clip<R>(&mut self, clip: &Clip, f: impl FnOnce(&mut RasterBackend, &Clip) -> R) -> R {
        if self.region.is_origin() || clip.shapes.is_empty() {
            return f(&mut self.rb, clip);
        }
        let (dx, dy) = (-(self.region.x as f32), -(self.region.y as f32));
        let shapes = self.clips.entry(clip.id).or_insert_with(|| {
            clip.shapes
                .iter()
                .map(|s| match s {
                    ClipShape::Rect { w, h, transform } => ClipShape::Rect {
                        w: *w,
                        h: *h,
                        transform: transform.post_translate(dx, dy),
                    },
                    ClipShape::Path {
                        path,
                        evenodd,
                        transform,
                    } => ClipShape::Path {
                        path: path.clone(),
                        evenodd: *evenodd,
                        transform: transform.post_translate(dx, dy),
                    },
                })
                .collect()
        });
        let moved = Clip {
            id: clip.id,
            shapes,
        };
        f(&mut self.rb, &moved)
    }
}

impl RenderBackend for RegionBackend {
    fn set_antialias(&mut self, on: bool) {
        self.rb.set_antialias(on);
    }

    fn far_window(&self, transform: Transform) -> FarWin {
        self.rb.far_window(self.shift(transform))
    }

    fn fill_path(
        &mut self,
        path: &Path,
        transform: Transform,
        paint: &ResolvedPaint,
        rule: FillRule,
        clip: &Clip,
    ) {
        let t = self.shift(transform);
        self.with_clip(clip, |rb, c| rb.fill_path(path, t, paint, rule, c));
    }

    fn stroke_path(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        let t = self.shift(transform);
        self.with_clip(clip, |rb, c| rb.stroke_path(path, t, color, stroke, c));
    }

    fn stroke_lines(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        let t = self.shift(transform);
        self.with_clip(clip, |rb, c| rb.stroke_lines(path, t, color, stroke, c));
    }

    fn draw_text(&mut self, run: &TextRun, transform: Transform, clip: &Clip) {
        let t = self.shift(transform);
        self.with_clip(clip, |rb, c| rb.draw_text(run, t, c));
    }

    fn begin_group(
        &mut self,
        mask: Option<MaskLayer>,
        alpha: f32,
        blend: BlendKind,
        effect: GroupEffect,
    ) {
        self.rb.begin_group(mask, alpha, blend, effect);
    }

    fn end_group(&mut self) {
        self.rb.end_group();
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
        let t = self.shift(transform);
        self.with_clip(clip, |rb, c| {
            rb.draw_image(rgba, iw, ih, x, y, w, h, interpolate, t, c)
        });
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
        keys: &[String],
    ) {
        let t = self.shift(transform);
        self.with_clip(clip, |rb, c| {
            rb.draw_circles(cx, cy, r, fill, stroke, t, c, keys)
        });
    }

    fn wants_styled_circles(&self, n: usize) -> bool {
        self.rb.wants_styled_circles(n)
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
        let t = self.shift(transform);
        self.with_clip(clip, |rb, c| {
            rb.draw_styled_circles(cx, cy, r, fill, stroke, style, t, c)
        })
    }
}

/// A box `[x0, y0, x1, y1]` in device px.
type Bounds = [f64; 4];

fn union(a: Option<Bounds>, b: Bounds) -> Option<Bounds> {
    Some(match a {
        None => b,
        Some(a) => [
            a[0].min(b[0]),
            a[1].min(b[1]),
            a[2].max(b[2]),
            a[3].max(b[3]),
        ],
    })
}

fn grow(b: Bounds, by: f64) -> Bounds {
    [b[0] - by, b[1] - by, b[2] + by, b[3] + by]
}

/// The device box of the local rectangle `(x0, y0)`-`(x1, y1)` under `t`.
fn mapped(x0: f64, y0: f64, x1: f64, y1: f64, t: &Transform) -> Bounds {
    let (a, b, c, d, e, f) = (
        t.sx as f64,
        t.ky as f64,
        t.kx as f64,
        t.sy as f64,
        t.tx as f64,
        t.ty as f64,
    );
    let mut out = [
        f64::INFINITY,
        f64::INFINITY,
        f64::NEG_INFINITY,
        f64::NEG_INFINITY,
    ];
    for (x, y) in [(x0, y0), (x1, y0), (x1, y1), (x0, y1)] {
        let (px, py) = (a * x + c * y + e, b * x + d * y + f);
        out = [
            out[0].min(px),
            out[1].min(py),
            out[2].max(px),
            out[3].max(py),
        ];
    }
    out
}

fn path_box(path: &Path, t: &Transform) -> Bounds {
    let r = path.bounds();
    mapped(
        r.left() as f64,
        r.top() as f64,
        r.right() as f64,
        r.bottom() as f64,
        t,
    )
}

/// The pixels a run of draws can touch, measured without drawing: every
/// primitive's device box, grown by its pen's reach and a margin for
/// anti-aliasing. Clips are left out (see the module notes). A group with a
/// blur or shadow makes the extent the whole page.
pub struct ExtentBackend {
    bounds: Option<Bounds>,
    whole_page: bool,
}

/// Anti-aliasing reaches a pixel past an edge; two leaves room for rounding.
const AA_MARGIN: f64 = 2.0;

impl ExtentBackend {
    pub fn new() -> Self {
        ExtentBackend {
            bounds: None,
            whole_page: false,
        }
    }

    /// The region of the `w` x `h` page the draws can touch, or `None` when
    /// it must be the whole page.
    pub fn region(&self, w: u32, h: u32) -> Option<RasterRegion> {
        if self.whole_page {
            None
        } else {
            Some(RasterRegion::covering(self.bounds, w, h))
        }
    }

    fn add(&mut self, b: Bounds) {
        if b.iter().any(|v| v.is_nan()) {
            self.whole_page = true;
            return;
        }
        if b[2] > b[0] && b[3] > b[1] {
            self.bounds = union(self.bounds, b);
        }
    }
}

impl RenderBackend for ExtentBackend {
    fn paints_masks(&self) -> bool {
        false
    }

    fn fill_path(
        &mut self,
        path: &Path,
        transform: Transform,
        _paint: &ResolvedPaint,
        _rule: FillRule,
        _clip: &Clip,
    ) {
        self.add(grow(path_box(path, &transform), AA_MARGIN));
    }

    fn stroke_path(
        &mut self,
        path: &Path,
        transform: Transform,
        _color: Rgba,
        stroke: &StrokeStyle,
        _clip: &Clip,
    ) {
        if stroke.width <= 0.0 {
            return;
        }
        let reach = pen_reach(&skia_stroke(stroke), &transform);
        // A crisp stroke is moved up to half a pixel onto the grid.
        self.add(grow(path_box(path, &transform), reach + 1.0));
    }

    fn draw_text(&mut self, run: &TextRun, transform: Transform, _clip: &Clip) {
        let base = if run.rot != 0.0 {
            transform.pre_concat(rotation_about(run.rot, run.ax, run.ay))
        } else {
            transform
        };
        let halo = run.halo.map(|(_, hw)| {
            let pen = tiny_skia::Stroke {
                width: (hw * 2.0) as f32,
                line_join: tiny_skia::LineJoin::Round,
                line_cap: tiny_skia::LineCap::Round,
                ..Default::default()
            };
            pen_reach(&pen, &base)
        });
        let margin = AA_MARGIN.max(halo.unwrap_or(0.0));
        let n = run
            .gid
            .len()
            .min(run.gx.len())
            .min(run.gy.len())
            .min(run.gsize.len())
            .min(run.gpath.len())
            .min(run.gface.len());
        for i in 0..n {
            let Some(outline) =
                glyph_outline_cached(&run.gpath[i], run.gface[i], run.gid[i], run.gsize[i] as f32)
            else {
                continue;
            };
            let ox = run.ax + run.gx[i] - run.hjust * run.w;
            let oy = run.ay - (run.gy[i] - run.vjust * run.h);
            let place = Transform::from_row(1.0, 0.0, 0.0, -1.0, ox as f32, oy as f32);
            // A glyph sprite is placed at a quantised sub-pixel phase, within
            // a pixel of the outline.
            let b = path_box(outline.as_ref(), &base.pre_concat(place));
            self.add(grow(b, margin + 1.0));
        }
        for r in run.rules {
            if let Some(p) = text_rule_path(run, r) {
                self.add(grow(path_box(&p, &base), margin));
            }
        }
    }

    fn begin_group(
        &mut self,
        _mask: Option<MaskLayer>,
        _alpha: f32,
        _blend: BlendKind,
        effect: GroupEffect,
    ) {
        if !effect.is_none() {
            self.whole_page = true;
        }
    }

    fn end_group(&mut self) {}

    fn draw_image(
        &mut self,
        _rgba: &[u8],
        _iw: u32,
        _ih: u32,
        x: f64,
        y: f64,
        w: f64,
        h: f64,
        _interpolate: bool,
        transform: Transform,
        _clip: &Clip,
    ) {
        let (x0, x1) = (x - w / 2.0, x + w / 2.0);
        let (y0, y1) = (y - h / 2.0, y + h / 2.0);
        let b = mapped(x0.min(x1), y0.min(y1), x0.max(x1), y0.max(y1), &transform);
        self.add(grow(b, AA_MARGIN));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn no_clip() -> Clip<'static> {
        Clip { id: 0, shapes: &[] }
    }

    fn red() -> ResolvedPaint {
        ResolvedPaint::Solid(Rgba {
            r: 255,
            g: 0,
            b: 0,
            a: 255,
        })
    }

    const CLEAR: Rgba = Rgba {
        r: 0,
        g: 0,
        b: 0,
        a: 0,
    };

    fn stroke(width: f32) -> StrokeStyle {
        StrokeStyle {
            width,
            dash: Vec::new(),
            phase: 0.0,
            cap: LineCap::Square,
            join: LineJoin::Mitre,
            miter: 10.0,
            crisp: false,
            paint: None,
        }
    }

    /// Draw `draw` on a page-sized raster and on the region `ExtentBackend`
    /// measures for it, and compare: outside the region the page is clear,
    /// and inside it the two differ by at most one anti-aliasing step in at
    /// most `max_off` pixels. Returns the region.
    fn compare(w: u32, h: u32, max_off: usize, draw: impl Fn(&mut dyn Draw)) -> RasterRegion {
        let mut page = RasterBackend::new(w, h, CLEAR);
        draw(&mut page);
        let mut ext = ExtentBackend::new();
        draw(&mut ext);
        let region = ext.region(w, h).unwrap();
        let mut part = RegionBackend::new(region, CLEAR);
        draw(&mut part);
        let (page, part) = (page.into_pixmap(), part.into_pixmap());
        let mut off = 0;
        for y in 0..h as i32 {
            for x in 0..w as i32 {
                let p = page.pixel(x as u32, y as u32).unwrap();
                let (rx, ry) = (x - region.x, y - region.y);
                if rx < 0 || ry < 0 || rx >= region.w as i32 || ry >= region.h as i32 {
                    assert_eq!(p.alpha(), 0, "page pixel ({x}, {y}) outside the region");
                    continue;
                }
                let q = part.pixel(rx as u32, ry as u32).unwrap();
                let d = [
                    p.red().abs_diff(q.red()),
                    p.green().abs_diff(q.green()),
                    p.blue().abs_diff(q.blue()),
                    p.alpha().abs_diff(q.alpha()),
                ];
                let worst = *d.iter().max().unwrap();
                assert!(worst <= 16, "pixel ({x}, {y}) differs by {worst}");
                off += (worst > 0) as usize;
            }
        }
        assert!(off <= max_off, "{off} pixels differ");
        region
    }

    /// The drawing calls the comparisons use, callable on any backend.
    trait Draw {
        fn fill(&mut self, path: &Path, t: Transform, paint: &ResolvedPaint, clip: &Clip);
        fn line(&mut self, path: &Path, t: Transform, st: &StrokeStyle);
        fn group(&mut self, mask: Option<MaskLayer>, alpha: f32);
        fn end(&mut self);
    }

    impl<B: RenderBackend> Draw for B {
        fn fill(&mut self, path: &Path, t: Transform, paint: &ResolvedPaint, clip: &Clip) {
            self.fill_path(path, t, paint, FillRule::Winding, clip);
        }
        fn line(&mut self, path: &Path, t: Transform, st: &StrokeStyle) {
            self.stroke_path(
                path,
                t,
                Rgba {
                    r: 0,
                    g: 0,
                    b: 0,
                    a: 255,
                },
                st,
                &no_clip(),
            );
        }
        fn group(&mut self, mask: Option<MaskLayer>, alpha: f32) {
            self.begin_group(mask, alpha, BlendKind::Normal, GroupEffect::default());
        }
        fn end(&mut self) {
            self.end_group();
        }
    }

    fn circle(cx: f32, cy: f32, r: f32) -> Path {
        let mut pb = PathBuilder::new();
        pb.push_circle(cx, cy, r);
        pb.finish().unwrap()
    }

    #[test]
    fn a_region_holds_the_pages_pixels() {
        let path = rect_path(30.3, 20.7, 15.2, 9.9).unwrap();
        let t = Transform::from_row(1.0, 0.0, 0.2, 1.0, 3.25, 1.5);
        let region = compare(100, 60, 4, |b| b.fill(&path, t, &red(), &no_clip()));
        assert!(region.w < 40 && region.h < 30);
    }

    #[test]
    fn curves_strokes_and_gradients_match_the_page_within_one_step() {
        let disc = circle(120.37, 80.61, 31.3);
        let zigzag = {
            let mut pb = PathBuilder::new();
            pb.move_to(60.2, 150.7);
            pb.line_to(90.9, 120.1);
            pb.line_to(121.3, 151.4);
            pb.line_to(150.6, 119.8);
            pb.finish().unwrap()
        };
        let grad = ResolvedPaint::Linear {
            x1: 90.0,
            y1: 50.0,
            x2: 150.0,
            y2: 110.0,
            stops: vec![
                Stop {
                    offset: 0.0,
                    color: Rgba {
                        r: 255,
                        g: 0,
                        b: 0,
                        a: 255,
                    },
                },
                Stop {
                    offset: 1.0,
                    color: Rgba {
                        r: 0,
                        g: 0,
                        b: 255,
                        a: 128,
                    },
                },
            ],
            extend: Extend::Pad,
        };
        let rot = Transform::from_rotate_at(17.0, 120.0, 100.0);
        let region = compare(320, 240, 40, |b| {
            b.fill(&disc, rot, &grad, &no_clip());
            b.line(&zigzag, rot, &stroke(7.3));
        });
        assert!(region.w < 200 && region.h < 200);
    }

    #[test]
    fn a_clip_masks_and_nested_opacity_match_the_page_within_one_step() {
        let shapes = [ClipShape::Path {
            path: circle(160.0, 120.0, 40.5),
            evenodd: false,
            transform: Transform::identity(),
        }];
        let clip = Clip {
            id: 7,
            shapes: &shapes,
        };
        let a = circle(150.3, 110.2, 30.1);
        let c = circle(175.8, 128.9, 30.1);
        let mask_at = |region: RasterRegion| {
            let mut mb = RegionBackend::new(region, CLEAR);
            mb.fill_path(
                &rect_path(140.4, 95.2, 50.0, 50.0).unwrap(),
                Transform::identity(),
                &red(),
                FillRule::Winding,
                &no_clip(),
            );
            MaskLayer {
                pixmap: mb.into_pixmap(),
                kind: MaskKind::Alpha,
            }
        };
        // The mask is drawn at the region of the raster it modulates, as the
        // walk draws it; measure that region first.
        let mut ext = ExtentBackend::new();
        ext.fill(&a, Transform::identity(), &red(), &clip);
        ext.fill(&c, Transform::identity(), &red(), &clip);
        let region = ext.region(320, 240).unwrap();
        let page = RasterRegion::page(320, 240);
        let mut whole = RasterBackend::new(320, 240, CLEAR);
        let mut part = RegionBackend::new(region, CLEAR);
        let paint = |b: &mut dyn Draw, m: MaskLayer| {
            b.group(Some(m), 1.0);
            b.group(None, 0.5);
            b.fill(&a, Transform::identity(), &red(), &clip);
            b.fill(&c, Transform::identity(), &red(), &clip);
            b.end();
            b.end();
        };
        paint(&mut whole, mask_at(page));
        paint(&mut part, mask_at(region));
        let (whole, part) = (whole.into_pixmap(), part.into_pixmap());
        let mut off = 0;
        for y in 0..240 {
            for x in 0..320 {
                let p = whole.pixel(x as u32, y as u32).unwrap();
                let (rx, ry) = (x - region.x, y - region.y);
                if rx < 0 || ry < 0 || rx >= region.w as i32 || ry >= region.h as i32 {
                    assert_eq!(p.alpha(), 0);
                    continue;
                }
                let q = part.pixel(rx as u32, ry as u32).unwrap();
                let worst = p.alpha().abs_diff(q.alpha()).max(p.red().abs_diff(q.red()));
                assert!(worst <= 16, "pixel ({x}, {y}) differs by {worst}");
                off += (worst > 0) as usize;
            }
        }
        assert!(off <= 20, "{off} pixels differ");
    }

    #[test]
    fn an_effect_measures_the_whole_page() {
        let mut ext = ExtentBackend::new();
        ext.begin_group(
            None,
            1.0,
            BlendKind::Normal,
            GroupEffect {
                blur: Some(2.0),
                shadow: None,
            },
        );
        assert_eq!(ext.region(10, 10), None);
    }

    #[test]
    fn nothing_drawn_is_one_pixel() {
        assert_eq!(
            ExtentBackend::new().region(10, 10),
            Some(RasterRegion {
                x: 0,
                y: 0,
                w: 1,
                h: 1
            })
        );
    }
}

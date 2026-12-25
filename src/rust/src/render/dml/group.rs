//! The `RenderBackend` impl: each draw goes to the vector writer or to the
//! raster capture of a group DrawingML cannot express, and closing groups
//! fold their opacity into their shapes where that is exact.

use super::*;

/// Mirror a call to the page raster, if kept, then route it to the active
/// capture (returning) or fall through to the vector writer.
macro_rules! route {
    ($self:ident, $call:ident ( $($arg:expr),* )) => {
        if let Some(m) = $self.mirror.as_mut() {
            m.$call($($arg),*);
        }
        if let Some(c) = $self.capture.as_mut() {
            c.rb.$call($($arg),*);
            if c.exclusive {
                return;
            }
        }
    };
}

pub(super) fn copy_mask(m: &Option<MaskLayer>) -> Option<MaskLayer> {
    m.as_ref().map(|m| MaskLayer {
        pixmap: m.pixmap.clone(),
        kind: m.kind,
    })
}

impl RenderBackend for DmlBackend {
    fn far_window(&self, transform: Transform) -> FarWin {
        let (w, h) = (self.w, self.h);
        FarWin::for_page(transform, w, h)
    }
    /// A `push_circle` path becomes a preset ellipse (`is_ellipse`).
    fn exact_circles(&self) -> bool {
        true
    }
    /// A group that opens a capture is drawn on a raster of its region, so
    /// the walk measures it; inside a capture every group shares the
    /// capture's raster and needs no measuring.
    fn wants_group_extent(&self) -> bool {
        self.capture.is_none()
    }
    /// Hold the measured region for the `begin_group` that follows.
    fn set_group_extent(&mut self, region: Option<RasterRegion>) {
        self.next_extent = Some(region);
    }
    /// Inside a capture a mask is drawn at the capture's region; a group that
    /// opens a capture draws its mask at the region just measured for it.
    fn mask_region(&self) -> Option<RasterRegion> {
        match (&self.capture, self.next_extent) {
            (Some(c), _) => Some(c.rb.region()),
            (None, Some(r)) => Some(r.unwrap_or(RasterRegion::page(self.w, self.h))),
            (None, None) => None,
        }
    }
    /// The vector shapes leave anti-aliasing to the viewer, but the page
    /// mirror and an open capture rasterise, and must draw the node as the
    /// raster backend would.
    fn set_antialias(&mut self, on: bool) {
        if let Some(m) = self.mirror.as_mut() {
            m.set_antialias(on);
        }
        if let Some(c) = self.capture.as_mut() {
            c.rb.set_antialias(on);
        }
    }
    fn fill_path(
        &mut self,
        path: &Path,
        transform: Transform,
        paint: &ResolvedPaint,
        rule: FillRule,
        clip: &Clip,
    ) {
        route!(self, fill_path(path, transform, paint, rule, clip));
        self.vec_fill(path, transform, paint, rule, clip);
    }

    fn stroke_path(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        route!(self, stroke_path(path, transform, color, stroke, clip));
        self.vec_stroke(path, transform, color, stroke, clip);
    }

    #[allow(clippy::too_many_arguments)]
    fn fill_and_stroke_path(
        &mut self,
        path: &Path,
        transform: Transform,
        paint: &ResolvedPaint,
        rule: FillRule,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        route!(
            self,
            fill_and_stroke_path(path, transform, paint, rule, color, stroke, clip)
        );
        self.vec_fill_stroke(path, transform, paint, rule, color, stroke, clip);
    }

    fn draw_text(&mut self, run: &TextRun, transform: Transform, clip: &Clip) {
        self.flush_points();
        route!(self, draw_text(run, transform, clip));
        self.vec_text(run, transform, clip);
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
        self.flush_points();
        route!(
            self,
            draw_image(rgba, iw, ih, x, y, w, h, interpolate, transform, clip)
        );
        self.vec_image(rgba, iw, ih, x, y, w, h, interpolate, transform, clip);
    }

    fn begin_group(
        &mut self,
        mask: Option<MaskLayer>,
        alpha: f32,
        blend: BlendKind,
        effect: GroupEffect,
    ) {
        self.flush_points();
        let extent = self.next_extent.take();
        // The mask was drawn at the region of the raster it modulates; the
        // page mirror needs it at page size.
        let mask_at = match &self.capture {
            Some(c) => Some(c.rb.region()),
            None => extent.map(|r| r.unwrap_or(RasterRegion::page(self.w, self.h))),
        };
        if let Some(m) = self.mirror.as_mut() {
            let page_mask = match (copy_mask(&mask), mask_at) {
                (Some(ml), Some(r)) => Some(mask_to_page(ml, r, self.w, self.h)),
                (ml, _) => ml,
            };
            m.begin_group(page_mask, alpha, blend, effect);
        }
        let plain =
            mask.is_none() && alpha >= 1.0 && blend == BlendKind::Normal && effect.is_none();
        let opacity_only =
            mask.is_none() && blend == BlendKind::Normal && effect.is_none() && alpha < 1.0;
        if let Some(c) = self.capture.as_mut() {
            c.depth += 1;
            let shadow = !c.exclusive;
            if shadow && !plain && !opacity_only && !c.failed {
                // Folding stops here; say why the region became a picture.
                c.failed = true;
                c.reason = group_reason(mask.is_some(), blend, effect);
            }
            c.rb.begin_group(mask, alpha, blend, effect);
            if shadow && opacity_only {
                self.frames.push(Frame::new("Group"));
                self.groups.push(GroupKind::Fold(alpha));
            } else {
                self.groups.push(GroupKind::Plain);
            }
            return;
        }
        if plain {
            self.groups.push(GroupKind::Plain);
            return;
        }
        let reason = group_reason(mask.is_some(), blend, effect);
        let exclusive = mask.is_some() || blend != BlendKind::Normal || !effect.is_none();
        let is_blend = blend != BlendKind::Normal && self.mirror.is_some();
        let region = extent
            .flatten()
            .unwrap_or(RasterRegion::page(self.w, self.h));
        let mut rb = RegionBackend::new(
            region,
            Rgba {
                r: 0,
                g: 0,
                b: 0,
                a: 0,
            },
        );
        // For a blend, the capture only measures coverage: composite normally.
        let cap_blend = if is_blend { BlendKind::Normal } else { blend };
        rb.begin_group(mask, alpha, cap_blend, effect);
        if !exclusive {
            self.frames.push(Frame::new("Group"));
        }
        self.capture = Some(Capture {
            rb,
            depth: 1,
            exclusive,
            blend: is_blend,
            alpha,
            failed: false,
            reason,
        });
        self.groups.push(GroupKind::Capture);
    }

    fn end_group(&mut self) {
        self.flush_points();
        if let Some(m) = self.mirror.as_mut() {
            m.end_group();
        }
        let kind = self.groups.pop();
        let Some(c) = self.capture.as_mut() else {
            return;
        };
        c.rb.end_group();
        c.depth -= 1;
        if let Some(GroupKind::Fold(alpha)) = kind {
            // A nested opacity: fold it into its own shapes, or give up on
            // folding the whole capture if they overlap.
            let frame = self.frames.pop().expect("fold frame");
            if !self.fold_into_parent(frame, alpha) {
                let c = self.capture.as_mut().expect("capture");
                c.failed = true;
                c.reason = "group opacity over overlapping shapes";
            }
            return;
        }
        if c.depth > 0 || !matches!(kind, Some(GroupKind::Capture)) {
            return;
        }
        let c = self.capture.take().expect("capture");
        if !c.exclusive {
            let frame = self.frames.pop().expect("group frame");
            if !c.failed && self.fold_into_parent(frame, c.alpha) {
                return;
            }
        }
        let region = c.rb.region();
        let mut pm = c.rb.into_pixmap();
        if c.blend {
            // The blended result, where the group reaches.
            if let Some(m) = self.mirror.as_ref() {
                blend_from_mirror(&mut pm, region, m.page());
            }
        }
        if self.emit_pixmap_at(&pm, region, [0.0, 0.0, self.w as f64, self.h as f64]) {
            self.warn(&format!(
                "{} are drawn as a picture of the region they cover",
                c.reason
            ));
        }
    }

    fn begin_panel(&mut self, name: &str, _pannable: bool) {
        self.flush_points();
        self.frames.push(Frame::new(name));
    }

    #[allow(clippy::too_many_arguments)]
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
        // Every circle is a point mark: held back and merged.
        self.in_circles = true;
        circles_by_path(self, cx, cy, r, fill, stroke.as_ref(), transform, clip);
        self.in_circles = false;
    }

    fn begin_marker(
        &mut self,
        _shape: u32,
        _cx: f64,
        _cy: f64,
        _r: f64,
        _transform: Transform,
        _clip: &Clip,
    ) {
        self.marker_armed = true;
    }

    fn set_element_key(&mut self, _key: Option<&str>) {
        // A new element or node: what follows is a point mark only if it
        // announces itself with `begin_marker`.
        self.marker_armed = false;
    }

    fn end_panel(&mut self) {
        // A panel opened inside a capture frame closes into it.
        if self.frames.len() > 1 {
            self.close_frame(false);
        }
    }

    fn take_warnings(&mut self) -> Vec<String> {
        self.warnings.clone()
    }
}

impl DmlBackend {
    /// Fold `alpha` into a closed frame's shapes and splice them into the
    /// current frame, when that is exactly what the group would composite to:
    /// no two shapes overlap and none overlaps itself. Returns false (and
    /// writes nothing) otherwise.
    pub(super) fn fold_into_parent(&mut self, frame: Frame, alpha: f32) -> bool {
        if frame.self_overlap || any_overlap_bounds(&frame.items) {
            return false;
        }
        if let Some(b) = frame.bbox {
            let body = fold_alpha(&frame.body, alpha);
            self.splice(&body, b, frame.items, false);
        }
        true
    }
}

/// Why a group has to be drawn as a picture, for the warning.
pub(super) fn group_reason(mask: bool, blend: BlendKind, effect: GroupEffect) -> &'static str {
    if mask {
        "masks"
    } else if blend != BlendKind::Normal {
        "blend modes"
    } else if !effect.is_none() {
        "blur and shadow effects"
    } else {
        "group opacity over overlapping shapes"
    }
}

/// Replace a capture with the page mirror wherever the capture covers
/// anything. The mirror already holds the blended result composited over
/// everything beneath, so where the group reaches, the picture shows the
/// mirror as it is (a faint glow included); elsewhere it stays transparent.
pub(super) fn blend_from_mirror(pm: &mut Pixmap, region: RasterRegion, page: &Pixmap) {
    let src = page.pixels();
    let (w, pw) = (pm.width() as usize, page.width() as usize);
    for (i, p) in pm.pixels_mut().iter_mut().enumerate() {
        if p.alpha() > 0 {
            let x = region.x as usize + i % w;
            let y = region.y as usize + i / w;
            *p = src[y * pw + x];
        }
    }
}

/// Multiply the number after every `key` (an attribute value ending in `"`)
/// by `a`.
pub(super) fn scale_values(xml: &str, key: &str, a: f64) -> String {
    let mut out = String::with_capacity(xml.len());
    let mut rest = xml;
    while let Some(i) = rest.find(key) {
        let j = i + key.len();
        out.push_str(&rest[..j]);
        let end = rest[j..].find('"').map(|e| j + e).unwrap_or(rest.len());
        let v: f64 = rest[j..end].parse().unwrap_or(100_000.0);
        out.push_str(&((v * a).round() as i64).to_string());
        rest = &rest[end..];
    }
    out.push_str(rest);
    out
}

/// Multiply the opacity of every colour and picture in a run of shapes by `a`.
pub(super) fn fold_alpha(xml: &str, a: f32) -> String {
    let a = a.clamp(0.0, 1.0) as f64;
    // Existing alpha values (colours and pictures) scale.
    let mut s = scale_values(xml, "<a:alpha val=\"", a);
    s = scale_values(&s, "<a:alphaModFix amt=\"", a);
    let amt = (a * 100_000.0).round() as i64;
    // Opaque colours gain an alpha.
    let mut o = String::with_capacity(s.len() + 64);
    let key = "<a:srgbClr val=\"";
    let mut r = s.as_str();
    while let Some(i) = r.find(key) {
        let j = i + key.len() + 6; // the six hex digits
        o.push_str(&r[..j]);
        let tail = &r[j..];
        if let Some(stripped) = tail.strip_prefix("\"/>") {
            o.push_str(&format!("\"><a:alpha val=\"{amt}\"/></a:srgbClr>"));
            r = stripped;
        } else {
            r = tail;
        }
    }
    o.push_str(r);
    s = o;
    // Pictures without an alpha gain one.
    let mut o = String::with_capacity(s.len() + 64);
    let mut r = s.as_str();
    let key = "<a:blip r:embed=\"";
    while let Some(i) = r.find(key) {
        let j = i + key.len();
        let end = r[j..].find('"').map(|e| j + e).unwrap_or(r.len());
        o.push_str(&r[..end]);
        let tail = &r[end..];
        if let Some(stripped) = tail.strip_prefix("\"/>") {
            o.push_str(&format!("\"><a:alphaModFix amt=\"{amt}\"/></a:blip>"));
            r = stripped;
        } else {
            r = tail;
        }
    }
    o.push_str(r);
    o
}

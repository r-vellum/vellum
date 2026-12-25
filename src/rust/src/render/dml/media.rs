//! Pictures: rasters, the raster fallback for what DrawingML cannot express,
//! and the PNG media the fragment references.

use super::*;

impl DmlBackend {
    /// A raster the clip cuts in a way a picture crop cannot express (a path
    /// clip, or a rotated picture): draw it through the raster backend with
    /// the clip applied and place the visible part as a picture.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn raster_region(
        &mut self,
        rgba: &[u8],
        iw: u32,
        ih: u32,
        x: f64,
        y: f64,
        w: f64,
        h: f64,
        interpolate: bool,
        t: Transform,
        clip: &Clip,
        ib: [f64; 4],
    ) {
        if self.w as u64 * self.h as u64 > self.raster_cap {
            self.raster_refused = true;
            return;
        }
        self.warn(
            "a raster under a clip it cannot crop to is drawn as a picture of its visible part",
        );
        let mut rb = RasterBackend::new(
            self.w,
            self.h,
            Rgba {
                r: 0,
                g: 0,
                b: 0,
                a: 0,
            },
        );
        rb.draw_image(rgba, iw, ih, x, y, w, h, interpolate, t, clip);
        let pm = rb.into_pixmap();
        self.emit_pixmap_region(&pm, ib);
    }

    /// Place the part of a page-sized pixmap inside device-px bounds `b` as a
    /// picture, trimmed to what it actually covers. Returns false when the
    /// region is empty.
    pub(super) fn emit_pixmap_region(&mut self, pm: &Pixmap, b: [f64; 4]) -> bool {
        self.emit_pixmap_at(pm, RasterRegion::page(pm.width(), pm.height()), b)
    }

    /// [`Self::emit_pixmap_region`] for a pixmap of `region` of the page:
    /// `b` is in page px, and the picture lands where the region lies.
    pub(super) fn emit_pixmap_at(
        &mut self,
        pm: &Pixmap,
        region: RasterRegion,
        b: [f64; 4],
    ) -> bool {
        let (pw, ph) = (pm.width() as i64, pm.height() as i64);
        let (rx, ry) = (region.x as f64, region.y as f64);
        let x0 = ((b[0] - rx).floor() as i64).clamp(0, pw);
        let y0 = ((b[1] - ry).floor() as i64).clamp(0, ph);
        let x1 = ((b[2] - rx).ceil() as i64).clamp(0, pw);
        let y1 = ((b[3] - ry).ceil() as i64).clamp(0, ph);
        // Trim to non-transparent pixels.
        let px = pm.pixels();
        let (mut tx0, mut ty0, mut tx1, mut ty1) = (x1, y1, x0, y0);
        for yy in y0..y1 {
            for xx in x0..x1 {
                if px[(yy * pw + xx) as usize].alpha() > 0 {
                    tx0 = tx0.min(xx);
                    ty0 = ty0.min(yy);
                    tx1 = tx1.max(xx + 1);
                    ty1 = ty1.max(yy + 1);
                }
            }
        }
        if tx1 <= tx0 || ty1 <= ty0 {
            return false;
        }
        let (cw, ch) = ((tx1 - tx0) as u32, (ty1 - ty0) as u32);
        let mut rgba = Vec::with_capacity((cw * ch * 4) as usize);
        for yy in ty0..ty1 {
            for xx in tx0..tx1 {
                let c = px[(yy * pw + xx) as usize].demultiply();
                rgba.extend_from_slice(&[c.red(), c.green(), c.blue(), c.alpha()]);
            }
        }
        let Some(png) = straight_png(&rgba, cw, ch) else {
            return false;
        };
        self.emit_picture(
            png,
            rx + (tx0 + tx1) as f64 / 2.0,
            ry + (ty0 + ty1) as f64 / 2.0,
            cw as f64,
            ch as f64,
            0.0,
            false,
            None,
        );
        true
    }

    /// Register a PNG and return its media token.
    pub(super) fn media_ref(&mut self, png: Vec<u8>) -> String {
        let key = fnv64(&png);
        let idx = match self.media_index.get(&key) {
            Some(&i) => i,
            None => {
                self.media.push(png);
                self.media_index.insert(key, self.media.len() - 1);
                self.media.len() - 1
            }
        };
        format!("{MEDIA_TOKEN}{idx}{MEDIA_TOKEN}")
    }

    /// Write a picture of `png` covering the device-px box centred at `(cx, cy)`
    /// of size `w` x `h`, rotated `rot` degrees clockwise, flipped vertically
    /// when `flip`. `src` crops the image (fractions of each edge, `l t r b`).
    #[allow(clippy::too_many_arguments)]
    pub(super) fn emit_picture(
        &mut self,
        png: Vec<u8>,
        cx: f64,
        cy: f64,
        w: f64,
        h: f64,
        rot: f64,
        flip: bool,
        src: Option<[f64; 4]>,
    ) {
        let ew = self.len(w).max(1);
        let eh = self.len(h).max(1);
        let x0 = self.ex(cx) - ew / 2;
        let y0 = self.ey(cy) - eh / 2;
        let token = self.media_ref(png);
        let id = self.id();
        let rot_emu = (rot * 60_000.0).round() as i64 % 21_600_000;
        let rot_attr = if rot_emu != 0 {
            format!(" rot=\"{rot_emu}\"")
        } else {
            String::new()
        };
        let flip_attr = if flip { " flipV=\"1\"" } else { "" };
        let src_rect = match src {
            Some([l, t, r, b]) => {
                let p = |v: f64| (v * 100_000.0).round() as i64;
                format!(
                    "<a:srcRect l=\"{}\" t=\"{}\" r=\"{}\" b=\"{}\"/>",
                    p(l),
                    p(t),
                    p(r),
                    p(b)
                )
            }
            None => String::new(),
        };
        let xml = format!(
            "<p:pic><p:nvPicPr><p:cNvPr id=\"{id}\" name=\"Picture {id}\"/><p:cNvPicPr><a:picLocks noChangeAspect=\"1\"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>\
             <p:blipFill><a:blip r:embed=\"{token}\"/>{src_rect}<a:stretch><a:fillRect/></a:stretch></p:blipFill>\
             <p:spPr><a:xfrm{rot_attr}{flip_attr}><a:off x=\"{x0}\" y=\"{y0}\"/><a:ext cx=\"{ew}\" cy=\"{eh}\"/></a:xfrm>\
             <a:prstGeom prst=\"rect\"><a:avLst/></a:prstGeom></p:spPr></p:pic>"
        );
        let b = rotated_bounds(x0, y0, ew, eh, rot);
        self.push(&xml, b);
    }
}

/// Encode straight RGBA as PNG declaring `xppm` x `yppm` pixels per metre, so
/// an application that sizes a picture from its resolution sizes it exactly.
pub(super) fn png_with_density(
    rgba: &[u8],
    w: u32,
    h: u32,
    xppm: u32,
    yppm: u32,
) -> Option<Vec<u8>> {
    let n = (w as usize).checked_mul(h as usize)?;
    if rgba.len() < n * 4 {
        return None;
    }
    let mut out = Vec::new();
    {
        let mut enc = png::Encoder::new(&mut out, w, h);
        enc.set_color(png::ColorType::Rgba);
        enc.set_depth(png::BitDepth::Eight);
        enc.set_pixel_dims(Some(png::PixelDimensions {
            xppu: xppm,
            yppu: yppm,
            unit: png::Unit::Meter,
        }));
        let mut writer = enc.write_header().ok()?;
        writer.write_image_data(&rgba[..n * 4]).ok()?;
    }
    Some(out)
}

/// FNV-1a over bytes: a stable key for de-duplicating media.
pub(in crate::render) fn fnv64(bytes: &[u8]) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    for &b in bytes {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x0000_0100_0000_01b3);
    }
    h
}

/// Nearest-neighbour upscale of straight RGBA by an integer factor: DrawingML
/// has no "don't interpolate" flag, so a pixelated raster is enlarged until
/// smoothing cannot blur its cells.
pub(super) fn upscale_nearest(rgba: &[u8], iw: u32, ih: u32, f: u32) -> Vec<u8> {
    let (ow, oh) = (iw * f, ih * f);
    let mut out = vec![0u8; (ow as usize) * (oh as usize) * 4];
    for y in 0..oh {
        let sy = (y / f) as usize;
        for x in 0..ow {
            let sx = (x / f) as usize;
            let s = (sy * iw as usize + sx) * 4;
            let d = (y as usize * ow as usize + x as usize) * 4;
            out[d..d + 4].copy_from_slice(&rgba[s..s + 4]);
        }
    }
    out
}

impl DmlBackend {
    // An image's placement, size and pixels as the display list stores them.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn vec_image(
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
        if iw == 0 || ih == 0 {
            return;
        }
        // A far image is cut to the part over the page first.
        let fitted;
        let (rgba, iw, ih, x, y, w, h, interpolate) = match super::fit::vector_image(
            rgba,
            iw,
            ih,
            x,
            y,
            w,
            h,
            interpolate,
            transform,
            self.w,
            self.h,
        ) {
            super::fit::VecImage::Keep => (rgba, iw, ih, x, y, w, h, interpolate),
            super::fit::VecImage::Draw(f) => {
                fitted = f;
                (
                    &fitted.rgba[..],
                    fitted.iw,
                    fitted.ih,
                    fitted.x,
                    fitted.y,
                    fitted.w,
                    fitted.h,
                    fitted.interpolate,
                )
            }
            super::fit::VecImage::Skip => return,
        };
        let t = transform;
        let (sx, ky, kx, sy) = (t.sx as f64, t.ky as f64, t.kx as f64, t.sy as f64);
        let (ax, ay) = (sx.hypot(ky), kx.hypot(sy));
        if (sx * kx + ky * sy).abs() > 1e-6 * ax.max(ay) * ax.max(ay) {
            self.warn("a skewed raster is drawn unskewed");
        }
        let (cx, cy) = map_pt(t, tiny_skia::Point::from_xy(x as f32, y as f32));
        let (dw, dh) = ((w * ax).abs(), (h * ay).abs());
        let rot = ky.atan2(sx).to_degrees().rem_euclid(360.0);
        let flip = sx * sy - kx * ky < 0.0;
        // The cell's corners on the page.
        let corners: Vec<Pt> = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
            .iter()
            .map(|(u, v)| {
                map_pt(
                    t,
                    tiny_skia::Point::from_xy((x + u * w) as f32, (y + v * h) as f32),
                )
            })
            .collect();
        let ib = [
            corners.iter().map(|p| p.0).fold(f64::INFINITY, f64::min),
            corners.iter().map(|p| p.1).fold(f64::INFINITY, f64::min),
            corners
                .iter()
                .map(|p| p.0)
                .fold(f64::NEG_INFINITY, f64::max),
            corners
                .iter()
                .map(|p| p.1)
                .fold(f64::NEG_INFINITY, f64::max),
        ];
        let mut crop: Option<[f64; 4]> = None;
        let (mut cx, mut cy, mut dw, mut dh) = (cx, cy, dw, dh);
        match self.coverage(Some(ib), clip) {
            Coverage::Outside => return,
            Coverage::Inside => {}
            Coverage::Partial => {
                let r = self.region(clip).expect("a partial coverage has a region");
                let upright = rot.abs() < 1e-9 && !flip;
                if !(r.rect && upright) {
                    self.raster_region(rgba, iw, ih, x, y, w, h, interpolate, t, clip, ib);
                    return;
                }
                // An upright picture in a rectangular clip: crop the image
                // (`a:srcRect`) and shrink the frame to the visible part.
                let v = [
                    ib[0].max(r.bbox[0]),
                    ib[1].max(r.bbox[1]),
                    ib[2].min(r.bbox[2]),
                    ib[3].min(r.bbox[3]),
                ];
                if v[2] <= v[0] || v[3] <= v[1] {
                    return;
                }
                let (iw_, ih_) = (ib[2] - ib[0], ib[3] - ib[1]);
                crop = Some([
                    (v[0] - ib[0]) / iw_,
                    (v[1] - ib[1]) / ih_,
                    (ib[2] - v[2]) / iw_,
                    (ib[3] - v[3]) / ih_,
                ]);
                cx = (v[0] + v[2]) / 2.0;
                cy = (v[1] + v[3]) / 2.0;
                dw = v[2] - v[0];
                dh = v[3] - v[1];
            }
        }
        let png = if interpolate {
            straight_png(rgba, iw, ih)
        } else {
            // Enlarge until each cell spans at least a few output pixels at
            // twice the scene's resolution, within a pixel budget.
            let target = (dw.max(dh) * 2.0) / iw.max(ih) as f64;
            let budget = (16_000_000.0 / (iw as f64 * ih as f64)).sqrt();
            let f = target.ceil().min(budget.floor()).max(1.0) as u32;
            if f > 1 {
                straight_png(&upscale_nearest(rgba, iw, ih, f), iw * f, ih * f)
            } else {
                straight_png(rgba, iw, ih)
            }
        };
        let Some(png) = png else { return };
        self.emit_picture(png, cx, cy, dw, dh, rot, flip, crop);
    }
}

/// Write each PNG to `dir` as `vellum-<content hash>.png` and return the paths,
/// in media order. Content-named, so writing the same image twice is harmless.
pub fn write_media_files(media: &[Vec<u8>], dir: &str) -> std::io::Result<Vec<String>> {
    media
        .iter()
        .map(|png| {
            let p = std::path::Path::new(dir).join(format!("vellum-{:016x}.png", fnv64(png)));
            std::fs::write(&p, png)?;
            Ok(p.to_string_lossy().into_owned())
        })
        .collect()
}

/// Resolve a fragment's media tokens with `f(index)`.
pub fn resolve_media(xml: &str, mut f: impl FnMut(usize) -> String) -> String {
    let mut out = String::with_capacity(xml.len());
    let mut parts = xml.split(MEDIA_TOKEN);
    if let Some(first) = parts.next() {
        out.push_str(first);
    }
    let mut in_token = true;
    for part in parts {
        if in_token {
            match part.parse::<usize>() {
                Ok(i) => out.push_str(&xml_escape(&f(i))),
                Err(_) => out.push_str(part),
            }
        } else {
            out.push_str(part);
        }
        in_token = !in_token;
    }
    out
}

//! Baseline JPEG encoding of a finished page raster.
//!
//! JPEG has no alpha channel, so a page that is not opaque is flattened on
//! white first; an opaque page is already its own background. The resolution
//! goes in the JFIF header in dots per inch, which publishers' and word
//! processors' importers read to place the figure at its physical size. JFIF
//! stores whole numbers, so a fractional resolution is rounded.
//!
//! The encoder (`jpeg-encoder`) uses 4:4:4 chroma at quality 90 and above and
//! 4:2:0 below, so the default quality keeps coloured lines and small text
//! free of chroma bleeding.

use tiny_skia::Pixmap;

/// The largest width or height a JPEG frame header can declare.
const MAX_SIDE: u32 = u16::MAX as u32;

/// Encode `pm` as a JPEG of `quality` (1 to 100) declaring `dpi`.
pub(crate) fn encode_jpeg(pm: &Pixmap, dpi: f64, quality: u8) -> Result<Vec<u8>, String> {
    let (w, h) = (pm.width(), pm.height());
    if w > MAX_SIDE || h > MAX_SIDE {
        return Err(format!(
            "a JPEG is at most {MAX_SIDE} pixels on each side; this page is {w} x {h}"
        ));
    }
    let rgb = flatten_on_white(pm);
    let mut out = Vec::new();
    let mut enc = jpeg_encoder::Encoder::new(&mut out, quality.clamp(1, 100));
    enc.set_density(jpeg_encoder::PixelDensity::dpi(jfif_density(dpi)));
    enc.encode(&rgb, w as u16, h as u16, jpeg_encoder::ColorType::Rgb)
        .map_err(|e| e.to_string())?;
    Ok(out)
}

/// The page's pixels as 8-bit RGB composited over white. The pixmap is
/// premultiplied, so `source over white` is the colour plus `255 - alpha`.
fn flatten_on_white(pm: &Pixmap) -> Vec<u8> {
    let mut out = Vec::with_capacity((pm.width() as usize) * (pm.height() as usize) * 3);
    for p in pm.pixels() {
        let under = 255 - p.alpha();
        out.push(p.red().saturating_add(under));
        out.push(p.green().saturating_add(under));
        out.push(p.blue().saturating_add(under));
    }
    out
}

/// `dpi` as a JFIF density: whole dots per inch, at least 1.
fn jfif_density(dpi: f64) -> u16 {
    if dpi.is_finite() && dpi > 0.0 {
        dpi.round().clamp(1.0, u16::MAX as f64) as u16
    } else {
        72
    }
}

/// [`encode_jpeg`] written to `path`.
pub(crate) fn save_jpeg(
    pm: &Pixmap,
    dpi: f64,
    quality: u8,
    path: impl AsRef<std::path::Path>,
) -> Result<(), String> {
    let bytes = encode_jpeg(pm, dpi, quality)?;
    std::fs::write(path, bytes).map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    // The APP0 (JFIF) segment's units and X density.
    fn jfif(b: &[u8]) -> (u8, u16) {
        assert_eq!(&b[..4], &[0xFF, 0xD8, 0xFF, 0xE0]);
        assert_eq!(&b[6..11], b"JFIF\0");
        (b[13], u16::from_be_bytes([b[14], b[15]]))
    }

    #[test]
    fn a_page_is_a_jfif_file_with_its_resolution() {
        let mut pm = Pixmap::new(16, 8).unwrap();
        pm.fill(tiny_skia::Color::from_rgba8(10, 20, 30, 255));
        let b = encode_jpeg(&pm, 300.0, 90).unwrap();
        assert_eq!(jfif(&b), (1, 300));
        assert_eq!(&b[b.len() - 2..], &[0xFF, 0xD9]);
    }

    #[test]
    fn a_fractional_resolution_is_rounded() {
        assert_eq!(jfif_density(72.5), 73);
        assert_eq!(jfif_density(0.2), 1);
        assert_eq!(jfif_density(1e9), u16::MAX);
    }

    #[test]
    fn a_transparent_page_is_flattened_on_white() {
        let mut pm = Pixmap::new(2, 1).unwrap();
        pm.fill(tiny_skia::Color::TRANSPARENT);
        assert_eq!(flatten_on_white(&pm), [255; 6]);
        pm.fill(tiny_skia::Color::from_rgba8(0, 0, 0, 128));
        assert_eq!(flatten_on_white(&pm)[..3], [127, 127, 127]);
    }

    #[test]
    fn a_page_too_wide_for_jpeg_is_refused() {
        let pm = Pixmap::new(70_000, 1).unwrap();
        assert!(encode_jpeg(&pm, 72.0, 90).unwrap_err().contains("65535"));
    }

    #[test]
    fn a_lower_quality_is_a_smaller_file() {
        let mut pm = Pixmap::new(64, 64).unwrap();
        for (i, p) in pm.pixels_mut().iter_mut().enumerate() {
            let v = (i * 37 % 251) as u8;
            *p = tiny_skia::ColorU8::from_rgba(v, 255 - v, v / 2, 255).premultiply();
        }
        let hi = encode_jpeg(&pm, 72.0, 95).unwrap();
        let lo = encode_jpeg(&pm, 72.0, 30).unwrap();
        assert!(lo.len() < hi.len());
    }
}

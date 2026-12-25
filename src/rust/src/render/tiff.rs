//! Baseline TIFF encoding of a finished page raster.
//!
//! One strip of 8-bit RGB samples, or RGBA with the alpha declared as
//! unassociated (straight) when any pixel is not opaque, compressed with
//! Deflate (TIFF compression 8, a zlib stream, from `flate2`), little-endian.
//! The resolution goes in `XResolution`/`YResolution` per inch, which
//! publishers' and word processors' importers read to place the figure at its
//! physical size. A page with an opaque background is written as RGB, the
//! layout journals ask for.

use std::io::Write;
use tiny_skia::Pixmap;

// Field types.
const SHORT: u16 = 3;
const LONG: u16 = 4;
const RATIONAL: u16 = 5;

/// Encode `pm` as a TIFF declaring `dpi`.
pub(crate) fn encode_tiff(pm: &Pixmap, dpi: f64) -> Result<Vec<u8>, String> {
    let (w, h) = (pm.width(), pm.height());
    let rgba = super::straight_rgba(pm);
    let opaque = rgba.as_chunks::<4>().0.iter().all(|p| p[3] == 255);
    let spp: u16 = if opaque { 3 } else { 4 };
    let samples: Vec<u8> = if opaque {
        rgba.as_chunks::<4>()
            .0
            .iter()
            .flat_map(|p| [p[0], p[1], p[2]])
            .collect()
    } else {
        rgba
    };
    let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::new(6));
    z.write_all(&samples).map_err(|e| e.to_string())?;
    let data = z.finish().map_err(|e| e.to_string())?;

    let (res_num, res_den) = resolution_rational(dpi);
    let n_entries: u32 = if opaque { 13 } else { 14 };
    let ifd_len = 2 + 12 * n_entries + 4;
    // Out-of-line values follow the IFD: BitsPerSample, the two resolutions,
    // then the strip.
    let bps_at = 8 + ifd_len;
    let xres_at = bps_at + 2 * spp as u32;
    let yres_at = xres_at + 8;
    let strip_at = yres_at + 8;
    let data_len = u32::try_from(data.len()).map_err(|_| "image too large for TIFF".to_string())?;

    let mut out = Vec::with_capacity(strip_at as usize + data.len());
    out.extend_from_slice(b"II");
    out.extend_from_slice(&42u16.to_le_bytes());
    out.extend_from_slice(&8u32.to_le_bytes());
    out.extend_from_slice(&(n_entries as u16).to_le_bytes());
    let mut entry = |tag: u16, typ: u16, count: u32, value: u32| {
        out.extend_from_slice(&tag.to_le_bytes());
        out.extend_from_slice(&typ.to_le_bytes());
        out.extend_from_slice(&count.to_le_bytes());
        // A single SHORT sits left-justified in the value field.
        out.extend_from_slice(&value.to_le_bytes());
    };
    // Entries in ascending tag order.
    entry(256, LONG, 1, w);
    entry(257, LONG, 1, h);
    entry(258, SHORT, spp as u32, bps_at);
    entry(259, SHORT, 1, 8); // Deflate
    entry(262, SHORT, 1, 2); // RGB
    entry(273, LONG, 1, strip_at);
    entry(277, SHORT, 1, spp as u32);
    entry(278, LONG, 1, h);
    entry(279, LONG, 1, data_len);
    entry(282, RATIONAL, 1, xres_at);
    entry(283, RATIONAL, 1, yres_at);
    entry(284, SHORT, 1, 1); // chunky
    entry(296, SHORT, 1, 2); // per inch
    if !opaque {
        entry(338, SHORT, 1, 2); // unassociated alpha
    }
    out.extend_from_slice(&0u32.to_le_bytes()); // no next IFD
    for _ in 0..spp {
        out.extend_from_slice(&8u16.to_le_bytes());
    }
    for _ in 0..2 {
        out.extend_from_slice(&res_num.to_le_bytes());
        out.extend_from_slice(&res_den.to_le_bytes());
    }
    debug_assert_eq!(out.len(), strip_at as usize);
    out.extend_from_slice(&data);
    Ok(out)
}

/// `dpi` as a TIFF RATIONAL: a denominator of 10000 keeps four decimals, so a
/// small or fractional resolution is not written as 0, and the fraction is
/// reduced. A resolution too large for that denominator drops decimals until
/// the numerator fits.
fn resolution_rational(dpi: f64) -> (u32, u32) {
    let dpi = if dpi.is_finite() && dpi > 0.0 {
        dpi
    } else {
        0.0
    };
    let mut den: u32 = 10_000;
    while den > 1 && dpi * den as f64 > u32::MAX as f64 {
        den /= 10;
    }
    let num = (dpi * den as f64).round().min(u32::MAX as f64) as u32;
    let gcd = {
        let (mut a, mut b) = (num, den);
        while b != 0 {
            (a, b) = (b, a % b);
        }
        a.max(1)
    };
    (num / gcd, den / gcd)
}

/// [`encode_tiff`] written to `path`.
pub(crate) fn save_tiff(
    pm: &Pixmap,
    dpi: f64,
    path: impl AsRef<std::path::Path>,
) -> Result<(), String> {
    let bytes = encode_tiff(pm, dpi)?;
    std::fs::write(path, bytes).map_err(|e| e.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Read;

    fn u16_at(b: &[u8], at: usize) -> u16 {
        u16::from_le_bytes([b[at], b[at + 1]])
    }
    fn u32_at(b: &[u8], at: usize) -> u32 {
        u32::from_le_bytes([b[at], b[at + 1], b[at + 2], b[at + 3]])
    }
    // The value field of the entry for `tag`, with its count.
    fn field(b: &[u8], tag: u16) -> Option<(u32, u32)> {
        let ifd = u32_at(b, 4) as usize;
        let n = u16_at(b, ifd) as usize;
        (0..n)
            .map(|i| ifd + 2 + 12 * i)
            .find_map(|e| (u16_at(b, e) == tag).then(|| (u32_at(b, e + 4), u32_at(b, e + 8))))
    }
    fn strip(b: &[u8]) -> Vec<u8> {
        let at = field(b, 273).unwrap().1 as usize;
        let len = field(b, 279).unwrap().1 as usize;
        let mut out = Vec::new();
        flate2::read::ZlibDecoder::new(&b[at..at + len])
            .read_to_end(&mut out)
            .unwrap();
        out
    }

    #[test]
    fn an_opaque_page_is_rgb_with_its_resolution() {
        let mut pm = Pixmap::new(3, 2).unwrap();
        pm.fill(tiny_skia::Color::from_rgba8(10, 20, 30, 255));
        let b = encode_tiff(&pm, 300.0).unwrap();
        assert_eq!(&b[..4], b"II*\0");
        assert_eq!(field(&b, 256).unwrap().1, 3);
        assert_eq!(field(&b, 257).unwrap().1, 2);
        assert_eq!(field(&b, 277).unwrap().1, 3);
        assert!(field(&b, 338).is_none());
        let xres = field(&b, 282).unwrap().1 as usize;
        assert_eq!((u32_at(&b, xres), u32_at(&b, xres + 4)), (300, 1));
        assert_eq!(field(&b, 296).unwrap().1, 2);
        assert_eq!(strip(&b), [10, 20, 30].repeat(6));
    }

    #[test]
    fn a_small_or_fractional_resolution_is_kept() {
        assert_eq!(resolution_rational(0.004), (1, 250));
        assert_eq!(resolution_rational(72.5), (145, 2));
        assert_eq!(resolution_rational(96.0), (96, 1));
        assert_eq!(resolution_rational(1e7), (10_000_000, 1));
    }

    #[test]
    fn a_transparent_page_keeps_straight_alpha() {
        let mut pm = Pixmap::new(2, 1).unwrap();
        pm.fill(tiny_skia::Color::from_rgba8(200, 100, 0, 128));
        let b = encode_tiff(&pm, 96.0).unwrap();
        assert_eq!(field(&b, 277).unwrap().1, 4);
        assert_eq!(field(&b, 338).unwrap().1, 2);
        let px = strip(&b);
        assert_eq!(px.len(), 8);
        assert_eq!(px[3], 128);
        // un-premultiplied: the colour survives the alpha
        assert!((px[0] as i32 - 200).abs() <= 1);
    }
}

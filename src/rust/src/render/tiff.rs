//! Baseline TIFF encoding of a finished page raster.
//!
//! One strip of 8-bit RGB samples, or RGBA with the alpha declared as
//! unassociated (straight) when any pixel is not opaque, compressed with
//! Deflate (TIFF compression 8, a zlib stream, from `flate2`), little-endian.
//! The rows are converted and compressed one at a time straight into the
//! file, and the image directory follows the strip, the header's pointer to
//! it filled in last, so no copy of the image or of its compressed bytes is
//! held. The resolution goes in `XResolution`/`YResolution` per inch, which
//! publishers' and word processors' importers read to place the figure at
//! its physical size. A page with an opaque background is written as RGB,
//! the layout journals ask for.
//!
//! One strip, without a predictor, makes the smallest file for a plot: the
//! TIFF specification's 8 KB strips each start the compressor afresh, and
//! horizontal differencing (Predictor 2) breaks up the repeats deflate finds
//! between rows of flat colour and antialiased edges, so either one makes a
//! plot's file larger (both together about twice as large).

use std::io::{Seek, SeekFrom, Write};
use tiny_skia::Pixmap;

// Field types.
const SHORT: u16 = 3;
const LONG: u16 = 4;
const RATIONAL: u16 = 5;

/// A writer that counts the bytes written through it, so the strips'
/// offsets and sizes are known as they are written.
struct Counted<W: Write> {
    inner: W,
    n: u64,
}

impl<W: Write> Write for Counted<W> {
    fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
        let k = self.inner.write(buf)?;
        self.n += k as u64;
        Ok(k)
    }
    fn flush(&mut self) -> std::io::Result<()> {
        self.inner.flush()
    }
}

/// Row `y` of `pm` as straight (un-premultiplied) samples, `spp` per pixel
/// (3 drops the alpha), into `row`.
fn sample_row(pm: &Pixmap, y: u32, spp: usize, row: &mut Vec<u8>) {
    let w = pm.width() as usize;
    row.clear();
    for p in &pm.pixels()[y as usize * w..(y as usize + 1) * w] {
        let c = p.demultiply();
        row.extend_from_slice(&[c.red(), c.green(), c.blue(), c.alpha()][..spp]);
    }
}

/// An offset or size within the file as a TIFF LONG.
fn long(n: u64) -> Result<u32, String> {
    u32::try_from(n).map_err(|_| "image too large for TIFF".to_string())
}

/// Write `pm` as a TIFF declaring `dpi` to `out`, from its start, in strips
/// of `rps` rows (`None`: one strip).
fn write_tiff<W: Write + Seek>(
    pm: &Pixmap,
    dpi: f64,
    rps: Option<u32>,
    out: W,
) -> Result<(), String> {
    let io = |e: std::io::Error| e.to_string();
    let (w, h) = (pm.width(), pm.height());
    let opaque = pm.pixels().iter().all(|p| p.alpha() == 255);
    let spp: u16 = if opaque { 3 } else { 4 };
    let rps = rps.unwrap_or(h).clamp(1, h.max(1));
    let n_strips = h.div_ceil(rps) as usize;

    let mut out = Counted { inner: out, n: 0 };
    // The header, its directory pointer filled in once the strips are down.
    out.write_all(b"II").map_err(io)?;
    out.write_all(&42u16.to_le_bytes()).map_err(io)?;
    out.write_all(&0u32.to_le_bytes()).map_err(io)?;

    let mut offsets = Vec::with_capacity(n_strips);
    let mut counts = Vec::with_capacity(n_strips);
    let mut row = Vec::with_capacity(w as usize * spp as usize);
    for s in 0..n_strips as u32 {
        let at = out.n;
        let mut z = flate2::write::ZlibEncoder::new(&mut out, flate2::Compression::new(6));
        for y in s * rps..((s + 1) * rps).min(h) {
            sample_row(pm, y, spp as usize, &mut row);
            z.write_all(&row).map_err(io)?;
        }
        z.finish().map_err(io)?;
        offsets.push(long(at)?);
        counts.push(long(out.n - at)?);
    }
    // The directory starts on a word boundary.
    if out.n % 2 == 1 {
        out.write_all(&[0]).map_err(io)?;
    }

    let (res_num, res_den) = resolution_rational(dpi);
    let n_entries: u32 = if opaque { 13 } else { 14 };
    let ifd_at = out.n;
    let ifd_len = 2 + 12 * n_entries as u64 + 4;
    // Out-of-line values follow the directory: BitsPerSample, the two
    // resolutions, then the strip offsets and sizes when there are several.
    let bps_at = ifd_at + ifd_len;
    let xres_at = bps_at + 2 * spp as u64;
    let yres_at = xres_at + 8;
    let offsets_at = yres_at + 8;
    let counts_at = offsets_at + 4 * n_strips as u64;
    let several = n_strips > 1;
    let mut dir = Vec::with_capacity((counts_at - ifd_at) as usize + 4 * n_strips);
    dir.extend_from_slice(&(n_entries as u16).to_le_bytes());
    let mut entry = |tag: u16, typ: u16, count: u32, value: u32| {
        dir.extend_from_slice(&tag.to_le_bytes());
        dir.extend_from_slice(&typ.to_le_bytes());
        dir.extend_from_slice(&count.to_le_bytes());
        // A single SHORT sits left-justified in the value field.
        dir.extend_from_slice(&value.to_le_bytes());
    };
    let n = n_strips as u32;
    // One strip's offset and size sit in the entry itself.
    let (strip_offsets, strip_counts) = if several {
        (long(offsets_at)?, long(counts_at)?)
    } else {
        (offsets[0], counts[0])
    };
    // Entries in ascending tag order.
    entry(256, LONG, 1, w);
    entry(257, LONG, 1, h);
    entry(258, SHORT, spp as u32, long(bps_at)?);
    entry(259, SHORT, 1, 8); // Deflate
    entry(262, SHORT, 1, 2); // RGB
    entry(273, LONG, n, strip_offsets);
    entry(277, SHORT, 1, spp as u32);
    entry(278, LONG, 1, rps);
    entry(279, LONG, n, strip_counts);
    entry(282, RATIONAL, 1, long(xres_at)?);
    entry(283, RATIONAL, 1, long(yres_at)?);
    entry(284, SHORT, 1, 1); // chunky
    entry(296, SHORT, 1, 2); // per inch
    if !opaque {
        entry(338, SHORT, 1, 2); // unassociated alpha
    }
    dir.extend_from_slice(&0u32.to_le_bytes()); // no next IFD
    for _ in 0..spp {
        dir.extend_from_slice(&8u16.to_le_bytes());
    }
    for _ in 0..2 {
        dir.extend_from_slice(&res_num.to_le_bytes());
        dir.extend_from_slice(&res_den.to_le_bytes());
    }
    if several {
        for v in offsets.iter().chain(counts.iter()) {
            dir.extend_from_slice(&v.to_le_bytes());
        }
    }
    out.write_all(&dir).map_err(io)?;
    let mut inner = out.inner;
    inner.seek(SeekFrom::Start(4)).map_err(io)?;
    inner.write_all(&long(ifd_at)?.to_le_bytes()).map_err(io)?;
    inner.flush().map_err(io)
}

/// Encode `pm` as a TIFF declaring `dpi`.
#[cfg(test)]
pub(crate) fn encode_tiff(pm: &Pixmap, dpi: f64) -> Result<Vec<u8>, String> {
    encode_tiff_strips(pm, dpi, None)
}

/// [`encode_tiff`] in strips of `rps` rows.
#[cfg(test)]
fn encode_tiff_strips(pm: &Pixmap, dpi: f64, rps: Option<u32>) -> Result<Vec<u8>, String> {
    let mut buf = std::io::Cursor::new(Vec::new());
    write_tiff(pm, dpi, rps, &mut buf)?;
    Ok(buf.into_inner())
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

/// `pm` as a TIFF declaring `dpi`, written to `path`.
pub(crate) fn save_tiff(
    pm: &Pixmap,
    dpi: f64,
    path: impl AsRef<std::path::Path>,
) -> Result<(), String> {
    write_via_temp(path.as_ref(), |w| write_tiff(pm, dpi, None, w))
}

/// Run `write` on a temporary file beside `path` and move it to `path` once
/// it succeeds. A failed write (an image too large for TIFF, a full disk)
/// removes the temporary file and leaves `path` as it was, never a truncated
/// file whose header points nowhere.
fn write_via_temp(
    path: &std::path::Path,
    write: impl FnOnce(std::io::BufWriter<&mut std::fs::File>) -> Result<(), String>,
) -> Result<(), String> {
    let name = path
        .file_name()
        .ok_or_else(|| format!("{} is not a file path", path.display()))?;
    let mut tmp_name = std::ffi::OsString::from(".");
    tmp_name.push(name);
    tmp_name.push(format!(".{}.tmp", std::process::id()));
    let tmp = path.with_file_name(tmp_name);
    let result = (|| {
        let mut f = std::fs::File::create(&tmp).map_err(|e| e.to_string())?;
        write(std::io::BufWriter::new(&mut f))?;
        f.sync_all().map_err(|e| e.to_string())?;
        drop(f);
        std::fs::rename(&tmp, path).map_err(|e| e.to_string())
    })();
    if result.is_err() {
        let _ = std::fs::remove_file(&tmp);
    }
    result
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
    // The values of the LONG array field `tag` (inline when it holds one).
    fn longs(b: &[u8], tag: u16) -> Vec<u32> {
        let (n, v) = field(b, tag).unwrap();
        if n == 1 {
            return vec![v];
        }
        (0..n as usize)
            .map(|i| u32_at(b, v as usize + 4 * i))
            .collect()
    }
    // The image's samples, every strip inflated.
    fn strip(b: &[u8]) -> Vec<u8> {
        assert!(field(b, 317).is_none()); // no predictor
        let mut out = Vec::new();
        for (at, len) in longs(b, 273).into_iter().zip(longs(b, 279)) {
            let (at, len) = (at as usize, len as usize);
            flate2::read::ZlibDecoder::new(&b[at..at + len])
                .read_to_end(&mut out)
                .unwrap();
        }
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

    #[test]
    fn a_page_is_one_strip_written_before_its_directory() {
        let mut pm = Pixmap::new(300, 100).unwrap();
        pm.fill(tiny_skia::Color::from_rgba8(240, 240, 240, 255));
        let b = encode_tiff(&pm, 96.0).unwrap();
        assert_eq!(field(&b, 273).unwrap(), (1, 8));
        assert_eq!(field(&b, 278).unwrap().1, 100);
        // the directory follows the strip, on a word boundary
        let (_, len) = field(&b, 279).unwrap();
        assert!(u32_at(&b, 4) >= 8 + len);
        assert_eq!(u32_at(&b, 4) % 2, 0);
        assert_eq!(strip(&b), [240u8].repeat(300 * 100 * 3));
    }

    #[test]
    fn strips_of_several_rows_list_their_offsets_and_sizes() {
        let (w, h) = (30u32, 10u32);
        let mut pm = Pixmap::new(w, h).unwrap();
        for (i, p) in pm.pixels_mut().iter_mut().enumerate() {
            let v = (i * 7 % 251) as u8;
            *p = tiny_skia::PremultipliedColorU8::from_rgba(v, v / 2, 255 - v, 255).unwrap();
        }
        let b = encode_tiff_strips(&pm, 96.0, Some(3)).unwrap();
        assert_eq!(field(&b, 278).unwrap().1, 3);
        let offsets = longs(&b, 273);
        assert_eq!(offsets.len(), 4);
        assert_eq!(longs(&b, 279).len(), 4);
        assert_eq!(offsets[0], 8);
        assert!(offsets.windows(2).all(|o| o[0] < o[1]));
        let rgb: Vec<u8> = super::super::straight_rgba(&pm)
            .chunks(4)
            .flat_map(|p| [p[0], p[1], p[2]])
            .collect();
        assert_eq!(strip(&b), rgb);
        // the same pixels as one strip
        assert_eq!(strip(&encode_tiff(&pm, 96.0).unwrap()), rgb);
    }

    #[test]
    fn save_tiff_writes_the_bytes_encode_tiff_gives() {
        let mut pm = Pixmap::new(40, 300).unwrap();
        pm.fill(tiny_skia::Color::from_rgba8(1, 2, 3, 200));
        let path = std::env::temp_dir().join(format!("vellum-tiff-{}.tif", std::process::id()));
        save_tiff(&pm, 150.0, &path).unwrap();
        let saved = std::fs::read(&path).unwrap();
        std::fs::remove_file(&path).unwrap();
        assert_eq!(saved, encode_tiff(&pm, 150.0).unwrap());
    }

    #[test]
    fn a_failed_write_leaves_the_path_as_it_was() {
        let dir = std::env::temp_dir().join(format!("vellum-tiff-fail-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("plot.tif");
        let fail = |mut w: std::io::BufWriter<&mut std::fs::File>| {
            w.write_all(b"II*\0partial").unwrap();
            Err("image too large for TIFF".to_string())
        };
        // no file is left behind
        assert!(write_via_temp(&path, fail).is_err());
        assert!(!path.exists());
        // an earlier file is kept
        std::fs::write(&path, b"earlier").unwrap();
        assert!(write_via_temp(&path, fail).is_err());
        assert_eq!(std::fs::read(&path).unwrap(), b"earlier");
        // and the temporary file is gone either way
        assert_eq!(std::fs::read_dir(&dir).unwrap().count(), 1);
        std::fs::remove_dir_all(&dir).unwrap();
    }
}

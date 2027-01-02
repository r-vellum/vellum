use extendr_api::prelude::*;

mod aggregate;
mod bidi;
mod booleans;
mod cache;
mod color;
mod contour;
mod cvd;
mod font;
mod geom;
mod math;
mod oklab;
mod pick;
mod place;
mod render;
mod ribbon;
mod scene;
mod sketch;
mod spatial;
mod svgpath;
mod units;

/// The error an `#[extendr]` function returns for R to raise. Returning it in a
/// `Result`, rather than calling `throw_r_error()`, lets the Rust frames unwind:
/// `Rf_error` longjmps straight back to R and skips the destructors of whatever
/// those frames own (page-sized pixmaps, strings, `RefCell` borrows, a thread
/// pool, the protection of the `Robj` arguments), while a returned error drops
/// them all before extendr raises it.
pub(crate) fn r_error(msg: impl Into<String>) -> Error {
    Error::Other(msg.into())
}

/// What an `#[extendr]` function that can fail returns: its body's `Result`,
/// already evaluated, so every value the body owned is dropped before an error
/// is raised.
///
/// extendr turns a returned `Err` into a panic that its wrapper catches and
/// raises as an R error. On webR, where unwinding depends on the Rust
/// toolchain and the webR build sharing one exception-handling model, an
/// expected error does not rely on it: it is returned as an R condition of
/// class `vellum_rust_error`, which the R wrapper raises (`.vl_raise()`;
/// `document.rs` wraps every function returning `Fallible`). Raising it from
/// Rust with `Rf_error` would longjmp past the extendr wrapper's frame, whose
/// argument `Robj`s are still alive, so their protection would never be
/// released.
pub(crate) struct Fallible<T>(pub(crate) extendr_api::Result<T>);

/// Run the body of an `#[extendr]` function that can fail.
pub(crate) fn fallible<T>(body: impl FnOnce() -> extendr_api::Result<T>) -> Fallible<T> {
    Fallible(body())
}

impl<T: Into<Robj>> From<Fallible<T>> for Robj {
    fn from(value: Fallible<T>) -> Self {
        match value.0 {
            Ok(v) => v.into(),
            Err(e) => error_value(e.to_string()),
        }
    }
}

#[cfg(not(target_family = "wasm"))]
fn error_value(msg: String) -> Robj {
    std::panic::panic_any(msg)
}

#[cfg(target_family = "wasm")]
fn error_value(msg: String) -> Robj {
    let mut cond = list!(message = msg, call = ());
    cond.set_class(["vellum_rust_error", "error", "condition"])
        .expect("a list takes a class");
    cond.into()
}

/// Backend identity and build info (internal diagnostic).
/// @keywords internal
#[extendr]
fn rs_backend_info() -> String {
    format!("vellum Rust backend v{}", env!("CARGO_PKG_VERSION"))
}

/// Empty the persistent glyph-outline cache (font bytes + extracted outlines).
/// @keywords internal
#[extendr]
fn rs_clear_glyph_cache() {
    font::clear_glyph_cache();
}

/// Empty the repaint-boundary sub-raster cache and reset its counters.
/// @keywords internal
#[extendr]
fn rs_clear_subraster_cache() {
    scene::clear_subraster_cache();
}

/// Glyph sprite cache stats: `c(hits, misses, resident)` (tests/diagnostics).
/// @keywords internal
#[extendr]
fn rs_glyph_sprite_stats() -> Vec<i32> {
    let (h, m, n) = font::glyph_sprite_stats();
    vec![h as i32, m as i32, n as i32]
}

/// Sub-raster cache stats: `c(hits, misses, resident_entries)` (tests/diagnostics).
/// @keywords internal
#[extendr]
fn rs_subraster_stats() -> Vec<i32> {
    scene::subraster_stats()
        .into_iter()
        .map(|v| v as i32)
        .collect()
}

/// Packed `0xRRGGBBAA` colours to Oklab, optionally as a viewer with a
/// colour-vision deficiency would see them.
///
/// One call answers both halves of "are these two colours distinct to everyone":
/// pass `kind = ""` for normal vision and a deficiency name for the simulated
/// view, then compare distances in the same perceptual space. It reuses the
/// render path's own matrices, so the linter cannot drift from what
/// `vl_render(cvd = )` draws.
///
/// @param cols Packed colours as doubles (0xRRGGBBAA).
/// @param kind A deficiency name, or "" for no simulation.
/// @return Flattened `L, a, b` triples, three doubles per colour.
/// @keywords internal
#[extendr]
fn rs_cvd_oklab(cols: Vec<f64>, kind: &str) -> crate::Fallible<Vec<f64>> {
    crate::fallible(|| {
        let sim = if kind.is_empty() || kind == "none" {
            None
        } else {
            match crate::cvd::Cvd::from_name(kind) {
                Some(k) => Some(k),
                None => return Err(r_error(format!("unknown cvd kind '{kind}'"))),
            }
        };
        let mut out = Vec::with_capacity(cols.len() * 3);
        for v in cols {
            let p = v.max(0.0) as u32;
            let mut c = crate::color::Rgba {
                r: (p >> 24) as u8,
                g: (p >> 16) as u8,
                b: (p >> 8) as u8,
                a: p as u8,
            };
            if let Some(k) = sim {
                c = crate::cvd::simulate(c, k);
            }
            let (lab, _) = crate::oklab::rgba_to_oklab(c);
            out.extend(lab.iter().map(|v| *v as f64));
        }
        Ok(out)
    })
}

/// Arm or disarm per-node render timing on this thread.
/// @param on Logical.
/// @keywords internal
#[extendr]
fn rs_set_profiling(on: bool) {
    scene::set_profiling(on);
}

/// Take the per-node render times (seconds) collected since the last take.
/// @keywords internal
#[extendr]
fn rs_take_node_times() -> Vec<f64> {
    scene::take_node_times()
}

/// Expand a stroked polyline into the outline of the stroke, as a fillable path.
///
/// Input and output are device pixels. `nper` gives the point count of each
/// sub-path in `x`/`y`. Returns `list(outline, too_fine)`: `outline` is
/// `c(n_subpaths, len1, len2, ..., x..., y...)`, the sub-path lengths followed
/// by the flattened coordinates, and `too_fine` whether a subpath was left
/// solid because its dash pattern would cut it into more than 100,000 dashes.
///
/// tiny-skia already ships the stroker the rasterizer uses, so this is the exact
/// same expansion that drawing performs -- not a reimplementation that could
/// drift from it.
///
/// `dash` is the line type's pattern in multiples of the line width (empty for
/// a solid line) and `phase` its start, in line widths. A dashed stroke is cut
/// into its dashes by the splitter `rs_stroke_to_path_var()` uses, a closed
/// subpath round its whole ring, and each dash is stroked as an open
/// sub-path with the line's caps. A solid stroke takes the path it always
/// took.
///
/// @keywords internal
#[extendr]
// An R entry point: one parameter per argument of the R caller.
#[allow(clippy::too_many_arguments)]
fn rs_stroke_to_path(
    x: &[f64],
    y: &[f64],
    nper: &[i32],
    closed: bool,
    width: f64,
    cap: i32,
    join: i32,
    miter: f64,
    dash: &[f64],
    phase: f64,
) -> List {
    use tiny_skia::{LineCap, LineJoin, PathBuilder, Stroke};
    let n = x.len().min(y.len());
    let nibs: Vec<f32> = dash.iter().map(|&d| d as f32).collect();
    let dashed = if nibs.is_empty() {
        None
    } else {
        let nib = crate::ribbon::Nib {
            cap: crate::ribbon::Cap::from_code(cap),
            ..crate::ribbon::Nib::default()
        };
        let hw = vec![width * 0.5; n];
        crate::ribbon::dash_subpaths(&x[..n], &y[..n], nper, &hw, closed, &nibs, phase, &nib)
    };
    let too_fine = dashed.as_ref().is_some_and(|d| d.too_fine);
    let (x, y, nper) = match &dashed {
        Some(d) => (&d.x[..], &d.y[..], &d.nper[..]),
        None => (x, y, nper),
    };
    let mut pb = PathBuilder::new();
    let mut at = 0usize;
    for (i, &cnt) in nper.iter().enumerate() {
        let cnt = cnt.max(0) as usize;
        if at + cnt > x.len().min(y.len()) || cnt < 2 {
            at += cnt;
            continue;
        }
        pb.move_to(x[at] as f32, y[at] as f32);
        for k in 1..cnt {
            pb.line_to(x[at + k] as f32, y[at + k] as f32);
        }
        let ring = match &dashed {
            Some(d) => d.closed.get(i).copied().unwrap_or(false),
            None => closed,
        };
        if ring {
            pb.close();
        }
        at += cnt;
    }
    let none = || list!(outline = Vec::<f64>::new(), too_fine = too_fine);
    let path = match pb.finish() {
        Some(p) => p,
        None => return none(),
    };
    let stroke = Stroke {
        width: width as f32,
        miter_limit: miter as f32,
        line_cap: match cap {
            1 => LineCap::Butt,
            2 => LineCap::Square,
            _ => LineCap::Round,
        },
        line_join: match join {
            1 => LineJoin::Miter,
            2 => LineJoin::Bevel,
            _ => LineJoin::Round,
        },
        ..Stroke::default()
    };
    let outline = match path.stroke(&stroke, 1.0) {
        Some(o) => o,
        None => return none(),
    };
    // Flatten to polylines: the caller wants coordinates, and a fillable outline
    // of a polyline stroke is straight segments plus arcs, which flatten cleanly.
    let mut subs: Vec<Vec<(f64, f64)>> = Vec::new();
    let mut cur: Vec<(f64, f64)> = Vec::new();
    for seg in outline.segments() {
        use tiny_skia::PathSegment::*;
        match seg {
            MoveTo(p) => {
                if cur.len() >= 2 {
                    subs.push(std::mem::take(&mut cur));
                } else {
                    cur.clear();
                }
                cur.push((p.x as f64, p.y as f64));
            }
            LineTo(p) => cur.push((p.x as f64, p.y as f64)),
            QuadTo(c, p) => flatten_quad(&mut cur, c, p),
            CubicTo(c1, c2, p) => flatten_cubic(&mut cur, c1, c2, p),
            Close => {
                if let Some(&first) = cur.first() {
                    cur.push(first);
                }
                if cur.len() >= 2 {
                    subs.push(std::mem::take(&mut cur));
                } else {
                    cur.clear();
                }
            }
        }
    }
    if cur.len() >= 2 {
        subs.push(cur);
    }
    let mut out =
        Vec::with_capacity(1 + subs.len() + subs.iter().map(|s| s.len() * 2).sum::<usize>());
    out.push(subs.len() as f64);
    for sp in &subs {
        out.push(sp.len() as f64);
    }
    for sp in &subs {
        for p in sp {
            out.push(p.0);
        }
    }
    for sp in &subs {
        for p in sp {
            out.push(p.1);
        }
    }
    list!(outline = out, too_fine = too_fine)
}

/// Flatten a quadratic segment into line segments at roughly pixel accuracy.
/// Expand a stroke whose width varies along it into a fillable outline.
///
/// Input and output are device pixels. Returns `list(outline, too_fine)`:
/// `outline` in the same flat encoding as [`rs_stroke_to_path`],
/// `c(n_subpaths, len1, len2, ..., x..., y...)`, and `too_fine`, whether a
/// subpath was left solid because its dash pattern would cut it into more
/// than 100,000 dashes.
///
/// `hw` is the **half**-width at each vertex, parallel to `x`/`y`, so the caller
/// owns every question about how a width profile is positioned along the line.
/// `arc <= 0` means "auto" (about one point per pixel of arc).
///
/// `dash` is the line type's pattern in multiples of the line width (as
/// `.encode_lty()` gives it; empty for a solid line) and `phase` its start, in
/// line widths. A dashed stroke is cut into its dashes along each subpath
/// first, as a dashed `lwd_profile` line is drawn, and each dash becomes an
/// open ribbon of its own; a closed subpath is cut round its whole ring, a
/// dash across its first vertex turning there as at any other corner. A
/// subpath that cannot be cut (no length, or too fine a pattern) is kept
/// whole while the others are cut.
///
/// This is a separate entry point rather than a flag on `rs_stroke_to_path`
/// because the two are genuinely different generators -- tiny-skia's stroker
/// versus our own offsetter (see `ribbon.rs`). Keeping them apart means a scene
/// with no width profile takes byte-for-byte the path it always took.
///
/// @keywords internal
#[extendr]
// An R entry point: one parameter per argument of the R caller.
#[allow(clippy::too_many_arguments)]
fn rs_stroke_to_path_var(
    x: &[f64],
    y: &[f64],
    nper: &[i32],
    closed: bool,
    hw: &[f64],
    cap: i32,
    join: i32,
    miter: f64,
    arc: i32,
    dash: &[f64],
    phase: f64,
) -> List {
    let nib = crate::ribbon::Nib {
        cap: crate::ribbon::Cap::from_code(cap),
        join: crate::ribbon::Join::from_code(join),
        miter: if miter.is_finite() && miter > 0.0 {
            miter
        } else {
            10.0
        },
        arc: if arc > 0 { arc as usize } else { 0 },
    };
    let nibs: Vec<f32> = dash.iter().map(|&d| d as f32).collect();
    let dashed = crate::ribbon::dash_subpaths(x, y, nper, hw, closed, &nibs, phase, &nib);
    let too_fine = dashed.as_ref().is_some_and(|d| d.too_fine);
    let (ox, oy, onper) = match &dashed {
        Some(d) => crate::ribbon::variable_stroke_each(&d.x, &d.y, &d.nper, &d.hw, &d.closed, &nib),
        None => crate::ribbon::variable_stroke(x, y, nper, hw, closed, &nib),
    };
    if onper.is_empty() {
        return list!(outline = Vec::<f64>::new(), too_fine = too_fine);
    }
    let mut out = Vec::with_capacity(1 + onper.len() + ox.len() + oy.len());
    out.push(onper.len() as f64);
    for &len in &onper {
        out.push(len as f64);
    }
    out.extend_from_slice(&ox);
    out.extend_from_slice(&oy);
    list!(outline = out, too_fine = too_fine)
}

fn flatten_quad(out: &mut Vec<(f64, f64)>, c: tiny_skia::Point, p: tiny_skia::Point) {
    let a = *out.last().unwrap_or(&(c.x as f64, c.y as f64));
    let steps = curve_steps(a, (p.x as f64, p.y as f64));
    for i in 1..=steps {
        let t = i as f64 / steps as f64;
        let mt = 1.0 - t;
        out.push((
            mt * mt * a.0 + 2.0 * mt * t * c.x as f64 + t * t * p.x as f64,
            mt * mt * a.1 + 2.0 * mt * t * c.y as f64 + t * t * p.y as f64,
        ));
    }
}

/// Flatten a cubic segment into line segments at roughly pixel accuracy.
fn flatten_cubic(
    out: &mut Vec<(f64, f64)>,
    c1: tiny_skia::Point,
    c2: tiny_skia::Point,
    p: tiny_skia::Point,
) {
    let a = *out.last().unwrap_or(&(c1.x as f64, c1.y as f64));
    let steps = curve_steps(a, (p.x as f64, p.y as f64));
    for i in 1..=steps {
        let t = i as f64 / steps as f64;
        let mt = 1.0 - t;
        out.push((
            mt * mt * mt * a.0
                + 3.0 * mt * mt * t * c1.x as f64
                + 3.0 * mt * t * t * c2.x as f64
                + t * t * t * p.x as f64,
            mt * mt * mt * a.1
                + 3.0 * mt * mt * t * c1.y as f64
                + 3.0 * mt * t * t * c2.y as f64
                + t * t * t * p.y as f64,
        ));
    }
}

/// Segment count for flattening: proportional to the chord, clamped so a tiny
/// join does not cost 24 points and a long sweep is still smooth.
fn curve_steps(a: (f64, f64), b: (f64, f64)) -> usize {
    let d = ((b.0 - a.0).powi(2) + (b.1 - a.1).powi(2)).sqrt();
    (d.ceil() as usize).clamp(2, 24)
}

/// Decode a PNG file to straight (un-premultiplied) RGBA.
///
/// Returns `c(width, height, r, g, b, a, r, g, b, a, ...)` -- the two dimensions
/// followed by the pixels in row-major order, top-left first. The `png` crate is
/// already vendored for the encode path, so this needs no new dependency and no
/// R-side image package.
///
/// @param path Path to a PNG file.
/// @keywords internal
#[extendr]
fn rs_read_png(path: &str) -> crate::Fallible<Vec<i32>> {
    crate::fallible(|| {
        let file = match std::fs::File::open(path) {
            Ok(f) => f,
            Err(e) => return Err(r_error(format!("cannot open '{path}': {e}"))),
        };
        let mut decoder = png::Decoder::new(std::io::BufReader::new(file));
        // Expand palette and sub-byte images to 8-bit samples (and a tRNS chunk to
        // alpha), and drop 16-bit to 8. Without it an indexed PNG came back as grey
        // palette indices and a 1-, 2- or 4-bit one as packed bytes.
        decoder.set_transformations(png::Transformations::EXPAND | png::Transformations::STRIP_16);
        let mut reader = match decoder.read_info() {
            Ok(r) => r,
            Err(e) => return Err(r_error(format!("not a readable PNG: {e}"))),
        };
        // The RGBA result is 16 bytes a pixel (four i32s), sized from the header
        // before any pixel is decoded, so a small file declaring a vast image would
        // ask for gigabytes. Refuse it before allocating.
        const MAX_PNG_PX: u64 = 1 << 27;
        let (hw, hh) = (reader.info().width, reader.info().height);
        if hw as u64 * hh as u64 > MAX_PNG_PX {
            return Err(r_error(format!(
                "PNG too large: {hw} x {hh} px exceeds the {MAX_PNG_PX} px limit"
            )));
        }
        let mut buf = vec![0u8; reader.output_buffer_size().unwrap_or(0)];
        let info = match reader.next_frame(&mut buf) {
            Ok(i) => i,
            Err(e) => return Err(r_error(format!("cannot decode PNG: {e}"))),
        };

        let (w, h) = (info.width as usize, info.height as usize);
        let src = &buf[..info.buffer_size()];
        // Normalise what the decoder produced (gray / gray+alpha / RGB / RGBA; the
        // transformations above make it 8-bit) to straight 8-bit RGBA.
        let step = match info.bit_depth {
            png::BitDepth::Sixteen => 2usize,
            _ => 1usize,
        };
        let chans = info.color_type.samples();
        let mut out = Vec::with_capacity(2 + w * h * 4);
        out.push(w as i32);
        out.push(h as i32);
        for px in 0..(w * h) {
            let at = px * chans * step;
            if at + (chans - 1) * step >= src.len() {
                return Err(r_error("truncated PNG pixel data"));
            }
            let s = |c: usize| src[at + c * step] as i32;
            let (r, g, b, a) = match chans {
                1 => (s(0), s(0), s(0), 255),
                2 => (s(0), s(0), s(0), s(1)),
                3 => (s(0), s(1), s(2), 255),
                _ => (s(0), s(1), s(2), s(3)),
            };
            out.extend_from_slice(&[r, g, b, a]);
        }
        Ok(out)
    })
}

// Macro to generate exports.
// This ensures exported functions are registered with R.
// See corresponding C code in `entrypoint.c`.
/// Largest axis-aligned empty rectangle in `region`, avoiding `boxes`.
///
/// @param boxes Flat numeric `c(x0, y0, x1, y1, ...)` of obstacles.
/// @param region Numeric `c(x0, y0, x1, y1)` to search within.
/// @param nx,ny Grid resolution; the answer is exact on this grid.
/// @return Numeric `c(x0, y0, x1, y1)`, all zero if there is no room.
/// @keywords internal
#[extendr]
fn rs_largest_empty_rect(
    boxes: &[f64],
    region: &[f64],
    nx: i32,
    ny: i32,
) -> crate::Fallible<Vec<f64>> {
    crate::fallible(|| {
        if region.len() < 4 {
            return Ok(vec![0.0; 4]);
        }
        let r = [region[0], region[1], region[2], region[3]];
        let (nx, ny) = (nx.max(1) as usize, ny.max(1) as usize);
        // The search allocates an `nx * ny` occupancy grid; `vl_empty_region(grid =)`
        // passes the resolution through, so a huge grid would abort the session.
        const MAX_CELLS: usize = 1 << 24;
        if nx.saturating_mul(ny) > MAX_CELLS {
            return Err(r_error(format!(
                "empty-region grid too large: {nx} x {ny} cells exceeds the {MAX_CELLS} cell limit"
            )));
        }
        Ok(place::largest_empty_rect(boxes, r, nx, ny).to_vec())
    })
}

/// Every overlapping pair among `boxes`, as flat 1-based index pairs.
///
/// @param boxes Flat numeric `c(x0, y0, x1, y1, ...)`.
/// @param pad Grow every box outward by this much before testing.
/// @return Flat `c(i1, j1, i2, j2, ...)`, 1-based, low index first.
/// @keywords internal
#[extendr]
fn rs_box_overlaps(boxes: &[f64], pad: f64) -> Vec<i32> {
    place::box_overlaps(boxes, pad)
        .into_iter()
        .map(|i| i + 1)
        .collect()
}

/// Convex or concave hull of a point set, as 1-based point indices in order.
///
/// @param x,y Point coordinates.
/// @param concavity Threshold; non-finite or non-positive gives the convex hull.
/// @return Integer vector of 1-based indices.
/// @keywords internal
#[extendr]
fn rs_hull(x: &[f64], y: &[f64], concavity: f64) -> Vec<i32> {
    let idx = if concavity.is_finite() && concavity > 0.0 {
        place::concave_hull(x, y, concavity)
    } else {
        place::convex_hull(x, y)
    };
    idx.into_iter().map(|i| i as i32 + 1).collect()
}

/// Boolean operation over two sets of closed rings.
///
/// @param ax,ay,anper,bx,by,bnper Flat ring coordinates and per-ring lengths.
/// @param op 0 union, 1 intersect, 2 difference, 3 xor.
/// @param even_odd Interpret the inputs with the even-odd rule.
/// @return List of `x`, `y`, `nper`.
/// @keywords internal
#[extendr]
// An R entry point: one parameter per argument of the R caller.
#[allow(clippy::too_many_arguments)]
fn rs_path_op(
    ax: &[f64],
    ay: &[f64],
    anper: &[i32],
    bx: &[f64],
    by: &[f64],
    bnper: &[i32],
    op: i32,
    even_odd: bool,
) -> List {
    let (x, y, nper) = booleans::path_op(
        ax,
        ay,
        anper,
        bx,
        by,
        bnper,
        booleans::Op::from_code(op),
        even_odd,
    );
    list!(x = x, y = y, nper = nper)
}

/// Marching-squares contour segments at one level.
///
/// @param z Row-major grid values, `nx` wide by `ny` tall.
/// @param nx,ny Grid dimensions.
/// @param level Contour level.
/// @return Flat `c(x0, y0, x1, y1, ...)` in grid coordinates.
/// @keywords internal
#[extendr]
fn rs_contour(z: &[f64], nx: i32, ny: i32, level: f64) -> Vec<f64> {
    contour::marching_squares(z, nx.max(0) as usize, ny.max(0) as usize, level).coords
}

/// Marching-squares contours at one level, chained into polylines.
///
/// @param z Row-major grid values, `nx` wide by `ny` tall.
/// @param nx,ny Grid dimensions.
/// @param level Contour level.
/// @return List of `x`, `y`, `nper`, `closed` in grid coordinates.
/// @keywords internal
#[extendr]
fn rs_contour_lines(z: &[f64], nx: i32, ny: i32, level: f64) -> List {
    let segs = contour::marching_squares(z, nx.max(0) as usize, ny.max(0) as usize, level);
    let (x, y, nper, closed) = contour::chain(&segs.coords);
    list!(x = x, y = y, nper = nper, closed = closed)
}

/// Parse SVG path data into flattened rings.
///
/// @param d The `d` attribute of an SVG `<path>`.
/// @return List of `x`, `y`, `nper`, `closed`.
/// @keywords internal
#[extendr]
fn rs_svg_path(d: &str) -> List {
    let p = svgpath::parse(d);
    list!(x = p.x, y = p.y, nper = p.nper, closed = p.closed)
}

/// Write several scenes as the pages of one PDF.
///
/// @param scenes A list of compiled scenes.
/// @param path Output file.
/// @return Degradation warnings, de-duplicated across pages.
/// @keywords internal
#[extendr]
fn rs_pdf_pages(scenes: List, path: &str) -> crate::Fallible<Vec<String>> {
    crate::fallible(|| Ok(scene::pdf_pages(scenes, Some(path))?.0))
}

/// Several scenes as the pages of one PDF, returned as raw bytes.
///
/// @param scenes A list of compiled scenes.
/// @return A list of `bytes` and `warnings`.
/// @keywords internal
#[extendr]
fn rs_pdf_pages_raw(scenes: List) -> crate::Fallible<List> {
    crate::fallible(|| {
        let (warnings, bytes) = scene::pdf_pages(scenes, None)?;
        Ok(list!(bytes = bytes, warnings = warnings))
    })
}

/// Several scenes as the slides of one PowerPoint file.
///
/// @param scenes A list of compiled scenes.
/// @param outline_text Write text as glyph outlines.
/// @param title The presentation title (empty: the first scene's).
/// @return A list of `bytes` and `warnings`.
/// @keywords internal
#[extendr]
fn rs_pptx_pages(scenes: List, outline_text: bool, title: &str) -> crate::Fallible<List> {
    crate::fallible(|| {
        let (warnings, bytes) = scene::pptx_pages(scenes, outline_text, title)?;
        Ok(list!(bytes = Raw::from_bytes(&bytes), warnings = warnings))
    })
}

extendr_module! {
    mod vellum;
    fn rs_backend_info;
    fn rs_clear_glyph_cache;
    fn rs_clear_subraster_cache;
    fn rs_subraster_stats;
    fn rs_glyph_sprite_stats;
    fn rs_read_png;
    fn rs_cvd_oklab;
    fn rs_stroke_to_path;
    fn rs_stroke_to_path_var;
    fn rs_set_profiling;
    fn rs_take_node_times;
    fn rs_largest_empty_rect;
    fn rs_box_overlaps;
    fn rs_hull;
    fn rs_path_op;
    fn rs_contour;
    fn rs_contour_lines;
    fn rs_svg_path;
    fn rs_pdf_pages;
    fn rs_pdf_pages_raw;
    fn rs_pptx_pages;
    use scene;
    use aggregate;
    use math;
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    /// The signatures (up to the opening brace) of the functions R calls: every
    /// `fn` after an `#[extendr]` attribute or inside an `#[extendr] impl`.
    fn exported_signatures(src: &str) -> Vec<String> {
        let lines: Vec<&str> = src.lines().collect();
        let mut out = Vec::new();
        let mut i = 0;
        while i < lines.len() {
            // `#[extendr]` or `#[extendr(...)]` on an item; an argument's
            // `#[extendr(default = ...)]` has the argument after it.
            let attr = lines[i].trim();
            if !(attr.starts_with("#[extendr") && attr.ends_with(']')) {
                i += 1;
                continue;
            }
            let mut j = i + 1;
            while lines[j].trim_start().starts_with("//") || lines[j].trim_start().starts_with("#[")
            {
                j += 1;
            }
            let is_impl = lines[j].starts_with("impl");
            let mut depth = 0i32;
            let mut k = j;
            loop {
                let line = lines[k];
                let starts_fn = line.trim_start().starts_with("fn ")
                    || line.trim_start().starts_with("pub fn ");
                if starts_fn && (!is_impl || depth == 1) {
                    let mut sig = String::new();
                    let mut s = k;
                    while !lines[s].trim_end().ends_with('{') {
                        sig.push_str(lines[s]);
                        s += 1;
                    }
                    sig.push_str(lines[s]);
                    out.push(sig);
                    if !is_impl {
                        break;
                    }
                }
                depth += line.matches('{').count() as i32 - line.matches('}').count() as i32;
                k += 1;
                if is_impl && depth == 0 && k > j + 1 {
                    break;
                }
            }
            i = k;
        }
        out
    }

    fn rust_files(dir: &Path, out: &mut Vec<std::path::PathBuf>) {
        for entry in std::fs::read_dir(dir).unwrap() {
            let path = entry.unwrap().path();
            if path.is_dir() {
                rust_files(&path, out);
            } else if path.extension().is_some_and(|e| e == "rs") {
                out.push(path);
            }
        }
    }

    // A bare `Result` from an exported function raises its error with a panic;
    // `Fallible` raises it on webR without unwinding.
    #[test]
    fn exported_functions_that_can_fail_return_fallible() {
        let mut files = Vec::new();
        rust_files(
            &Path::new(env!("CARGO_MANIFEST_DIR")).join("src"),
            &mut files,
        );
        let sources: Vec<_> = files
            .iter()
            .map(|f| (f, std::fs::read_to_string(f).unwrap()))
            .collect();
        // Type aliases of a `Result`, which would hide one from a plain search.
        let aliases: Vec<String> = sources
            .iter()
            .flat_map(|(_, src)| src.lines())
            .filter_map(|line| {
                let rest = line.trim().split_once("type ")?.1;
                let (name, rhs) = rest.split_once('=')?;
                let name = name.split('<').next()?.trim();
                rhs.contains("Result").then(|| name.to_string())
            })
            .collect();
        let mut seen = 0;
        let mut bare = Vec::new();
        for (file, src) in &sources {
            for sig in exported_signatures(src) {
                seen += 1;
                let ret = sig.split_once("->").map_or("", |(_, r)| r);
                let names_result = ret
                    .split(|c: char| !c.is_alphanumeric() && c != '_')
                    .any(|w| w.ends_with("Result") || aliases.iter().any(|a| a == w));
                if names_result {
                    bare.push(format!("{}: {}", file.display(), sig.trim()));
                }
            }
        }
        assert!(seen > 30, "found only {seen} exported functions");
        assert!(bare.is_empty(), "return `Fallible`:\n{}", bare.join("\n"));
    }
}

//! Paths as DrawingML shapes: geometry, fills, lines and dashes, and the
//! merging of point marks into a few multi-path shapes.

use super::*;

impl DmlBackend {
    /// The `a:custGeom` for `paths` (one `a:path` each) in the box at
    /// `(x0, y0)` of size `w` x `h` (EMU). `open` marks a stroke-only shape whose
    /// paths must not be filled. `arcs` writes an ellipse as two `a:arcTo`
    /// halves rather than its curves: a few dozen bytes, for the many circles
    /// of a merged point layer.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn cust_geom(
        &self,
        paths: &[DevPath],
        x0: i64,
        y0: i64,
        w: i64,
        h: i64,
        open: bool,
        arcs: bool,
    ) -> String {
        use std::fmt::Write;
        let mut s = String::from(
            "<a:custGeom><a:avLst/><a:gdLst/><a:ahLst/><a:cxnLst/>\
             <a:rect l=\"l\" t=\"t\" r=\"r\" b=\"b\"/><a:pathLst>",
        );
        for p in paths {
            let _ = write!(s, "<a:path w=\"{w}\" h=\"{h}\"");
            if open {
                s.push_str(" fill=\"none\"");
            }
            s.push('>');
            if arcs && is_ellipse(p) {
                if let Some(b) = p.bounds() {
                    let (ex0, ex1) = (self.ex(b[0]) as f64, self.ex(b[2]) as f64);
                    let (ey0, ey1) = (self.ey(b[1]) as f64, self.ey(b[3]) as f64);
                    let (wr, hr) = (((ex1 - ex0) / 2.0).round(), ((ey1 - ey0) / 2.0).round());
                    let _ = write!(
                        s,
                        "<a:moveTo><a:pt x=\"{}\" y=\"{}\"/></a:moveTo>\
                         <a:arcTo wR=\"{wr}\" hR=\"{hr}\" stAng=\"0\" swAng=\"10800000\"/>\
                         <a:arcTo wR=\"{wr}\" hR=\"{hr}\" stAng=\"10800000\" swAng=\"10800000\"/>\
                         <a:close/></a:path>",
                        ex1 as i64 - x0,
                        ((ey0 + ey1) / 2.0).round() as i64 - y0,
                    );
                    continue;
                }
            }
            let pt = |s: &mut String, (x, y): Pt| {
                let _ = write!(
                    s,
                    "<a:pt x=\"{}\" y=\"{}\"/>",
                    self.ex(x) - x0,
                    self.ey(y) - y0
                );
            };
            for seg in &p.segs {
                match *seg {
                    Seg::Move(a) => {
                        s.push_str("<a:moveTo>");
                        pt(&mut s, a);
                        s.push_str("</a:moveTo>");
                    }
                    Seg::Line(a) => {
                        s.push_str("<a:lnTo>");
                        pt(&mut s, a);
                        s.push_str("</a:lnTo>");
                    }
                    Seg::Quad(c, a) => {
                        s.push_str("<a:quadBezTo>");
                        pt(&mut s, c);
                        pt(&mut s, a);
                        s.push_str("</a:quadBezTo>");
                    }
                    Seg::Cubic(c1, c2, a) => {
                        s.push_str("<a:cubicBezTo>");
                        pt(&mut s, c1);
                        pt(&mut s, c2);
                        pt(&mut s, a);
                        s.push_str("</a:cubicBezTo>");
                    }
                    Seg::Close => s.push_str("<a:close/>"),
                }
            }
            s.push_str("</a:path>");
        }
        s.push_str("</a:pathLst></a:custGeom>");
        s
    }

    /// Write one `p:sp` from device-px `paths` with the given fill and line XML.
    /// `filled` false marks open, stroke-only geometry; `pad` is how far the
    /// outline reaches past the geometry (device px). Returns false when there
    /// was nothing to draw. A point mark is held back to be merged with the
    /// rest of its layer (see [`DmlBackend::flush_points`]).
    pub(super) fn emit_geom(
        &mut self,
        name: &str,
        paths: &[DevPath],
        fill: &str,
        ln: &str,
        filled: bool,
        pad: f64,
    ) -> bool {
        let Some(bb) = bounds_of(paths) else {
            return false;
        };
        if self.off_page(bb) {
            return false;
        }
        if self.marker_armed || self.in_circles {
            // An outline of unknown reach overlaps everything: never merged.
            let pad = if pad.is_finite() {
                pad.max(0.0)
            } else {
                f64::INFINITY
            };
            self.points.push(PendingMark {
                name: name.to_string(),
                paths: paths.to_vec(),
                fill: fill.to_string(),
                ln: ln.to_string(),
                filled,
                reach: [bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad],
            });
            return true;
        }
        self.flush_points();
        self.write_geom(name, paths, fill, ln, filled, bb, None);
        true
    }

    /// Write the held-back point marks. A mark goes one level above every
    /// earlier mark it could overlap, so overlapping marks keep their order
    /// while marks on one level are disjoint; each level then writes one shape
    /// per style, with one `a:path` per mark. Disjoint paths paint the same
    /// whether an application fills a shape's paths separately or together,
    /// so the merged shapes draw exactly what one shape per mark drew.
    pub(super) fn flush_points(&mut self) {
        let marks = std::mem::take(&mut self.points);
        if marks.is_empty() {
            return;
        }
        let level = point_levels(&marks.iter().map(|m| m.reach).collect::<Vec<_>>());
        // Shapes in drawing order: by level, then by each style's first mark.
        let mut shapes: Vec<(usize, Vec<usize>)> = Vec::new();
        let mut index: HashMap<(usize, &str, &str, bool, usize), usize> = HashMap::new();
        for (i, m) in marks.iter().enumerate() {
            // A gradient or picture fill is laid out over the shape's box, so
            // only solid paint can be shared by several marks.
            let solid = |x: &str| {
                !(x.contains("<a:gradFill")
                    || x.contains("<a:blipFill")
                    || x.contains("<a:pattFill"))
            };
            let alone = if solid(&m.fill) && solid(&m.ln) {
                0
            } else {
                i + 1
            };
            let k = (level[i], m.fill.as_str(), m.ln.as_str(), m.filled, alone);
            match index.get(&k) {
                // A full shape starts another (see `MAX_MARKS`).
                Some(&s) if shapes[s].1.len() < MAX_MARKS => shapes[s].1.push(i),
                _ => {
                    index.insert(k, shapes.len());
                    shapes.push((level[i], vec![i]));
                }
            }
        }
        shapes.sort_by_key(|(lv, items)| (*lv, items[0]));
        for (_, items) in shapes {
            let first = &marks[items[0]];
            let paths: Vec<DevPath> = items
                .iter()
                .flat_map(|&i| marks[i].paths.iter().cloned())
                .collect();
            let Some(bb) = bounds_of(&paths) else {
                continue;
            };
            if items.len() == 1 {
                self.write_geom(
                    &first.name,
                    &paths,
                    &first.fill,
                    &first.ln,
                    first.filled,
                    bb,
                    None,
                );
                continue;
            }
            // Each mark's own box, so a group opacity folded over the shape
            // still sees which marks overlap other shapes.
            let boxes: Vec<Bounds> = items
                .iter()
                .filter_map(|&i| bounds_of(&marks[i].paths))
                .map(|b| {
                    let (x0, y0, w, h) = self.emu_box(b);
                    [x0, y0, x0 + w, y0 + h]
                })
                .collect();
            self.write_geom(
                "Points",
                &paths,
                &first.fill,
                &first.ln,
                first.filled,
                bb,
                Some(boxes),
            );
        }
    }

    /// Write one `p:sp` (see [`DmlBackend::emit_geom`]) covering device-px
    /// bounds `bb`. `items` are the boxes of the marks a merged shape holds.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn write_geom(
        &mut self,
        name: &str,
        paths: &[DevPath],
        fill: &str,
        ln: &str,
        filled: bool,
        bb: [f64; 4],
        items: Option<Vec<Bounds>>,
    ) {
        let (x0, y0, w, h) = self.emu_box(bb);
        let geom = match (paths, rect_of(paths)) {
            // An axis-aligned rectangle stays a real rectangle when edited.
            ([_], Some(_)) if filled => prst("rect"),
            ([p], _) if filled && is_ellipse(p) => prst("ellipse"),
            _ => self.cust_geom(paths, x0, y0, w, h, !filled, items.is_some()),
        };
        // A filled shape with an outline paints the inner half of the line
        // over its fill; overlapping glyph paths paint twice too.
        // A merged shape's marks are disjoint by construction (they may only
        // touch), so only a lone shape's paths are checked against each other.
        let overlaps_itself = (!fill.is_empty() && !ln.is_empty())
            || (paths.len() > 1 && items.is_none() && {
                let boxes: Vec<[f64; 4]> = paths.iter().filter_map(|p| p.bounds()).collect();
                any_overlap(&boxes)
            });
        if overlaps_itself {
            self.out().self_overlap = true;
        }
        let id = self.id();
        let fill = if fill.is_empty() { "<a:noFill/>" } else { fill };
        let ln = if ln.is_empty() {
            "<a:ln><a:noFill/></a:ln>".to_string()
        } else {
            ln.to_string()
        };
        let xml = format!(
            "<p:sp><p:nvSpPr><p:cNvPr id=\"{id}\" name=\"{name} {id}\"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>\
             <p:spPr><a:xfrm><a:off x=\"{x0}\" y=\"{y0}\"/><a:ext cx=\"{w}\" cy=\"{h}\"/></a:xfrm>\
             {geom}{fill}{ln}</p:spPr></p:sp>"
        );
        let b = [x0, y0, x0 + w, y0 + h];
        match items {
            None => self.push(&xml, b),
            Some(items) => self.splice(&xml, b, items, false),
        }
    }

    /// The fill XML for a paint (empty for no fill). Gradient and pattern
    /// geometry is in local px placed by `t`; DrawingML lays them out relative
    /// to the shape's box, `bb` (device px).
    // The negated comparison is meant: it is also true for NaN.
    #[allow(clippy::neg_cmp_op_on_partial_ord)]
    pub(super) fn fill_xml(
        &mut self,
        paint: &ResolvedPaint,
        t: Transform,
        bb: Option<[f64; 4]>,
    ) -> String {
        let bb = bb.unwrap_or([0.0, 0.0, 1.0, 1.0]);
        match paint {
            ResolvedPaint::Solid(c) => solid_fill(*c, 1.0),
            ResolvedPaint::Hatch { .. } => String::new(),
            ResolvedPaint::Linear {
                x1,
                y1,
                x2,
                y2,
                stops,
                extend,
            } => {
                let p1 = map_pt(t, tiny_skia::Point::from_xy(*x1 as f32, *y1 as f32));
                let p2 = map_pt(t, tiny_skia::Point::from_xy(*x2 as f32, *y2 as f32));
                let (dx, dy) = (p2.0 - p1.0, p2.1 - p1.1);
                let d = dx.hypot(dy);
                if !(d > 0.0) || stops.is_empty() {
                    return solid_fill(stops.last().map(|s| s.color).unwrap_or(Rgba::BLACK), 1.0);
                }
                let (ux, uy) = (dx / d, dy / d);
                // DrawingML's linear gradient runs along `ang` across the box:
                // 0 where the line through the box's trailing corner crosses the
                // axis, 1 at the leading corner (the box projected on the axis).
                let (w, h) = (bb[2] - bb[0], bb[3] - bb[1]);
                let len = (w * ux).abs() + (h * uy).abs();
                let (cx, cy) = ((bb[0] + bb[2]) / 2.0, (bb[1] + bb[3]) / 2.0);
                let c = (cx - p1.0) * ux + (cy - p1.1) * uy;
                let (t0, t1) = ((c - len / 2.0) / d, (c + len / 2.0) / d);
                let gs = self.gradient_stops(stops, *extend, t0, t1);
                let ang = (uy.atan2(ux).to_degrees().rem_euclid(360.0) * 60_000.0).round() as i64
                    % 21_600_000;
                format!("<a:gradFill flip=\"none\" rotWithShape=\"1\">{gs}<a:lin ang=\"{ang}\" scaled=\"0\"/></a:gradFill>")
            }
            ResolvedPaint::Radial {
                cx,
                cy,
                r,
                fx,
                fy,
                fr,
                stops,
                extend,
            } => {
                if stops.is_empty() {
                    return String::new();
                }
                if fx != cx || fy != cy {
                    self.warn("a radial gradient's focal point is moved to its centre");
                }
                let (ccx, ccy) = map_pt(t, tiny_skia::Point::from_xy(*cx as f32, *cy as f32));
                let det = (t.sx as f64 * t.sy as f64 - t.kx as f64 * t.ky as f64).abs();
                let sc = det.sqrt();
                let (rr, ff) = (r * sc, fr * sc);
                // A circle path gradient runs from the centre (0) to the
                // corner of the box farthest from it (1).
                let far = [
                    (bb[0], bb[1]),
                    (bb[2], bb[1]),
                    (bb[0], bb[3]),
                    (bb[2], bb[3]),
                ]
                .iter()
                .map(|(x, y)| (x - ccx).hypot(y - ccy))
                .fold(0.0, f64::max);
                let span = rr - ff;
                if !(span > 0.0) || !(far > 0.0) {
                    return solid_fill(stops.last().unwrap().color, 1.0);
                }
                let (t0, t1) = (-ff / span, (far - ff) / span);
                let gs = self.gradient_stops(stops, *extend, t0, t1);
                let (w, h) = ((bb[2] - bb[0]).max(1e-9), (bb[3] - bb[1]).max(1e-9));
                let pc = |v: f64| (v * 100_000.0).round() as i64;
                format!(
                    "<a:gradFill flip=\"none\" rotWithShape=\"1\">{gs}<a:path path=\"circle\">\
                     <a:fillToRect l=\"{}\" t=\"{}\" r=\"{}\" b=\"{}\"/></a:path></a:gradFill>",
                    pc((ccx - bb[0]) / w),
                    pc((ccy - bb[1]) / h),
                    pc((bb[2] - ccx) / w),
                    pc((bb[3] - ccy) / h),
                )
            }
            ResolvedPaint::Pattern {
                tile,
                tw,
                th,
                x,
                y,
                w,
                h,
                extend,
                opacity,
            } => {
                // A tiled picture fill. The tile's PNG declares the resolution
                // that makes one tile exactly one cell, so it tiles at 100%.
                let (sx, sy) = (
                    (t.sx as f64).hypot(t.ky as f64),
                    (t.kx as f64).hypot(t.sy as f64),
                );
                let (cw, ch) = (w * sx, h * sy);
                if !(cw > 0.0 && ch > 0.0) || *tw == 0 || *th == 0 {
                    return String::new();
                }
                let o = map_pt(
                    t,
                    tiny_skia::Point::from_xy((x - w / 2.0) as f32, (y - h / 2.0) as f32),
                );
                let dpi = EMU_PER_INCH / self.k;
                let ppm = |px: u32, dev: f64| {
                    ((px as f64) / (dev / dpi * 0.0254)).round().max(1.0) as u32
                };
                let Some(png) = png_with_density(tile, *tw, *th, ppm(*tw, cw), ppm(*th, ch)) else {
                    return String::new();
                };
                let token = self.media_ref(png);
                let (cwe, che) = (cw * self.k, ch * self.k);
                let tx = ((o.0 - bb[0]) * self.k).rem_euclid(cwe).round() as i64;
                let ty = ((o.1 - bb[1]) * self.k).rem_euclid(che).round() as i64;
                let flip = if matches!(extend, Extend::Reflect) {
                    "xy"
                } else {
                    "none"
                };
                let alpha = if *opacity < 1.0 {
                    format!(
                        "<a:alphaModFix amt=\"{}\"/>",
                        (opacity.max(0.0) as f64 * 100_000.0).round() as i64
                    )
                } else {
                    String::new()
                };
                format!(
                    "<a:blipFill dpi=\"0\" rotWithShape=\"1\"><a:blip r:embed=\"{token}\">{alpha}</a:blip><a:srcRect/>\
                     <a:tile tx=\"{tx}\" ty=\"{ty}\" sx=\"100000\" sy=\"100000\" flip=\"{flip}\" algn=\"tl\"/></a:blipFill>"
                )
            }
        }
    }

    /// `a:gsLst` for the part `[t0, t1]` of a gradient's parameter (`t` = 0 at
    /// the first stop's position, 1 at the last's), stretched to DrawingML's
    /// 0..100%: the colour at every stop crossing (both sides of a hard stop),
    /// at both ends, minus stops a straight blend between their neighbours
    /// already reproduces.
    // The negated comparison is meant: it is also true for NaN.
    #[allow(clippy::neg_cmp_op_on_partial_ord)]
    pub(super) fn gradient_stops(
        &mut self,
        stops: &[Stop],
        extend: Extend,
        t0: f64,
        t1: f64,
    ) -> String {
        let span = t1 - t0;
        let mut pts: Vec<(f64, Rgba)> = Vec::new();
        if !(span > 0.0) || !span.is_finite() {
            let c = grad_color(stops, extend, t0);
            pts.push((0.0, c));
            pts.push((1.0, c));
        } else {
            let mut ts: Vec<f64> = vec![t0, t1];
            let periods = span.ceil() + 2.0;
            if matches!(extend, Extend::Pad) || periods <= 64.0 {
                let (k0, k1) = match extend {
                    Extend::Pad => (0i64, 0i64),
                    _ => (t0.floor() as i64 - 1, t1.ceil() as i64 + 1),
                };
                for k in k0..=k1 {
                    for st in stops {
                        let o = st.offset as f64;
                        ts.push(k as f64 + o);
                        if matches!(extend, Extend::Reflect) {
                            ts.push(k as f64 + 1.0 - o);
                        }
                    }
                }
            } else {
                self.warn("a gradient repeating many times is approximated");
                for i in 0..=256 {
                    ts.push(t0 + span * i as f64 / 256.0);
                }
            }
            ts.retain(|t| *t >= t0 && *t <= t1);
            ts.sort_by(f64::total_cmp);
            ts.dedup();
            let eps = 1e-9 * span.max(1.0);
            for &tt in &ts {
                let a = grad_color(stops, extend, (tt - eps).max(t0));
                let b = grad_color(stops, extend, (tt + eps).min(t1));
                let pos = (tt - t0) / span;
                pts.push((pos, a));
                if a != b {
                    pts.push((pos, b));
                }
            }
        }
        // Drop stops that interpolation between their neighbours reproduces.
        let mut keep: Vec<(f64, Rgba)> = Vec::with_capacity(pts.len());
        for (i, p) in pts.iter().enumerate() {
            if i == 0 || i == pts.len() - 1 {
                keep.push(*p);
                continue;
            }
            let prev = *keep.last().unwrap();
            let next = pts[i + 1];
            let span = next.0 - prev.0;
            let f = if span > 0.0 {
                (p.0 - prev.0) / span
            } else {
                0.0
            };
            let lerp = |a: u8, b: u8| a as f64 + (b as f64 - a as f64) * f;
            let near = |a: u8, b: u8, c: u8| (lerp(a, b) - c as f64).abs() <= 1.0;
            let redundant = span > 0.0
                && p.0 > prev.0
                && p.0 < next.0
                && near(prev.1.r, next.1.r, p.1.r)
                && near(prev.1.g, next.1.g, p.1.g)
                && near(prev.1.b, next.1.b, p.1.b)
                && near(prev.1.a, next.1.a, p.1.a);
            if !redundant {
                keep.push(*p);
            }
        }
        let mut out = String::from("<a:gsLst>");
        for (pos, c) in keep {
            out.push_str(&format!(
                "<a:gs pos=\"{}\">{}</a:gs>",
                (pos.clamp(0.0, 1.0) * 100_000.0).round() as i64,
                srgb(c, 1.0)
            ));
        }
        out.push_str("</a:gsLst>");
        out
    }

    /// The `a:ln` for a stroke whose lengths scale by `scale` into device px.
    pub(super) fn ln_xml(
        &mut self,
        color: Rgba,
        st: &StrokeStyle,
        scale: f64,
        t: Transform,
        bb: Option<[f64; 4]>,
    ) -> String {
        // DrawingML caps a line at 20116800 EMU (1584 pt).
        let w = self.len(st.width as f64 * scale).clamp(1, 20_116_800);
        let cap = match st.cap {
            LineCap::Butt => "flat",
            LineCap::Round => "rnd",
            LineCap::Square => "sq",
        };
        let fill = match &st.paint {
            None => solid_fill(color, 1.0),
            Some(p) => {
                let f = self.fill_xml(p, t, bb);
                if f.is_empty() {
                    "<a:noFill/>".to_string()
                } else {
                    f
                }
            }
        };
        let dash = self.dash_xml(st);
        let join = match st.join {
            LineJoin::Round => "<a:round/>".to_string(),
            LineJoin::Bevel => "<a:bevel/>".to_string(),
            LineJoin::Mitre => format!(
                "<a:miter lim=\"{}\"/>",
                (st.miter.max(1.0) as f64 * 100_000.0).round() as i64
            ),
        };
        format!("<a:ln w=\"{w}\" cap=\"{cap}\">{fill}{dash}{join}</a:ln>")
    }

    /// `a:custDash` for a dashed stroke: dash and gap lengths in thousandths of
    /// a percent of the line width. A dash phase has no DrawingML equivalent;
    /// it is folded in by rotating the pattern, which is exact for butt caps.
    pub(super) fn dash_xml(&mut self, st: &StrokeStyle) -> String {
        if st.dash.is_empty() || st.width <= 0.0 {
            return String::new();
        }
        let mut cyc: Vec<f64> = st.dash.iter().map(|d| *d as f64).collect();
        let total: f64 = cyc.iter().sum();
        let mut phase = (st.phase as f64).rem_euclid(total.max(f64::MIN_POSITIVE));
        // Find the entry the phase falls in. Rounding can leave the phase a
        // whisker short of a whole cycle (`rem_euclid` of a tiny negative
        // phase), past the last entry: that is no phase at all.
        let mut i = 0;
        let shifted = phase > 0.0 && phase.is_finite();
        if shifted {
            while i < cyc.len() && phase >= cyc[i] {
                phase -= cyc[i];
                i += 1;
            }
        }
        if shifted && i < cyc.len() {
            // Rotate the cycle so it starts `phase` in: entries alternate
            // dash/gap, so keep the parity by padding with zero-length entries.
            let mut rot: Vec<f64> = Vec::with_capacity(cyc.len() + 2);
            if i % 2 == 1 {
                rot.push(0.0); // the pattern now opens in a gap
            }
            rot.push(cyc[i] - phase);
            rot.extend_from_slice(&cyc[i + 1..]);
            rot.extend_from_slice(&cyc[..i]);
            rot.push(phase);
            if rot.len() % 2 == 1 {
                rot.push(0.0);
            }
            let zero_dash = rot.iter().step_by(2).any(|d| *d == 0.0);
            if zero_dash && !matches!(st.cap, LineCap::Butt) {
                self.warn("dash phase is approximated on capped dashes");
            }
            cyc = rot;
        }
        let wd = st.width as f64;
        let pct = |v: f64| ((v / wd) * 100_000.0).round().max(0.0) as i64;
        let mut s = String::from("<a:custDash>");
        for pair in cyc.chunks(2) {
            let d = pct(pair[0]);
            let sp = pct(*pair.get(1).unwrap_or(&0.0));
            s.push_str(&format!("<a:ds d=\"{d}\" sp=\"{sp}\"/>"));
        }
        s.push_str("</a:custDash>");
        s
    }
}

pub(super) fn prst(name: &str) -> String {
    format!("<a:prstGeom prst=\"{name}\"><a:avLst/></a:prstGeom>")
}

/// A gradient's colour at parameter `t`, with `extend` applied outside 0..1,
/// interpolated in straight RGBA between the stops around it.
pub(super) fn grad_color(stops: &[Stop], extend: Extend, t: f64) -> Rgba {
    let Some(first) = stops.first() else {
        return Rgba::BLACK;
    };
    let t = match extend {
        Extend::Pad => t.clamp(0.0, 1.0),
        Extend::Repeat => t - t.floor(),
        Extend::Reflect => {
            let m = t.rem_euclid(2.0);
            if m > 1.0 {
                2.0 - m
            } else {
                m
            }
        }
    };
    if t <= first.offset as f64 {
        return first.color;
    }
    for w in stops.windows(2) {
        let (a, b) = (&w[0], &w[1]);
        if t <= b.offset as f64 {
            let span = (b.offset - a.offset) as f64;
            let f = if span > 0.0 {
                (t - a.offset as f64) / span
            } else {
                1.0
            };
            let l = |x: u8, y: u8| {
                (x as f64 + (y as f64 - x as f64) * f)
                    .round()
                    .clamp(0.0, 255.0) as u8
            };
            return Rgba {
                r: l(a.color.r, b.color.r),
                g: l(a.color.g, b.color.g),
                b: l(a.color.b, b.color.b),
                a: l(a.color.a, b.color.a),
            };
        }
    }
    stops.last().unwrap().color
}

impl DmlBackend {
    pub(super) fn vec_fill(
        &mut self,
        path: &Path,
        transform: Transform,
        paint: &ResolvedPaint,
        rule: FillRule,
        clip: &Clip,
    ) {
        if matches!(paint, ResolvedPaint::Hatch { .. }) {
            return;
        }
        // Far geometry is cut to the page first, as on PNG: clamping each
        // point to `MAX_PX` alone would bend a long line's visible part.
        let fitted;
        let solid = matches!(paint, ResolvedPaint::Solid(_));
        let (path, transform) =
            match super::fit::vector_fill(path, transform, self.w, self.h, solid) {
                super::fit::VecFill::Keep => (path, transform),
                super::fit::VecFill::Draw(p, t) => {
                    fitted = p;
                    (&fitted, t)
                }
                super::fit::VecFill::Skip => return,
            };
        let dp = match self.clip_area(DevPath::from_path(path, transform), rule, clip) {
            Clipped::Drop => return,
            // A cut is already free of overlaps (the overlay resolved them).
            Clipped::Cut(dp) => dp,
            Clipped::Keep(dp) => normalize_fill(dp, rule),
        };
        if dp.is_empty() {
            return;
        }
        let fill = self.fill_xml(paint, transform, dp.bounds());
        if fill.is_empty() {
            return;
        }
        self.emit_geom("Freeform", &[dp], &fill, "", true, 0.0);
    }

    pub(super) fn vec_stroke(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        if stroke.width <= 0.0 {
            return;
        }
        // Far geometry is cut to the page first, as on PNG.
        use super::fit::VecStroke;
        match super::fit::vector_stroke_style(path, transform, stroke, self.w, self.h) {
            VecStroke::Keep => self.vec_stroke_unfitted(path, transform, color, stroke, clip),
            VecStroke::Runs(runs) => {
                for (run, phase) in runs {
                    let style = StrokeStyle {
                        phase,
                        ..stroke.clone()
                    };
                    self.vec_stroke_unfitted(&run, transform, color, &style, clip);
                }
            }
            VecStroke::Outline => self.stroke_outline(path, transform, color, stroke, clip),
            VecStroke::Skip => {}
        }
    }

    /// A stroke whose geometry is in range (see `vec_stroke`).
    pub(super) fn vec_stroke_unfitted(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        // DrawingML lines take no picture fill: a patterned stroke is drawn as
        // its outline, filled with the pattern.
        let patterned = matches!(stroke.paint, Some(ResolvedPaint::Pattern { .. }));
        let Some(scale) = uniform_scale(transform).filter(|_| !patterned) else {
            self.stroke_outline(path, transform, color, stroke, clip);
            return;
        };
        let dp = match self.clip_line(DevPath::from_path(path, transform), clip) {
            Clipped::Drop => return,
            Clipped::Cut(dp) | Clipped::Keep(dp) => dp,
        };
        if dp.is_empty() {
            return;
        }
        let ln = self.ln_xml(color, stroke, scale, transform, dp.bounds());
        let closed = dp_all_closed(&dp);
        let pad = stroke_reach(stroke, scale);
        self.emit_geom("Line", &[dp], "", &ln, closed, pad);
    }

    #[allow(clippy::too_many_arguments)]
    pub(super) fn vec_fill_stroke(
        &mut self,
        path: &Path,
        transform: Transform,
        paint: &ResolvedPaint,
        rule: FillRule,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        // One shape with both a fill and an outline, as a user would draw it,
        // when the outline can be a DrawingML line: the geometry must not need
        // rewriting for the fill rule (that would change where the outline runs)
        // and the pen must scale uniformly.
        let scale = uniform_scale(transform);
        let dp = DevPath::from_path(path, transform);
        let boxes = dp.subpath_bounds();
        let plain = boxes.len() <= 1 || !any_overlap(&boxes);
        // A shape the clip cuts is drawn as its cut fill and its cut outline.
        let cov = self.coverage(dp.bounds(), clip);
        if cov == Coverage::Outside {
            return;
        }
        if cov == Coverage::Partial
            || scale.is_none()
            || !plain
            || matches!(paint, ResolvedPaint::Hatch { .. })
            || matches!(stroke.paint, Some(ResolvedPaint::Pattern { .. }))
            || stroke.width <= 0.0
            || !matches!(
                super::fit::vector_stroke_style(path, transform, stroke, self.w, self.h),
                super::fit::VecStroke::Keep
            )
        {
            self.vec_fill(path, transform, paint, rule, clip);
            self.vec_stroke(path, transform, color, stroke, clip);
            return;
        }
        if dp.is_empty() {
            return;
        }
        let bb = dp.bounds();
        let fill = self.fill_xml(paint, transform, bb);
        let ln = self.ln_xml(color, stroke, scale.unwrap_or(1.0), transform, bb);
        let pad = stroke_reach(stroke, scale.unwrap_or(1.0));
        self.emit_geom("Freeform", &[dp], &fill, &ln, true, pad);
    }
}

/// How far a stroke drawn under a uniform `scale` reaches past its geometry,
/// in device px: half the line width; a square cap reaches a half-width
/// diagonal (`half * sqrt 2`) past an end, and a miter join up to the miter
/// limit's worth.
pub(super) fn stroke_reach(st: &StrokeStyle, scale: f64) -> f64 {
    let half = st.width as f64 * scale / 2.0;
    let cap = match st.cap {
        crate::color::LineCap::Square => half * std::f64::consts::SQRT_2,
        _ => half,
    };
    let join = match st.join {
        crate::color::LineJoin::Mitre => half * (st.miter as f64).max(1.0),
        _ => half,
    };
    cap.max(join)
}

/// The level of each box (see [`DmlBackend::flush_points`]): one above the
/// highest earlier box it overlaps (touching edges do not count).
///
/// Boxes are found through a uniform grid of cells half a typical box in
/// size, so a typical box covers at least one cell whole. A box covering a
/// cell overlaps every later box reaching into that cell and outranks every
/// earlier one there, so the cell keeps only the highest such level (its
/// floor) and the boxes registered since that only reach in partly. A dense
/// layer then stays linear: each cell holds a handful of boxes.
pub(super) fn point_levels(boxes: &[[f64; 4]]) -> Vec<usize> {
    #[derive(Default)]
    struct Cell {
        /// One above the highest level of a box covering the cell (0: none).
        floor: usize,
        /// Boxes reaching partly into the cell, above the floor.
        part: Vec<usize>,
    }
    let n = boxes.len();
    let mut level = vec![0usize; n];
    if n < 2 {
        return level;
    }
    let mut sizes: Vec<f64> = boxes
        .iter()
        .map(|b| (b[2] - b[0]).max(b[3] - b[1]))
        .filter(|v| v.is_finite() && *v > 0.0)
        .collect();
    sizes.sort_by(|a, b| a.total_cmp(b));
    let cell = (sizes.get(sizes.len() / 2).copied().unwrap_or(1.0) / 2.0).max(0.5);
    let overlap =
        |a: &[f64; 4], b: &[f64; 4]| a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];
    let mut grid: HashMap<(i64, i64), Cell> = HashMap::new();
    // Boxes spanning too many cells are checked against every other box.
    let mut wide: Vec<usize> = Vec::new();
    const MAX_CELLS: i64 = 256;
    for i in 0..n {
        let b = &boxes[i];
        // The cells the box's interior reaches into.
        let lo = |v: f64| (v / cell).floor().clamp(-1e15, 1e15) as i64;
        let hi = |v: f64| (v / cell).ceil().clamp(-1e15, 1e15) as i64 - 1;
        let (cx0, cy0) = (lo(b[0]), lo(b[1]));
        let (cx1, cy1) = (hi(b[2]).max(cx0), hi(b[3]).max(cy0));
        let many = (cx1 - cx0 + 1).saturating_mul(cy1 - cy0 + 1) > MAX_CELLS;
        let mut lv = 0usize;
        for &j in &wide {
            if overlap(b, &boxes[j]) {
                lv = lv.max(level[j] + 1);
            }
        }
        if many {
            for j in 0..i {
                if overlap(b, &boxes[j]) {
                    lv = lv.max(level[j] + 1);
                }
            }
            level[i] = lv;
            wide.push(i);
            continue;
        }
        for gx in cx0..=cx1 {
            for gy in cy0..=cy1 {
                if let Some(c) = grid.get(&(gx, gy)) {
                    lv = lv.max(c.floor);
                    for &j in &c.part {
                        if level[j] + 1 > lv && overlap(b, &boxes[j]) {
                            lv = level[j] + 1;
                        }
                    }
                }
            }
        }
        level[i] = lv;
        for gx in cx0..=cx1 {
            for gy in cy0..=cy1 {
                let c = grid.entry((gx, gy)).or_default();
                let covers = b[0] <= gx as f64 * cell
                    && b[2] >= (gx + 1) as f64 * cell
                    && b[1] <= gy as f64 * cell
                    && b[3] >= (gy + 1) as f64 * cell;
                if covers {
                    // Every box already here reaches into the cell, so it
                    // overlaps this one and sits below it.
                    c.floor = c.floor.max(lv + 1);
                    let floor = c.floor;
                    c.part.retain(|&j| level[j] + 1 > floor);
                } else {
                    c.part.push(i);
                }
            }
        }
    }
    level
}

/// Whether any two EMU boxes overlap (touching edges do not count).
pub(super) fn any_overlap_bounds(items: &[Bounds]) -> bool {
    let boxes: Vec<[f64; 4]> = items
        .iter()
        .map(|b| {
            [
                b[0] as f64 + 0.5,
                b[1] as f64 + 0.5,
                b[2] as f64 - 0.5,
                b[3] as f64 - 0.5,
            ]
        })
        .collect();
    boxes.len() > 1 && any_overlap(&boxes)
}

/// Whether every subpath of `p` ends in a close.
pub(super) fn dp_all_closed(p: &DevPath) -> bool {
    let mut open = false;
    let mut any = false;
    for s in &p.segs {
        match s {
            Seg::Move(_) => {
                if open {
                    return false;
                }
                open = true;
                any = true;
            }
            Seg::Close => open = false,
            _ => {}
        }
    }
    any && !open
}

//! Text as native DrawingML text boxes, or as glyph outlines where a text
//! box cannot express the label.

use super::*;

/// `bold`, `italic` from a text run's face string (`"bold.italic"`, or with a
/// numeric weight suffix, `"italic@300"`: weight 600 and up is bold).
pub(super) fn face_flags(face: &str) -> (bool, bool) {
    let (name, weight) = match face.split_once('@') {
        Some((f, w)) => (f, w.parse::<u16>().ok()),
        None => (face, None),
    };
    let bold = match weight {
        Some(w) => w >= 600,
        None => name.contains("bold"),
    };
    let italic = name.contains("italic") || name.contains("oblique");
    (bold, italic)
}

/// The typeface a text run names: the family of the font file vellum measured
/// with (so a viewer that has it lays the text out exactly), else the requested
/// family, with R's generic aliases mapped to fonts Office ships.
pub(super) fn typeface(run: &TextRun) -> String {
    typeface_at(run, 0)
}

/// [`typeface`] from the font of glyph `g` (the first glyph of a run).
pub(super) fn typeface_at(run: &TextRun, g: usize) -> String {
    if let (Some(p), Some(f)) = (run.gpath.get(g), run.gface.get(g)) {
        if let Some(name) = font_family_name(p, *f) {
            return name;
        }
    }
    match run.family {
        "" | "sans" | "sans-serif" => "Arial".to_string(),
        "serif" => "Times New Roman".to_string(),
        "mono" | "monospace" => "Courier New".to_string(),
        f => f.to_string(),
    }
}

impl DmlBackend {
    /// Text that has to be drawn as glyph outlines: one shape per colour (each
    /// glyph its own `a:path`, so overlapping glyphs never punch holes), the
    /// halo as an outlined shape underneath, `vl_tex()` rules as rectangles.
    pub(super) fn text_outlines(&mut self, run: &TextRun, transform: Transform, clip: &Clip) {
        let base = if run.rot != 0.0 {
            transform.pre_concat(crate::units::rotation_about(run.rot, run.ax, run.ay))
        } else {
            transform
        };
        let n = run
            .gid
            .len()
            .min(run.gx.len())
            .min(run.gy.len())
            .min(run.gsize.len())
            .min(run.gpath.len())
            .min(run.gface.len());
        // Glyph paths grouped by colour, in first-use order.
        let mut by_col: Vec<(Rgba, Vec<DevPath>)> = Vec::new();
        let mut all: Vec<DevPath> = Vec::new();
        let add = |by_col: &mut Vec<(Rgba, Vec<DevPath>)>, c: Rgba, p: DevPath| match by_col
            .iter_mut()
            .find(|(k, _)| *k == c)
        {
            Some((_, v)) => v.push(p),
            None => by_col.push((c, vec![p])),
        };
        for i in 0..n {
            let Some(outline) =
                glyph_outline_cached(&run.gpath[i], run.gface[i], run.gid[i], run.gsize[i] as f32)
            else {
                continue;
            };
            let ox = run.ax + run.gx[i] - run.hjust * run.w;
            let oy = run.ay - (run.gy[i] - run.vjust * run.h);
            let place = base.pre_concat(Transform::from_row(
                1.0, 0.0, 0.0, -1.0, ox as f32, oy as f32,
            ));
            let dp = DevPath::from_path(outline.as_ref(), place);
            let col = run.gcolor.get(i).copied().unwrap_or(run.color);
            all.push(dp.clone());
            add(&mut by_col, col, dp);
        }
        for r in run.rules {
            if let Some(p) = text_rule_path(run, r) {
                let dp = DevPath::from_path(&p, base);
                all.push(dp.clone());
                add(&mut by_col, r.col, dp);
            }
        }
        // Cut every glyph to the clip, as a fill.
        let cut = |paths: Vec<DevPath>, me: &mut Self| -> Vec<DevPath> {
            paths
                .into_iter()
                .filter_map(|p| match me.clip_area(p, FillRule::Winding, clip) {
                    Clipped::Drop => None,
                    Clipped::Keep(p) | Clipped::Cut(p) => Some(p),
                })
                .collect()
        };
        let halo_paths = if run.halo.is_some() {
            all.clone()
        } else {
            Vec::new()
        };
        let all = cut(all, self);
        let by_col: Vec<(Rgba, Vec<DevPath>)> = by_col
            .into_iter()
            .map(|(c, v)| (c, cut(v, self)))
            .filter(|(_, v)| !v.is_empty())
            .collect();
        if all.is_empty() {
            return;
        }
        self.frames
            .push(Frame::new(&format!("Text: {}", run.label)));
        if let Some((hcol, hw)) = run.halo {
            if hcol.a > 0 {
                let scale = uniform_scale(base).unwrap_or(1.0);
                let st = StrokeStyle {
                    width: (hw * 2.0) as f32,
                    dash: Vec::new(),
                    cap: LineCap::Round,
                    join: LineJoin::Round,
                    miter: 10.0,
                    crisp: false,
                    paint: None,
                    phase: 0.0,
                };
                let ln = self.ln_xml(hcol, &st, scale, base, None);
                // The halo is an outline of whole glyphs; where the clip cuts
                // the glyphs, outline the cut shapes instead.
                let paths = if self.coverage(bounds_of(&halo_paths), clip) == Coverage::Inside {
                    halo_paths
                } else {
                    all.clone()
                };
                self.emit_geom("Halo", &paths, "", &ln, true, 0.0);
            }
        }
        for (c, paths) in by_col {
            if c.a == 0 {
                continue;
            }
            let fill = solid_fill(c, 1.0);
            self.emit_geom("Glyphs", &paths, &fill, "", true, 0.0);
        }
        self.close_frame(true);
    }
}

impl DmlBackend {
    pub(super) fn vec_text(&mut self, run: &TextRun, transform: Transform, clip: &Clip) {
        if run.label.is_empty() && run.rules.is_empty() {
            return;
        }
        // A `vl_md()` label whose runs are all text (no math) is written as one
        // text run per styled span; `paras` holds each line's spans.
        let paras = rich_paras(run);
        // vellum sets a `vl_md()` label's box around its text lines only, so
        // blank lines before or after them are left out; `cut` counts
        // them.
        let (paras, cut) = match paras {
            Some(ps) => {
                let (ps, cut) = trim_blank_paras(ps);
                (Some(ps), cut)
            }
            None => (None, (0, 0)),
        };
        let (lines, nonblank, label_lines): (Vec<(usize, usize)>, Vec<usize>, Vec<&str>) =
            match &paras {
                Some(ps) => {
                    let mut lines = Vec::new();
                    let mut nonblank = Vec::new();
                    let mut g = 0usize;
                    for (i, p) in ps.iter().enumerate() {
                        let n: usize = p.iter().map(|sp| sp.glyphs).sum();
                        if p.iter().any(|sp| !span_text(sp).is_empty()) {
                            nonblank.push(i);
                            lines.push((g, g + n));
                        }
                        g += n;
                    }
                    (lines, nonblank, Vec::new())
                }
                None => {
                    // A CRLF line break is one break: its `\r` is not text.
                    let mut label_lines: Vec<&str> = run
                        .label
                        .split('\n')
                        .map(|l| l.strip_suffix('\r').unwrap_or(l))
                        .collect();
                    // vellum splits a label as `strsplit()` does, which drops
                    // one trailing empty line: "abc\n" is set as one line, so
                    // it is one paragraph here too.
                    if label_lines.len() > 1 && label_lines.last() == Some(&"") {
                        label_lines.pop();
                    }
                    // Indices of the label lines that hold text, in order.
                    let nonblank = (0..label_lines.len())
                        .filter(|&i| !label_lines[i].is_empty())
                        .collect();
                    (line_runs(run), nonblank, label_lines)
                }
            };
        let scale = uniform_scale(transform);
        let reflected = (transform.sx as f64 * transform.sy as f64
            - transform.kx as f64 * transform.ky as f64)
            < 0.0;
        let outline = self.outline_text
            || (!run.gcolor.is_empty() && paras.is_none())
            || !run.rules.is_empty()
            || run.halo.is_some()
            || run.w <= 0.0
            || run.color.a == 0
            || scale.is_none()
            || reflected
            // Each glyph line must be one of the label's non-blank lines (a
            // blank line has no glyphs, so it has no glyph line either).
            || (lines.len() > 1 && lines.len() != nonblank.len());
        // The label's box in local px, before rotation.
        let x0 = run.ax - run.hjust * run.w;
        let mut y0 = run.ay - (1.0 - run.vjust) * run.h;
        let mut h = run.h;
        if paras.is_some() && cut.0 != cut.1 {
            // A `vl_md()` box always reaches the label's middle, so text lines
            // off the middle (more blank lines cut before them than after, or
            // the reverse) sit at one end of a taller box: shrink the box to
            // them. Each glyph's line box is its face's at its size, from its
            // baseline (`gy`, up from the box's bottom), so a raised or
            // lowered run (`^sup^`, `~sub~`) counts where it sits, as vellum
            // measured it. That is 1.0 em for Helvetica but 1.16 em for DejaVu
            // Sans. Glyph sizes are local px, like the box.
            let ext = lines
                .iter()
                .flat_map(|&(lo, hi)| lo..hi)
                .filter_map(|g| {
                    let pt = run.gsize.get(g)? * 72.0 / run.dpi;
                    let (a, d) =
                        crate::font::font_line_extent(run.gpath.get(g)?, *run.gface.get(g)?, pt)?;
                    let y = *run.gy.get(g)?;
                    Some((y - d * run.dpi / 72.0, y + a * run.dpi / 72.0))
                })
                .fold(None, |m: Option<(f64, f64)>, (b, t)| {
                    Some(m.map_or((b, t), |(mb, mt)| (mb.min(b), mt.max(t))))
                });
            if let Some((bot, top)) = ext {
                let tall = top - bot;
                if tall > 0.0 && tall < h {
                    y0 += h - top;
                    h = tall;
                }
            }
        }
        let rot_t = crate::units::rotation_about(run.rot, run.ax, run.ay);
        let full = transform.pre_concat(rot_t);
        {
            let corners = [
                (x0, y0),
                (x0 + run.w, y0),
                (x0 + run.w, y0 + h),
                (x0, y0 + h),
            ];
            let pts: Vec<Pt> = corners
                .iter()
                .map(|(x, y)| map_pt(full, tiny_skia::Point::from_xy(*x as f32, *y as f32)))
                .collect();
            let b = [
                pts.iter().map(|p| p.0).fold(f64::INFINITY, f64::min),
                pts.iter().map(|p| p.1).fold(f64::INFINITY, f64::min),
                pts.iter().map(|p| p.0).fold(f64::NEG_INFINITY, f64::max),
                pts.iter().map(|p| p.1).fold(f64::NEG_INFINITY, f64::max),
            ];
            match self.coverage(Some(b), clip) {
                Coverage::Outside => return,
                // Outlines are cut exactly, below; a text run cannot be.
                Coverage::Partial if !outline => {
                    self.warn("text crossing a clip edge is drawn whole")
                }
                _ => {}
            }
        }
        if outline {
            self.text_outlines(run, transform, clip);
            return;
        }
        let s = scale.unwrap_or(1.0);
        // Centre of the box on the page, and the box size.
        let (ccx, ccy) = map_pt(
            full,
            tiny_skia::Point::from_xy((x0 + run.w / 2.0) as f32, (y0 + h / 2.0) as f32),
        );
        let (bw, bh) = (run.w * s, h * s);
        // Page rotation: the label's own (counter-clockwise) plus the
        // transform's, as DrawingML's clockwise 60000ths of a degree.
        let t_ang = (transform.ky as f64)
            .atan2(transform.sx as f64)
            .to_degrees();
        let rot = (t_ang - run.rot).rem_euclid(360.0);
        let rot_emu = (rot * 60_000.0).round() as i64 % 21_600_000;
        let ew = self.len(bw).max(1);
        let eh = self.len(bh).max(1);
        let ox = self.ex(ccx) - ew / 2;
        let oy = self.ey(ccy) - eh / 2;
        // One line aligns away from its anchor; several keep the alignment
        // their glyphs were set with, and lines that line up every way (all
        // as wide, `md("a\n\nb")`) align as one line does.
        let algn = match infer_align(run, &lines) {
            Some(a) if lines.len() > 1 => a,
            _ => match run.hjust {
                h if h <= 0.25 => "l",
                h if h >= 0.75 => "r",
                _ => "ctr",
            },
        };
        // The box is vellum's line boxes from the font's ascent and descent,
        // and the text sits on its bottom whatever the label's vjust.
        // LibreOffice assumes a fixed line, 1.0 em above the baseline and
        // 0.2 em below, whatever the font: anchored at the top or middle a
        // label drew up to 0.23 em low there (Helvetica), while on the bottom
        // it is exact for a font whose descent is about 0.2 em and low by the
        // excess for a deeper one (Avenir Next, Hoefler Text). Keynote follows
        // the font, except Helvetica's ascent. PowerPoint itself is not
        // verified.
        let anchor = "b";
        let pt = run.size * s;
        let sz = ((pt * 100.0).round() as i64).clamp(100, 400_000);
        let (bold, italic) = face_flags(run.face);
        let face = dml_escape(&typeface(run));
        let mut rpr = format!("<a:rPr sz=\"{sz}\"");
        if bold {
            rpr.push_str(" b=\"1\"");
        }
        if italic {
            rpr.push_str(" i=\"1\"");
        }
        rpr.push_str(&format!(
            " dirty=\"0\">{}<a:latin typeface=\"{face}\"/><a:ea typeface=\"{face}\"/><a:cs typeface=\"{face}\"/></a:rPr>",
            solid_fill(run.color, 1.0)
        ));
        // Line pitch from the glyph baselines, so a multi-line label keeps
        // vellum's spacing rather than the font's default. A label of several
        // paragraphs with fewer than two glyph lines (a leading or trailing
        // blank line) cannot measure it from its glyphs, so it takes
        // vellum's line pitch directly.
        let n_paras = match &paras {
            Some(ps) => ps.len(),
            None => label_lines.len(),
        };
        let ln_spc = if lines.len() > 1 {
            let (a, b) = (lines[0].0, lines[1].0);
            // The first two glyph lines may have blank lines between them.
            let steps = (nonblank[1] - nonblank[0]).max(1) as f64;
            // A rich label's line breaks carry vellum's line pitch (its glyphs
            // sit at run-dependent heights, so they cannot give it).
            let rich_pitch = run
                .spans
                .iter()
                .find(|sp| sp.brk && sp.size > 0.0)
                .filter(|_| paras.is_some())
                .map(|sp| sp.size * s);
            let pitch_pt = match rich_pitch {
                Some(p) => p,
                None => {
                    let pitch_px = (run.gy[a] - run.gy[b]).abs() * s / steps;
                    pitch_px * 72.0 / (EMU_PER_INCH / self.k)
                }
            };
            spc_pts(pitch_pt)
        } else if n_paras > 1 {
            // A rich label's line break carries its pitch; a plain label's is
            // its size times its gp's lineheight.
            let pitch_pt = run
                .spans
                .iter()
                .find(|sp| sp.brk && sp.size > 0.0)
                .filter(|_| paras.is_some())
                .map_or(run.size * run.lineheight, |sp| sp.size)
                * s;
            spc_pts(pitch_pt)
        } else {
            String::new()
        };
        let mut body = String::new();
        if let Some(ps) = &paras {
            let mut g = 0usize;
            let mut col = run.color;
            for p in ps {
                body.push_str(&format!("<a:p><a:pPr algn=\"{algn}\">{ln_spc}</a:pPr>"));
                let mut any = false;
                for sp in p {
                    if let Some(c) = run.gcolor.get(g).filter(|_| sp.glyphs > 0) {
                        col = *c;
                    }
                    g += sp.glyphs;
                    if span_text(sp).is_empty() {
                        continue;
                    }
                    any = true;
                    let rpr = span_rpr(run, sp, g - sp.glyphs, s, col);
                    body.push_str(&format!(
                        "<a:r>{rpr}<a:t>{}</a:t></a:r>",
                        dml_escape(span_text(sp))
                    ));
                }
                if !any {
                    body.push_str(&format!("<a:endParaRPr sz=\"{sz}\" dirty=\"0\"/>"));
                }
                body.push_str("</a:p>");
            }
        }
        for line in label_lines {
            body.push_str(&format!("<a:p><a:pPr algn=\"{algn}\">{ln_spc}</a:pPr>"));
            if line.is_empty() {
                body.push_str(&format!("<a:endParaRPr sz=\"{sz}\" dirty=\"0\"/>"));
            } else {
                body.push_str(&format!("<a:r>{rpr}<a:t>{}</a:t></a:r>", dml_escape(line)));
            }
            body.push_str("</a:p>");
        }
        let id = self.id();
        let rot_attr = if rot_emu != 0 {
            format!(" rot=\"{rot_emu}\"")
        } else {
            String::new()
        };
        let xml = format!(
            "<p:sp><p:nvSpPr><p:cNvPr id=\"{id}\" name=\"TextBox {id}\"/><p:cNvSpPr txBox=\"1\"/><p:nvPr/></p:nvSpPr>\
             <p:spPr><a:xfrm{rot_attr}><a:off x=\"{ox}\" y=\"{oy}\"/><a:ext cx=\"{ew}\" cy=\"{eh}\"/></a:xfrm>\
             {geom}<a:noFill/></p:spPr>\
             <p:txBody><a:bodyPr wrap=\"none\" lIns=\"0\" tIns=\"0\" rIns=\"0\" bIns=\"0\" anchor=\"{anchor}\" rtlCol=\"0\">\
             <a:noAutofit/></a:bodyPr><a:lstStyle/>{body}</p:txBody></p:sp>",
            geom = prst("rect"),
        );
        let b = rotated_bounds(ox, oy, ew, eh, rot);
        self.push(&xml, b);
    }
}

/// A styled run's text as written: a CRLF break's `\r` at its end dropped.
pub(super) fn span_text(sp: &TextSpan) -> &str {
    sp.text.strip_suffix('\r').unwrap_or(&sp.text)
}

/// `paras` without the blank paragraphs before its first and after its last
/// non-blank one, and how many went from each end. All blank: kept whole.
pub(super) fn trim_blank_paras(
    paras: Vec<Vec<&TextSpan>>,
) -> (Vec<Vec<&TextSpan>>, (usize, usize)) {
    let blank = |p: &Vec<&TextSpan>| p.iter().all(|sp| span_text(sp).is_empty());
    let Some(first) = paras.iter().position(|p| !blank(p)) else {
        return (paras, (0, 0));
    };
    let last = paras.iter().rposition(|p| !blank(p)).unwrap_or(first);
    let cut = (first, paras.len() - 1 - last);
    let kept = paras
        .into_iter()
        .skip(first)
        .take(last + 1 - first)
        .collect();
    (kept, cut)
}

/// A paragraph's exact line spacing, `pt` points.
pub(super) fn spc_pts(pt: f64) -> String {
    format!(
        "<a:lnSpc><a:spcPts val=\"{}\"/></a:lnSpc>",
        (pt * 100.0).round() as i64
    )
}

/// A rich label's styled runs split into lines, when the label can be written
/// as native text runs: it has runs (a `vl_md()` label; a `vl_tex()` label and a
/// `vl_md()` label with math have none, and math has rules and glyph text too),
/// and they account for exactly the label's glyphs.
pub(super) fn rich_paras<'r>(run: &'r TextRun) -> Option<Vec<Vec<&'r TextSpan>>> {
    if run.gcolor.is_empty()
        || run.spans.is_empty()
        || !run.rules.is_empty()
        || !run.gtext.is_empty()
    {
        return None;
    }
    let n: usize = run.spans.iter().map(|sp| sp.glyphs).sum();
    if n != run.gid.len() || n != run.gcolor.len() {
        return None;
    }
    let mut paras = vec![Vec::new()];
    for sp in run.spans {
        if sp.brk {
            paras.push(Vec::new());
        } else if let Some(p) = paras.last_mut() {
            p.push(sp);
        }
    }
    Some(paras)
}

/// The `a:rPr` of one styled run whose glyphs start at `g0`, drawn under a
/// uniform `scale`, in colour `col`. A raised or lowered run (`^sup^`,
/// `~sub~`) is written as a DrawingML baseline shift at the size of the text
/// around it, because PowerPoint and LibreOffice shrink a shifted run
/// themselves: writing the shrunk size too would shrink it twice.
pub(super) fn span_rpr(run: &TextRun, sp: &TextSpan, g0: usize, scale: f64, col: Rgba) -> String {
    // markdown sets a shifted run at 0.7 of the size around it.
    let (size, baseline) = if sp.dy != 0.0 && sp.size > 0.0 {
        let around = sp.size / 0.7;
        (around, (sp.dy / around * 100_000.0).round() as i64)
    } else {
        (sp.size, 0)
    };
    let sz = ((size * scale * 100.0).round() as i64).clamp(100, 400_000);
    let (bold, italic) = face_flags(&sp.face);
    let face = dml_escape(&typeface_at(run, g0));
    let mut rpr = format!("<a:rPr sz=\"{sz}\"");
    if bold {
        rpr.push_str(" b=\"1\"");
    }
    if italic {
        rpr.push_str(" i=\"1\"");
    }
    if baseline != 0 {
        rpr.push_str(&format!(
            " baseline=\"{}\"",
            baseline.clamp(-100_000, 100_000)
        ));
    }
    rpr.push_str(&format!(
        " dirty=\"0\">{}<a:latin typeface=\"{face}\"/><a:ea typeface=\"{face}\"/><a:cs typeface=\"{face}\"/></a:rPr>",
        solid_fill(col, 1.0)
    ));
    rpr
}

/// The alignment a multi-line label's lines were set with, read back from the
/// glyph positions: lines sharing a left edge are left-aligned, else the edge
/// (right, or centre) that varies least. A line's right edge is its last
/// glyph's pen position plus its outline's extent. `None` when that cannot
/// tell: fewer than two lines, or lines flush both left and right.
pub(super) fn infer_align(run: &TextRun, lines: &[(usize, usize)]) -> Option<&'static str> {
    let mut edges: Vec<(f64, f64)> = Vec::new();
    for &(lo, hi) in lines {
        if lo >= hi {
            continue;
        }
        let left = run.gx[lo];
        let last = hi - 1;
        let ext = glyph_outline_cached(
            &run.gpath[last],
            run.gface[last],
            run.gid[last],
            run.gsize[last] as f32,
        )
        .map(|p| p.bounds().right() as f64)
        .unwrap_or(0.0);
        edges.push((left, run.gx[last] + ext.max(0.0)));
    }
    if edges.len() < 2 {
        return None;
    }
    let spread = |f: &dyn Fn(&(f64, f64)) -> f64| {
        let v: Vec<f64> = edges.iter().map(f).collect();
        v.iter().cloned().fold(f64::NEG_INFINITY, f64::max)
            - v.iter().cloned().fold(f64::INFINITY, f64::min)
    };
    let l = spread(&|e| e.0);
    let r = spread(&|e| e.1);
    let c = spread(&|e| (e.0 + e.1) / 2.0);
    if l <= 0.5 && r <= 0.5 {
        // flush both ways: any alignment sets them so
        None
    } else if l <= 0.5 || (l <= r && l <= c) {
        Some("l")
    } else if r <= c {
        Some("r")
    } else {
        Some("ctr")
    }
}

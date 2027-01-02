//! The SVG backend and its serialization helpers.

use super::fit::{self, VecFill, VecStroke};
use super::*;

pub struct SvgBackend {
    w: u32,
    h: u32,
    defs: String,
    body: String,
    /// A stack of open group buffers; drawing appends to the top (or `body` when
    /// empty). `end_group` pops one and wraps it in a `<g>` (with its mask).
    groups: Vec<String>,
    group_masks: Vec<Option<MaskLayer>>,
    /// The `<mask>` def id of each open group's vector mask, if it has one.
    group_mask_ids: Vec<Option<String>>,
    /// The vector mask `vector_mask` built, for the `begin_group` that follows.
    pending_mask: Option<String>,
    /// Depth of mask content being drawn. Mask content is not a mark the reader
    /// sees, so it carries no data keys and opens no panel groups.
    in_mask: usize,
    /// Panels opened inside mask content, which `end_panel` closes without
    /// output.
    mask_panels: usize,
    group_alpha: Vec<f32>,
    group_blend: Vec<BlendKind>,
    group_effect: Vec<GroupEffect>,
    clip_attrs: HashMap<usize, String>,
    /// Deduplicates gradient/pattern `<defs>` by content signature so repeated
    /// identical fills reference one def instead of emitting N copies.
    def_ids: HashMap<String, String>,
    next_clip: u32,
    next_grad: u32,
    /// Prepended to every generated `<defs>` id (`c0`, `g0`, `fx0`): the
    /// document-id token ([`ID_TOKEN`]) and a dash, so a standalone document's ids
    /// read `vl1a2b3c4d-c0` once [`resolve_ids`] fills the token in. The
    /// animated-SVG builder adds a per-frame part (`f3-`): all its frames live in
    /// ONE document, so without it every frame would define the same `c0` and all
    /// 48 `url(#…c0)` references would resolve to the first — which sits inside a
    /// `visibility:hidden` group, and a hidden `<clipPath>` child contributes no
    /// geometry, so the clip empties and the panel disappears.
    id_prefix: String,
    /// Whether `into_string` resolves the document-id token itself (a standalone
    /// document) or leaves it for the caller that splices this render into a
    /// larger document (an animation frame; see `set_id_prefix`).
    resolve_ids: bool,
    /// When true, text is emitted as filled glyph `<path>` outlines (pixel-faithful,
    /// matching raster/PDF) instead of selectable `<text>` (renderer-shaped).
    outline_text: bool,
    /// Per-node metadata buffers (`begin_node`/`end_node`): a stack of partial
    /// buffers that drawing appends to, and a parallel stack of the wrapping `<g>`
    /// attributes (`None` = this node carried no metadata, so no buffer was pushed).
    node_stack: Vec<String>,
    node_open: Vec<Option<String>>,
    /// The open output frames innermost last, across both stacks: `true` a
    /// compositing group (`groups`), `false` a metadata or panel buffer
    /// (`node_stack`). `out()` writes into the innermost, so a group opened
    /// inside a panel captures its own content.
    frames: Vec<bool>,
    /// Pannable-panel state (clip-stable pan group). `panel_pannable` records, per
    /// open panel, whether it is pannable (so `end_panel` closes one group or two).
    /// While inside a pannable panel, the first clipped element's clip is hoisted
    /// onto the outer panel group (`pan_clip_id`) and suppressed on the elements
    /// (which live in the inner, transformable group). `pan_active` guards against
    /// nested pannable panels (the inner one falls back to an ordinary panel).
    panel_pannable: Vec<bool>,
    pan_active: bool,
    pan_clip_pending: bool,
    pan_clip_id: Option<usize>,
    /// Index in `node_open` of the open pannable panel's outer frame, the one
    /// that receives the hoisted clip. Recorded when the panel opens, because
    /// per-node `<g>` frames opened inside the panel sit above it on the stack.
    pan_outer: usize,
    /// Per-element data key for the next primitive (`set_element_key`); spliced
    /// into the emitted element as `data-key="…"`. `None` = no attribute. Held as
    /// `Rc<str>` so `emit` (called once per fill and once per stroke of an element)
    /// can take a cheap refcount-bump clone rather than copying the key each time.
    cur_element_key: Option<Rc<str>>,
    /// Memoised `fill="…" fill-opacity="…"` for the last solid paint. A batched
    /// primitive resolves one paint for the whole run, so this hits on every
    /// element after the first — skipping a per-element `rgb_hex` + `format!`.
    last_solid_fill: Option<(Rgba, String)>,
    /// Scene-level accessible name / long description (a11y). When either is set,
    /// the root `<svg>` gains `role="img"` + `aria-labelledby` and emits
    /// `<title>`/`<desc>` children. `a11y_prefix`, when non-empty, is the
    /// document's id prefix (for the title/desc and every `<defs>` id); empty, the
    /// prefix is derived from the document's content (see [`resolve_ids`]).
    a11y_title: Option<String>,
    a11y_desc: Option<String>,
    a11y_prefix: String,
}

impl SvgBackend {
    pub fn new(w: u32, h: u32, bg: Rgba, outline_text: bool) -> Self {
        let mut body = String::new();
        if bg.a > 0 {
            body.push_str(&format!(
                "<rect width=\"{w}\" height=\"{h}\" fill=\"{}\" fill-opacity=\"{}\"/>",
                rgb_hex(bg),
                opacity(bg)
            ));
        }
        SvgBackend {
            w,
            h,
            defs: String::new(),
            body,
            groups: Vec::new(),
            group_masks: Vec::new(),
            group_mask_ids: Vec::new(),
            pending_mask: None,
            in_mask: 0,
            mask_panels: 0,
            group_alpha: Vec::new(),
            group_blend: Vec::new(),
            group_effect: Vec::new(),
            clip_attrs: HashMap::new(),
            def_ids: HashMap::new(),
            next_clip: 0,
            next_grad: 0,
            id_prefix: format!("{ID_TOKEN}-"),
            resolve_ids: true,
            outline_text,
            node_stack: Vec::new(),
            node_open: Vec::new(),
            frames: Vec::new(),
            panel_pannable: Vec::new(),
            pan_active: false,
            pan_clip_pending: false,
            pan_clip_id: None,
            pan_outer: 0,
            cur_element_key: None,
            last_solid_fill: None,
            a11y_title: None,
            a11y_desc: None,
            a11y_prefix: String::new(),
        }
    }

    /// Set the scene-level accessible name (`title`) and long description
    /// (`desc`), and an explicit document id `prefix`. Empty strings are treated
    /// as absent (an empty prefix is derived from the content).
    pub fn set_a11y(&mut self, title: &str, desc: &str, prefix: &str) {
        self.a11y_title = if title.is_empty() {
            None
        } else {
            Some(title.to_string())
        };
        self.a11y_desc = if desc.is_empty() {
            None
        } else {
            Some(desc.to_string())
        };
        self.a11y_prefix = prefix.to_string();
    }

    /// Namespace this backend's generated `<defs>` ids, for when its output is
    /// spliced into a document alongside other renders (animation frames). The
    /// document-id token is then left in place: the caller resolves it once, over
    /// the whole document, with [`resolve_ids`].
    pub fn set_id_prefix(&mut self, prefix: &str) {
        self.id_prefix = format!("{ID_TOKEN}-{prefix}");
        self.resolve_ids = false;
    }

    /// Return the id of a `<defs>` entry with signature `key`, emitting it via
    /// `make(id)` the first time and reusing it afterwards.
    ///
    /// The `key` is a `format!` string (callers include the serialized stops /
    /// tile-`Rc` pointer + geometry). A struct/`Rc`-keyed map would avoid the string
    /// alloc, but the key cost is dwarfed by the surrounding SVG serialization, so it
    /// is intentionally left as-is.
    fn intern_def(&mut self, key: String, make: impl FnOnce(&str) -> String) -> String {
        if let Some(id) = self.def_ids.get(&key) {
            return id.clone();
        }
        let id = format!("{}g{}", self.id_prefix, self.next_grad);
        self.next_grad += 1;
        let def = make(&id);
        self.defs.push_str(&def);
        self.def_ids.insert(key, id.clone());
        id
    }

    /// The buffer currently receiving output: the innermost open frame (a
    /// per-node metadata or panel buffer, or a compositing group), else the body.
    fn out(&mut self) -> &mut String {
        match self.frames.last() {
            Some(true) if !self.groups.is_empty() => self.groups.last_mut().unwrap(),
            Some(false) if !self.node_stack.is_empty() => self.node_stack.last_mut().unwrap(),
            _ => &mut self.body,
        }
    }

    /// The `fill="..."` attributes for a resolved paint (registers a gradient def
    /// when needed). Gradient coords are local px (`userSpaceOnUse`); the element's
    /// own `transform` maps them to device, exactly like the path geometry.
    fn svg_fill(&mut self, paint: &ResolvedPaint) -> String {
        match paint {
            // Expanded to stroked spans by the walk; nothing to reference here.
            ResolvedPaint::Hatch { .. } => String::from("fill=\"none\""),
            ResolvedPaint::Solid(c) => {
                if let Some((pc, s)) = &self.last_solid_fill {
                    if pc == c {
                        return s.clone();
                    }
                }
                let s = format!(
                    "fill=\"{}\"{}",
                    rgb_hex(*c),
                    opacity_attr("fill-opacity", *c)
                );
                self.last_solid_fill = Some((*c, s.clone()));
                s
            }
            ResolvedPaint::Linear {
                x1,
                y1,
                x2,
                y2,
                stops,
                extend,
            } => {
                let stops_xml = svg_stops(stops);
                let s = svg_spread(*extend);
                let key = format!("L|{x1}|{y1}|{x2}|{y2}|{s}|{stops_xml}");
                let id = self.intern_def(key, |id| {
                    format!(
                        "<linearGradient id=\"{id}\" gradientUnits=\"userSpaceOnUse\" \
                         x1=\"{x1}\" y1=\"{y1}\" x2=\"{x2}\" y2=\"{y2}\" spreadMethod=\"{s}\">{stops_xml}</linearGradient>"
                    )
                });
                format!("fill=\"url(#{id})\"")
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
                let stops_xml = svg_stops(stops);
                let s = svg_spread(*extend);
                // SVG's `fx`/`fy` default to `cx`/`cy` and `fr` to 0, so a concentric
                // gradient omits them — keeping its output byte-identical to before.
                let focal = if *fr != 0.0 || *fx != *cx || *fy != *cy {
                    format!(" fx=\"{fx}\" fy=\"{fy}\" fr=\"{fr}\"")
                } else {
                    String::new()
                };
                let key = format!("R|{cx}|{cy}|{r}|{focal}|{s}|{stops_xml}");
                let id = self.intern_def(key, |id| {
                    format!(
                        "<radialGradient id=\"{id}\" gradientUnits=\"userSpaceOnUse\" \
                         cx=\"{cx}\" cy=\"{cy}\" r=\"{r}\"{focal} spreadMethod=\"{s}\">{stops_xml}</radialGradient>"
                    )
                });
                format!("fill=\"url(#{id})\"")
            }
            ResolvedPaint::Pattern {
                tile,
                tw,
                th,
                x,
                y,
                w,
                h,
                opacity,
                ..
            } => {
                // The tile is embedded as a PNG data URI and stretched over a
                // userSpaceOnUse cell; the element's own transform maps it to
                // device, like the path. (SVG patterns tile by repeat; the
                // reflect/pad extend modes degrade to repeat here.) Dedup by the
                // tile's `Rc` identity + geometry so we don't re-encode the PNG.
                let (px, py) = (x - w / 2.0, y - h / 2.0);
                let key = format!("P|{:p}|{px}|{py}|{w}|{h}", Arc::as_ptr(tile));
                let id = match self.def_ids.get(&key) {
                    Some(id) => id.clone(),
                    None => {
                        let png = straight_png(tile, *tw, *th);
                        let href = match png {
                            Some(bytes) => format!("data:image/png;base64,{}", b64(&bytes)),
                            None => return String::from("fill=\"none\""),
                        };
                        let id = format!("{}g{}", self.id_prefix, self.next_grad);
                        self.next_grad += 1;
                        self.defs.push_str(&format!(
                            "<pattern id=\"{id}\" patternUnits=\"userSpaceOnUse\" \
                             x=\"{px}\" y=\"{py}\" width=\"{w}\" height=\"{h}\">\
                             <image href=\"{href}\" x=\"0\" y=\"0\" width=\"{w}\" height=\"{h}\" \
                             preserveAspectRatio=\"none\"/></pattern>"
                        ));
                        self.def_ids.insert(key, id.clone());
                        id
                    }
                };
                let op = if *opacity < 1.0 {
                    format!(" fill-opacity=\"{opacity}\"")
                } else {
                    String::new()
                };
                format!("fill=\"url(#{id})\"{op}")
            }
        }
    }

    pub fn into_string(self) -> String {
        // Accessibility: when a scene name/description is set, mark the root as an
        // image with an accessible name+description via `role="img"` +
        // `aria-labelledby`, and emit `<title>`/`<desc>` as the first children
        // (the placement AT expects). Absent => byte-identical to before.
        let mut svg_attrs = String::new();
        let mut a11y_head = String::new();
        if self.a11y_title.is_some() || self.a11y_desc.is_some() {
            // The document-id token; `resolve_ids` replaces it with the prefix.
            let p = ID_TOKEN;
            let mut ids: Vec<String> = Vec::new();
            if let Some(t) = &self.a11y_title {
                ids.push(format!("{p}-t"));
                a11y_head.push_str(&format!("<title id=\"{p}-t\">{}</title>", xml_escape(t)));
            }
            if let Some(d) = &self.a11y_desc {
                ids.push(format!("{p}-d"));
                a11y_head.push_str(&format!("<desc id=\"{p}-d\">{}</desc>", xml_escape(d)));
            }
            svg_attrs = format!(" role=\"img\" aria-labelledby=\"{}\"", ids.join(" "));
        }
        let doc = format!(
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n\
             <svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{w}\" height=\"{h}\" \
             viewBox=\"0 0 {w} {h}\"{a}>{head}<defs>{defs}</defs>{body}</svg>\n",
            w = self.w,
            h = self.h,
            a = svg_attrs,
            head = a11y_head,
            defs = self.defs,
            body = self.body
        );
        if self.resolve_ids {
            resolve_ids(doc, &self.a11y_prefix)
        } else {
            doc
        }
    }

    /// Append `element`, wrapped in a clipping `<g>` when a clip applies. The
    /// clip group carries no transform, so its `userSpaceOnUse` clipPath (device
    /// coords) and the element's own `transform` both resolve in device space
    /// and stay aligned — putting `clip-path` directly on a transformed element
    /// would double-transform the clip region.
    fn emit(&mut self, element: &str, clip: &Clip) {
        let mut attr = self.clip_attr(clip);
        // Pannable panel: hoist the first clipped element's clip onto the outer
        // panel group (so it stays put under the inner group's transform), and
        // suppress that clip on the elements themselves. The outer frame is the one
        // recorded by `begin_panel` (not simply the frame below the top: an element
        // inside a per-node `<g>` has that frame on top of the inner pan frame).
        if self.pan_active && !attr.is_empty() {
            if self.pan_clip_pending {
                if let Some(Some(outer)) = self.node_open.get_mut(self.pan_outer) {
                    outer.push_str(&attr);
                }
                self.pan_clip_id = Some(clip.id);
                self.pan_clip_pending = false;
            }
            if self.pan_clip_id == Some(clip.id) {
                attr = String::new(); // hoisted to the outer group; don't re-clip here
            }
        }
        let has_clip = !attr.is_empty();
        // A per-element `data-key` is spliced into the shape's opening tag when set
        // (kept, not cleared, so a fill+stroke pair for one element both carry it;
        // the batched render loop clears it when the node ends). Writing straight
        // into the output buffer avoids copying the whole `element` string (and, when
        // keyed, the extra splice buffer) that the previous formatting approach did.
        let key = self.cur_element_key.clone(); // cheap Rc refcount bump when set
        let out = self.out();
        if has_clip {
            out.push_str("<g");
            out.push_str(&attr);
            out.push('>');
        }
        match &key {
            Some(k) => push_data_keyed(out, element, k),
            None => out.push_str(element),
        }
        if has_clip {
            out.push_str("</g>");
        }
    }

    /// The stroke attributes (`stroke=… stroke-width=… …`, no `fill`) of a
    /// stroke. `bake` is the similarity scale when the geometry is baked into
    /// device coordinates (lengths scale with it), `None` when the element keeps
    /// its own `transform`. A `<circle>` (`circle`) has no ends and no corners,
    /// so its cap, join and miter limit are left out: they cannot change it.
    fn stroke_attrs(
        &mut self,
        color: Rgba,
        stroke: &StrokeStyle,
        bake: Option<f64>,
        circle: bool,
    ) -> String {
        // Lengths in the element's own units: scaled (and rounded) when baked,
        // otherwise written exactly as before.
        let len = |v: f32| -> String {
            match bake {
                Some(k) if k != 1.0 => {
                    let mut o = String::new();
                    push_num(&mut o, v as f64 * k, 3);
                    o
                }
                _ => v.to_string(),
            }
        };
        let dash = if stroke.dash.is_empty() {
            String::new()
        } else {
            let arr: Vec<String> = stroke.dash.iter().map(|d| len(*d)).collect();
            let off = if stroke.phase != 0.0 {
                format!(" stroke-dashoffset=\"{}\"", len(stroke.phase))
            } else {
                String::new()
            };
            format!(" stroke-dasharray=\"{}\"{off}", arr.join(","))
        };
        // A gradient/pattern stroke reuses the fill machinery: `svg_fill` already
        // emits the <defs> entry and returns `fill="url(#id)"` (plus a pattern's
        // `fill-opacity`), so rewrite the attribute names.
        let stroke_attr = match &stroke.paint {
            Some(p) => self
                .svg_fill(p)
                .replace("fill-opacity=", "stroke-opacity=")
                .replace("fill=", "stroke="),
            None => format!(
                "stroke=\"{}\"{}",
                rgb_hex(color),
                opacity_attr("stroke-opacity", color)
            ),
        };
        if circle {
            return format!(
                "{} stroke-width=\"{}\"{dash}",
                stroke_attr,
                len(stroke.width)
            );
        }
        // The miter limit only shapes miter joins; a round join ignores it.
        let miter = match stroke.join {
            LineJoin::Round => String::new(),
            _ => format!(" stroke-miterlimit=\"{}\"", stroke.miter),
        };
        format!(
            "{} stroke-width=\"{}\" stroke-linecap=\"{}\" stroke-linejoin=\"{}\"{miter}{dash}",
            stroke_attr,
            len(stroke.width),
            svg_cap(stroke.cap),
            svg_join(stroke.join),
        )
    }

    /// A stroke whose geometry is in range (see `stroke_path`).
    fn stroke_unfitted(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        // A solid stroke under a similarity transform (uniform scale, rotation,
        // translation) is baked into device coordinates, with the width and dash
        // scaled by the same factor: the outline it strokes is the same. Anything
        // else (a gradient/pattern stroke laid out in local px, or a non-uniform
        // scale that would stretch the pen) keeps local geometry + `transform`.
        let bake = match &stroke.paint {
            None => similarity_scale(transform),
            Some(_) => None,
        };
        let element = match bake {
            Some(_) => {
                // An undashed circle becomes a `<circle>`: it starts at the same
                // east point and runs the same way, but a dash would expose the
                // tiny length difference from the quadratic approximation.
                // A large circle (past `unit_circle_fits`) keeps its dashes as
                // a `<circle>` too: the unit circle's quads are 3.1e-3 r off
                // there, and PNG and PDF draw it near-exactly.
                let circle = if stroke.dash.is_empty() {
                    circle_of(path).and_then(|c| bake_circle(c, transform))
                } else {
                    let win = self.far_window(transform);
                    circle_of(path)
                        .filter(|c| !win.unit_circle_fits(c.2))
                        .and_then(|c| bake_circle(c, transform))
                };
                match circle {
                    Some((cx, cy, r)) => {
                        let paint = self.stroke_attrs(color, stroke, bake, true);
                        format!(
                            "<circle {} fill=\"none\" {paint}/>",
                            circle_attrs(cx, cy, r)
                        )
                    }
                    None => {
                        let paint = self.stroke_attrs(color, stroke, bake, false);
                        format!(
                            "<path d=\"{}\" fill=\"none\" {paint}/>",
                            path_to_d(path, Some(transform), Some(COORD_DECIMALS)),
                        )
                    }
                }
            }
            None => {
                let paint = self.stroke_attrs(color, stroke, bake, false);
                format!(
                    "<path d=\"{}\" fill=\"none\" {paint}{}/>",
                    path_to_d(path, None, Some(coord_decimals(transform))),
                    transform_attr(transform),
                )
            }
        };
        self.emit(&element, clip);
    }

    /// A ` clip-path="url(#…)"` attribute for this clip (empty string = none).
    /// Nested `<clipPath>` elements (each referencing the previous) intersect.
    fn clip_attr(&mut self, clip: &Clip) -> String {
        if clip.shapes.is_empty() {
            return String::new();
        }
        if let Some(a) = self.clip_attrs.get(&clip.id) {
            return a.clone();
        }
        let mut parent_ref = String::new();
        let mut last = String::new();
        for shape in clip.shapes {
            let id = format!("{}c{}", self.id_prefix, self.next_clip);
            self.next_clip += 1;
            // Clip geometry is baked to device coords (userSpaceOnUse) so the
            // wrapping `<g>` carries no transform.
            let rule = matches!(shape, ClipShape::Path { evenodd: true, .. });
            let rule_attr = if rule { " clip-rule=\"evenodd\"" } else { "" };
            self.defs.push_str(&format!(
                "<clipPath id=\"{id}\" clipPathUnits=\"userSpaceOnUse\"{parent_ref}><path d=\"{d}\"{rule_attr}/></clipPath>",
                d = clip_shape_d(shape, self.w, self.h),
            ));
            parent_ref = format!(" clip-path=\"url(#{id})\"");
            last = id;
        }
        let attr = format!(" clip-path=\"url(#{last})\"");
        self.clip_attrs.insert(clip.id, attr.clone());
        attr
    }
}

impl RenderBackend for SvgBackend {
    /// The mask's content becomes the children of a `<mask>` def, drawn by the
    /// same calls as the page, so it stays vector at any zoom. SVG reads a mask
    /// as luminance; an alpha mask's content is filtered to white at its own
    /// alpha first.
    fn vector_mask<M: MaskContent>(&mut self, kind: MaskKind, content: &M) -> bool {
        // Capture the content in a buffer of its own. A pannable panel's clip
        // hoisting applies to the page's elements, not to the mask's.
        let pan = (self.pan_active, self.pan_clip_pending);
        self.pan_active = false;
        let key = self.cur_element_key.take();
        self.in_mask += 1;
        self.groups.push(String::new());
        self.frames.push(true);
        content.draw(self);
        self.frames.pop();
        let inner = self.groups.pop().unwrap_or_default();
        self.in_mask -= 1;
        self.cur_element_key = key;
        (self.pan_active, self.pan_clip_pending) = pan;
        // An alpha mask's content is drawn through a filter that turns every
        // pixel white at its own alpha, so the mask's luminance is that alpha.
        // This reads the same in every viewer, where `mask-type="alpha"` is
        // ignored by some and the mask taken as luminance.
        let inner = match kind {
            MaskKind::Alpha => {
                let fid = format!("{}fx{}", self.id_prefix, self.next_grad);
                self.next_grad += 1;
                self.defs.push_str(&format!(
                    "<filter id=\"{fid}\" filterUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\" \
                     width=\"{w}\" height=\"{h}\"><feColorMatrix type=\"matrix\" \
                     values=\"0 0 0 0 1 0 0 0 0 1 0 0 0 0 1 0 0 0 1 0\"/></filter>",
                    w = self.w,
                    h = self.h,
                ));
                format!("<g filter=\"url(#{fid})\">{inner}</g>")
            }
            MaskKind::Luminance => inner,
        };
        let id = format!("{}g{}", self.id_prefix, self.next_grad);
        self.next_grad += 1;
        self.defs.push_str(&format!(
            "<mask id=\"{id}\" maskUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\" \
             width=\"{w}\" height=\"{h}\">{inner}</mask>",
            w = self.w,
            h = self.h,
        ));
        self.pending_mask = Some(id);
        true
    }

    fn far_window(&self, transform: Transform) -> FarWin {
        let (w, h) = (self.w, self.h);
        FarWin::for_page(transform, w, h)
    }
    /// A `push_circle` path becomes a `<circle>` (`circle_of`); a dashed one
    /// too when it is large (below).
    fn exact_circles(&self) -> bool {
        true
    }
    fn fill_path(
        &mut self,
        path: &Path,
        transform: Transform,
        paint: &ResolvedPaint,
        rule: FillRule,
        clip: &Clip,
    ) {
        // Far geometry is cut to the page first, as on PNG.
        let fitted;
        let solid = matches!(paint, ResolvedPaint::Solid(_));
        let (path, transform) = match fit::vector_fill(path, transform, self.w, self.h, solid) {
            VecFill::Keep => (path, transform),
            VecFill::Draw(p, t) => {
                fitted = p;
                (&fitted, t)
            }
            VecFill::Skip => return,
        };
        let fill = self.svg_fill(paint);
        let rule_attr = match rule {
            FillRule::EvenOdd => " fill-rule=\"evenodd\"",
            FillRule::Winding => "",
        };
        // A solid fill looks the same however the geometry reaches device space,
        // so its transform is baked into the coordinates (no per-element
        // `transform`), and a circle is written as a `<circle>`. A gradient or
        // pattern is laid out in local px, so it keeps local geometry and the
        // element's own `transform`.
        let element = if matches!(paint, ResolvedPaint::Solid(_)) {
            match circle_of(path).and_then(|c| bake_circle(c, transform)) {
                Some((cx, cy, r)) => format!("<circle {} {fill}/>", circle_attrs(cx, cy, r)),
                None => format!(
                    "<path d=\"{}\" {fill}{rule_attr}/>",
                    path_to_d(path, Some(transform), Some(COORD_DECIMALS)),
                ),
            }
        } else {
            format!(
                "<path d=\"{}\" {fill}{rule_attr}{}/>",
                path_to_d(path, None, Some(coord_decimals(transform))),
                transform_attr(transform),
            )
        };
        self.emit(&element, clip);
    }

    fn stroke_path(
        &mut self,
        path: &Path,
        transform: Transform,
        color: Rgba,
        stroke: &StrokeStyle,
        clip: &Clip,
    ) {
        // Written so a NaN or infinite width is skipped too, as on PDF.
        if !(stroke.width > 0.0 && stroke.width.is_finite()) {
            return;
        }
        // Far geometry is cut to the page first, as on PNG.
        match fit::vector_stroke_style(path, transform, stroke, self.w, self.h) {
            VecStroke::Keep => self.stroke_unfitted(path, transform, color, stroke, clip),
            VecStroke::Runs(runs) => {
                for (run, phase) in runs {
                    let style = StrokeStyle {
                        phase,
                        ..stroke.clone()
                    };
                    self.stroke_unfitted(&run, transform, color, &style, clip);
                }
            }
            VecStroke::Outline => {
                if let Some(outline) = fit::stroke_outline_path(path, transform, stroke) {
                    let paint = stroke.paint.clone().unwrap_or(ResolvedPaint::Solid(color));
                    self.fill_path(&outline, transform, &paint, FillRule::Winding, clip);
                }
            }
            VecStroke::Skip => {}
        }
    }

    /// One element carrying both paints when the pair can be: a solid fill and
    /// an undashed solid stroke under a similarity transform (so both bake into
    /// the same device coordinates). SVG paints fill then stroke on one element
    /// (`paint-order: normal`), exactly what the fill + `fill="none"` twin drew,
    /// at about half the bytes and DOM nodes per keyed point. Anything else
    /// (gradient/pattern paint, dashes, a non-uniform scale) keeps the twin.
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
        let bake = similarity_scale(transform);
        let merge = matches!(paint, ResolvedPaint::Solid(_))
            && stroke.paint.is_none()
            && stroke.dash.is_empty()
            && stroke.width > 0.0
            && bake.is_some()
            && matches!(
                fit::vector_stroke_style(path, transform, stroke, self.w, self.h),
                VecStroke::Keep
            );
        if !merge {
            self.fill_path(path, transform, paint, rule, clip);
            self.stroke_path(path, transform, color, stroke, clip);
            return;
        }
        let fill = self.svg_fill(paint);
        let element = match circle_of(path).and_then(|c| bake_circle(c, transform)) {
            Some((cx, cy, r)) => {
                let st = self.stroke_attrs(color, stroke, bake, true);
                format!("<circle {} {fill} {st}/>", circle_attrs(cx, cy, r))
            }
            None => {
                let st = self.stroke_attrs(color, stroke, bake, false);
                let rule_attr = match rule {
                    FillRule::EvenOdd => " fill-rule=\"evenodd\"",
                    FillRule::Winding => "",
                };
                format!(
                    "<path d=\"{}\" {fill}{rule_attr} {st}/>",
                    path_to_d(path, Some(transform), Some(COORD_DECIMALS)),
                )
            }
        };
        self.emit(&element, clip);
    }

    fn draw_text(&mut self, run: &TextRun, transform: Transform, clip: &Clip) {
        if run.label.is_empty() && run.rules.is_empty() {
            return;
        }
        // A rich (per-glyph colour) label can't be a single `<text>` element, so it
        // always takes the outline path even when native text is otherwise preferred.
        // Neither can a label with rules (a vl_tex() label, even one with no glyphs).
        let rich = !run.gcolor.is_empty() || !run.rules.is_empty();
        // Glyph runs grouped into lines by a change of baseline. SVG `<text>`
        // ignores newlines outright, so a multi-line run emitted as one element
        // would silently collapse onto one line -- which it did until wrapped
        // text made that a headline feature rather than a corner case.
        let lines = line_runs(run);
        let label_lines = crate::bidi::label_lines(run.label);
        // Per-line native text needs the label split to agree with the glyph
        // grouping. When it doesn't, outlines are the honest fallback: they carry
        // no such assumption and already place every glyph by its own baseline.
        let multiline_ok = lines.len() == label_lines.len();
        if self.outline_text || rich || (lines.len() > 1 && !multiline_ok) {
            // Glyph-faithful: fill the same skrifa outlines the raster backend uses,
            // each placed by the shared glyph transform — so SVG matches raster/PDF
            // exactly (no dependence on the viewer's fonts).
            let base = if run.rot != 0.0 {
                transform.pre_concat(rotation_about(run.rot, run.ax, run.ay))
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
            let mut paths = String::new();
            // Halo first, as a complete pass: all outlines stroked before any is
            // filled, so a wide halo cannot paint over an already-filled neighbour.
            if let Some((hcol, hw)) = run.halo {
                for i in 0..n {
                    let outline = match glyph_outline_cached(
                        &run.gpath[i],
                        run.gface[i],
                        run.gid[i],
                        run.gsize[i] as f32,
                    ) {
                        Some(p) => p,
                        None => continue,
                    };
                    let ox = run.ax + run.gx[i] - run.hjust * run.w;
                    let oy = run.ay - (run.gy[i] - run.vjust * run.h);
                    let place = base.pre_concat(Transform::from_row(
                        1.0, 0.0, 0.0, -1.0, ox as f32, oy as f32,
                    ));
                    // `hw * 2` for the same reason as the raster backend: the stroke
                    // is centred, so half is hidden under the fill.
                    paths.push_str(&format!(
                        "<path d=\"{}\" fill=\"none\" stroke=\"{}\" stroke-opacity=\"{}\" \
                         stroke-width=\"{}\" stroke-linejoin=\"round\" stroke-linecap=\"round\"{}/>",
                        path_to_d(outline.as_ref(), None, None), rgb_hex(hcol), opacity(hcol), hw * 2.0,
                        transform_attr(place)
                    ));
                }
                for r in run.rules {
                    if let Some(p) = text_rule_path(run, r) {
                        paths.push_str(&format!(
                            "<path d=\"{}\" fill=\"none\" stroke=\"{}\" stroke-opacity=\"{}\" \
                             stroke-width=\"{}\" stroke-linejoin=\"round\"{}/>",
                            path_to_d(&p, None, None),
                            rgb_hex(hcol),
                            opacity(hcol),
                            hw * 2.0,
                            transform_attr(base)
                        ));
                    }
                }
            }
            for i in 0..n {
                let outline = match glyph_outline_cached(
                    &run.gpath[i],
                    run.gface[i],
                    run.gid[i],
                    run.gsize[i] as f32,
                ) {
                    Some(p) => p,
                    None => continue,
                };
                let ox = run.ax + run.gx[i] - run.hjust * run.w;
                let oy = run.ay - (run.gy[i] - run.vjust * run.h);
                let place = base.pre_concat(Transform::from_row(
                    1.0, 0.0, 0.0, -1.0, ox as f32, oy as f32,
                ));
                // Per-glyph fill for rich labels; otherwise inherit the group's fill.
                let fill_attr = match run.gcolor.get(i) {
                    Some(&c) => format!(" fill=\"{}\" fill-opacity=\"{}\"", rgb_hex(c), opacity(c)),
                    None => String::new(),
                };
                paths.push_str(&format!(
                    "<path d=\"{}\"{}{}/>",
                    path_to_d(outline.as_ref(), None, None),
                    fill_attr,
                    transform_attr(place)
                ));
            }
            // A vl_tex() label's fraction bars and radical overbars.
            for r in run.rules {
                if let Some(p) = text_rule_path(run, r) {
                    paths.push_str(&format!(
                        "<path d=\"{}\" fill=\"{}\" fill-opacity=\"{}\"{}/>",
                        path_to_d(&p, None, None),
                        rgb_hex(r.col),
                        opacity(r.col),
                        transform_attr(base)
                    ));
                }
            }
            if !paths.is_empty() {
                let element = format!(
                    "<g fill=\"{col}\" fill-opacity=\"{op}\">{paths}</g>",
                    col = rgb_hex(run.color),
                    op = opacity(run.color),
                );
                self.emit(&element, clip);
            }
            return;
        }
        let anchor = match run.hjust {
            h if h <= 0.0 => "start",
            h if h >= 1.0 => "end",
            _ => "middle",
        };
        let baseline = match run.vjust {
            v if v <= 0.0 => "text-after-edge",
            v if v >= 1.0 => "text-before-edge",
            _ => "central",
        };
        // Local-px font size (the viewport transform is isometric, so 1 local
        // unit == 1 device px); shape_text size is in points.
        let font_px = run.size * run.dpi / 72.0;
        let (face, weight) = face_weight_attr(run.face);
        let style = if face.contains("italic") || face.contains("oblique") {
            " font-style=\"italic\""
        } else {
            ""
        };
        // Local coordinates carry `COORD_DECIMALS` once `transform` scales
        // them. The font size keeps two more digits: its error grows with the
        // length of the label.
        let dec = coord_decimals(transform);
        let num = |v: f64| {
            let mut s = String::new();
            push_num(&mut s, v, dec);
            s
        };
        // The viewport transform (omitted when it is the identity, as it is for
        // a plain page), then the label's rotation about its anchor. SVG rotate
        // is clockwise in the y-down frame; grid angle is CCW.
        let mut tf = Vec::with_capacity(2);
        if !is_identity(transform) {
            tf.push(matrix_str(transform));
        }
        if run.rot != 0.0 {
            tf.push(format!(
                "rotate({} {} {})",
                num(-run.rot),
                num(run.ax),
                num(run.ay)
            ));
        }
        let tf_attr = if tf.is_empty() {
            String::new()
        } else {
            format!(" transform=\"{}\"", tf.join(" "))
        };
        let mut size = String::new();
        push_num(&mut size, font_px, dec + 2);
        let family = css_font_family(run);
        // `paint-order="stroke fill"` is exactly the two-pass halo the raster and
        // outline paths do by hand, and it keeps the text selectable.
        let halo_attr = match run.halo {
            Some((hcol, hw)) => format!(
                " paint-order=\"stroke fill\" stroke=\"{}\" stroke-opacity=\"{}\" \
                 stroke-width=\"{}\" stroke-linejoin=\"round\"",
                rgb_hex(hcol),
                opacity(hcol),
                hw * 2.0
            ),
            None => String::new(),
        };
        // Multi-line: one `<text>` per line, positioned from that line's own
        // glyphs. The baseline is explicit (alphabetic) rather than inherited
        // from vjust, because the per-line geometry has already applied it.
        // The lines are anchored where they line up (`line_anchor()`): a
        // right- or centre-aligned block writes each line at its right edge or
        // centre with `end` or `middle`, so the lines stay flush in a viewer
        // that draws them in another font than the one they were measured in.
        if lines.len() > 1 {
            let (along, ends) = line_anchor(run, &lines, font_px);
            let mut out = String::new();
            for (li, &(lo, hi)) in lines.iter().enumerate() {
                let text = label_lines[li];
                if text.is_empty() || lo >= hi {
                    continue; // a blank line has no glyphs and needs no element
                }
                let (left, right) = ends[li];
                let lx = match along {
                    "end" => right,
                    "middle" => (left + right) / 2.0,
                    _ => left,
                };
                out.push_str(&format!(
                    "<text x=\"{x}\" y=\"{y}\"{tf_attr} fill=\"{col}\"{op} \
                     font-family=\"{fam}\" font-size=\"{size}\" \
                     text-anchor=\"{along}\" dominant-baseline=\"alphabetic\"\
                     {weight}{style}{halo}>{label}</text>",
                    x = num(run.ax + lx - run.hjust * run.w),
                    y = num(run.ay - (run.gy[lo] - run.vjust * run.h)),
                    col = rgb_hex(run.color),
                    op = opacity_attr("fill-opacity", run.color),
                    fam = xml_escape(&family),
                    halo = halo_attr,
                    label = xml_escape(text),
                ));
            }
            if !out.is_empty() {
                self.emit(&out, clip);
            }
            return;
        }
        let element = format!(
            "<text x=\"{x}\" y=\"{y}\"{tf_attr} fill=\"{col}\"{op} \
             font-family=\"{fam}\" font-size=\"{size}\" text-anchor=\"{anchor}\" \
             dominant-baseline=\"{baseline}\"{weight}{style}{halo}>{label}</text>",
            x = num(run.ax),
            y = num(run.ay),
            col = rgb_hex(run.color),
            op = opacity_attr("fill-opacity", run.color),
            fam = xml_escape(&family),
            halo = halo_attr,
            label = xml_escape(run.label),
        );
        self.emit(&element, clip);
    }

    fn begin_group(
        &mut self,
        mask: Option<MaskLayer>,
        alpha: f32,
        blend: BlendKind,
        effect: GroupEffect,
    ) {
        self.groups.push(String::new());
        self.frames.push(true);
        self.group_masks.push(mask);
        self.group_mask_ids.push(self.pending_mask.take());
        self.group_alpha.push(alpha);
        self.group_blend.push(blend);
        self.group_effect.push(effect);
    }

    fn end_group(&mut self) {
        let mask = self.group_masks.pop().flatten();
        let mask_id = self.group_mask_ids.pop().flatten();
        let alpha = self.group_alpha.pop().unwrap_or(1.0);
        let blend = self.group_blend.pop().unwrap_or(BlendKind::Normal);
        let effect = self.group_effect.pop().unwrap_or_default();
        let inner = self.groups.pop().unwrap_or_default();
        self.frames.pop();
        // Blur and drop shadow are native SVG filter primitives, so the viewer
        // does the work and the group stays vector. The filter region is widened
        // past the default -10%/120% box, which clips a wide blur or a far offset.
        let filter_attr = if effect.is_none() {
            String::new()
        } else {
            let id = format!("{}fx{}", self.id_prefix, self.next_grad);
            self.next_grad += 1;
            let mut prims = String::new();
            if let Some(sh) = effect.shadow {
                prims.push_str(&format!(
                    "<feDropShadow dx=\"{dx}\" dy=\"{dy}\" stdDeviation=\"{sd}\" \
                     flood-color=\"{col}\" flood-opacity=\"{op}\"/>",
                    dx = sh.dx,
                    dy = sh.dy,
                    sd = sh.blur,
                    col = rgb_hex(sh.col),
                    op = opacity(sh.col),
                ));
            }
            if let Some(r) = effect.blur {
                prims.push_str(&format!("<feGaussianBlur stdDeviation=\"{r}\"/>"));
            }
            self.defs.push_str(&format!(
                "<filter id=\"{id}\" x=\"-50%\" y=\"-50%\" width=\"200%\" height=\"200%\">{prims}</filter>"
            ));
            format!(" filter=\"url(#{id})\"")
        };
        // A raster mask (from a caller that rasterised it) is baked into a
        // grayscale image (gray == coverage), so one luminance mask serves both
        // kinds.
        // Group opacity is a `<g opacity>` (applies to the composited layer).
        let raster_mask = mask.and_then(|ml| mask_png(&ml.pixmap, ml.kind));
        let mask_attr = match (mask_id, raster_mask) {
            (Some(id), _) => format!(" mask=\"url(#{id})\""),
            (None, Some(png)) => {
                let id = format!("{}g{}", self.id_prefix, self.next_grad);
                self.next_grad += 1;
                self.defs.push_str(&format!(
                    "<mask id=\"{id}\" maskUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\" \
                     width=\"{w}\" height=\"{h}\"><image href=\"data:image/png;base64,{b}\" \
                     x=\"0\" y=\"0\" width=\"{w}\" height=\"{h}\" preserveAspectRatio=\"none\"/></mask>",
                    w = self.w,
                    h = self.h,
                    b = b64(&png),
                ));
                format!(" mask=\"url(#{id})\"")
            }
            (None, None) => String::new(),
        };
        let opacity_attr = if alpha < 1.0 {
            format!(" opacity=\"{alpha}\"")
        } else {
            String::new()
        };
        // Group blend is CSS `mix-blend-mode` (blends the group against the backdrop).
        let blend_attr = match blend.svg() {
            Some(mode) => format!(" style=\"mix-blend-mode:{mode}\""),
            None => String::new(),
        };
        self.out().push_str(&format!(
            "<g{mask_attr}{opacity_attr}{blend_attr}{filter_attr}>{inner}</g>"
        ));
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
        let png = match straight_png(rgba, iw, ih) {
            Some(b) => b,
            None => return,
        };
        let rendering = if interpolate {
            ""
        } else {
            " image-rendering=\"pixelated\""
        };
        let element = format!(
            "<image href=\"data:image/png;base64,{b}\" x=\"{px}\" y=\"{py}\" width=\"{w}\" height=\"{h}\" \
             preserveAspectRatio=\"none\"{rendering}{tr}/>",
            b = b64(&png),
            px = x - w / 2.0,
            py = y - h / 2.0,
            tr = transform_attr(transform),
        );
        self.emit(&element, clip);
    }

    // Per-node semantic metadata: route this node's elements into a fresh buffer,
    // then wrap them in a `<g …>` carrying the attributes. A node with no metadata
    // pushes `None` (no buffer) so the common case is free of an extra group.
    fn begin_node(&mut self, meta: &NodeMeta) {
        let attrs = meta.svg_attrs();
        if attrs.is_empty() {
            self.node_open.push(None);
        } else {
            self.node_stack.push(String::new());
            self.frames.push(false);
            self.node_open.push(Some(attrs));
        }
    }

    fn wants_node_meta(&self) -> bool {
        true
    }

    /// Close a node's metadata group. A node that drew nothing (a label whose
    /// colour is `NA`) leaves no empty group behind.
    fn end_node(&mut self) {
        if let Some(Some(attrs)) = self.node_open.pop() {
            let inner = self.node_stack.pop().unwrap_or_default();
            self.frames.pop();
            if !inner.is_empty() {
                self.out().push_str(&format!("<g {attrs}>{inner}</g>"));
            }
        }
    }

    fn set_element_key(&mut self, key: Option<&str>) {
        self.cur_element_key = if self.in_mask > 0 {
            None
        } else {
            key.map(Rc::from)
        };
    }

    fn wants_element_keys(&self) -> bool {
        true
    }

    // A named panel group: route the enclosed nodes into a fresh buffer, then wrap
    // them in `<g data-vellum-panel="…">`. Reuses the node-metadata buffer stack
    // (identical mechanism), so panels and per-node `<g>`s nest correctly. The
    // wrapper carries no transform — elements keep their baked device-space
    // transforms, matching the clip-`<g>` invariant.
    fn begin_panel(&mut self, name: &str, pannable: bool) {
        if self.in_mask > 0 {
            self.mask_panels += 1;
            return;
        }
        // A pannable panel (and not already inside one) emits TWO nested frames: an
        // outer `<g data-vellum-panel>` that will carry the hoisted clip (added
        // lazily from the first clipped element, in `emit`) and stays untransformed,
        // and an inner `<g data-vellum-pan>` a host can transform. Otherwise a single
        // `<g data-vellum-panel>` as before.
        let pan = pannable && !self.pan_active;
        self.node_stack.push(String::new());
        self.frames.push(false);
        self.node_open
            .push(Some(format!("data-vellum-panel=\"{}\"", xml_escape(name))));
        if pan {
            self.pan_outer = self.node_open.len() - 1;
            self.node_stack.push(String::new());
            self.frames.push(false);
            self.node_open
                .push(Some(format!("data-vellum-pan=\"{}\"", xml_escape(name))));
            self.pan_active = true;
            self.pan_clip_pending = true;
            self.pan_clip_id = None;
        }
        self.panel_pannable.push(pan);
    }

    fn end_panel(&mut self) {
        if self.mask_panels > 0 {
            self.mask_panels -= 1;
            return;
        }
        let pan = self.panel_pannable.pop().unwrap_or(false);
        // Close the (inner, if pannable) group into its parent frame.
        if let Some(Some(attrs)) = self.node_open.pop() {
            let inner = self.node_stack.pop().unwrap_or_default();
            self.frames.pop();
            self.out().push_str(&format!("<g {attrs}>{inner}</g>"));
        }
        if pan {
            // Close the outer panel group (its attrs may have gained clip-path).
            if let Some(Some(attrs)) = self.node_open.pop() {
                let outer = self.node_stack.pop().unwrap_or_default();
                self.frames.pop();
                self.out().push_str(&format!("<g {attrs}>{outer}</g>"));
            }
            self.pan_active = false;
            self.pan_clip_pending = false;
            self.pan_clip_id = None;
        }
    }
}

/// Append `element` to `out` with a `data-key="…"` attribute spliced into its
/// opening tag, right after the tag name (so it lands inside `<tag …>`). Writes
/// directly into the output buffer — no intermediate element/attribute Strings.
/// Used by `SvgBackend::emit` to tag individual elements of a batched primitive.
fn push_data_keyed(out: &mut String, element: &str, key: &str) {
    // The opening tag name runs from the leading `<` to the first space, `/`, or
    // `>`; splice the attribute there.
    let at = element.find([' ', '/', '>']).unwrap_or(element.len());
    out.push_str(&element[..at]);
    out.push_str(" data-key=\"");
    out.push_str(xml_escape(key).as_ref());
    out.push('"');
    out.push_str(&element[at..]);
}

/// Encode a mask raster as an opaque grayscale PNG where each pixel's gray level
/// is its coverage (alpha or luminance), for use as an SVG luminance `<mask>`.
pub(super) fn mask_png(pm: &Pixmap, kind: MaskKind) -> Option<Vec<u8>> {
    let mut out = Pixmap::new(pm.width(), pm.height())?;
    let src = pm.pixels();
    let dst = out.pixels_mut();
    for (s, d) in src.iter().zip(dst.iter_mut()) {
        let cov = mask_coverage(s.demultiply(), kind);
        *d = tiny_skia::ColorU8::from_rgba(cov, cov, cov, 255).premultiply();
    }
    out.encode_png().ok()
}

fn rgb_hex(c: Rgba) -> String {
    format!("#{:02x}{:02x}{:02x}", c.r, c.g, c.b)
}

fn b64(bytes: &[u8]) -> String {
    use base64::Engine;
    base64::engine::general_purpose::STANDARD.encode(bytes)
}

fn svg_spread(extend: Extend) -> &'static str {
    match extend {
        Extend::Pad => "pad",
        Extend::Repeat => "repeat",
        Extend::Reflect => "reflect",
    }
}

fn svg_cap(c: LineCap) -> &'static str {
    match c {
        LineCap::Round => "round",
        LineCap::Butt => "butt",
        LineCap::Square => "square",
    }
}

fn svg_join(j: LineJoin) -> &'static str {
    match j {
        LineJoin::Round => "round",
        LineJoin::Mitre => "miter",
        LineJoin::Bevel => "bevel",
    }
}

fn svg_stops(stops: &[Stop]) -> String {
    stops
        .iter()
        .map(|s| {
            format!(
                "<stop offset=\"{}\" stop-color=\"{}\" stop-opacity=\"{}\"/>",
                s.offset,
                rgb_hex(s.color),
                opacity(s.color)
            )
        })
        .collect()
}

pub(super) fn opacity(c: Rgba) -> f32 {
    c.a as f32 / 255.0
}

fn matrix_str(t: Transform) -> String {
    format!(
        "matrix({} {} {} {} {} {})",
        t.sx, t.ky, t.kx, t.sy, t.tx, t.ty
    )
}

fn is_identity(t: Transform) -> bool {
    t.sx == 1.0 && t.ky == 0.0 && t.kx == 0.0 && t.sy == 1.0 && t.tx == 0.0 && t.ty == 0.0
}

fn transform_attr(t: Transform) -> String {
    if is_identity(t) {
        String::new()
    } else {
        format!(" transform=\"{}\"", matrix_str(t))
    }
}

/// Coordinate precision for geometry already in device px (SVG user units):
/// half a hundredth of a pixel at most, far below what any rasteriser resolves.
const COORD_DECIMALS: u32 = 2;

/// Decimal places for local coordinates drawn under `t`: enough that the
/// rounding error stays at [`COORD_DECIMALS`] once `t` scales it up (a unit
/// circle placed by `matrix(r 0 0 r …)` needs more digits than device px do).
fn coord_decimals(t: Transform) -> u32 {
    let s = (t.sx as f64)
        .hypot(t.ky as f64)
        .max((t.kx as f64).hypot(t.sy as f64));
    if !s.is_finite() || s <= 1.0 {
        return COORD_DECIMALS;
    }
    (COORD_DECIMALS as f64 + s.log10().ceil()).min(9.0) as u32
}

/// Append `v` rounded to `dec` decimal places, with trailing zeros (and a bare
/// `.`) dropped and `-0` written as `0`. Non-finite or huge values fall back to
/// the plain shortest form.
fn push_num(out: &mut String, v: f64, dec: u32) {
    use std::fmt::Write;
    let p = 10u64.pow(dec);
    let m = (v * p as f64).round();
    if !m.is_finite() || m.abs() >= 9.0e15 {
        let _ = write!(out, "{v}");
        return;
    }
    let m = m as i64;
    if m < 0 {
        out.push('-');
    }
    let a = m.unsigned_abs();
    let (ip, mut fp) = (a / p, a % p);
    let _ = write!(out, "{ip}");
    if fp != 0 {
        let mut d = dec as usize;
        while fp % 10 == 0 {
            fp /= 10;
            d -= 1;
        }
        let _ = write!(out, ".{fp:0d$}");
    }
}

/// ` name="a"` for a colour's alpha, or nothing when it is opaque (SVG's
/// default opacity is 1).
fn opacity_attr(name: &str, c: Rgba) -> String {
    if c.a == 255 {
        String::new()
    } else {
        format!(" {name}=\"{}\"", opacity(c))
    }
}

/// The scale factor of `t` when it is a similarity without reflection (uniform
/// scale, rotation, translation), so a stroke drawn under it can be baked into
/// device coordinates with its width scaled by that factor.
fn similarity_scale(t: Transform) -> Option<f64> {
    let (sx, ky, kx, sy) = (t.sx as f64, t.ky as f64, t.kx as f64, t.sy as f64);
    let s = sx.hypot(ky);
    let tol = 1e-6 * s;
    if s > 0.0 && s.is_finite() && (sx - sy).abs() <= tol && (kx + ky).abs() <= tol {
        Some(s)
    } else {
        None
    }
}

/// `(cx, cy, r)` when `path` is exactly the circle tiny-skia's `push_circle`
/// builds: a move to the east point, eight quadratic arcs running clockwise (in
/// y-down device space) through every 45 degrees, and a close. Checking every
/// on- and off-curve point keeps an arbitrary eight-quad path from passing.
fn circle_of(path: &Path) -> Option<(f64, f64, f64)> {
    use tiny_skia::PathSegment;
    let mut segs = path.segments();
    let start = match segs.next()? {
        PathSegment::MoveTo(p) => p,
        _ => return None,
    };
    let mut quads = [(start, start); 8];
    for q in quads.iter_mut() {
        match segs.next()? {
            PathSegment::QuadTo(c, p) => *q = (c, p),
            _ => return None,
        }
    }
    if !matches!(segs.next(), Some(PathSegment::Close)) || segs.next().is_some() {
        return None;
    }
    // The west point (after four arcs) and the east start fix the centre/radius.
    let west = quads[3].1;
    let (cx, cy) = (
        (start.x as f64 + west.x as f64) / 2.0,
        (start.y as f64 + west.y as f64) / 2.0,
    );
    let r = (start.x as f64 - west.x as f64) / 2.0;
    if !r.is_finite() || r <= 0.0 || !cx.is_finite() || !cy.is_finite() {
        return None;
    }
    let tol = r * 1e-4 + 1e-5;
    let near = |p: tiny_skia::Point, ang: f64, rad: f64| {
        (p.x as f64 - (cx + rad * ang.cos())).abs() <= tol
            && (p.y as f64 - (cy + rad * ang.sin())).abs() <= tol
    };
    let step = std::f64::consts::FRAC_PI_4;
    let rc = r / (step / 2.0).cos(); // control points sit on the tangents' crossing
    if !near(start, 0.0, r) {
        return None;
    }
    for (k, (c, p)) in quads.iter().enumerate() {
        let k = k as f64;
        if !near(*c, (k + 0.5) * step, rc) || !near(*p, (k + 1.0) * step, r) {
            return None;
        }
    }
    Some((cx, cy, r))
}

/// Map a local circle to device space when `t` is a similarity (else `None`:
/// a non-uniform scale would make it an ellipse).
fn bake_circle((cx, cy, r): (f64, f64, f64), t: Transform) -> Option<(f64, f64, f64)> {
    let s = similarity_scale(t)?;
    let (sx, ky, kx, sy) = (t.sx as f64, t.ky as f64, t.kx as f64, t.sy as f64);
    Some((
        sx * cx + kx * cy + t.tx as f64,
        ky * cx + sy * cy + t.ty as f64,
        r * s,
    ))
}

/// `cx="…" cy="…" r="…"` in device px.
fn circle_attrs(cx: f64, cy: f64, r: f64) -> String {
    let mut o = String::with_capacity(40);
    o.push_str("cx=\"");
    push_num(&mut o, cx, COORD_DECIMALS);
    o.push_str("\" cy=\"");
    push_num(&mut o, cy, COORD_DECIMALS);
    o.push_str("\" r=\"");
    push_num(&mut o, r, COORD_DECIMALS);
    o.push('"');
    o
}

/// A path's `d`. `map` bakes a transform into the coordinates; `dec` rounds them
/// to that many decimals (`None` keeps the shortest exact `f32` form, which the
/// glyph outlines and clip paths still use).
fn path_to_d(path: &Path, map: Option<Transform>, dec: Option<u32>) -> String {
    use std::fmt::Write;
    use tiny_skia::PathSegment;
    let mut d = String::with_capacity(path.len() * 14);
    let pt = |d: &mut String, p: tiny_skia::Point| {
        let (x, y) = match map {
            Some(t) => {
                let (x, y) = (p.x as f64, p.y as f64);
                (
                    t.sx as f64 * x + t.kx as f64 * y + t.tx as f64,
                    t.ky as f64 * x + t.sy as f64 * y + t.ty as f64,
                )
            }
            None => (p.x as f64, p.y as f64),
        };
        match dec {
            Some(n) => {
                push_num(d, x, n);
                d.push(' ');
                push_num(d, y, n);
            }
            // Unrounded: the shortest exact `f32` form, as before.
            None => {
                let _ = write!(d, "{} {}", x as f32, y as f32);
            }
        }
    };
    // Each non-close segment leaves exactly one trailing space; dropped below.
    for seg in path.segments() {
        match seg {
            PathSegment::MoveTo(p) => {
                d.push('M');
                pt(&mut d, p);
                d.push(' ');
            }
            PathSegment::LineTo(p) => {
                d.push('L');
                pt(&mut d, p);
                d.push(' ');
            }
            PathSegment::QuadTo(c, p) => {
                d.push('Q');
                pt(&mut d, c);
                d.push(' ');
                pt(&mut d, p);
                d.push(' ');
            }
            PathSegment::CubicTo(c1, c2, p) => {
                d.push('C');
                pt(&mut d, c1);
                d.push(' ');
                pt(&mut d, c2);
                d.push(' ');
                pt(&mut d, p);
                d.push(' ');
            }
            PathSegment::Close => d.push('Z'),
        }
    }
    if d.ends_with(' ') {
        d.pop();
    }
    d
}

/// A clip shape as a closed SVG path `d` in device coords (transform baked in),
/// for a `w` x `h` px page. A region reaching far beyond the page is cut to it
/// first, as on PNG: viewers drop a clip path at 1e12 px, which would hide
/// everything under it. One with nothing left on the page admits nothing.
pub(super) fn clip_shape_d(shape: &ClipShape, w: u32, h: u32) -> String {
    match shape {
        ClipShape::Rect {
            w: rw,
            h: rh,
            transform,
        } => {
            let c = rect_corners(*rw, *rh, *transform);
            if !fit::rect_corners_near(&c) {
                if let Some(Some(dev)) = rect_path(0.0, 0.0, *rw, *rh)
                    .and_then(|p| fit::vector_clip(&p, *transform, w, h))
                {
                    return path_to_d(&dev, None, None);
                }
                return String::new();
            }
            let [(x0, y0), (x1, y1), (x2, y2), (x3, y3)] = c;
            format!("M{x0} {y0} L{x1} {y1} L{x2} {y2} L{x3} {y3} Z")
        }
        ClipShape::Path {
            path, transform, ..
        } => match fit::vector_clip(path, *transform, w, h) {
            Some(Some(dev)) => path_to_d(&dev, None, None),
            Some(None) => String::new(),
            None => match path.clone().transform(*transform) {
                Some(p) => path_to_d(&p, None, None),
                None => String::new(),
            },
        },
    }
}

/// Where the lines of a multi-line text run line up, read from their glyphs:
/// `"start"` when they share a left edge (as every left-aligned and justified
/// block does), else `"end"` when they share a right edge, `"middle"` when
/// they share a centre, and `"start"` when none of these holds. Also returns
/// each line's left and right edge (glyph frame, px): the first glyph's pen
/// position and the pen position plus advance of its last glyph that is not
/// white space. Edges count as shared within a twentieth of the font size (at
/// least half a pixel), as the advances read here can differ slightly from the
/// shaper's.
fn line_anchor(
    run: &TextRun,
    lines: &[(usize, usize)],
    font_px: f64,
) -> (&'static str, Vec<(f64, f64)>) {
    let ends: Vec<(f64, f64)> = lines
        .iter()
        .map(|&(lo, hi)| {
            if lo >= hi {
                return (f64::NAN, f64::NAN);
            }
            // White space that ends a line is not drawn, and the shaper sets
            // an aligned line by its text without it.
            let last = (lo..hi)
                .rev()
                .find(|&i| {
                    !crate::font::is_space_glyph_cached(&run.gpath[i], run.gface[i], run.gid[i])
                })
                .unwrap_or(hi - 1);
            let adv = crate::font::glyph_advance_cached(
                &run.gpath[last],
                run.gface[last],
                run.gid[last],
                run.gsize[last] as f32,
            )
            .unwrap_or(0.0);
            (run.gx[lo], run.gx[last] + adv)
        })
        .collect();
    let drawn: Vec<(f64, f64)> = ends.iter().copied().filter(|e| e.0.is_finite()).collect();
    let spread = |f: &dyn Fn(&(f64, f64)) -> f64| {
        let v = drawn.iter().map(f);
        v.clone().fold(f64::NEG_INFINITY, f64::max) - v.fold(f64::INFINITY, f64::min)
    };
    let tol = (font_px / 20.0).max(0.5);
    let anchor = if drawn.len() < 2 || spread(&|e| e.0) <= 1e-6 {
        "start"
    } else if spread(&|e| e.1) <= tol {
        "end"
    } else if spread(&|e| (e.0 + e.1) / 2.0) <= tol {
        "middle"
    } else {
        "start"
    };
    (anchor, ends)
}

// Escape a string for XML text or a double-quoted attribute value. Shared with
// the scene (`NodeMeta::svg_attrs`, the SVG identity attributes) so the two can't drift.
/// Stands in for the document's id prefix while the document is written. R
/// strings cannot hold NUL, so no user text (labels, keys, metadata) contains it.
pub(crate) const ID_TOKEN: char = '\0';

/// Replace the document-id token in a finished SVG document with its id prefix:
/// `prefix` when given, else `vl` + a hash of the document itself. Rendering the
/// same scene twice therefore gives byte-identical SVG (ids do not come from
/// a session counter), while different scenes embedded in one HTML page still
/// get distinct ids. The id counters (`c0`, `g1`, ...) restart at 0 in every
/// render.
pub(crate) fn resolve_ids(doc: String, prefix: &str) -> String {
    if !doc.contains(ID_TOKEN) {
        return doc;
    }
    // Interpolated into `id`/`url(#…)`/`aria-labelledby` values.
    let p = xml_escape(&doc_id_prefix(&doc, prefix)).into_owned();
    doc.replace(ID_TOKEN, &p)
}

/// The id prefix [`resolve_ids`] would give `doc` (unescaped): `prefix` when
/// given, else `vl` + a hash of the document.
pub(crate) fn doc_id_prefix(doc: &str, prefix: &str) -> String {
    if prefix.is_empty() {
        format!("vl{:08x}", content_hash(doc.as_bytes()))
    } else {
        prefix.to_string()
    }
}

/// FNV-1a (64-bit) folded to 32 bits: a stable, platform-independent content
/// hash for the id prefix (not cryptographic).
fn content_hash(bytes: &[u8]) -> u32 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    for &b in bytes {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x0000_0100_0000_01b3);
    }
    (h ^ (h >> 32)) as u32
}

/// The `font-family` list for a native-text run. R's generic names (`sans`,
/// `serif`, `mono`, and the empty default) are not CSS: a browser ignores
/// `font-family="mono"` and falls back to its default font. They become the
/// CSS generic families, after the family of the font the generic name matched
/// (the run's `primary`), so a viewer that has that font lays the text out as
/// measured and any other viewer at least keeps the kind of font. The first
/// glyph's font is not used: it can be a fallback font (a label that starts
/// with CJK text or an emoji). A named family is followed by the generic
/// family of the font it was drawn in (`named_generic()`), so a viewer without
/// it gets a font of the same kind rather than the browser's default serif.
/// One that is a CSS generic keyword is quoted, as only R's generics map to
/// CSS generic families: R knows no family named `monospace` and measures it
/// in the default font, so it is written `'monospace', sans-serif`, which a
/// browser reads as a family it lacks and then as the kind of font that was
/// measured.
fn css_font_family(run: &TextRun) -> String {
    let generic = match run.family {
        "" | "sans" => "sans-serif",
        "serif" => "serif",
        "mono" => "monospace",
        f if CSS_GENERIC_FAMILIES.contains(&f.to_ascii_lowercase().as_str()) => {
            return format!("{}, sans-serif", css_quote(f))
        }
        f => return format!("{}, {}", css_quote(f), named_generic(run)),
    };
    if run.primary.is_empty() {
        generic.to_string()
    } else {
        format!("{}, {generic}", css_quote(run.primary))
    }
}

/// The CSS generic family of the font a run in a named family was drawn in:
/// the face most of its glyphs come from (others are fallback fonts for
/// characters the family lacks), as the file classifies itself, else as its
/// name says (`generic_from_name()`).
fn named_generic(run: &TextRun) -> &'static str {
    // the distinct faces, each with its glyph count; a label uses a few
    let mut faces: Vec<((&str, u32), usize)> = Vec::new();
    for (path, &face) in run.gpath.iter().zip(run.gface) {
        let key = (path.as_str(), face);
        match faces.iter_mut().find(|(k, _)| *k == key) {
            Some((_, c)) => *c += 1,
            None => faces.push((key, 1)),
        }
    }
    // the first of the most used faces
    let main = faces
        .iter()
        .fold(None, |best: Option<&((&str, u32), usize)>, f| match best {
            Some(b) if b.1 >= f.1 => Some(b),
            _ => Some(f),
        });
    main.and_then(|((path, face), _)| crate::font::font_generic_family(path, *face))
        .unwrap_or_else(|| generic_from_name(run.family))
}

/// The CSS generic family a family name suggests, word by word: a word "Mono"
/// or "Code" (or one ending in "mono", or starting "monospace") is monospace,
/// so "Fira Code" and "DejaVu Sans Mono" are but "Encode Sans", "Lucida Sans
/// Unicode" and "Monotype Corsiva" are not; then "Sans" is sans-serif and
/// "Serif" serif, as is a word starting with one of the serif families below,
/// many of which leave their files unclassified (Playfair Display, Palatino,
/// Didot). Any other name is taken as sans-serif, the kind of most interface
/// and brand fonts that carry no classification (Inter); a browser's own
/// default is a serif, a worse stand-in for those.
fn generic_from_name(family: &str) -> &'static str {
    let name = family.to_ascii_lowercase();
    let words = || name.split(|c: char| !c.is_ascii_alphanumeric());
    if words()
        .any(|w| w == "mono" || w == "code" || w.ends_with("mono") || w.starts_with("monospace"))
    {
        "monospace"
    } else if name.contains("sans") {
        "sans-serif"
    } else if name.contains("serif")
        || words().any(|w| SERIF_NAMES.iter().any(|s| w.starts_with(s)))
    {
        "serif"
    } else {
        "sans-serif"
    }
}

/// The starts of words in the names of common serif families.
const SERIF_NAMES: &[&str] = &[
    "antiqua",
    "athelas",
    "baskerville",
    "bembo",
    "bodoni",
    "bookman",
    "cambria",
    "caslon",
    "century",
    "charter",
    "cochin",
    "constantia",
    "cormorant",
    "crimson",
    "didot",
    "garamond",
    "georgia",
    "goudy",
    "literata",
    "lora",
    "merriweather",
    "minion",
    "palatino",
    "perpetua",
    "playfair",
    "sabon",
    "schoolbook",
    "slab",
    "spectral",
    "times",
    "vollkorn",
];

/// The CSS generic font-family keywords, which a browser reads as a kind of
/// font rather than a family name unless they are quoted.
const CSS_GENERIC_FAMILIES: &[&str] = &[
    "serif",
    "sans-serif",
    "monospace",
    "cursive",
    "fantasy",
    "system-ui",
    "ui-serif",
    "ui-sans-serif",
    "ui-monospace",
    "ui-rounded",
    "math",
    "emoji",
    "fangsong",
];

/// A font family name as a CSS string in single quotes (the attribute itself
/// is double-quoted), so names with spaces or digits stay one name.
fn css_quote(name: &str) -> String {
    format!("'{}'", name.replace('\\', "\\\\").replace('\'', "\\'"))
}

pub(crate) fn xml_escape(s: &str) -> Cow<'_, str> {
    // Fast path: the overwhelming majority of keys / ids / labels contain none of
    // the XML metacharacters or forbidden characters, so return the input
    // untouched (no allocation).
    // U+FFFE/U+FFFF encode as EF BF BE/BF, so the three-byte window check
    // runs only when the first scan met an 0xEF lead byte.
    let b = s.as_bytes();
    let mut lead_ef = false;
    let special = b.iter().any(|&c| {
        lead_ef |= c == 0xEF;
        matches!(c, b'&' | b'<' | b'>' | b'"') || (c < 0x20 && !matches!(c, b'\t' | b'\n' | b'\r'))
    });
    let plain = !special
        && !(lead_ef
            && b.windows(3)
                .any(|w| w[0] == 0xEF && w[1] == 0xBF && w[2] >= 0xBE));
    if plain {
        return Cow::Borrowed(s);
    }
    let mut out = String::with_capacity(s.len() + 8);
    for c in s.chars() {
        match c {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            // XML 1.0 forbids the C0 controls other than tab, LF and CR, and
            // U+FFFE/U+FFFF, even as character references: a label carrying
            // one (a field separator or an ANSI escape from imported data)
            // would make the whole document unreadable, so it is dropped.
            '\t' | '\n' | '\r' => out.push(c),
            c if c < ' ' || c == '\u{FFFE}' || c == '\u{FFFF}' => {}
            _ => out.push(c),
        }
    }
    Cow::Owned(out)
}

// --- PDF backend (krilla) ---------------------------------------------------

/// Split a text run's face string into its fontface part and the SVG
/// `font-weight` attribute. The R side appends a numeric weight as
/// `"<face>@<weight>"` when `fontweight` is set (e.g. `"italic@300"`); that
/// number is the attribute. Without a suffix the face name decides: bold or
/// nothing, exactly as before weights existed.
fn face_weight_attr(face: &str) -> (&str, String) {
    match face.split_once('@') {
        Some((f, w)) => match w.parse::<u16>() {
            Ok(n) => (f, format!(" font-weight=\"{n}\"")),
            Err(_) => (f, String::new()),
        },
        None if face.contains("bold") => (face, " font-weight=\"bold\"".to_string()),
        None => (face, String::new()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn control_characters_are_dropped_from_svg_text() {
        assert_eq!(xml_escape("a\u{1}b\u{1b}c\u{FFFE}d\u{FFFF}e"), "abcde");
        assert_eq!(xml_escape("t\u{2}<i>"), "t&lt;i&gt;");
        // Tab, LF and CR are allowed XML characters and stay.
        assert_eq!(xml_escape("a\tb\nc\rd"), "a\tb\nc\rd");
        // Characters that merely share a UTF-8 lead byte with U+FFFE stay.
        assert_eq!(xml_escape("\u{FFFD}\u{FF01}"), "\u{FFFD}\u{FF01}");
        assert!(matches!(xml_escape("plain"), Cow::Borrowed(_)));
    }

    #[test]
    fn text_without_escapes_is_borrowed_whatever_its_script() {
        for s in [
            "plain",
            "",
            "caf\u{e9} \u{4e2d}\u{6587}",
            "\u{FFFD}\u{FF01}x",
            "a\tb\nc\rd",
        ] {
            assert!(matches!(xml_escape(s), Cow::Borrowed(_)), "{s:?}");
        }
        // A forbidden noncharacter anywhere, even after an allowed 0xEF-led
        // character or at the very end, still takes the escaping path.
        assert_eq!(xml_escape("\u{FF01}\u{FFFE}"), "\u{FF01}");
        assert_eq!(xml_escape("end\u{FFFF}"), "end");
        assert_eq!(xml_escape("\u{FFFF}<"), "&lt;");
    }

    fn num(v: f64, dec: u32) -> String {
        let mut s = String::new();
        push_num(&mut s, v, dec);
        s
    }

    // A run in `family` whose glyphs come from `glyph_font` and whose generic
    // family matched `primary`.
    fn family_of(family: &str, primary: &str, glyph_font: &str) -> String {
        let gpath = [glyph_font.to_string()];
        let run = TextRun {
            ax: 0.0,
            ay: 0.0,
            w: 1.0,
            h: 1.0,
            hjust: 0.0,
            vjust: 0.0,
            rot: 0.0,
            color: Rgba {
                r: 0,
                g: 0,
                b: 0,
                a: 255,
            },
            gid: &[1],
            gx: &[0.0],
            gy: &[0.0],
            gsize: &[12.0],
            gpath: &gpath,
            gface: &[0],
            gcolor: &[],
            rules: &[],
            gtext: "",
            spans: &[],
            halo: None,
            label: "x",
            family,
            primary,
            face: "plain",
            size: 12.0,
            lineheight: crate::render::LINEHEIGHT,
            dpi: 72.0,
        };
        css_font_family(&run)
    }

    #[test]
    fn css_font_family_names_the_matched_font_not_the_first_glyphs() {
        // The first glyph is a fallback font's (a label starting with CJK).
        let fallback = "/System/Library/Fonts/Hiragino Sans GB.ttc";
        assert_eq!(
            family_of("sans", "Helvetica", fallback),
            "'Helvetica', sans-serif"
        );
        assert_eq!(family_of("", "Arial", fallback), "'Arial', sans-serif");
        assert_eq!(family_of("serif", "Times", fallback), "'Times', serif");
        assert_eq!(
            family_of("mono", "Courier New", fallback),
            "'Courier New', monospace"
        );
        // No match known: the CSS generic family alone.
        assert_eq!(family_of("mono", "", fallback), "monospace");
    }

    #[test]
    fn css_font_family_maps_only_r_generics_to_css_generics() {
        assert_eq!(family_of("monospace", "", ""), "'monospace', sans-serif");
        assert_eq!(family_of("sans-serif", "", ""), "'sans-serif', sans-serif");
        assert_eq!(family_of("Cursive", "", ""), "'Cursive', sans-serif");
    }

    #[test]
    fn css_font_family_follows_a_named_family_with_its_generic_family() {
        // No readable font file here: the name says what kind of font it is.
        assert_eq!(
            family_of("Helvetica Neue", "", ""),
            "'Helvetica Neue', sans-serif"
        );
        assert_eq!(family_of("Palatino", "", ""), "'Palatino', serif");
        assert_eq!(family_of("Noto Serif", "", ""), "'Noto Serif', serif");
        assert_eq!(
            family_of("PT Sans Serif", "", ""),
            "'PT Sans Serif', sans-serif"
        );
        assert_eq!(family_of("Fira Code", "", ""), "'Fira Code', monospace");
        assert_eq!(
            family_of("JetBrains Mono", "", ""),
            "'JetBrains Mono', monospace"
        );
    }

    #[test]
    fn an_unclassified_family_is_serif_by_its_name_else_sans_serif() {
        // Inter and Playfair Display leave PANOSE and the IBM class empty:
        // Playfair is a known serif name, Inter falls back to sans-serif.
        assert_eq!(generic_from_name("Inter"), "sans-serif");
        assert_eq!(family_of("Inter", "", ""), "'Inter', sans-serif");
        assert_eq!(generic_from_name("Playfair Display"), "serif");
        assert_eq!(
            family_of("Playfair Display", "", ""),
            "'Playfair Display', serif"
        );
        assert_eq!(generic_from_name("Roboto Slab"), "serif");
        assert_eq!(generic_from_name("Source Sans 3"), "sans-serif");
        assert_eq!(generic_from_name("Lato"), "sans-serif");
        // a serif name is a word of the family name, not any part of it
        assert_eq!(generic_from_name("Colorado"), "sans-serif");
        for serif in [
            "Times New Roman",
            "Crimson Pro",
            "Cormorant Garamond",
            "Vollkorn",
            "Century Schoolbook",
            "Cochin",
        ] {
            assert_eq!(generic_from_name(serif), "serif", "{serif}");
        }
    }

    #[test]
    fn mono_and_code_name_a_monospace_family_only_as_words() {
        for mono in [
            "Fira Code",
            "JetBrains Mono",
            "Source Code Pro",
            "Roboto Mono",
            "DejaVu Sans Mono",
            "SFMono",
        ] {
            assert_eq!(generic_from_name(mono), "monospace", "{mono}");
        }
        for sans in ["Encode Sans", "Lucida Sans Unicode"] {
            assert_eq!(generic_from_name(sans), "sans-serif", "{sans}");
        }
        assert_eq!(generic_from_name("Monotype Corsiva"), "sans-serif");
    }

    #[test]
    fn css_quote_keeps_a_family_name_one_string() {
        assert_eq!(css_quote("DejaVu Sans"), "'DejaVu Sans'");
        assert_eq!(css_quote("O'Font"), "'O\\'Font'");
    }

    #[test]
    fn push_num_rounds_and_trims() {
        assert_eq!(num(57.530643, 2), "57.53");
        assert_eq!(num(1.0, 2), "1");
        assert_eq!(num(0.5, 2), "0.5");
        assert_eq!(num(0.0049, 2), "0");
        assert_eq!(num(-0.0049, 2), "0");
        assert_eq!(num(-3.456, 2), "-3.46");
        assert_eq!(num(0.04, 2), "0.04");
        assert_eq!(num(12.3, 0), "12");
        assert_eq!(num(f64::NAN, 2), "NaN");
    }

    #[test]
    fn coord_decimals_follow_the_scale() {
        assert_eq!(coord_decimals(Transform::identity()), 2);
        assert_eq!(coord_decimals(Transform::from_translate(5.0, 7.0)), 2);
        assert_eq!(coord_decimals(Transform::from_scale(3.78, 3.78)), 3);
        assert_eq!(coord_decimals(Transform::from_scale(250.0, 1.0)), 5);
    }

    #[test]
    fn circle_of_recognises_push_circle_only() {
        let mut pb = PathBuilder::new();
        pb.push_circle(53.75, 285.9, 3.78);
        let c = circle_of(&pb.finish().unwrap()).unwrap();
        assert!((c.0 - 53.75).abs() < 1e-4 && (c.1 - 285.9).abs() < 1e-4);
        assert!((c.2 - 3.78).abs() < 1e-4);
        // an ellipse, a rect and a polygon are not circles
        let mut pb = PathBuilder::new();
        pb.push_oval(tiny_skia::Rect::from_xywh(0.0, 0.0, 10.0, 6.0).unwrap());
        assert!(circle_of(&pb.finish().unwrap()).is_none());
        let mut pb = PathBuilder::new();
        pb.push_rect(tiny_skia::Rect::from_xywh(0.0, 0.0, 4.0, 4.0).unwrap());
        assert!(circle_of(&pb.finish().unwrap()).is_none());
    }

    fn pen(dash: Vec<f32>) -> StrokeStyle {
        StrokeStyle {
            width: 1.0,
            dash,
            cap: LineCap::Round,
            join: LineJoin::Round,
            miter: 10.0,
            crisp: false,
            paint: None,
            phase: 0.0,
        }
    }

    fn pair_svg(transform: Transform, stroke: &StrokeStyle) -> String {
        let mut b = SvgBackend::new(10, 10, Rgba::WHITE, false);
        let mut pb = PathBuilder::new();
        pb.push_circle(5.0, 5.0, 2.0);
        let clip = Clip { id: 0, shapes: &[] };
        let red = Rgba {
            r: 255,
            g: 0,
            b: 0,
            a: 255,
        };
        b.fill_and_stroke_path(
            &pb.finish().unwrap(),
            transform,
            &ResolvedPaint::Solid(red),
            FillRule::Winding,
            Rgba::BLACK,
            stroke,
            &clip,
        );
        b.into_string()
    }

    #[test]
    fn solid_fill_and_stroke_merge_into_one_element() {
        let svg = pair_svg(Transform::identity(), &pen(Vec::new()));
        assert_eq!(svg.matches("<circle").count(), 1, "{svg}");
        assert!(svg.contains("fill=\"#ff0000\" stroke=\"#000000\" stroke-width=\"1\"/>"));
        assert!(
            !svg.contains("stroke-linecap"),
            "a circle drops cap/join: {svg}"
        );
        // a dash or a non-uniform scale keeps the fill + stroke twin
        let dashed = pair_svg(Transform::identity(), &pen(vec![2.0, 1.0]));
        assert_eq!(dashed.matches("fill=\"none\"").count(), 1, "{dashed}");
        let squashed = pair_svg(Transform::from_scale(2.0, 1.0), &pen(Vec::new()));
        assert_eq!(squashed.matches("fill=\"none\"").count(), 1, "{squashed}");
    }

    #[test]
    fn circles_bake_only_under_similarities() {
        let c = (0.0, 0.0, 1.0);
        let t = Transform::from_row(3.0, 0.0, 0.0, 3.0, 10.0, 20.0);
        assert_eq!(bake_circle(c, t), Some((10.0, 20.0, 3.0)));
        assert!(bake_circle(c, Transform::from_scale(3.0, 2.0)).is_none());
        assert!(bake_circle(c, Transform::from_scale(-1.0, 1.0)).is_none());
    }

    #[test]
    fn face_weight_plain_faces_keep_their_old_attributes() {
        assert_eq!(face_weight_attr("plain"), ("plain", String::new()));
        assert_eq!(
            face_weight_attr("bold.italic"),
            ("bold.italic", " font-weight=\"bold\"".to_string())
        );
    }

    #[test]
    fn face_weight_a_numeric_weight_becomes_the_attribute() {
        assert_eq!(
            face_weight_attr("italic@300"),
            ("italic", " font-weight=\"300\"".to_string())
        );
        // the number wins over a bold face name
        assert_eq!(
            face_weight_attr("bold@600"),
            ("bold", " font-weight=\"600\"".to_string())
        );
    }
}

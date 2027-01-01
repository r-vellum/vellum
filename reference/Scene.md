# A drawing scene held in the Rust backend. Internal: the public R API is the S7 layer (`vl_scene()`, grobs, `vl_render()`), which compiles to this object.

A drawing scene held in the Rust backend. Internal: the public R API is
the S7 layer
([`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
grobs,
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)),
which compiles to this object.

## Usage

``` r
Scene
```

## Methods

### Method `new`

Create a scene `width` x `height` inches at `dpi`, with background `bg`
(a length-4 integer RGBA vector). A root viewport covering the whole
page (npc == native) is created as viewport 0.

### Method `set_a11y`

Set the scene-level accessible name / description (a11y). Emitted by the
SVG backend (`role="img"` + `<title>`/`<desc>`) and the tagged-PDF path.
`prefix` uniquifies the SVG `<title>`/`<desc>` ids across a page.

### Method `set_render_opts`

Set the render options R resolved for this render: the path
simplification tolerance in device px (`0` disables it), the
glyph-bitmap mode (0 off, 1 auto, 2 on) and the CVD simulation (`""` for
none). Changing the tolerance or the glyph mode drops the memoised
raster and geometry, which were drawn under the old values; the CVD
simulation is a post-pass over the memo, so it never invalidates it.

### Method `want_bitmap_text`

Whether the page backend should enable the glyph-bitmap fast path for
this render: mode 2 (on) always, mode 1 (auto) above the glyph
threshold, mode 0 (off) never, as this scene's render options say.

### Method `set_meta`

Set the semantic metadata applied to subsequently-emitted primitives
(one per grob). Empty strings clear a field. Emitted by vector backends.

### Method `push_viewport`

Push a viewport as a child of the current one and make it current.
Returns the new viewport's id. If `lrow`/`lcol` are \>= 0 the viewport
is placed into that (0-based) cell of the parent's layout; otherwise it
is placed by centre/size in parent coordinates.

### Method `set_clip_path`

Attach an arbitrary clip path (in the current viewport's coordinates) to
the current viewport; `nper` gives the point count of each closed
sub-path.

### Method `pop_viewport`

Move the cursor up `n` levels (towards the root). Stops at the root.

### Method `to_root`

Move the cursor to the root viewport.

### Method `set_layout`

Attach a row/column layout to the current viewport. Tracks are given as
parallel value + unit-code vectors; the unit `"null"` marks a flexible
track whose value is its weight. `respect` enables grid-style aspect
locking (equal physical size for a `null` width unit and a `null` height
unit; see `solve_layout`).

### Method `rects`

A whole batch of rectangles in one call, sharing one gpar. Coordinates
and per-coordinate unit codes are parallel slices. `estyle` is the
per-element style over the gpar (see `ElemStyle::from_robj`; `NULL` =
the gpar's for every element).

### Method `circles`

A whole batch of circles in one call, sharing one gpar (also used for
`points`, with the radius carrying the marker size). `estyle` as for
`rects`.

### Method `markers`

A batch of markers (point glyphs) sharing one gpar. Like `circles` but
each element carries a `shape` code (0 circle, 1 square, 2 triangle, 3
diamond, 4 plus, 5 cross, 6 triangle_down, 7 star); `size` is the marker
radius. Filled shapes fill+stroke per gpar; plus/cross are stroke-only.
(circle_grob / default points use the faster `circles` path; this is for
shape variety.) `estyle` as for `rects`.

### Method `hexagons`

A batch of hexagons for hex-binning. `flat` picks flat-top vs
pointy-top; `estyle` is the per-element style over the gpar, as for
`rects`. Geometry: if `w`/`h` are empty each hex is regular with
circumradius `size`; otherwise `w`/`h` are the per-hex full width/height
(corner-to-corner along each axis), resolved per-axis so a hex can tile
a non-square lattice, and `size` is ignored.

### Method `sectors`

A batch of annular sectors (pie/donut/rose wedges). `(x,y)` is the
centre, `r0`/`r1` the inner/outer radius, `theta0`/`theta1` the
start/end angle in **radians** (0 at 3 o'clock, CCW). `estyle` is the
per-element style over the gpar, as for `rects`. `r0=0` ⇒ pie slice;
`r0=r1` ⇒ an arc outline (no fill).

### Method `segments`

A batch of disjoint line segments (stroke only), sharing one gpar.

### Method `add_loop`

A batch of self-loops (cubic-Bézier teardrops). See `Node::Loop`.
`estyle` and `keys` as for `rects`.

### Method `path`

A general path. `nper` gives the number of points in each closed
sub-path (so holes are sub-paths under the even-odd or winding rule).

### Method `image`

A raster image: `rgba` is a flat straight-RGBA integer vector (`iw` x
`ih`, top-left, 4 per pixel), drawn into a `w` x `h` cell centred at
`(x, y)`.

### Method `text`

Add pre-shaped text. The R wrapper does shaping (via `textshaping`) and
passes per-glyph ids/positions/fonts plus the block size. `primary` is
the family name of the font a generic `family` matched (see
`TextRun::primary`).

### Method `text_path`

Add one pre-shaped label set along a polyline baseline. Identical to
[`text()`](https://rdrr.io/r/graphics/text.html) except that the anchor
is the path rather than a point: `hjust` slides the run along it (0 =
start, 1 = end) and `vjust` still positions the line box against the
baseline.

### Method `texts`

Add a whole batch of pre-shaped text labels in one call (one shaping
pass on the R side, one FFI here). Glyphs are flat across all labels,
split by `nper` (glyph count per label); positions/sizes/rot/labels are
per-label; just is shared. `family`, `primary`, `face` and `size` hold
one value for every label or one per label. `col`/`alpha` are the shared
colour and opacity; `estyle` is the per-label style over them (`col`,
`alpha`; see `ElemStyle::from_robj`, `NULL` = none). `lineheight` is the
labels' line pitch as a multiple of `size` (their gp's `lineheight`).

### Method `texts_rich`

Like `texts`, but with a **per-glyph** fill colour stream (`gcol`, a
flat RGBA int stream, 4 ints per glyph, parallel to the glyph arrays).
Used by rich (multi-run) labels where colour varies within a single
label. Everything else matches `texts`; the shared `col` becomes the
fallback only when a glyph's colour is absent (it never is here, but
keeps the gpar resolve consistent).

`nrules`/`rules`/`rcol` optionally add filled rectangles per label (a
[`vl_tex()`](https://r-vellum.github.io/vellum/reference/vl_tex.md)
label's fraction bars and radical overbars): a rule count per label,
then `x, y, w, h` in the glyph frame (px, y up from the box bottom) and
an RGBA colour per rule. Empty vectors mean no rules. `gtext` optionally
gives each label's per-glyph text for PDF extraction (empty: the label
itself).

`nspans`/`span_text`/`span_face`/`span_num` optionally give each label's
styled runs (a
[`vl_md()`](https://r-vellum.github.io/vellum/reference/vl_md.md)
label's spans), for backends that write native rich text (PowerPoint): a
run count per label, then per run its text, its face string and three
numbers – size and baseline shift (points) and glyph count (`-1` marks a
line break, whose size is the line pitch). Empty vectors mean no runs.
`lineheight` is as for `texts`.

### Method `mask_begin`

Begin collecting a mask's content for the current viewport. Until the
matching `mask_end`, primitives are routed into the mask instead of the
drawn scene. `kind` is 0 (alpha) or 1 (luminance). Returns its index.

### Method `mask_end`

Stop routing primitives into the most recent mask.

### Method `group_start`

Open an isolated compositing group, modulated by mask index `mask`
(negative = no mask, just isolation), group opacity `alpha`, and blend
mode `blend` (a code; 0 = normal). Routed through `emit_node` so a group
nested inside a mask (a mask grob that itself masks a viewport) lands in
the same node list as its content, keeping markers and content in sync.

`blur` is a Gaussian radius in device px (0 = none). `shadow` is
`c(dx, dy, blur, r, g, b, a)` in device px / 0-255, or empty for none.

### Method `group_end`

Close the most recently opened group.

### Method `begin_panel`

Open a named panel group around the following nodes (paired with
`end_panel`). The SVG backend wraps them in
`<g data-vellum-panel="name">`; other backends ignore it. Emitted by the
R compiler for named viewports.

### Method `end_panel`

Close the most recently opened panel group.

### Method `subraster_start`

Open a repaint boundary for the current subtree, tagged with content id
`nid` (a per-subtree token from R). See `Node::SubrasterStart`.

### Method `subraster_end`

Close the most recently opened repaint boundary.

### Method `len`

Number of primitives currently in the scene.

### Method `dim`

Device dimensions in pixels, `c(width, height)`.

### Method `dpi`

Device resolution in dots per inch.

### Method `render_png`

Render the scene to a PNG file. Returns any degradation warnings (none
for the raster backend today; uniform with the SVG/PDF signatures).

### Method `render_tiff`

Render the scene to a TIFF file (Deflate-compressed RGB, or RGBA when
the page is not opaque), declaring the scene's resolution. Returns any
degradation warnings, as `render_png` does.

### Method `render_jpeg`

Render the scene to a JPEG file of `quality` (1 to 100), flattened on
white where the page is not opaque, declaring the scene's resolution.
Returns any degradation warnings, as `render_png` does.

### Method `render_png_raw`

Render the scene and return the PNG bytes rather than writing a file.
`list(bytes = <raw>, warnings = <character>)` – warnings are returned
rather than dropped so the caller can surface them exactly as
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
does. Shares the memoised pixmap with `render_png`. `layer` (0 all, 1
unkeyed, 2 keyed) and `panels` (`NULL` or names) restrict the walk for
the split render; a layer render bypasses the memo, and the keyed layer
has a transparent page. `run` picks one run of the `keyed_flagged` layer
(0 = every run).

### Method `render_pdf_raw`

Render the scene and return the PDF bytes rather than writing a file.
Same shape as `render_png_raw`.

### Method `render_svg`

Render the scene to an SVG file. `outline_text` emits glyph outlines
instead of selectable `<text>` (pixel-faithful, matches raster/PDF).
Returns any degradation warnings.

### Method `render_dml`

Render the scene as a DrawingML fragment: one `<p:grpSp>` placed `left`,
`top` EMU from the slide corner, for officer's `ph_with()`. Rasters are
written to `media_dir` as PNG files and referenced by path (officer
copies them into the package on save); an empty `media_dir` leaves
placeholder names instead (tests). `list(xml, files, warnings)`.

### Method `render_svg_string`

Render the scene and return the SVG document as a string (rather than
writing it to a file). Same output as `render_svg`; the interactivity
layer needs the markup in-memory to embed it in an htmlwidget, and tests
use it to assert on emitted attributes. Degradation warnings are dropped
here (the file path surfaces them); callers wanting them use
`render_svg`. `layer` (0 all, 1 unkeyed, 2 keyed) and `panels` (`NULL`
or names) restrict the walk for the split render; the keyed layer has no
page background.

### Method `display_list_raw`

The marks-only display list: every keyed primitive, resolved to device
px, as columnar base64 tables. Internal to vellumwidget; see
[`vl_scene_display_list()`](https://r-vellum.github.io/vellum/reference/vl_scene_display_list.md).
`panels` (`NULL` or names) restricts it to marks in those panels. `keys`
(`NULL` or a character vector): the caller's key table; `record$key`
then indexes it, and only the keys it lacks are listed. `precision`:
`"f32"`, `"u16"`, `"u24"`, or a number, the largest rounding error in
device px a quantised geometry column may have.

### Method `render_pdf`

Render the scene to a PDF file. Returns any degradation warnings (e.g. a
tiling pattern or mask the PDF walk could not honour).

### Method `rgba`

Render and return the whole image as row-major RGBA bytes
`[r, g, b, a, ...]` (top-left origin, x fastest).

### Method `rgba_packed`

Render and return the whole image as one packed RGBA integer per pixel
(red in the low byte, alpha in the high byte), row-major from the
top-left: the layout of an R `nativeRaster`, at a quarter of the memory
of `rgba()`.

### Method `content_bbox`

Render and return the tight bounding box of non-transparent content as
`c(min_x, min_y, max_x, max_y)` (device px, inclusive), or an empty
vector if nothing was drawn. Used to measure a grob's extent
(grobwidth/height).

### Method `resolved_geometry`

Resolved per-viewport geometry for the debug overlay /
[`vl_why_size()`](https://r-vellum.github.io/vellum/reference/vl_why_size.md).
Runs the layout pass and returns, per viewport (row = viewport id), its
parent id, local pixel size, affine transform
(`c(sx, ky, kx, sy, tx, ty)` mapping local px -\> device px), solved
layout track edges (local px, plus the `respect` centering offset), and
the device-px bbox of its innermost clip. R joins this with the viewport
names it recorded during compilation.

### Method `lint_table`

Per-node facts a linter needs, in paint order: one row per drawn node
(not per element – the rules that matter are about a whole mark).

Everything here is measured from the *resolved* scene, which is the
point: a linter built on top of the drawing code can say "this text is 4
px tall" or "this mark is entirely off-canvas" with the same numbers the
renderer used, rather than re-deriving geometry and drifting from it.

### Method `node_index`

Node identity for the profiler: kind, name, and element count, in node
order – the same order
[`rs_take_node_times()`](https://r-vellum.github.io/vellum/reference/rs_take_node_times.md)
reports.

### Method `pick_table`

Exact distance from a device-px point to every keyed element, and the
element's true geometry.

[`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md)
reports bounding boxes, which is the right thing for a rectangular brush
and misleading for anything diagonal or thin: a segment's bbox is the
whole rectangle its endpoints span. This walks the same elements and
reports the distance to their actual geometry, plus the geometry itself
(flat `gx`/`gy` split by `gn`) so a client that must hit-test locally
can do it exactly rather than asking per event.

Filled shapes contain their interior — a point inside a polygon is at
distance zero, so clicking the middle of a choropleth region hits it.

### Method `nearest_table`

The `n` keyed elements nearest device px `(px, py)` within `max_dist`
px: `key`, `kind`, `dist`, nearest first, ties in paint order. Answers
from a uniform-grid spatial index built once per scene (and dropped when
it is drawn into), so a hover-rate caller does not rebuild the pick
table per probe. Same rows as `pick_table()` sorted by `dist`.

### Method `brush_table`

The keyed elements meeting the device-px rectangle with corners
`(x0, y0)`, `(x1, y1)`: `key`, `kind`, in paint order. `mode` is
`"intersect"`, `"contain"` or `"centre"` (see `spatial::Region`).

### Method `lasso_table`

The keyed elements meeting the device-px polygon `(xs, ys)` (closed
implicitly, even-odd rule): `key`, `kind`, in paint order.

### Method `font_table`

The font files this scene's text actually resolved to.

Read off the shaped glyphs rather than re-resolved from family names, so
it reports what was *used*, not what would be picked if asked again.
Returns `path`, `index` (face within a collection) and `glyphs` (how
many glyphs came from that face).

### Method `element_table`

Per-element device-px bounding boxes for the batched mark nodes (the
ones that can carry data keys): rects, circles, points/markers,
hexagons, sectors, segments. Rows are emitted in paint order (the
compiler's DFS), one per drawn element — the same order and count the R
grammar enumerates, so
[`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md)
zips this with R-side semantics positionally (and cross-checks the `key`
column). Columns: `key` ("" = none), enclosing `panel` ("" = none), and
device-px bbox `x0,y0,x1,y1` (y-down). Each box is the extent of the
element's recorded outline, so a sector's box is its wedge (centre
included for a pie slice), not the outer-radius disc.

### Method `occupancy_table`

Device-px boxes of what the scene's points, lines and segments ink,
inside the search rectangle `rect` (`c(x0, y0, x1, y1)`, device px): one
per point, grown by its stroke; runs at most `step` px long along each
straight piece of a line or segment, grown by half the stroke width, and
a box round each mitred join's spike. Columns: `node` (index in draw
order, as in `lint_table()`) and `x0,y0,x1,y1` (y-down).
[`vl_empty_region()`](https://r-vellum.github.io/vellum/reference/vl_empty_region.md)
reads it so the room between points and beside a line counts as free.

### Method `pixel`

Render and return the RGBA of device pixel `(x, y)` as `c(r, g, b, a)`.

### Method `hit_test`

Hit-test: the name of the grob that drew the topmost primitive covering
device pixel `(x, y)`: `NA` when it has none, `NULL` when nothing is
drawn there. Reads the recorded geometry (see `recording`): nodes are
tested topmost-first, a fill by its fill rule, a round mark by its disc,
a text label by its (rotated) box, and a line or segment by a band of
half its stroke width (at least 2 px, so a hairline stays clickable). A
candidate counts only if the pixel survives its viewport's clip, tested
with the same aliased clip mask the renderer builds.

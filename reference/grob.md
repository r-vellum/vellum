# Graphical objects (grobs)

Grobs are immutable value objects describing something to draw. Build
them with the constructors below, add them to a scene with
[`vl_draw()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
and render with
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md).
Coordinates accept a
[`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
vector or a bare numeric (interpreted in the `default_units`).

## Usage

``` r
vl_rect_grob(
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
)

vl_roundrect_grob(
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  r = 0.1,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  rot = 0,
  default_units = "npc"
)

vl_lines_grob(
  x,
  y,
  arrow = NULL,
  start_cap = NULL,
  end_cap = NULL,
  offset = NULL,
  sketch = NULL,
  lwd_profile = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
)

vl_polygon_grob(
  x,
  y,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
)

vl_bezier_grob(
  x,
  y,
  n = 60,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
)

vl_spline_grob(
  x,
  y,
  shape = 1,
  n = 20,
  open = TRUE,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
)

vl_circle_grob(
  x = 0.5,
  y = 0.5,
  r = 0.25,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
)

vl_points_grob(
  x,
  y,
  size = vl_unit(2, "mm"),
  shape = "circle",
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
)

vl_hexagon_grob(
  x = 0.5,
  y = 0.5,
  size = vl_unit(2, "mm"),
  width = NULL,
  height = NULL,
  orientation = c("flat", "pointy"),
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
)

vl_sector_grob(
  x = 0.5,
  y = 0.5,
  r0 = 0,
  r1 = 0.5,
  theta0 = 0,
  theta1 = 2 * pi,
  arrow = NULL,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
)

vl_loop_grob(
  x = 0.5,
  y = 0.5,
  size = vl_unit(4, "mm"),
  foot = vl_unit(0, "mm"),
  angle = 0,
  width = 1,
  arrow = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
)

vl_segments_grob(
  x0,
  y0,
  x1,
  y1,
  arrow = NULL,
  start_cap = NULL,
  end_cap = NULL,
  offset = NULL,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
)

vl_path_grob(
  x,
  y,
  path_id = NULL,
  rule = c("winding", "evenodd"),
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
)

vl_raster_grob(
  image,
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  interpolate = TRUE,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
)

vl_text_grob(
  label,
  x = 0.5,
  y = 0.5,
  just = "centre",
  rot = 0,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  width = NULL,
  height = NULL,
  align = "left",
  fit = FALSE,
  key = NULL,
  meta = NULL,
  col = NULL,
  alpha = NULL,
  fontsize = NULL,
  fontface = NULL,
  fontfamily = NULL,
  default_units = "npc"
)
```

## Arguments

- x, y:

  Coordinates
  ([`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric, read in `default_units`).

- width, height:

  Grob size
  ([`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric, read in `default_units`), recycled like `x`/`y`. For most
  grobs the drawn rectangle size. For `vl_hexagon_grob()`, the optional
  per-hexagon **full** corner-to-corner extent along x/y: when both are
  given they override `size` (resolved per-axis, so a hexagon can be
  *non-regular* and tile a non-square lattice — e.g. `"native"` units
  tile in data space regardless of device aspect); a *regular* flat
  hexagon is `height == width * sqrt(3) / 2`; leave both `NULL` to use
  circumradius `size`; must be given together. For `vl_loop_grob()`,
  `width` is instead a dimensionless lateral petal scale in `(0, 1]`
  (recycled per loop): `1` (default) is the full teardrop, smaller
  narrows the petal's **waist** without shortening it (the igraph
  "narrowing" factor).

  For `vl_text_grob()` these mean something different: `width` is an
  **absolute** wrapping measure (`mm`/`cm`/`in`/`pt`), and giving it
  breaks the label into lines that fit, making the drawn block a box of
  exactly that width — so `just` anchors the box rather than the longest
  line. `height` is used only by `fit`. Relative units are rejected
  there on purpose: wrapping happens when the grob is built, and a
  viewport has no size in `npc`/`native` until render time.

- sketch:

  Optional
  [`vl_sketch()`](https://r-vellum.github.io/vellum/reference/vl_sketch.md)
  spec for a hand-drawn look; `NULL` = crisp.

- gp:

  Graphical parameters, from
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md).

- name:

  Optional name (for
  [`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)).

- vp:

  Optional
  [`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md)
  to draw this grob inside.

- id:

  An optional semantic identifier, emitted by the SVG backend as
  `data-vellum-id` (for interactivity, accessibility, and testing;
  ignored by raster/PDF).

- role:

  Optional ARIA role, emitted by the SVG backend as `role=` for
  accessibility (ignored by the raster and PDF backends).

- key:

  Optional data key(s): one per element for the batched marks (points,
  circles, rects, rounded rects, hexagons, sectors, segments, loops,
  text labels), recycled to the element count like `fill`, and one for a
  grob that draws one shape (lines, polygons, paths, Béziers, splines,
  rasters, text along a path). Every grob takes one. Emitted by the SVG
  backend as `data-key` on each element and surfaced by
  [`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md),
  [`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md)
  and
  [`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
  — the join key a host uses to map an interaction back to a datum — and
  the identity an animation pairs marks by. `NULL` (default) emits
  nothing (a static render is unchanged). Ignored by raster/PDF.
  Character or integer keys are used as they are; a whole double key
  below 2^53 is written in full, without an exponent (`1e5` is
  `"100000"`), and any other double as by
  [`as.character()`](https://rdrr.io/r/base/character.html) (`0.1 + 0.2`
  is `"0.3"`).

- meta:

  Optional free-form per-element metadata, one record per element as for
  `key`: a list with one entry (record) per element (recycled), e.g.
  tooltip text or field values, or a data frame with one row per element
  and one column per field (columnar, cheaper for many elements; row `i`
  stands for the record of its values, a `NULL` list-column entry
  leaving its field out). It never reaches the backend (nothing drawn
  changes); it rides on the scene and is returned by
  [`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md).
  `NULL` (default) = none.

- col, lwd, lty, alpha:

  Stroke colour, line width, line type and opacity of each element of a
  batched mark (see **Per-element style**): one value, or one per
  element. `NULL` (default) uses the value in `gp`. For
  `vl_text_grob()`, `col` and `alpha` are each label's colour and
  opacity. An `lty` given per element holds one line type per entry: a
  character vector of names or hex strings, a vector of integer codes,
  or a list, which can also hold a numeric vector of dash lengths.

  On `vl_segments_grob()` and `vl_loop_grob()` these are the whole style
  (they have no fill), and on `vl_segments_grob()` an explicit value
  strokes each segment on its own even when it is one value. Reach for
  them instead of building one grob per segment: varying width or colour
  that way costs an R-side grob each, which is the dominant expense on
  scenes made of many small marks. No backend can stroke segments
  differently in a single call, so the saving is in R, not in the output
  size.

  These vary the width *per element*, so the width steps between
  segments and the joins show. For width varying smoothly *along* one
  line, with no joins to give it away, see `lwd_profile` in
  [`vl_stroke_to_path()`](https://r-vellum.github.io/vellum/reference/vl_stroke_to_path.md).

- fill:

  Fill colour of each element of a batched mark (see **Per-element
  style**): one colour, or one per element. `NULL` (default) uses
  `gp$fill`. A hexagon or sector without a fill fills nothing; it does
  not inherit one.

- default_units:

  Unit a **bare numeric** is read in, for the position and size
  arguments (`x`, `y`, `width`, `height`, `x0`..`y1`, `r`, `r0`/`r1`),
  as grid's `default.units`. Defaults to `"npc"` in every constructor;
  pass `"native"` to read bare numbers on the viewport's
  `xscale`/`yscale`, or an absolute unit such as `"mm"`. A
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  keeps its own unit. Arguments with a physical default of their own
  ignore it: a bare `size` on `vl_points_grob()`, `vl_hexagon_grob()`
  and `vl_loop_grob()`, and `foot`, `start_cap`, `end_cap` and `offset`,
  stay `"mm"`; an arrow `length` stays `"in"`. See **Units** below for
  how a relative length resolves.

- r:

  Radius
  ([`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric, read in `default_units`). An `"npc"` radius is a fraction
  of the viewport's shorter side, so the circle stays round.

- rot:

  Rotation in degrees, counter-clockwise. A text label turns about its
  anchor; a `vl_roundrect_grob()` box turns about its centre, one angle
  or one per box, so a batch of turned label boxes is one grob.

- arrow:

  A
  [`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md)
  spec to draw heads on the line/segment ends, or `NULL` for none.

- start_cap, end_cap:

  Optional **absolute-length**
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)s
  (`mm`/`cm`/ `in`/`pt`; a bare numeric is taken as `mm`) that shorten
  the drawn line inward from its start/end by that physical amount,
  resolved **at render** in device space — so the gap is exact at any
  size, dpi, and aspect ratio, with no reliance on the native scale. For
  `vl_segments_grob()` the caps are per-element (scalar or length-n,
  recycled like the coordinates); for `vl_lines_grob()` a single
  (scalar) cap trims each end of the whole polyline. `NULL` (default)
  leaves the endpoint untouched. When a
  [`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md)
  is also present its head is placed at the *capped* end, so the tip
  lands on the boundary (e.g. a node marker) rather than under it. This
  is what lets a directed edge stop at a node's radius. See the
  acceptance notes in the package for the degenerate cases (a cap `>=`
  the segment length draws nothing; a zero-length segment is skipped).

- offset:

  Optional **absolute-length**
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  (`mm`/`cm`/`in`/`pt`; a bare numeric is `mm`) that shifts the line
  **perpendicular** to its own direction by that physical amount,
  resolved **at render** in device space. The sign picks the side (`+`
  left of the direction of travel, `−` right). For `vl_segments_grob()`
  it is per-element (scalar or length-n) — passing a vector spreads
  parallel/reciprocal edges by a fixed physical spacing that tracks mm
  node sizes at any figure size; for `vl_lines_grob()` a single (scalar)
  offset rigidly translates the whole polyline along the perpendicular
  of its overall direction. Applied **before** `start_cap`/`end_cap` and
  the arrowhead (offset, then cap, then head). `NULL`/`0` (default)
  leaves the geometry untouched.

- lwd_profile:

  For `vl_lines_grob()`, an optional numeric vector of **one width
  multiplier per vertex**, turning the polyline into a variable-width
  stroke that tapers smoothly between vertices. Each value scales the
  resolved `lwd`, so `c(1, 2, 0)` runs from the nominal width, through
  double, to a point. Resolved **at render**, inside the grob's
  viewport, so the taper is correct at any figure size and moves with a
  panel that is laid out later – which is the difference from
  [`vl_stroke_to_path()`](https://r-vellum.github.io/vellum/reference/vl_stroke_to_path.md),
  whose outline is baked at a page size you supply. `NULL` (default)
  draws an ordinary uniform stroke, and is byte-for-byte the output you
  got before this argument existed.

  A varying-width stroke is generated as an outline and **filled** (no
  backend can stroke one path at several widths), so PNG, SVG and PDF
  all get the same geometry – it degrades nowhere. The stroke colour
  paints the ribbon. A dashed `lty` cuts the line into its dashes along
  its length, each a tapered piece with the line's caps and joins; the
  pattern scales by the line's mean width, as a constant-width dash
  scales by its width. A zero-length dash (`lty = "03"`) is a dot under
  round or square caps, and a `"blank"` `lty` draws nothing. A pattern
  that would cut the line into more than 100,000 dashes is drawn solid,
  with a warning. Each ribbon is unique geometry, so it opts out of the
  batching fast paths – fine for the low element counts this is meant
  for, not for a million points. Cannot be combined with `sketch`. For a
  profile spread by **arc length** rather than per vertex, see
  [`vl_stroke_to_path()`](https://r-vellum.github.io/vellum/reference/vl_stroke_to_path.md)'s
  `along` argument.

- n:

  Number of points to sample the curve at (flattened to a polyline).

- shape:

  Marker shape(s): `"circle"` (default), `"square"`, `"triangle"`,
  `"diamond"`, `"plus"`, `"cross"`, `"triangle_down"`, or `"star"`,
  recycled per point. Filled shapes (all but `"plus"`/`"cross"`) paint
  `gp$fill` and outline with `gp$col`, so an *open* marker is
  `fill = NA` with a `col`, a *filled* one sets `fill`;
  `"plus"`/`"cross"` are stroke-only line glyphs.

- open:

  If `FALSE`, the spline is closed (wraps end to start).

- size:

  Loop extent: an **absolute**
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  (`mm`/`cm`/`in`/`pt`; a bare numeric is `mm`), resolved to a device
  length **at render** so the loop tracks a node's mm size at any page
  size/dpi. Nested loops on one vertex pass growing `size` (same
  `x`/`y`/`angle`) for concentric teardrops. Recycled per loop.

- orientation:

  Hexagon orientation: `"flat"` (default, flat top/bottom edge) or
  `"pointy"` (vertex at top). `size` is the circumradius (centre to
  vertex).

- r0, r1:

  Inner and outer radius of each sector
  ([`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric, read in `default_units`; an `"npc"` radius is a fraction
  of the viewport's shorter side). `r0 = 0` gives a pie slice;
  `r0 == r1` gives an arc outline (stroke only, no fill).

- theta0, theta1:

  Start and end angle of each sector, in **radians**, with 0 at 3
  o'clock and increasing counter-clockwise.

- foot:

  Node radius the loop's two **feet** attach at (an **absolute**
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md);
  `0` = both feet at the vertex, like igraph). A positive `foot` puts
  the feet on the node's boundary so the loop visibly leaves and
  re-enters the node edge, and a directed loop's head lands on the
  boundary rather than under the marker. Recycled per loop.

- angle:

  Outward direction of the loop in **radians** (which way the teardrop
  bulges away from the vertex, e.g. away from the layout centroid).

- x0, y0, x1, y1:

  Segment start/end coordinates
  ([`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric, read in `default_units`).

- path_id:

  **`vl_path_grob()` only**: groups points (one value per point) into
  closed sub-paths, as `id` does in grid's
  [`grid::pathGrob()`](https://rdrr.io/r/grid/grid.path.html): all
  points sharing a `path_id` form one sub-path (so a hole is a separate
  `path_id`), in first-appearance order. `NULL` makes a single sub-path.
  Before it existed, `id` did this; an `id` with one value per point
  still does, with a deprecation warning.

- rule:

  Fill rule: `"winding"` (non-zero, default) or `"evenodd"`.

- image:

  A raster image. Either a
  [`grDevices::as.raster()`](https://rdrr.io/r/grDevices/as.raster.html)-compatible
  object — a matrix/array of colours or greyscale values, or a `raster`
  — or a **path to a PNG file**, decoded in the Rust backend so no R
  image package is needed. A numeric RGB/RGBA array in `[0, 1]` (what
  [`png::readPNG()`](https://rdrr.io/pkg/png/man/readPNG.html) returns)
  takes a fast path that skips the per-pixel colour-string round-trip
  [`as.raster()`](https://rdrr.io/r/grDevices/as.raster.html) would
  otherwise do; the pixels are identical either way.

- interpolate:

  Smoothly interpolate when scaling (default `TRUE`)? `FALSE` keeps hard
  pixel edges.

- label:

  Character string(s) to draw, a rich label
  ([`vl_md()`](https://r-vellum.github.io/vellum/reference/vl_md.md),
  [`vl_tex()`](https://r-vellum.github.io/vellum/reference/vl_tex.md)),
  or a list of labels, one per position. A list may mix rich labels with
  plain strings, which are drawn literally (no markup is read).

- just:

  Justification: `c(hjust, vjust)` as names (`"left"`, `"centre"`,
  `"right"`, `"bottom"`, `"top"`) or numbers in `[0, 1]`.

- align:

  Alignment of lines within the box: `"left"` (default),
  `"centre"`/`"center"`, `"right"`, or `"justify"` (flush both edges,
  last line of each paragraph left as-is). Without a `width`, the lines
  of a multi-line label align within its widest line, and `"justify"`
  sets them left.

- fit:

  Auto-fit sizing. `FALSE` (default) keeps `gp$fontsize`. `TRUE` shrinks
  the font — never grows it — until the wrapped block fits `width` ×
  `height`, down to a floor of 4 pt; a number sets that floor instead.
  Requires `width`, and one font for every label.

- fontsize, fontface, fontfamily:

  **`vl_text_grob()` only**: each label's font size (points), face and
  family (see **Per-element style**): one value, or one per label.
  `NULL` (default) uses the value in `gp`.

## Value

A grob object.

## Details

`vl_sector_grob()` draws a batch of annular sectors (pie / donut / rose
wedges) in a single call. `fill` (or a colour vector in `gp$fill`)
recycles per sector, as does the stroke style. `r0` must not exceed
`r1`.

Passing `r0 == r1` gives an **open arc** (stroke only). Combined with an
absolute (`mm`) radius at a `"native"` centre and a
[`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md),
the radius is resolved to a device length at render (like a marker
`size`), so the arc tracks an mm size at any page size or dpi; the
arrowhead sits tangent to the outer arc's end. (For node-link
**self-loops**, prefer `vl_loop_grob()` — a teardrop, not a ring.)

`vl_loop_grob()` draws **self-loops** for node-link diagrams as an
igraph-style cubic **Bézier teardrop**: it leaves the vertex `(x, y)` (a
`"native"` anchor), bulges out to `size` along `angle`, and returns,
with an optional
[`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md)
head tangent to the curve at the returning foot. `size` and `foot` are
absolute and resolved to device px **at render**, so the loop is a fixed
physical size that scales with the mm node markers — no native-per-mm
estimation, exact at any figure size/dpi.

## Units

As in grid, a bare numeric position or size is interpreted in the
constructor's `default_units`, which is `"npc"` in **every**
constructor: `0` is the left/bottom edge of the viewport and `1` the
right/top. To place marks on a viewport's `xscale`/`yscale`, pass
`default_units = "native"` or wrap the values in `vl_unit(x, "native")`.
A [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
always keeps its own unit, so one grob can mix units per element.

A few arguments are absolute by nature and keep their own default
whatever `default_units` says: a bare `size` on `vl_points_grob()`,
`vl_hexagon_grob()` and `vl_loop_grob()`, and `foot`, `start_cap`,
`end_cap` and `offset`, are millimetres; an arrow's `length` is inches.

How a relative **length** resolves depends on what it measures:

- A `width` resolves against the viewport's width and a `height` against
  its height (rects, rasters, viewports, and the `width`/`height` of a
  hexagon – so an `"npc"` or `"native"` hexagon follows the viewport's
  aspect, and can tile a non-square lattice).

- A radius is one length on both axes: circle and roundrect `r`, sector
  `r0`/`r1`, and a point or hexagon `size`. An `"npc"` radius is a
  fraction of the viewport's **shorter** side (grid's `"snpc"`), so
  circles stay round in a non-square viewport; a `"native"` radius is
  measured on the x scale.

## Per-element style

The batched marks, `vl_rect_grob()`, `vl_roundrect_grob()`,
`vl_circle_grob()`, `vl_points_grob()`, `vl_hexagon_grob()`,
`vl_sector_grob()`, `vl_segments_grob()` and `vl_loop_grob()`, take
`col`, `fill`, `lwd`, `lty` and `alpha` per element (segments and loops
have no `fill`). Each is one value or one per element, recycled to the
element count, and comes from the argument of that name or, when that is
`NULL`, from `gp`: a colour, width or opacity vector in `gp`, or a
character vector or list of line types in `gp$lty` (a numeric `gp$lty`
is one dash pattern), is taken per element too. Any other length is an
error that names the argument, raised when the grob is built.

One value is the same as setting it in `gp`, so a one-style grob is
stored and drawn exactly as one built with `gp` alone. A batch whose
elements differ in style stays one grob and paints its elements in
order, so overlapping elements stack as they are listed. An element's
`alpha` multiplies the alpha of the viewports above it, as `gp$alpha`
does. A missing value (`NA`) draws nothing for a colour, a width or a
line type, and keeps the opacity of the enclosing viewports for `alpha`.

`vl_text_grob()` takes `col`, `alpha`, `fontsize`, `fontface` and
`fontfamily` per label under the same rules: an argument of that name or
a vector in `gp`, of length 1 or one per label. A label with a missing
`fontsize` or `col` draws nothing. A `gp$fontsize` per label is scaled
by `gp$cex`, and `gp$fontweight` applies to every label. Auto-fit
(`fit`) picks one size for every label, so it needs one font. A `"char"`
or `"line"` unit resolved against such a grob (see
[`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md))
uses its base size: the first of a `gp$fontsize` vector, as grid does,
or a single `gp$fontsize` given with per-label `fontsize`, else the
default 12 pt; a missing one also falls back to 12 pt. A list of labels
counts one element per label; a single
[`vl_md()`](https://r-vellum.github.io/vellum/reference/vl_md.md) or
[`vl_tex()`](https://r-vellum.github.io/vellum/reference/vl_tex.md)
label is drawn at every position. Labels with a size per label are
shaped at their size rounded to 1/64 pt and scaled to it, so a
continuous size per label costs one shaping pass per 1/64 pt rather than
one per label. Each glyph keeps its exact size. Its position is no less
accurate than shaping at the exact size: HarfBuzz rounds every advance
to 1/64 pt at whatever size it shapes, and those roundings add up along
a label either way. Against the font's unrounded advances, the end of a
40-character label between 6 and 30 pt lands within about 0.25 pt when
shaped this way, and within about 0.4 pt when shaped at its exact size.

The other grobs draw in one style, so a vector in their `gp` is an
error.

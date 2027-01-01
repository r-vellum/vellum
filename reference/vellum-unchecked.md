# Constructors without argument checks (internal API)

Internal API for vellumplot: these functions may change or go away
without notice, and other code should not use them.

`new_vl_gpar()`, `new_vl_unit()`, `new_vl_viewport()` and
`new_vl_text_grob()` take the arguments of
[`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md),
[`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md),
[`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md)
and
[`vl_text_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
and build the same object, but skip the argument checks and the S7
validation. A caller that builds many of them from inputs it has already
checked (a plot's axes, gridlines and panels) saves most of their cost.
A wrong input is not caught here; it fails later, at render time, or
draws something other than intended. `new_vl_unit()` and
`new_vl_text_grob()` hand anything beyond their plain case (a derived
unit, a text grob set in a box or styled per label) to the checked
constructor. Once per session they are compared with the checked
constructors on default inputs; if they build anything else (an S7
release that stores objects differently, say), every call goes to the
checked constructor.

## Usage

``` r
new_vl_gpar(
  col = NULL,
  fill = NULL,
  lwd = NULL,
  alpha = NULL,
  lty = NULL,
  lineend = NULL,
  linejoin = NULL,
  linemitre = NULL,
  fontfamily = NULL,
  fontface = NULL,
  fontsize = NULL,
  cex = NULL,
  lineheight = NULL,
  halo_col = NULL,
  halo_width = NULL,
  features = NULL,
  antialias = NULL,
  crisp = NULL,
  dash_phase = NULL,
  fontweight = NULL
)

new_vl_unit(values, units = "npc")

new_vl_viewport(
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  xscale = c(0, 1),
  yscale = c(0, 1),
  angle = 0,
  clip = FALSE,
  gp = new_vl_gpar(),
  layout = NULL,
  row = NULL,
  col = NULL,
  rowspan = 1,
  colspan = 1,
  mask = NULL,
  alpha = NULL,
  blend = NULL,
  blur = NULL,
  shadow = NULL,
  name = NULL,
  meta = NULL,
  pannable = FALSE,
  cache = FALSE,
  default_units = "npc"
)

new_vl_text_grob(
  label,
  x = 0.5,
  y = 0.5,
  just = "centre",
  rot = 0,
  gp = new_vl_gpar(),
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

- col:

  Stroke/text colour, or a gradient from
  [`vl_linear_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md)
  /
  [`vl_radial_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md)
  or a
  [`vl_pattern()`](https://r-vellum.github.io/vellum/reference/vl_pattern.md)
  to **stroke with a gradient or pattern** — the same paint model as
  `fill`, applied to the stroked region instead of the enclosed one. A
  gradient here affects stroked paths; text and markers fall back to its
  first stop, since a glyph run has no path to run a ramp along. A
  [`vl_hatch()`](https://r-vellum.github.io/vellum/reference/vl_hatch.md)
  is fill-only and is an error here.

- fill:

  Fill colour, or a gradient from
  [`vl_linear_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md)
  /
  [`vl_radial_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md).
  A colour (for `col` or `fill`) may be a vector, which the batched
  grobs take per element (see **Per-element style** in
  [grob](https://r-vellum.github.io/vellum/reference/grob.md)), but not
  an empty one: use `NA` for no paint or `NULL` to inherit.

- lwd:

  Line width (1 == 1/96 inch), non-negative; `0` draws no stroke. A
  vector is taken per element by the batched grobs, as a colour is.

- alpha:

  Opacity multiplier in `[0, 1]`. A vector is taken per element by the
  batched grobs, as a colour is.

- lty:

  Line type: a name (`"solid"`, `"dashed"`, `"dotted"`, `"dotdash"`,
  `"longdash"`, `"twodash"`), an integer code `0:6`, a hex dash string
  (e.g. `"44"`), or a numeric vector of on/off dash lengths. Dash
  lengths scale with `lwd`. A character vector of several line types, or
  a list of them, is taken per element by the batched grobs.

- lineend:

  Line cap: `"round"` (default), `"butt"`, or `"square"`.

- linejoin:

  Line join: `"round"` (default), `"mitre"`, or `"bevel"`.

- linemitre:

  Mitre limit (\>= 1) for mitre joins; default 10.

- fontfamily:

  Font family (text grobs).

- fontface:

  One of `"plain"`, `"bold"`, `"italic"`, `"bold.italic"` (also
  `"oblique"`/`"bold.oblique"`), or grid's integer code `1:4` for the
  first four. Anything else is an error.

- fontsize:

  Font size in points (positive).

- cex:

  Multiplier applied to `fontsize` (grid semantics), so a theme can ask
  for a relative size without knowing the base one. `cex = 2` is exactly
  equivalent to doubling `fontsize`: it scales drawn text, `char`/`line`
  units, and
  [`vl_grob_width()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)/[`vl_grob_height()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)
  measurement alike. `NULL` (the default) means 1.

- lineheight:

  Line-height multiple: the distance between the baselines of a
  multi-line label's lines, as a multiple of the font size, as in grid.
  `NULL` (default) means 1.2; 0 draws the lines on top of each other, as
  grid does. A text grob's
  [`vl_grob_height()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)
  measures its lines at the same spacing they are drawn at.

- halo_col:

  Halo colour for text (a "shadowtext" outline drawn *under* the glyphs,
  so a label stays legible over dense marks or map imagery). `NULL`
  (default) means no halo. Needs `halo_width` to be visible.

- halo_width:

  Halo thickness in points – the visible width outside the glyph. `NULL`
  or `0` means no halo. A good starting point is roughly an eighth of
  `fontsize`.

- features:

  OpenType font features, as a named numeric vector of four-character
  feature tags – e.g. `c(tnum = 1)` for tabular (fixed-width) figures so
  axis labels stop jittering between ticks, `c(smcp = 1)` for small
  caps, `c(onum = 1)` for oldstyle figures, `c(liga = 0)` to switch
  ligatures off, or `c(kern = 0)` to disable kerning. `NULL` (default)
  uses the font's own defaults. A feature the font does not carry is
  silently ignored – that is HarfBuzz's behaviour, not something vellum
  can check for you.

- antialias:

  Anti-alias this element's edges? `NULL` (default) inherits; the root
  default is `TRUE`. `FALSE` gives hard pixel edges, which is what pixel
  art, QR codes, and heatmap cells that must tile without a seam want.

- crisp:

  Snap axis-parallel strokes onto the pixel grid? `NULL` (default)
  inherits; the root default is `FALSE`. A 1-px rule at a fractional
  coordinate straddles two pixel rows and renders as two grey ones
  rather than one solid — the reason gridlines look muddy on screen.
  `TRUE` snaps horizontal and vertical runs so they land on whole
  pixels. Diagonals are unaffected (there is no grid to snap them to),
  and it only applies to raster output — a vector format has no pixel
  grid.

- dash_phase:

  How far into the dash pattern a dashed line starts, as a multiple of
  `lwd` (so it scales with the line width exactly as the dash nibbles
  do). Use it to line up dashes across adjacent strokes, or animate it
  for marching ants. `NULL` (default) means 0. Ignored for a solid line.

- fontweight:

  Font weight, for families that ship more than regular and bold: a
  number from `100` to `900` in steps of 100 (CSS numbering: 300 is
  light, 400 regular, 600 semi-bold, 700 bold, 900 black), or one of the
  CSS names `"thin"`, `"extra-light"`, `"light"`,
  `"normal"`/`"regular"`, `"medium"`, `"semi-bold"`, `"bold"`,
  `"extra-bold"`, `"black"` (hyphens and spaces optional, so
  `"semibold"` works). It picks the face file through systemfonts; a
  family without that exact weight uses its nearest one (fonts added for
  the session with
  [`systemfonts::add_fonts()`](https://systemfonts.r-lib.org/reference/add_fonts.html)
  or
  [`systemfonts::require_font()`](https://systemfonts.r-lib.org/reference/require_font.html)
  included). When set it replaces the weight `fontface` implies; the
  italic part of `fontface` still applies, so
  `fontface = "italic", fontweight = 300` is light italic. A `**bold**`
  run in a rich label is drawn at least 700. `NULL` (default) keeps
  `fontface` alone.

- values, units:

  As in
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md).

- x, y:

  Centre of the viewport
  ([`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric, in the parent).

- width, height:

  Size
  ([`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric, in the parent).

- xscale, yscale:

  Length-2 native coordinate ranges of finite numbers (the ends may be
  reversed to flip an axis). A zero-width range such as `c(1, 1)` has no
  native extent; it resolves as `c(0, 1)`.

- angle:

  Rotation in degrees, counter-clockwise about the centre.

- clip:

  Clip drawing to this viewport: `TRUE`/`FALSE` for the viewport
  rectangle, or a
  [`vl_polygon_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)/[`vl_path_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  (in this viewport's coordinates) to clip to an arbitrary path.

- gp:

  Inheritable graphical parameters, from
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md).

- layout:

  An optional
  [`vl_grid_layout()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md).

- rowspan, colspan:

  Number of cells to span.

- mask:

  An optional mask: a grob (or list of grobs), or a
  [`vl_as_mask()`](https://r-vellum.github.io/vellum/reference/vl_as_mask.md)
  result. The viewport's contents are rendered as an isolated layer and
  the mask modulates their visibility.

- blend:

  Optional blend mode for compositing the viewport's contents (as an
  isolated layer) onto the backdrop below it. One of `"normal"`
  (default), `"multiply"`, `"screen"`, `"overlay"`, `"darken"`,
  `"lighten"`, `"color-dodge"`, `"color-burn"`, `"hard-light"`,
  `"soft-light"`, `"difference"`, `"exclusion"`, `"hue"`,
  `"saturation"`, `"color"`, or `"luminosity"` (the CSS `mix-blend-mode`
  set). `NULL`/`"normal"` is ordinary over-compositing.

- blur:

  Optional Gaussian blur radius in points, applied to the viewport's
  contents as one isolated layer. Because it is a *group* effect,
  overlapping shapes inside the viewport blur together rather than each
  blurring over the others. `NULL`/`0` (default) means no blur. Raster
  convolves it; SVG emits a native `feGaussianBlur` and stays vector;
  PDF has no filter model and warns.

- shadow:

  Optional drop shadow from
  [`vl_shadow()`](https://r-vellum.github.io/vellum/reference/vl_shadow.md),
  cast by the viewport's contents as one silhouette. A shadow with no
  offset is a glow. Same per-backend behaviour as `blur`.

- name:

  Optional name (for
  [`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)).

- meta:

  Optional free-form metadata for this viewport (any R object, default
  `NULL`). Like a grob's `meta`, it never crosses to the rendering
  backend — it rides on the R scene and surfaces, for a *named*
  viewport, as the `meta` column of
  [`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md)'s
  `panels` table. A host (e.g. `vellumwidget`) reads it; `vellum`
  neither inspects nor validates it. This is the panel-level counterpart
  of the per-element grob `meta` channel, intended for panel-scoped
  conventions such as axis/scale descriptors.

- pannable:

  Emit this named panel as a **clip-stable pannable group** (default
  `FALSE`): an outer `<g data-vellum-panel>` carrying the panel's clip
  (untransformed, so the clip stays fixed) wrapping an inner
  `<g data-vellum-pan>` that holds the content. A host (e.g.
  `vellumwidget`) can set a `transform` on the inner group to pan/zoom
  the marks while the clip and the surrounding axes stay put. SVG only;
  requires a named viewport. No effect on the rendered (static) output —
  the extra inner group is inert until a host transforms it.

- cache:

  Repaint boundary (`TRUE`/`FALSE`, default `FALSE`). Flag this
  viewport's subtree as a cached sub-raster: on render it is rasterised
  once to its own layer and, on later renders where the subtree is
  **unchanged**, the cached pixels are composited instead of re-drawing
  the subtree. This makes partial redraw cheap — highlight/hover
  ([`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
  one element and re-render) or animation (one subtree changes, others
  static) re-rasterise only what changed.
  Raster/[`vl_display()`](https://r-vellum.github.io/vellum/reference/vl_display.md)
  only; SVG/PDF ignore it and render the subtree as vector (no fidelity
  loss). The subtree is drawn into its own 8-bit layer, so its pixels
  can differ from drawing it inline: by a channel step or two at
  anti-aliased edges on an opaque page, and on a translucent page by up
  to about four, inside shapes too. Ignored when the viewport also sets
  a non-normal `blend` (a blend needs the live backdrop). Ignored on a
  grob's own viewport (`vp =` on a single grob): a repaint boundary
  caches a pushed viewport's subtree. See
  [`vl_clear_render_cache()`](https://r-vellum.github.io/vellum/reference/vl_clear_render_cache.md).

- default_units:

  Unit a bare numeric `x`, `y`, `width` or `height` is read in, as
  grid's `default.units`. Defaults to `"npc"` (fractions of the parent),
  as in every grob constructor. `width` resolves against the parent's
  width and `height` against its height.

- label:

  Character string(s) to draw, a rich label
  ([`vl_md()`](https://r-vellum.github.io/vellum/reference/vl_md.md),
  [`vl_tex()`](https://r-vellum.github.io/vellum/reference/vl_tex.md)),
  or a list of labels, one per position. A list may mix rich labels with
  plain strings, which are drawn literally (no markup is read).

- just:

  Justification: `c(hjust, vjust)` as names (`"left"`, `"centre"`,
  `"right"`, `"bottom"`, `"top"`) or numbers in `[0, 1]`.

- rot:

  Rotation in degrees, counter-clockwise. A text label turns about its
  anchor; a
  [`vl_roundrect_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  box turns about its centre, one angle or one per box, so a batch of
  turned label boxes is one grob.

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

## Value

As the checked constructor.

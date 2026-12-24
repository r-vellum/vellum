# Viewports and layouts

A `viewport` is a rectangular region that establishes its own coordinate
systems (its `xscale`/`yscale` for `"native"` units), optionally
rotated, clipped, and carrying inheritable graphical parameters. Push
one onto a scene with
[`vl_push()`](https://r-vellum.github.io/vellum/reference/vl_scene.md).
A viewport may define a row/column `vl_grid_layout()`; child viewports
are then placed into cells via `row`/`col`.

## Usage

``` r
vl_viewport(
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  xscale = c(0, 1),
  yscale = c(0, 1),
  angle = 0,
  clip = FALSE,
  gp = vl_gpar(),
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

vl_grid_layout(
  widths = vl_unit(1, "null"),
  heights = vl_unit(1, "null"),
  respect = FALSE
)
```

## Arguments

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

  An optional `vl_grid_layout()`.

- row, col:

  Cell (1-based) of the parent's layout to place into.

- rowspan, colspan:

  Number of cells to span.

- mask:

  An optional mask: a grob (or list of grobs), or a
  [`vl_as_mask()`](https://r-vellum.github.io/vellum/reference/vl_as_mask.md)
  result. The viewport's contents are rendered as an isolated layer and
  the mask modulates their visibility.

- alpha:

  Optional group opacity in `[0, 1]`. The viewport's contents are
  composited as a single isolated layer at this opacity, so overlapping
  elements do not accumulate (unlike per-element `vl_gpar(alpha=)`).
  `NULL` (default) means fully opaque.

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

- widths, heights:

  Track sizes as a
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  vector. Use `"null"` units for flexible tracks that share leftover
  space in proportion to their value.

- respect:

  Logical; if `TRUE`, lock the layout's aspect grid-style: one unit of
  `"null"` width is forced to the same physical (device) size as one
  unit of `"null"` height. The axis whose `null` unit would be larger
  shrinks to match and the whole grid is centered in its parent (so
  absolute gutter tracks stay attached to the flexible cells). Encode a
  desired cell aspect in the `null` track weights — a cell of `null`
  width-weight `w` by height-weight `h` then renders with device aspect
  `w:h`. Default `FALSE` (tracks just fill the parent). This is how a
  fixed-aspect panel (e.g.
  [`coord_fixed()`](https://ggplot2.tidyverse.org/reference/coord_fixed.html),
  maps) is built on top of vellum.

## Value

A `viewport` object.

`vl_grid_layout()`: a layout object.

## Details

The group effects (`mask`, `alpha`, `blend`, `blur`, `shadow`) apply the
same way whether the viewport is pushed with
[`vl_push()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
or given as a single grob's own `vp`.

## Examples

``` r
vl_viewport(xscale = c(0, 10), yscale = c(0, 100))
#> <vellum::class_viewport>
#>  @ x       : unit [1:1] 0.5npc
#>  @ y       : unit [1:1] 0.5npc
#>  @ width   : unit [1:1] 1npc
#>  @ height  : unit [1:1] 1npc
#>  @ xscale  : num [1:2] 0 10
#>  @ yscale  : num [1:2] 0 100
#>  @ angle   : num 0
#>  @ clip    : logi FALSE
#>  @ gp      : <vellum::vl_gpar>
#>  .. @ col       : NULL
#>  .. @ fill      : NULL
#>  .. @ lwd       : NULL
#>  .. @ alpha     : NULL
#>  .. @ lty       : NULL
#>  .. @ lineend   : NULL
#>  .. @ linejoin  : NULL
#>  .. @ linemitre : NULL
#>  .. @ fontfamily: NULL
#>  .. @ fontface  : NULL
#>  .. @ fontweight: NULL
#>  .. @ fontsize  : NULL
#>  .. @ cex       : NULL
#>  .. @ lineheight: NULL
#>  .. @ halo_col  : NULL
#>  .. @ halo_width: NULL
#>  .. @ features  : NULL
#>  .. @ antialias : NULL
#>  .. @ crisp     : NULL
#>  .. @ dash_phase: NULL
#>  @ layout  : NULL
#>  @ row     : NULL
#>  @ col     : NULL
#>  @ rowspan : int 1
#>  @ colspan : int 1
#>  @ mask    : NULL
#>  @ alpha   : NULL
#>  @ blend   : NULL
#>  @ blur    : NULL
#>  @ shadow  : NULL
#>  @ name    : NULL
#>  @ meta    : NULL
#>  @ pannable: logi FALSE
#>  @ cache   : logi FALSE
```

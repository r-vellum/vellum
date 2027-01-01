# Text set along a path

`vl_text_path_grob()` places a label along a polyline baseline instead
of at a point: each glyph keeps the pen position shaping gave it and is
drawn at that distance along the path, rotated to the local tangent. Use
it for labels that follow an arc, a contour, a river or a curved axis.

## Usage

``` r
vl_text_path_grob(
  label,
  x,
  y,
  just = "centre",
  offset = 0,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
)
```

## Arguments

- label:

  A single character string.

- x, y:

  The baseline path, as
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric vectors (read in `default_units`) of equal length.

- just:

  Justification: `c(hjust, vjust)` as names (`"left"`, `"centre"`,
  `"right"`, `"bottom"`, `"top"`) or numbers in `[0, 1]`.

- offset:

  Perpendicular standoff from the baseline in points; positive is to the
  left of the direction of travel.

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

- default_units:

  Unit a **bare numeric** is read in, for the position and size
  arguments (`x`, `y`, `width`, `height`, `x0`..`y1`, `r`, `r0`/`r1`),
  as grid's `default.units`. Defaults to `"npc"` in every constructor;
  pass `"native"` to read bare numbers on the viewport's
  `xscale`/`yscale`, or an absolute unit such as `"mm"`. A
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  keeps its own unit. Arguments with a physical default of their own
  ignore it: a bare `size` on
  [`vl_points_grob()`](https://r-vellum.github.io/vellum/reference/grob.md),
  [`vl_hexagon_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  and
  [`vl_loop_grob()`](https://r-vellum.github.io/vellum/reference/grob.md),
  and `foot`, `start_cap`, `end_cap` and `offset`, stay `"mm"`; an arrow
  `length` stays `"in"`. See **Units** below for how a relative length
  resolves.

## Value

A grob.

## Details

The path is a sequence of points, exactly like
[`vl_lines_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
— pass the output of
[`vl_bezier_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)-style
control points already flattened, or any polyline. Arc length is
measured on the *rendered* path, so the result adapts to the viewport
the grob is drawn in.

`just` does double duty: the horizontal component slides the run along
the baseline (`"left"` starts at the first point, `"centre"` centres it,
`"right"` ends at the last), and the vertical component positions the
glyphs against the baseline as it would for ordinary text. For finer
control of the standoff — a label riding just above a curve rather than
sitting on it — use `offset`.

Glyphs follow the tangent, as in SVG `textPath`: a label on the
underside of a closed curve reads upside-down. That is the honest result
of the geometry, and the fix is to reverse the path rather than the
glyphs — set the lower arc as a second `vl_text_path_grob()` whose
points run the other way.

Glyphs are placed one per character. For Latin text that is exact;
scripts where shaping produces a different number of glyphs than
characters (Arabic, Devanagari, and ligature-heavy fonts) will still
draw, but the per-glyph text recovered by PDF copy-paste and by SVG
native text degrades to the whole label on the first glyph.

## Examples

``` r
th <- seq(pi, 0, length.out = 60)
vl_scene(4, 2.2, dpi = 96, bg = "white") |>
  vl_draw(vl_text_path_grob(
    "text that follows a curve",
    x = 0.5 + 0.42 * cos(th), y = 0.15 + 0.7 * sin(th),
    offset = 3, gp = vl_gpar(fontsize = 13)
  ))
```

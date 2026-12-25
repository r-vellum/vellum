# Render grid graphics (ggplot2 / lattice / grid) through vellum

`as_vellum()` converts a grid grob tree — or a ggplot2 plot — into a
[`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
by letting an offscreen grid device resolve all coordinates to absolute
units, then emitting vellum grobs. `vl_render_grid()` does that and
writes the result. This is the interop path (grid-based graphics
rendered by vellum's deterministic backend); a native graphics device is
future work.

## Usage

``` r
as_vellum(x, width = 7, height = 7, dpi = 96, bg = "white")

vl_render_grid(
  x,
  path,
  width = 7,
  height = 7,
  dpi = 96,
  bg = "white",
  text = c("native", "outline")
)
```

## Arguments

- x:

  A grid grob/gTree/gtable, or a ggplot object.

- width, height:

  Page size in inches.

- dpi, bg:

  As in
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md).

- path:

  Output file (`.png`/`.svg`/`.pdf`).

- text:

  Passed to
  [`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  (SVG text mode).

## Value

`as_vellum()`: a `vellum_scene`. `vl_render_grid()`: `path`, invisibly.

## Details

grid draws each segment of a `segmentsGrob()` with an arrow line first
and then its heads, so a later segment's line crosses an earlier
segment's head. vellum draws a batch of segments' lines before their
heads, so `as_vellum()` starts a new batch where a line crosses an
earlier head that looks different from it (a head with a fill of its
own, or lines in several colours). A grob that would need more than 64
such extra batches keeps its batches, and there a later line passes
under an earlier head.

Every function that takes a scene also takes a ggplot or a grid grob
directly:
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
[`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md),
[`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md),
[`vl_display()`](https://r-vellum.github.io/vellum/reference/vl_display.md)
and the rest convert it with `as_vellum()` at its default size (7 by 7
inches). Call `as_vellum()` yourself, or `vl_render_grid()`, to choose
the size. Each call converts the plot again, and for a ggplot that
conversion (ggplot2 building and drawing the plot) takes most of the
call's time: to ask several questions of one plot, such as
[`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md)
at many points, convert it once with `s <- as_vellum(p)` and pass `s`.

## Data identity

A ggplot whose layer data has a `data_id` or a `tooltip` column (map
them in [`aes()`](https://ggplot2.tidyverse.org/reference/aes.html), as
for ggiraph) keeps them: each point, rectangle and text label drawn from
a row carries the row's `data_id` as its data key and its `tooltip` in
its metadata, so
[`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md),
[`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md),
[`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md)
and
[`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
report them and the SVG has `data-key` attributes. Map them in the layer
you want keyed, such as `geom_point(aes(data_id = id))`. ggplot2 warns
there that it ignores an aesthetic its geom does not know, but it keeps
the column; wrap the layer in
[`suppressWarnings()`](https://rdrr.io/r/base/warning.html) to silence
it. Mapped in
[`ggplot2::ggplot()`](https://ggplot2.tidyverse.org/reference/ggplot.html)
instead, a discrete `data_id` joins every layer's grouping, so a line or
a smoother sees one group per row and draws nothing; set `group = 1` on
those layers if you map it there.

Only geoms that draw one point, rectangle or label per row carry them:
[`geom_point()`](https://ggplot2.tidyverse.org/reference/geom_point.html)
(under any coordinates),
[`geom_text()`](https://ggplot2.tidyverse.org/reference/geom_text.html),
and
[`geom_col()`](https://ggplot2.tidyverse.org/reference/geom_bar.html),
[`geom_bar()`](https://ggplot2.tidyverse.org/reference/geom_bar.html),
[`geom_tile()`](https://ggplot2.tidyverse.org/reference/geom_tile.html)
or
[`geom_rect()`](https://ggplot2.tidyverse.org/reference/geom_tile.html)
in Cartesian coordinates (in polar coordinates a rectangle becomes a
polygon). Lines, polygons and a stat that summarises rows (a box plot, a
density) draw no shape that stands for one row, so their marks have no
key. A grid grob has no data, so its marks have none either.

## Examples

``` r
if (FALSE) { # \dontrun{
library(ggplot2)
p <- ggplot(mtcars, aes(wt, mpg)) + geom_point()
vl_render_grid(p, "plot.png", width = 6, height = 4)
} # }
```

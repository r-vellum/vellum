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

## Examples

``` r
if (FALSE) { # \dontrun{
library(ggplot2)
p <- ggplot(mtcars, aes(wt, mpg)) + geom_point()
vl_render_grid(p, "plot.png", width = 6, height = 4)
} # }
```

# Spread (dilate) the pixels of a raster grob

Grow each non-empty pixel of a raster over a small neighbourhood so thin
marks stay visible. This is [datashader's](https://datashader.org)
`spread`: useful after
[`vl_datashade()`](https://r-vellum.github.io/vellum/reference/vl_datashade.md),
[`vl_datashade_lines()`](https://r-vellum.github.io/vellum/reference/vl_datashade_lines.md),
or
[`vl_datashade_segments()`](https://r-vellum.github.io/vellum/reference/vl_datashade_lines.md)
when the output is sparse (single-pixel lines, isolated points).
[`vl_dynspread()`](https://r-vellum.github.io/vellum/reference/vl_dynspread.md)
chooses the radius automatically from the image's density; `vl_spread()`
uses a fixed one.

## Usage

``` r
vl_spread(grob, px = 1L, shape = c("circle", "square"), how = c("over", "add"))
```

## Arguments

- grob:

  A raster [grob](https://r-vellum.github.io/vellum/reference/grob.md)
  (e.g. from
  [`vl_datashade()`](https://r-vellum.github.io/vellum/reference/vl_datashade.md)
  or
  [`vl_raster_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)).
  Anything else is an error: only a raster has pixels to spread.

- px:

  Spread radius in pixels (non-negative integer). `0` returns `grob`
  unchanged.

- shape:

  Neighbourhood shape: `"circle"` (default, Euclidean radius) or
  `"square"` (Chebyshev radius).

- how:

  How overlapping spread pixels combine: `"over"` (default) keeps the
  colour of the most-opaque contributor; `"add"` accumulates opacity
  (clamped) so overlaps darken.

## Value

A raster [grob](https://r-vellum.github.io/vellum/reference/grob.md)
with the spread applied.

## See also

[`vl_dynspread()`](https://r-vellum.github.io/vellum/reference/vl_dynspread.md),
[`vl_datashade()`](https://r-vellum.github.io/vellum/reference/vl_datashade.md),
[`vl_datashade_lines()`](https://r-vellum.github.io/vellum/reference/vl_datashade_lines.md).

## Examples

``` r
set.seed(1)
g <- vl_datashade_segments(rnorm(2000), rnorm(2000), rnorm(2000), rnorm(2000))
g2 <- vl_spread(g, px = 2)
```

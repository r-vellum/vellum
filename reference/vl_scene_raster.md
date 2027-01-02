# Read a rendered scene back as pixels

`vl_scene_raster()` renders `scene` and returns its pixels as an integer
array with dimensions `c(channel, x, y)` — RGBA channels in `0:255`,
top-left origin, `y` increasing downward. This is the form most
convenient for probing or testing (e.g. `vl_scene_raster(s)[1, x, y]` is
the red value at pixel `(x, y)`).

## Usage

``` r
vl_scene_raster(scene, cvd = "none", dpi = NULL, scale = 1)
```

## Arguments

- scene:

  A
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  (or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method).

- cvd:

  Simulate a colour-vision deficiency: `"none"` (default),
  `"protanopia"` (red-blind), `"deuteranopia"` (green-blind, the common
  one that breaks red/green encodings), `"tritanopia"` (blue-blind), or
  `"achromatopsia"` (total, and a fair proxy for greyscale printing).
  The simulation is a post-pass over the finished raster using the
  Machado et al. (2009) matrices applied in linear light, so it turns an
  accessibility check into a one-line change instead of an
  export-and-upload round trip. **Raster output only** — a vector format
  has no pixels to transform, and
  [`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  warns if you ask for one.

- dpi:

  Resolution in dots per inch. For
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  the scene's own (default 96). For the functions that render a scene
  ([`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  [`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md),
  [`vl_scene_png()`](https://r-vellum.github.io/vellum/reference/vl_scene_png.md),
  `vl_scene_raster()` and
  [`vl_render_frame()`](https://r-vellum.github.io/vellum/reference/vl_render_frame.md)),
  `NULL` (default) keeps the scene's, and a positive number replaces it
  for that render: a 6 by 4 inch scene at `dpi = 300` is a 1800 by 1200
  pixel PNG. The layout does not change with it, since absolute units
  cover more pixels. A raster gains pixels and an SVG's `width` and
  `height` attributes, which are pixels, grow with it; a PDF's page size
  in points does not. `scale` multiplies it.

- scale:

  Resolution multiplier (default `1`). `scale = 2` renders at twice the
  device pixels while keeping the **same physical size** — the retina /
  `ggsave(scaling=)` idiom. It multiplies `dpi`, so absolute units
  (`mm`, `pt`, `in`) cover proportionally more pixels and nothing about
  the layout changes; text does not get relatively bigger or smaller. A
  raster gains pixels, and an SVG's `width` and `height` attributes,
  which are pixels, grow with it (its `viewBox` grows too, so the
  drawing is the same); a PDF's page size in points is unchanged.

## Value

`vl_scene_raster()`: an integer array of dimension
`c(4, width, height)`. The
[`as.raster()`](https://rdrr.io/r/grDevices/as.raster.html) method: a
`raster` (character matrix, `c(height, width)`).

## Details

An
[`grDevices::as.raster()`](https://rdrr.io/r/grDevices/as.raster.html)
method returns the same image as a `raster` object (a character matrix
of hex colours), drawable with
[`graphics::plot()`](https://rdrr.io/r/graphics/plot.default.html) or
[`grid::rasterGrob()`](https://rdrr.io/r/grid/grid.raster.html).

## Examples

``` r
s <- vl_scene(2, 1, bg = "white") |>
  vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "red", col = NA)))
dim(vl_scene_raster(s)) # c(4, width_px, height_px)
#> [1]   4 192  96
```

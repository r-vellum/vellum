# Render a scene to PNG or PDF bytes

Like
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
with a `.png` / `.pdf` path, but returns the encoded document as a raw
vector instead of writing a file. These are the in-memory entry points
for a host that needs the bytes rather than a path — embedding a base64
data URI in an HTML widget, serving a plot from a web API, or writing to
a connection — without a temp-file round-trip.

## Usage

``` r
vl_scene_png(
  scene,
  scale = 1,
  cvd = "none",
  layer = c("all", "unkeyed", "keyed", "unkeyed_below", "unkeyed_above", "keyed_flagged"),
  panels = NULL,
  run = NULL,
  dpi = NULL
)

vl_scene_pdf(scene, dpi = NULL)
```

## Arguments

- scene:

  A
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method.

- scale:

  Resolution multiplier (default `1`). `scale = 2` renders at twice the
  device pixels while keeping the **same physical size** — the retina /
  `ggsave(scaling=)` idiom. It multiplies `dpi`, so absolute units
  (`mm`, `pt`, `in`) cover proportionally more pixels and nothing about
  the layout changes; text does not get relatively bigger or smaller. A
  raster gains pixels, and an SVG's `width` and `height` attributes,
  which are pixels, grow with it (its `viewBox` grows too, so the
  drawing is the same); a PDF's page size in points is unchanged.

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

- layer, panels, run:

  For `vl_scene_png()`: which part of the scene to draw, as for
  [`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md)
  (see its *Split render* section). The `"keyed"` layer has a
  transparent background, ready to composite over the `"unkeyed"` one.

- dpi:

  Resolution in dots per inch. For
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  the scene's own (default 96). For the functions that render a scene
  ([`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  [`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md),
  `vl_scene_png()`,
  [`vl_scene_raster()`](https://r-vellum.github.io/vellum/reference/vl_scene_raster.md)
  and
  [`vl_render_frame()`](https://r-vellum.github.io/vellum/reference/vl_render_frame.md)),
  `NULL` (default) keeps the scene's, and a positive number replaces it
  for that render: a 6 by 4 inch scene at `dpi = 300` is a 1800 by 1200
  pixel PNG. The layout does not change with it, since absolute units
  cover more pixels. A raster gains pixels and an SVG's `width` and
  `height` attributes, which are pixels, grow with it; a PDF's page size
  in points does not. `scale` multiplies it.

## Value

A raw vector: the encoded PNG or PDF document.

## Details

Together with
[`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md)
(a string) and
[`vl_scene_raster()`](https://r-vellum.github.io/vellum/reference/vl_scene_raster.md)
(pixels), every output format vellum supports can be produced without
touching disk.

Backend degradation warnings (see
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md))
are surfaced here too, so a PDF that could not honour a pattern or mask
reports it exactly as writing a file would.

## See also

[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
[`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md),
[`vl_scene_raster()`](https://r-vellum.github.io/vellum/reference/vl_scene_raster.md)

## Examples

``` r
s <- vl_scene(2, 2) |> vl_draw(vl_circle_grob(gp = vl_gpar(fill = "steelblue")))
png_bytes <- vl_scene_png(s)
length(png_bytes)
#> [1] 3370
rawToChar(png_bytes[2:4]) # "PNG"
#> [1] "PNG"
```

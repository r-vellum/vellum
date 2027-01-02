# Build and render a scene

`vl_scene()` creates an empty scene. `vl_push()` adds a viewport (and
descends into it), `vl_draw()` adds a grob, `vl_pop()` ascends. The
builder is a linear pipe; a *rendered or edited* scene is an immutable
value
([`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
copies on modify). `vl_render()` compiles the scene and writes the
output.

## Usage

``` r
vl_scene(
  width = 6,
  height = 4,
  dpi = 96,
  bg = "white",
  gp = vl_gpar(),
  xscale = c(0, 1),
  yscale = c(0, 1),
  clip = FALSE,
  title = NULL,
  desc = NULL,
  id_prefix = NULL
)

vl_push(scene, vp)

vl_draw(scene, grob)

vl_pop(scene, n = 1)

vl_render(
  scene,
  path,
  text = c("native", "outline"),
  debug = FALSE,
  scale = 1,
  cvd = "none",
  dpi = NULL,
  quality = 90
)
```

## Arguments

- width, height:

  Page size
  ([`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  or numeric inches).

- dpi:

  Resolution in dots per inch. For `vl_scene()`, the scene's own
  (default 96). For the functions that render a scene (`vl_render()`,
  [`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md),
  [`vl_scene_png()`](https://r-vellum.github.io/vellum/reference/vl_scene_png.md),
  [`vl_scene_raster()`](https://r-vellum.github.io/vellum/reference/vl_scene_raster.md)
  and
  [`vl_render_frame()`](https://r-vellum.github.io/vellum/reference/vl_render_frame.md)),
  `NULL` (default) keeps the scene's, and a positive number replaces it
  for that render: a 6 by 4 inch scene at `dpi = 300` is a 1800 by 1200
  pixel PNG. The layout does not change with it, since absolute units
  cover more pixels. A raster gains pixels and an SVG's `width` and
  `height` attributes, which are pixels, grow with it; a PDF's page size
  in points does not. `scale` multiplies it.

- bg:

  Background colour (or `NA` for transparent).

- gp:

  Page-level graphical parameters
  ([`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md))
  carried by the root viewport; inherited by everything drawn (e.g. a
  default `col`/`fontsize`).

- xscale, yscale:

  Native coordinate range of the root viewport, so `"native"` units work
  at the page level without an explicit `vl_push()`.

- clip:

  Clip drawing to the page rectangle?

- title, desc:

  Accessibility: an accessible **name** (a short title) and a longer
  **description** (alt text) for the scene. When either is set, the SVG
  backend emits `role="img"` + `<title>`/`<desc>` (referenced by
  `aria-labelledby`) and the PDF backend tags the page as a Figure with
  the description as Alt text. `NULL` (default) emits no accessibility
  markup, so output is unchanged. See
  [`vl_describe()`](https://r-vellum.github.io/vellum/reference/vl_describe.md)
  to set them on an existing scene.

- id_prefix:

  A prefix for the ids of the scene's SVG (see
  [`vl_describe()`](https://r-vellum.github.io/vellum/reference/vl_describe.md)),
  or `NULL` (default) to derive one from the content.

- scene:

  A `vl_scene()`.

- vp:

  A
  [`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md).

- grob:

  A grob (see
  [grob](https://r-vellum.github.io/vellum/reference/grob.md)).

- n:

  Number of viewport levels to ascend.

- path:

  Output file path; the format is taken from the extension (`.png`,
  `.tif`/`.tiff`, `.jpg`/`.jpeg`, `.svg`, `.pdf`, or `.pptx`). A `.pptx`
  is a one-slide PowerPoint file of editable shapes at the scene's size
  (see
  [`vl_as_dml()`](https://r-vellum.github.io/vellum/reference/vl_as_dml.md)
  for what that means, and
  [`vl_pptx_pages()`](https://r-vellum.github.io/vellum/reference/vl_pptx_pages.md)
  for several slides); it needs no other package. A TIFF is the same
  raster as the PNG, Deflate-compressed and declaring the scene's
  resolution, in RGB when the background is opaque (the form journals
  ask for) and RGBA otherwise. A JPEG is the same raster again,
  compressed lossily at `quality`; it has no transparency, so a
  transparent or translucent background is flattened on white, and its
  header declares the scene's resolution rounded to whole dots per inch.
  Prefer PNG or TIFF where you can: a plot's flat colours and sharp
  edges are what JPEG compresses worst. The JPEG encoder is based in
  part on the work of the Independent JPEG Group.

  A PDF page has the scene's physical size. A page side over 200 inches
  (14,400 pt) is valid PDF, but Adobe Acrobat and some other viewers
  shrink or refuse such a page, as vellum writes no `UserUnit` entry to
  scale it.

- text:

  For SVG and PowerPoint output, how text is written: `"native"`
  (default) emits selectable, editable text referencing system fonts,
  `"outline"` emits glyph outlines (pixel-faithful, identical to the
  raster/PDF backends, but not selectable). Ignored for PNG, TIFF and
  PDF.

- debug:

  If `TRUE`, overlay a layout-debug skeleton on the output: each
  viewport region (outlined and labelled by name), its layout track
  boundaries, and its clip region. Built from the resolved scene with
  [`vl_why_size()`](https://r-vellum.github.io/vellum/reference/vl_why_size.md);
  useful for understanding why elements land where they do. Default
  `FALSE`.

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
  has no pixels to transform, and `vl_render()` warns if you ask for
  one.

- quality:

  JPEG quality, a whole number from 1 (smallest file) to 100 (best
  picture). The default, 90, is higher than the 75 of
  [`grDevices::jpeg()`](https://rdrr.io/r/grDevices/png.html) and ragg:
  at 90 and above the colour is not subsampled, so thin coloured lines
  and small text keep their colour and edges. Ignored for other formats,
  and not checked for them either.

## Value

`vl_scene()`, `vl_push()`, `vl_draw()`, `vl_pop()`: a `vellum_scene`.

`vl_render()`: `path`, invisibly.

## Examples

``` r
s <- vl_scene(width = 4, height = 3) |>
  vl_push(vl_viewport(xscale = c(0, 10), yscale = c(0, 10))) |>
  vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey95", col = "grey50"))) |>
  vl_draw(vl_lines_grob(x = vl_unit(0:10, "native"), y = vl_unit(0:10, "native"),
                  gp = vl_gpar(col = "steelblue", lwd = 2)))
```

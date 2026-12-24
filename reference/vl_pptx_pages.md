# Write several scenes as the slides of one PowerPoint file

[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
with a `.pptx` path writes one slide; this writes a deck, one slide per
scene, without officer. The shapes are the same editable ones
[`vl_as_dml()`](https://r-vellum.github.io/vellum/reference/vl_as_dml.md)
puts on an officer slide.

## Usage

``` r
vl_pptx_pages(scenes, path = NULL, text = c("native", "outline"), title = NULL)
```

## Arguments

- scenes:

  A list of scenes (each a
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method), one page each. A single object instead of a list becomes the
  pages
  [`as_vellum_pages()`](https://r-vellum.github.io/vellum/reference/as_vellum_pages.md)
  makes of it: one for a scene, one per facet for a faceted plot whose
  package defines a method.

- path:

  Output file. `NULL` returns the bytes instead.

- text:

  `"native"` (default) for editable text, `"outline"` for glyph
  outlines.

- title:

  The presentation's title property. `NULL` (default) uses the first
  scene's `title`.

## Value

`path` invisibly, or a raw vector when `path` is `NULL`.

## Details

A presentation has a single slide size, so the deck takes the largest
scene's width and height (at least 1 inch, at most 56) and centres any
smaller scene on its slide. The file is byte-for-byte reproducible: it
carries no timestamps, user name or software version.

## See also

[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
for a single slide,
[`vl_as_dml()`](https://r-vellum.github.io/vellum/reference/vl_as_dml.md)
for officer decks.

## Examples

``` r
slides <- lapply(c("tomato", "steelblue"), function(col) {
  vl_scene(6, 4, dpi = 96, bg = "white") |>
    vl_draw(vl_rect_grob(width = 0.5, height = 0.5, gp = vl_gpar(fill = col))) |>
    vl_draw(vl_text_grob(col, gp = vl_gpar(fontsize = 24)))
})
f <- tempfile(fileext = ".pptx")
vl_pptx_pages(slides, f)
file.size(f) > 0
#> [1] TRUE
```

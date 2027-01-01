# Write several scenes as the pages of one PDF

[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
writes one page. This writes a document: a report's worth of figures,
one facet per page, an animation as a contact sheet.

## Usage

``` r
vl_pdf_pages(scenes, path = NULL)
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

## Value

`path` invisibly, or a raw vector when `path` is `NULL`.

## Details

Pages may differ in size — each carries its own page box — so a
landscape figure can sit between two portrait ones. As in
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
a page side over 200 inches (14,400 pt) is valid PDF that Adobe Acrobat
and some other viewers shrink or refuse.

Tagging follows each page's own metadata, exactly as it does for a
single-page render (see the [accessible output
article](https://r-vellum.github.io/vellum/articles/accessible-output.html)):
the pages are drawn by the same code, so a document cannot drift from a
single-page file.

## See also

[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
for a single page.

## Examples

``` r
pages <- lapply(c("tomato", "steelblue", "seagreen"), function(col) {
  vl_scene(4, 3, dpi = 96, bg = "white") |>
    vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = col)))
})
f <- tempfile(fileext = ".pdf")
vl_pdf_pages(pages, f)
file.size(f) > 0
#> [1] TRUE
```

# Split an object into pages

The seam through which
[`vl_pdf_pages()`](https://r-vellum.github.io/vellum/reference/vl_pdf_pages.md),
[`vl_pptx_pages()`](https://r-vellum.github.io/vellum/reference/vl_pptx_pages.md)
and
[`vl_render_all()`](https://r-vellum.github.io/vellum/reference/vl_render_all.md)
turn their input into pages. A plain list is already a list of pages and
is returned as it is; any other object is one page, unless its package
defines a method that splits it, as a grammar package may to put each
facet of a plot on a page of its own.

## Usage

``` r
as_vellum_pages(x, ...)
```

## Arguments

- x:

  A list of pages, a
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method.

- ...:

  Passed on to methods.

## Value

A list of pages, each a scene or an object
[`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
accepts.

## Details

A method returns a list whose entries
[`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
accepts. It may return plots rather than scenes: where
[`vl_render_all()`](https://r-vellum.github.io/vellum/reference/vl_render_all.md)
forks its workers (Linux and other Unix systems), each plot is then
compiled on its worker; elsewhere every page is compiled in the calling
session. Naming the pages lets
[`vl_render_all()`](https://r-vellum.github.io/vellum/reference/vl_render_all.md)
write them to a directory, one file per name.

## See also

[`vl_pdf_pages()`](https://r-vellum.github.io/vellum/reference/vl_pdf_pages.md),
[`vl_render_all()`](https://r-vellum.github.io/vellum/reference/vl_render_all.md)

## Examples

``` r
sc <- vl_scene(3, 2, dpi = 96)
length(as_vellum_pages(sc))
#> [1] 1
length(as_vellum_pages(list(sc, sc)))
#> [1] 2
```

# Show render warnings once per render

For package authors whose render functions do work of their own before
they hand a scene to vellum (a plot package that lays out its plot and
then calls
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)).
Warnings vellum raises for a render, such as a font family that is not
installed, are shown once per render: once however many times the render
runs into them, and again on the next render even when a cache spares it
the work that raised them. Outside a render, as when text is measured or
a scene is queried, each shows once per session. Wrapping the whole
render, layout included, in `vl_render_scope()` makes the warnings the
layout raises part of that render too, so they show once with the
render's own instead of once per session plus once in the render.

## Usage

``` r
vl_render_scope(code)
```

## Arguments

- code:

  Code that renders.

## Value

The value of `code`.

## Details

Scopes nest: a scope opened inside another joins it, and the warnings
show when the outermost one closes. vellum's own render functions
([`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
[`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md),
[`vl_scene_png()`](https://r-vellum.github.io/vellum/reference/vl_scene_png.md),
[`vl_scene_pdf()`](https://r-vellum.github.io/vellum/reference/vl_scene_png.md),
[`vl_scene_raster()`](https://r-vellum.github.io/vellum/reference/vl_scene_raster.md),
[`vl_pdf_pages()`](https://r-vellum.github.io/vellum/reference/vl_pdf_pages.md),
[`vl_render_all()`](https://r-vellum.github.io/vellum/reference/vl_render_all.md),
[`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md),
[`vl_render_frame()`](https://r-vellum.github.io/vellum/reference/vl_render_frame.md),
[`vl_pptx_pages()`](https://r-vellum.github.io/vellum/reference/vl_pptx_pages.md),
[`vl_display()`](https://r-vellum.github.io/vellum/reference/vl_display.md))
open one.
[`vl_render_all()`](https://r-vellum.github.io/vellum/reference/vl_render_all.md)
with `workers` brings the warnings its worker processes raise back into
its scope.

## Examples

``` r
s <- vl_scene(2, 1) |> vl_draw(vl_text_grob("Hello"))
path <- tempfile(fileext = ".png")
vl_render_scope({
  # layout work that measures text would go here
  vl_render(s, path)
})
```

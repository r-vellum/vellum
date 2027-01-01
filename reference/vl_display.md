# Display a scene in the active graphics device

`vl_display()` re-renders `scene` to fill the current graphics device
and draws it there. Interactively this is the RStudio / Positron
**Plots** pane; inside a knitr / Quarto chunk it becomes the chunk's
figure (it draws to the chunk's device). This is the seam any package
built on vellum can call to *show* output instead of writing a file:
`scene` is coerced via
[`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md),
so it also accepts e.g. a grammar's plot spec.

## Usage

``` r
vl_display(scene, ..., compile = NULL)
```

## Arguments

- scene:

  A
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method. May be omitted when `compile` is given.

- ...:

  Unused.

- compile:

  `NULL`, or a function `function(width, height)` that returns the scene
  (or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method) laid out for a drawing region of `width` x `height` inches.
  When given, it is drawn instead of `scene`.

## Value

The (coerced) scene, invisibly; `NULL` when only `compile` is given.

## Details

To fill the window (no letterbox margins, like ggplot2) the scene is
re-rendered at the device's size and pixel density, so its relative
(`npc`/`native`/layout) content reflows to the window and absolute
(`mm`/`in`/`pt`) content keeps its physical size. It draws through a
grid grob that re-rasterizes on every draw, so **resizing the Plots pane
re-renders the scene crisply** at the new size (round markers stay
round) rather than stretching one bitmap. Use
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
to write the scene at its *authored* width/height. Auto-printing a scene
at the console (or calling
[`plot()`](https://rdrr.io/r/graphics/plot.default.html) on it) displays
it.

A grammar whose layout depends on the page size (text that wraps, axis
labels that thin, legends that change columns) can pass `compile`
instead of a fixed scene: a function of the drawing region's `width` and
`height` in inches that returns the scene laid out for that size. It is
called when the scene is first drawn and again whenever the region takes
a new size (a resized Plots pane), so the layout is solved for the size
it is shown at. It is first called for the device's size before the page
is cleared, so an error leaves the previous plot in place. The current
and the previous size are kept (rounded to 0.01 in), so redrawing at
either does not compile again. Warnings from a compile are shown on the
first draw only, not again on every resize.

Inside a knitr / Quarto chunk the chunk's `dpi` option wins, so
`knitr::opts_chunk$set(dpi = 200)` yields a genuine 200-dpi figure even
on knitr's default `dev = "png"` device (which misreports its pixel
density); outside knitting the scene's authored
[`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
`dpi` is honored unless the live device reports a trustworthy higher
density (e.g. a resized Plots pane).

On a vector device ([`pdf()`](https://rdrr.io/r/grDevices/pdf.html),
[`cairo_pdf()`](https://rdrr.io/r/grDevices/cairo.html),
[`svg()`](https://rdrr.io/r/grDevices/cairo.html),
[`postscript()`](https://rdrr.io/r/grDevices/postscript.html), svglite,
or a knitr chunk with `dev = "pdf"`) the scene is still embedded as one
raster image, drawn at 300 dpi (or the higher dpi it would otherwise
use) so it stays sharp in print. A page too large for 25 million pixels
at 300 dpi gets the highest dpi that fits. Cairo's `Cairo()` device and
`quartz(type = "pdf")` cannot be told apart from screen devices, so they
keep the authored dpi. For true vector output write the scene with
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
to a `.pdf` or `.svg` path instead.

## Examples

``` r
if (FALSE) { # \dontrun{
vl_scene(4, 3) |>
  vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "tomato", col = NA))) |>
  vl_display()

# lay the scene out for the size it is drawn at
vl_display(compile = function(width, height) {
  vl_scene(width, height) |>
    vl_draw(vl_text_grob(sprintf("%.1f x %.1f in", width, height)))
})
} # }
```

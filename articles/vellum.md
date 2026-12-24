# Get started

vellum is a low-level graphics framework for R, in the spirit of grid.
You describe a scene with a small declarative API and render it to PNG,
SVG, PDF, or editable PowerPoint shapes.

The property most of the rest follows from is that vellum measures text
and solves layout itself, in process, instead of asking whichever device
happens to be current. So a scene has a size before there is a page,
layout is solved once rather than once per output format, and — the part
with no counterpart in grid — a finished scene can report where it put
every element
([`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md))
and answer what lies under a given point
([`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md)).
That read-back is what an interactive host, an accessibility layer, or a
test suite binds to.

It is the foundation layer a grammar of graphics builds on, the way grid
underlies ggplot2. It is not a plotting package itself, so there are no
scales, stats, geoms, or facets here. What it gives you is the drawing
substrate: units, viewports, grobs, layout, a deterministic renderer,
and a scene you can query afterwards.

``` r

library(vellum)
```

## A first scene

A scene starts with
[`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
which fixes the page size (in inches by default) and background. You
then add content with a pipeline of
[`vl_draw()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
calls and show the result. Auto-printing a scene displays it, so the
last line of a chunk is enough.

``` r

vl_scene(width = 6, height = 3, bg = "white") |>
  vl_draw(vl_rect_grob(
    width = 0.94, height = 0.82,
    gp = vl_gpar(fill = vl_linear_gradient(c("#1b2a4a", "#3a7bd5")), col = NA)
  )) |>
  vl_draw(vl_circle_grob(
    x = 0.16, y = 0.5, r = 0.28,
    gp = vl_gpar(fill = "#f7c948", col = NA)
  )) |>
  vl_draw(vl_text_grob(
    "vellum", x = 0.62, y = 0.5,
    gp = vl_gpar(fontsize = 48, col = "white", fontface = "bold")
  ))
```

![](vellum_files/figure-html/hello-1.png)

Three ideas do most of the work here.

**Grobs** are the drawable primitives:
[`vl_rect_grob()`](https://r-vellum.github.io/vellum/reference/grob.md),
[`vl_circle_grob()`](https://r-vellum.github.io/vellum/reference/grob.md),
[`vl_text_grob()`](https://r-vellum.github.io/vellum/reference/grob.md),
and a couple of dozen more (see
[`?grob`](https://r-vellum.github.io/vellum/reference/grob.md)). Each is
an immutable value object; building one draws nothing on its own.

**[`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)**
carries the graphical parameters (fill, stroke colour, line width, font,
opacity) attached to a grob. A `fill` can be a plain colour or a
gradient, as above.

**Coordinates default to `"npc"`**: normalised parent coordinates, where
`(0, 0)` is the bottom-left of the region and `(1, 1)` the top-right. So
`x = 0.16` sits near the left edge and `y = 0.5` is vertically centred.

## Building a scene: push, draw, pop

A scene is a tree of viewports and grobs, built functionally.
[`vl_push()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
descends into a new
[`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md),
[`vl_draw()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
adds a grob at the current level, and
[`vl_pop()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
ascends. A viewport is a rectangular region that establishes its own
coordinate systems, so once you push one with an `xscale` and `yscale`,
`"native"` units map data values straight onto the region.

``` r

set.seed(1)
x <- runif(60, 0, 10)
y <- 1.8 * x + rnorm(60, 0, 4)

vl_scene(5, 3.2, bg = "white") |>
  vl_push(vl_viewport(
    x = 0.57, y = 0.57, width = 0.82, height = 0.82,
    xscale = c(0, 10), yscale = range(pretty(y))
  )) |>
  vl_draw(vl_rect_grob(gp = vl_gpar(fill = "#f4f6f8", col = "#cfd8dc"))) |>
  vl_draw(vl_points_grob(
    vl_unit(x, "native"), vl_unit(y, "native"),
    size = vl_unit(3.2, "mm"),
    gp = vl_gpar(fill = "#3a7bd5", col = "#1b2a4a", lwd = 1)
  )) |>
  vl_pop()
```

![](vellum_files/figure-html/scatter-1.png)

The panel rectangle is drawn in `"npc"` (it fills its viewport), while
the points are placed in `"native"` units, so their positions follow the
data scales. A single
[`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
vector can even mix coordinate systems per axis. See [The scene graph
and the paint
model](https://r-vellum.github.io/vellum/articles/scene-and-paint.html)
for the full picture of units, viewports, and the paint model.

## Rendering to a file

Displaying a scene is convenient while exploring. To write output, call
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md);
it picks the backend from the file extension.

``` r

s <- vl_scene(4, 3) |>
  vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "tomato", col = NA)))

vl_render(s, "out.png")  # raster (tiny-skia)
vl_render(s, "out.svg")  # vector (hand-rolled SVG)
vl_render(s, "out.pdf")  # vector (krilla)
vl_render(s, "out.pptx") # editable PowerPoint shapes
```

The same scene value renders to all four formats with consistent
geometry, and raster, PDF and PowerPoint output is byte-stable, so it is
reproducible and snapshot-testable.
[`vignette("output-formats")`](https://r-vellum.github.io/vellum/articles/output-formats.md)
compares the formats, and [Editable PowerPoint
output](https://r-vellum.github.io/vellum/articles/powerpoint.html)
covers slides.

[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
takes two arguments worth knowing about. `scale` renders at a multiple
of the device pixels while keeping the same physical size — the retina
idiom — so nothing about the layout or the relative size of text
changes. `cvd` simulates a colour-vision deficiency, which is covered in
[Render
quality](https://r-vellum.github.io/vellum/articles/render-quality.html).

``` r

vl_render(s, "out@2x.png", scale = 2) # twice the pixels, same physical size
vl_render(s, "check.png", cvd = "deuteranopia") # as a red/green-blind reader sees it
```

You do not have to go through a file. Every format is also available in
memory, which is what a web handler or an HTML widget wants:

``` r

vl_scene_png(s) # raw vector: the encoded PNG
vl_scene_pdf(s) # raw vector: the encoded PDF
vl_scene_svg(s) # character: the SVG document
vl_scene_raster(s) # integer array: the pixels themselves
```

## Where to go next

Two more guides ship with the package (`browseVignettes("vellum")`); the
rest live on the [package
website](https://r-vellum.github.io/vellum/articles/), where their
figures do not count against the package’s size.

- [The scene graph and the paint
  model](https://r-vellum.github.io/vellum/articles/scene-and-paint.html):
  the scene graph, units and viewports, and the paint model (gradients,
  patterns, masks).
- [Asking a scene what it
  drew](https://r-vellum.github.io/vellum/articles/retained-mode.html):
  read back per-element geometry with
  [`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md),
  pick a node under a point with
  [`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md),
  and edit nodes by name.
- [Inspecting a
  scene](https://r-vellum.github.io/vellum/articles/inspecting-scenes.html):
  [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  to catch likely mistakes,
  [`vl_scene_stats()`](https://r-vellum.github.io/vellum/reference/vl_scene_stats.md)
  for coverage and crowding,
  [`vl_profile_render()`](https://r-vellum.github.io/vellum/reference/vl_profile_render.md)
  for where the time goes.
- [Render
  quality](https://r-vellum.github.io/vellum/articles/render-quality.html):
  colour-vision simulation, crisp gridlines, and group blur/shadow
  effects.
- [Typography](https://r-vellum.github.io/vellum/articles/typography.html):
  text in a box or on a path, halos, OpenType features, font weights,
  and math from TeX or plotmath notation.
- [`vignette("output-formats")`](https://r-vellum.github.io/vellum/articles/output-formats.md),
  [Editable PowerPoint
  output](https://r-vellum.github.io/vellum/articles/powerpoint.html)
  and [Keyframe
  animation](https://r-vellum.github.io/vellum/articles/animation.html):
  choosing a format, editable slides, and keyframe animation.
- [`vignette("coming-from-grid")`](https://r-vellum.github.io/vellum/articles/coming-from-grid.md):
  a translation guide if you already know grid.
- [Rendering grid and ggplot2 through
  vellum](https://r-vellum.github.io/vellum/articles/grid-interop.html):
  render existing grid, ggplot2, and lattice output through the vellum
  backend. \`\`\`

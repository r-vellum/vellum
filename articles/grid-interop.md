# Rendering grid and ggplot2 through vellum

You do not have to rewrite existing graphics to draw them with vellum’s
backend.
[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
converts a grid grob tree, or a ggplot2 plot, into a
[`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
and
[`vl_render_grid()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
does that and writes the result to a file. This is the interop path:
grid-based graphics rendered by vellum’s deterministic PNG / SVG / PDF
backend.

## How it works

grid graphics are lazy: a grob’s real geometry is only known once a
device and viewport resolve its units.
[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
leans on that machinery rather than reimplementing it. It spins up an
offscreen grid device, lets grid resolve every coordinate to an absolute
position, and then emits the corresponding vellum grobs. The output is a
normal `vellum_scene`, so everything else in vellum (multi-backend
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
[`vl_scene_raster()`](https://r-vellum.github.io/vellum/reference/vl_scene_raster.md),
[`vl_display()`](https://r-vellum.github.io/vellum/reference/vl_display.md))
applies.

## A grid grob tree

Any grob or gTree works. Here is a small hand-built one.

``` r

library(grid)

g <- gTree(children = gList(
  rectGrob(gp = grid::gpar(fill = "grey97", col = "grey70")),
  circleGrob(r = 0.3, gp = grid::gpar(fill = "#3a7bd5", col = NA)),
  textGrob("grid -> vellum", y = 0.12, gp = grid::gpar(fontface = "bold"))
))

as_vellum(g, width = 5, height = 3)
```

![](grid-interop_files/figure-html/grid-grob-1.png)

[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
returns a scene, which auto-prints (displays) here. Assign it and you
can render it to any backend:

``` r

vl_render_grid(g, "grid.png", width = 5, height = 3)
vl_render_grid(g, "grid.pdf", width = 5, height = 3)
```

## A ggplot2 plot

Passing a ggplot object works the same way: ggplot builds a gtable of
grobs, and
[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
renders that.

``` r

library(ggplot2)

p <- ggplot(mtcars, aes(wt, mpg, colour = factor(cyl))) +
  geom_point(size = 2) +
  labs(title = "mtcars", colour = "cyl") +
  theme_minimal()

as_vellum(p, width = 6, height = 4)
```

![](grid-interop_files/figure-html/ggplot-1.png)

To write it out, use
[`vl_render_grid()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
with the format in the file extension:

``` r

vl_render_grid(p, "mtcars.png", width = 6, height = 4)
vl_render_grid(p, "mtcars.svg", width = 6, height = 4)
```

Gradient fills
([`grid::linearGradient()`](https://rdrr.io/r/grid/patterns.html),
[`grid::radialGradient()`](https://rdrr.io/r/grid/patterns.html), as
ggplot2 3.5 and later accept for `fill`) become vellum gradients over
the same box. A gradient with `extend = "none"` pads with its end
colours instead of leaving the area beyond its ends empty, and a tiling
[`grid::pattern()`](https://rdrr.io/r/grid/patterns.html) fill is left
empty with a warning.

lattice output works through the same door: draw the lattice object to
capture its grob tree, or pass a captured grob to
[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md).

## What does not translate

[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
draws grid’s basic grobs (rects, rounded rects, lines, polylines,
segments, polygons, paths, X-splines, circles, points, text and rasters)
and any grob whose
[`makeContent()`](https://rdrr.io/r/grid/makeContent.html) method builds
them, which covers ggplot2’s and most extension packages’ grobs. A grob
it cannot draw, such as grid’s compositing groups
([`groupGrob()`](https://rdrr.io/r/grid/grid.group.html),
[`defineGrob()`](https://rdrr.io/r/grid/grid.group.html),
[`useGrob()`](https://rdrr.io/r/grid/grid.group.html)) or a
[`clipGrob()`](https://rdrr.io/r/grid/grid.clip.html), is left out with
one warning per grob class.

## When to use interop versus the native API

Reach for
[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
/
[`vl_render_grid()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
when you already have grid, ggplot2, or lattice output and want vellum’s
deterministic, multi-backend rendering (for example byte-stable PNGs for
snapshot tests, or one plot emitted to PNG, SVG, PDF, and PowerPoint
from the same source).

Build with the native
[`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
API instead when you want what the retained scene graph offers: named
and editable nodes, hit-testing, and a per-element
[`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md)
(see
[`vignette("retained-mode")`](https://r-vellum.github.io/vellum/articles/retained-mode.md)).
Interop reproduces the *pixels* of a grid scene, but a grammar built
directly on vellum is what carries the per-element identity that
interactivity needs.

A native vellum graphics device (so
[`plot()`](https://rdrr.io/r/graphics/plot.default.html) and friends
target vellum directly) is future work; until then,
[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
is the bridge. \`\`\`

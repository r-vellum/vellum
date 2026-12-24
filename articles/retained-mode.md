# Asking a scene what it drew: read-back, picking, and editing

A vellum scene is a value, and once it has been through the layout solve
it can answer questions about itself: where did each element end up, and
what is drawn at this point? That read-back is the capability with no
counterpart in grid, and it is what an interactive host, an
accessibility layer, or a test suite binds to. This vignette covers it,
and the editing API that goes with it.

Being retained is not the interesting part. grid retains its scene too:
a `gTree` is a value,
[`editGrob()`](https://rdrr.io/r/grid/grid.edit.html) derives a modified
copy, and a drawn plot’s display list can be walked and rewritten with
[`grid.ls()`](https://rdrr.io/r/grid/grid.ls.html),
[`grid.get()`](https://rdrr.io/r/grid/grid.get.html), and
[`grid.edit()`](https://rdrr.io/r/grid/grid.edit.html). Naming and
editing nodes below will look familiar for that reason. What grid leaves
to you is everything in the first paragraph, because its resolved
geometry exists only during a draw and is gone when the draw ends.

## Naming nodes

Every grob and viewport takes an optional `name`. A name turns a node
into something you can look up and modify later.

``` r

dots <- vl_scene(5, 3, bg = "white") |>
  vl_draw(vl_circle_grob(x = 0.25, y = 0.5, r = 0.16, name = "a",
                   gp = vl_gpar(fill = "#bdc3c7", col = NA))) |>
  vl_draw(vl_circle_grob(x = 0.55, y = 0.5, r = 0.16, name = "b",
                   gp = vl_gpar(fill = "#bdc3c7", col = NA))) |>
  vl_draw(vl_circle_grob(x = 0.85, y = 0.5, r = 0.16, name = "c",
                   gp = vl_gpar(fill = "#bdc3c7", col = NA)))

vl_node_names(dots)
#> [1] "a" "b" "c"
```

[`vl_node_names()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
lists the names in paint order, and
[`vl_get_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
returns the node itself, so you can inspect a value you built earlier.

``` r

vl_get_node(dots, "b")
#> <vellum::grob_circle>
#>  @ name  : chr "b"
#>  @ gp    : <vellum::vl_gpar>
#>  .. @ col       : logi NA
#>  .. @ fill      : chr "#bdc3c7"
#>  .. @ lwd       : NULL
#>  .. @ alpha     : NULL
#>  .. @ lty       : NULL
#>  .. @ lineend   : NULL
#>  .. @ linejoin  : NULL
#>  .. @ linemitre : NULL
#>  .. @ fontfamily: NULL
#>  .. @ fontface  : NULL
#>  .. @ fontweight: NULL
#>  .. @ fontsize  : NULL
#>  .. @ cex       : NULL
#>  .. @ lineheight: NULL
#>  .. @ halo_col  : NULL
#>  .. @ halo_width: NULL
#>  .. @ features  : NULL
#>  .. @ antialias : NULL
#>  .. @ crisp     : NULL
#>  .. @ dash_phase: NULL
#>  @ vp    : NULL
#>  @ id    : NULL
#>  @ role  : NULL
#>  @ keys  : NULL
#>  @ meta  : NULL
#>  @ x     : unit [1:1] 0.55npc
#>  @ y     : unit [1:1] 0.5npc
#>  @ r     : unit [1:1] 0.16npc
#>  @ sketch: NULL
#>  @ efill : NULL
#>  @ ecol  : NULL
#>  @ elwd  : NULL
#>  @ elty  : NULL
#>  @ ealpha: NULL
```

## Editing a node

[`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
returns a *new* scene with one node’s properties changed. It is
copy-on-modify: the original scene value is untouched, so you can derive
variants without disturbing the source.
[`editGrob()`](https://rdrr.io/r/grid/grid.edit.html) gives you the same
guarantee in grid; what
[`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
adds is that untouched subtrees keep their internal node ids, which is
what the repaint-boundary cache keys on. Both walk the tree to find the
node, but neither copies a subtree it did not touch: on a scene of
20,000 named sibling grobs an edit costs about 14 ms here against about
430 ms for [`editGrob()`](https://rdrr.io/r/grid/grid.edit.html),
because grid’s copy duplicates the siblings and this one does not. Here
we highlight the middle dot.

``` r

highlighted <- vl_edit_node(dots, "b", gp = vl_gpar(fill = "#e74c3c", col = NA))
highlighted
```

![](retained-mode_files/figure-html/edit-1.png)

The original is unchanged:

``` r

dots
```

![](retained-mode_files/figure-html/original-1.png)

This is the mechanism a host uses for hover and selection: keep one
scene, and on an interaction re-derive it with the touched node
restyled, then re-render. Flagging that node’s viewport with
`cache = TRUE` (a repaint boundary) makes the re-render cheap, since
only the changed subtree is re-rasterised.

## Hit-testing

[`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md)
answers the inverse question: given a point, which node is drawn on top
there? grid ships
[`grid.locator()`](https://rdrr.io/r/grid/grid.locator.html), which
waits for one interactive click and returns coordinates rather than a
node; you can build a picker on top of
[`grobPoints()`](https://rdrr.io/r/grid/grobCoords.html) and a
point-in-polygon test, or tag exported SVG elements the way gridSVG and
ggiraph do. vellum compiles the retained scene into a colour pick-buffer
instead, through the same transform, clipping, and paint-order code that
drew it, so the answer is exact with respect to geometry, clipping, and
paint order rather than coming from a second geometry implementation you
have to keep in sync. It is also an ordinary function call: no device,
no user, callable as often as you like. Coordinates default to `"npc"`
(`0..1`, y up); pass `units = "px"` for device pixels.

``` r

vl_hit_test(dots, x = 0.25, y = 0.5) # over dot "a"
#> [1] "a"
vl_hit_test(dots, x = 0.55, y = 0.5) # over dot "b"
#> [1] "b"
vl_hit_test(dots, x = 0.05, y = 0.1) # empty space
#> NULL
```

A point over a named grob returns its name; over an unnamed grob it
returns `NA`; over blank canvas it returns `NULL`. That is enough to
route a click back to the datum that drew the mark.

## A per-element model of the scene

[`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md)
picks one node;
[`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md)
returns the whole picture. It walks a rendered scene and returns one row
per drawn element, pairing each element’s identity with its resolved
device-pixel bounding box.

``` r

sm <- vl_scene_model(dots)
str(sm, max.level = 1)
#> List of 2
#>  $ elements:'data.frame':    3 obs. of  15 variables:
#>  $ panels  :'data.frame':    0 obs. of  15 variables:
sm$elements[, c("mark", "name", "x", "y", "w", "h")]
#>     mark name   x   y     w     h
#> 1 circle    a 120 144 92.16 92.16
#> 2 circle    b 264 144 92.16 92.16
#> 3 circle    c 408 144 92.16 92.16
```

The real power shows up when marks carry a data `key` (and optional
free-form `meta`), which the batched grobs accept per element. The `key`
is emitted by the SVG backend as `data-key` on each element and surfaced
here, so a host can render the SVG once
([`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md)),
then use this table to map a DOM event back to the originating row of
data.

``` r

keyed <- vl_scene(5, 3, bg = "white") |>
  vl_draw(vl_points_grob(
    x = vl_unit(c(0.25, 0.55, 0.85), "npc"), y = 0.5,
    size = vl_unit(6, "mm"),
    key = c("row-1", "row-2", "row-3"),
    gp = vl_gpar(fill = "#3a7bd5", col = NA)
  ))

vl_scene_model(keyed)$elements[, c("mark", "key", "x", "y")]
#>    mark   key   x   y
#> 1 point row-1 120 144
#> 2 point row-2 264 144
#> 3 point row-3 408 144
```

### Every mark family can be keyed

Points, rects, circles, hexagons, sectors and segments are *batched*
marks: they report a row whether or not they carry a key, so a plain
scene still yields a geometry table.

Lines, polygons, paths, rounded rects and text carry keys too, and
report a row **only when keyed**. The asymmetry is deliberate: a plot is
full of unkeyed gridlines and axis labels, and reporting those would
bury the marks that mean something in thousands of phantom elements.

``` r

series <- vl_scene(5, 2.4, bg = "white") |>
  vl_push(vl_viewport(name = "panel", xscale = c(1, 6), yscale = c(0, 10))) |>
  vl_draw(vl_lines_grob(vl_unit(1:6, "native"), vl_unit(c(2, 5, 4, 8, 6, 9), "native"),
                  gp = vl_gpar(col = "#2C6FA6", lwd = 2),
                  key = "series-A", meta = list(list(series = "A")))) |>
  vl_draw(vl_text_grob(c("low", "high"), x = vl_unit(c(1, 6), "native"),
                 y = vl_unit(c(2, 9), "native"), gp = vl_gpar(fontsize = 8),
                 key = c("lbl-low", "lbl-high"))) |>
  vl_pop()

vl_scene_model(series)$elements[, c("mark", "key", "x0", "x1")]
#>   mark      key         x0         x1
#> 1 line series-A   0.000000 480.000000
#> 2 text  lbl-low  -9.104167   9.104167
#> 3 text lbl-high 468.364583 491.635417
```

A whole series as one addressable thing — hover the line, highlight the
series — and per-label keys on the annotations. Neither was possible
before: the marks existed, but nothing could refer to them.

## Hit-testing that respects the shape

A bounding box is the right answer for a rectangular brush and the wrong
one for anything diagonal or thin. The line above runs from the
bottom-left of its panel to the top-right, so **its bounding box is
almost the whole panel**:

``` r

el <- vl_scene_model(series)$elements
el[el$key == "series-A", c("x0", "y0", "x1", "y1")]
#>   x0 y0  x1  y1
#> 1  0 23 480 184
```

Ask “what is nearest?” with only that, and the line answers from
anywhere in the plot.
[`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md)
measures to the geometry instead:

``` r

demo <- vl_scene(4, 3, bg = "white") |>
  vl_draw(vl_segments_grob(0.12, 0.12, 0.88, 0.88,
                     gp = vl_gpar(col = "#C0392B", lwd = 2), key = "diagonal")) |>
  vl_draw(vl_points_grob(0.82, 0.18, size = vl_unit(3, "mm"),
                   gp = vl_gpar(fill = "#2C6FA6", col = NA), key = "corner"))

# This probe is INSIDE the diagonal's bounding box, and far from the diagonal.
vl_nearest(demo, 0.82, 0.18, n = 2)
#>        key    kind    dist
#> 1   corner   point   0.000
#> 2 diagonal segment 147.456
```

Distances are to the real shape: perpendicular to a segment, to the disc
for round marks, to the nearest edge of an open polyline, and **zero
anywhere inside** a closed polygon or path — so clicking the middle of a
choropleth region hits the region rather than its nearest border.

``` r

region <- vl_scene(3, 3, bg = "white") |>
  vl_draw(vl_polygon_grob(c(0.2, 0.8, 0.5), c(0.2, 0.2, 0.8),
                    gp = vl_gpar(fill = "#F1C40F", col = "grey30"), key = "tri"))
vl_nearest(region, 0.5, 0.4)
#>   key    kind dist
#> 1 tri polygon    0
```

### Brushing and lasso selection

[`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
selects the keyed marks that meet a rectangle, and
[`vl_lasso()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
the ones that meet a free-form polygon. Like
[`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md),
they test the real geometry, so the diagonal is selected only when the
line itself enters the region, not because the region is inside its
bounding box:

``` r

vl_brush(demo, xmin = 0.7, xmax = 0.95, ymin = 0.05, ymax = 0.3) # the corner only
#>      key  kind
#> 1 corner point
vl_brush(demo, xmin = 0.4, xmax = 0.6, ymin = 0.4, ymax = 0.6)   # crosses the line
#>        key    kind
#> 1 diagonal segment
vl_lasso(demo, x = c(0.6, 0.98, 0.98), y = c(0.02, 0.02, 0.4))
#>      key  kind
#> 1 corner point
```

`mode` sets how a mark has to meet the region: `"intersect"` (the
default, any part touches it), `"contain"` (all of it inside) or
`"centre"` (the centre of its bounding box inside, the rule
vellumwidget’s client-side lasso uses, so a Shiny server can reproduce a
selection made in the browser exactly).

The first query on a scene builds a spatial index over its keyed
elements, and every later
[`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md),
[`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
or
[`vl_lasso()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
on the same scene reuses it, so a server answering a stream of brush
events pays for the index once.

### For a host that cannot ask

A browser cannot call back into R on every mouse move.
[`vl_element_geometry()`](https://r-vellum.github.io/vellum/reference/vl_element_geometry.md)
hands over the same true geometry **once**, so the client computes
distances locally at whatever rate it likes — typically an R-tree over
the boxes to shortlist candidates, then an exact test against these
vertices to rank them.

``` r

vl_element_geometry(demo)
#>        key    kind vertex ring      x      y rule
#> 1 diagonal segment      1    1  46.08 253.44 <NA>
#> 2 diagonal segment      2    1 337.92  34.56 <NA>
#> 3   corner   point      1    1 314.88 236.16 <NA>
```

Two endpoints for the segment and one centre for the point — not four
box corners. That is the difference that lets a client hit-test a
diagonal at all.

A `path` reports every ring’s vertices concatenated, with `ring` saying
which ring each belongs to, so a polygon with a hole (or a multipart
feature) can be reconstructed as the rings the engine actually measured
— without it, joining the whole run invents a phantom edge from each
ring’s end to the next ring’s start. Split on `ring` and test the rings
separately; the engine’s own rule is that being inside **any** ring is a
hit, so a point in a hole is at distance zero.

``` r

holed <- vl_scene(3, 2, dpi = 96, bg = "white") |>
  vl_draw(vl_path_grob(
    x = c(0.1, 0.9, 0.9, 0.1, 0.4, 0.6, 0.6, 0.4),
    y = c(0.1, 0.1, 0.9, 0.9, 0.4, 0.4, 0.6, 0.6),
    path_id = rep(1:2, each = 4), rule = "evenodd",
    gp = vl_gpar(fill = "steelblue"), key = "holed"
  ))
vl_element_geometry(holed)$ring
#> [1] 1 1 1 1 2 2 2 2
```

## Why this matters

Ranked by how much of it you cannot get elsewhere:

- the scene can be read back as a **table of elements with keys and
  geometry**
  ([`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md)),
  which is the host-agnostic bridge an interactive layer, a
  screen-reader description, or a positional test binds to;
- **any mark can be made addressable** — including lines, polygons and
  labels, which is what lets a whole series or an annotation be a thing
  the user can point at;
- marks can be picked and brushed by their **true geometry**
  ([`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md),
  [`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md),
  [`vl_lasso()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)),
  or that geometry handed to a client to do it itself
  ([`vl_element_geometry()`](https://r-vellum.github.io/vellum/reference/vl_element_geometry.md)),
  so a diagonal is not matched from the far corner of its bounding box;
- **any point can be picked** back to the node that drew it
  ([`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md)),
  through the same compile path that rendered the scene, so the answer
  agrees with the picture by construction;
- nodes can be **named, inspected, and edited**
  ([`vl_node_names()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md),
  [`vl_get_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md),
  [`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md))
  — as they can in grid, the difference being that you are editing a
  value rather than device state.

The first two are what `vellumwidget` is built on. It adds no drawing
code of its own: it renders the scene’s SVG, reads this table, and
attaches behaviour. \`\`\`

# Inspect and edit a scene by node name

`vl_node_names()` lists the names in a scene. `vl_get_node()` returns
the first node with a given name. `vl_edit_node()` returns a new scene
with that node's properties updated (copy-on-modify).

## Usage

``` r
vl_node_names(scene)

vl_get_node(scene, name)

vl_edit_node(scene, name, ..., all = FALSE, default_units = "npc")
```

## Arguments

- scene:

  A
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  (or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method).

- name:

  A node name, one string (set via the `name` argument of a
  grob/viewport).

- ...:

  Properties to set, e.g. `gp = vl_gpar(col = "red")`.

- all:

  `FALSE` (the default) edits the first node named `name`; `TRUE` edits
  every node with that name, as grid's `editGrob(global = TRUE)` does.

- default_units:

  The unit a bare number is read in, as in the grob constructors.

## Value

`vl_node_names()`: character. `vl_get_node()`: a node. `vl_edit_node()`:
a `vellum_scene`.

## Details

`vl_edit_node()` takes values the way the grob constructors do: a bare
number for a position or size is read in `default_units` (millimetres
for a point, hexagon or loop `size`, a loop `foot`, and a line's caps
and offset, as in the constructors), and an extent must not be negative.
The edited grob must still describe a consistent set of elements, so
changing how many points a grob draws means giving every per-element
property (`x`, `y`, `size`, ...) the new length; a mismatch is an error
at the edit, not later at render.

A batched grob (rect, roundrect, circle, point, hexagon, sector, segment
or loop) takes its style as its constructor does: `col =`, `fill =`,
`lwd =`, `lty =` and `alpha =` set one value or one per element, and a
value in a new `gp` replaces the per-element ones for its field (a
per-element vector in `gp` becomes them). A text grob takes `col =`,
`alpha =`, `fontsize =`, `fontface =` and `fontfamily =` per label the
same way.

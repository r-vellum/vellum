# Convert a scene to and from a plain list

`vl_as_scene_spec()` turns a rendered-ready scene into a plain nested
list of R vectors, and `vl_from_scene_spec()` rebuilds the scene from
it. Together they make a compiled scene a *value you can store or send*,
rather than something that only exists inside the session that built it.

## Usage

``` r
vl_as_scene_spec(scene)

vl_from_scene_spec(spec)
```

## Arguments

- scene:

  A
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method.

- spec:

  A list from `vl_as_scene_spec()`.

## Value

`vl_as_scene_spec()`: a nested list, with a `version` element: `3` when
the scene has a turned
[`vl_roundrect_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
(`rot`), which vellum 0.21.0 and earlier cannot read; `2` when it uses
per-element style that vellum 0.20.0 and earlier cannot read (any
per-element `col`, `fill`, `lwd`, `lty` or `alpha` but the `col` and
`lwd` of
[`vl_segments_grob()`](https://r-vellum.github.io/vellum/reference/grob.md),
and a
[`vl_text_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)'s
per-label style) or an arrowhead `fill`
([`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md));
and `1` otherwise. `vl_from_scene_spec()`: a `vellum_scene`.

## Details

This is one level below `vellumplot`'s plot spec. A plot spec is
portable and re-renderable at any size; a scene spec is the *resolved*
artifact — the grobs, units and viewports as they will actually be
drawn. They compose: keep the plot spec to re-render, keep the scene
spec to reproduce exactly this scene.

The conversion is generic over the S7 property model rather than written
per grob type, so a grob added to vellum later serializes with no change
here.

## See also

[`vl_scene_write()`](https://r-vellum.github.io/vellum/reference/vl_scene_write.md),
[`vl_scene_diff()`](https://r-vellum.github.io/vellum/reference/vl_scene_diff.md),
[`vl_scene_hash()`](https://r-vellum.github.io/vellum/reference/vl_scene_hash.md)

## Examples

``` r
s <- vl_scene(3, 2) |>
  vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "tomato", col = NA)))
spec <- vl_as_scene_spec(s)
spec$version
#> [1] 1
identical(vl_as_scene_spec(vl_from_scene_spec(spec)), spec)
#> [1] TRUE
```

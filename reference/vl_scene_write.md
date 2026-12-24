# Write and read a scene

Persist a scene so it can be rebuilt later, in another session, or in
another process. `.rds` is the default and needs nothing extra; `.json`
produces a portable text format and needs the jsonlite package.

## Usage

``` r
vl_scene_write(scene, path)

vl_scene_read(path)
```

## Arguments

- scene:

  A
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  or anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method.

- path:

  File path. The extension picks the format (`.rds` or `.json`).

## Value

`vl_scene_write()`: `path`, invisibly. `vl_scene_read()`: a
`vellum_scene`.

## Details

What this buys you: caching a built scene without re-running the code
that built it, sending one over a wire for a worker to render, and
keeping a reproducible intermediate between "the code" and "the pixels".

## See also

[`vl_as_scene_spec()`](https://r-vellum.github.io/vellum/reference/vl_as_scene_spec.md),
[`vl_scene_diff()`](https://r-vellum.github.io/vellum/reference/vl_scene_diff.md),
[`vl_scene_hash()`](https://r-vellum.github.io/vellum/reference/vl_scene_hash.md)

## Examples

``` r
s <- vl_scene(2, 2) |> vl_draw(vl_circle_grob(gp = vl_gpar(fill = "steelblue")))
f <- tempfile(fileext = ".rds")
vl_scene_write(s, f)
identical(vl_as_scene_spec(vl_scene_read(f)), vl_as_scene_spec(s))
#> [1] TRUE
```

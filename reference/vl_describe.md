# Set a scene's accessibility name and description

Attach (or replace) an accessible **name** (`title`) and long
**description** (`desc`, the alt text) on an existing scene. The SVG
backend then emits `role="img"` + `<title>`/`<desc>`, and the PDF
backend tags the page as a Figure with the description as Alt text —
meeting WCAG 1.1.1 (text alternative). Equivalent to passing
`title`/`desc`/`id_prefix` to
[`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md).
An argument left out keeps the scene's current value; pass `NULL` to
remove it.

## Usage

``` r
vl_describe(scene, title, desc, id_prefix)
```

## Arguments

- scene:

  A
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md).

- title:

  An accessible name (short), or `NULL` to remove it.

- desc:

  A long description / alt text, or `NULL` to remove it.

- id_prefix:

  A prefix for the SVG's ids, or `NULL` to derive one from the content.
  It must start with a letter or `_` and contain only letters, digits,
  `_` and `-` (it starts every id, and ids are listed space-separated in
  `aria-labelledby`).

## Value

The scene, with the accessibility fields set (a new value).

## Details

`id_prefix` names the ids an SVG of the scene carries: the `<title>` and
`<desc>` ids `aria-labelledby` points at, every `<defs>` entry
(gradients, clips, masks) and the CSS names of an animated SVG. By
default the prefix is derived from the SVG's own content, so different
scenes inlined into one HTML page never clash and the same scene always
gets the same ids. Set it to give a figure ids a page's CSS or script
can name.

## Examples

``` r
vl_scene(2, 2) |>
  vl_draw(vl_points_grob(c(0.3, 0.7), 0.5, gp = vl_gpar(fill = "red"))) |>
  vl_describe(title = "Two red dots", desc = "Two red points on a white field.")


# Fixed ids: <title id="fig1-t">, aria-labelledby="fig1-t"
vl_scene(2, 2) |>
  vl_describe(title = "An empty figure", id_prefix = "fig1") |>
  vl_scene_svg()
#> [1] "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"192\" height=\"192\" viewBox=\"0 0 192 192\" role=\"img\" aria-labelledby=\"fig1-t\"><title id=\"fig1-t\">An empty figure</title><defs></defs><rect width=\"192\" height=\"192\" fill=\"#ffffff\" fill-opacity=\"1\"/></svg>\n"
```

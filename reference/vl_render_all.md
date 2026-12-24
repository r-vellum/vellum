# Render many scenes in parallel

Renders a list of independent scenes across cores. This is
embarrassingly parallel — one whole scene per worker, nothing shared —
which is why it exists while *tiling a single raster* across threads
does not: that needs synchronised access to one pixmap, a complexity the
narrow speed-up does not justify.

## Usage

``` r
vl_render_all(scenes, paths, workers = NULL, ...)
```

## Arguments

- scenes:

  A named or unnamed list of scenes. A single object instead of a list
  becomes the pages
  [`as_vellum_pages()`](https://r-vellum.github.io/vellum/reference/as_vellum_pages.md)
  makes of it.

- paths:

  Output paths, one per scene. The format of each comes from its
  extension, exactly as in
  [`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md).
  When `scenes` is named and `paths` is a single directory, files are
  named after the list.

- workers:

  Number of parallel workers. Defaults to one per available core, capped
  at the number of scenes; on macOS, to rendering in turn.

- ...:

  Passed to
  [`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  for every scene.

## Value

The paths written, invisibly. A failed render raises an error that names
the path; when the scenes render in this session it is of class
`vellum_render_error` plus the classes of the error that stopped the
render, which it keeps as its parent.

## Details

The saving is real when the scenes are substantial and there are several
of them. For a handful of small figures the process/thread overhead
dominates and a plain `lapply(scenes, render)` is as fast; this reports
enough to tell.

Workers are forked R processes on Linux and other Unix systems. On macOS
a forked process can crash in the system font library, so there the
scenes render one after another unless `workers` is given. Then each
scene is built in the calling session and rendered by a fresh R session
that loads the installed vellum and takes the caller's `vellum.*`
options; that pays off only for many heavy scenes, since starting the
sessions takes about a second and each scene is copied to its worker. A
session running a vellum other than the installed one
(`devtools::load_all()`) renders in turn, with a message. On Windows the
scenes render one after another.

## See also

[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
[`vl_pdf_pages()`](https://r-vellum.github.io/vellum/reference/vl_pdf_pages.md)

## Examples

``` r
scenes <- list(
  a = vl_scene(3, 2, dpi = 96) |> vl_draw(vl_circle_grob(gp = vl_gpar(fill = "tomato"))),
  b = vl_scene(3, 2, dpi = 96) |> vl_draw(vl_rect_grob(gp = vl_gpar(fill = "steelblue")))
)
vl_render_all(scenes, file.path(tempdir(), c("a.png", "b.png")))
```

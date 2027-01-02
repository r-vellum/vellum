# Measure text

`vl_strwidth()` / `vl_strheight()` return the rendered width/height of
each string, using the same shaping (textshaping/HarfBuzz + systemfonts)
the renderer uses, so measurements match drawn text. Device-independent
(does not need an open scene). Vectorised over `label`. (Named `vl_*` to
avoid masking `grDevices::strwidth()`.)

## Usage

``` r
vl_strwidth(
  label,
  fontfamily = "",
  fontface = "plain",
  fontsize = 12,
  cex = 1,
  units = "in",
  features = NULL,
  fontweight = NULL,
  family = lifecycle::deprecated(),
  unit = lifecycle::deprecated()
)

vl_strheight(
  label,
  fontfamily = "",
  fontface = "plain",
  fontsize = 12,
  cex = 1,
  units = "in",
  features = NULL,
  fontweight = NULL,
  lineheight = NULL,
  family = lifecycle::deprecated(),
  unit = lifecycle::deprecated()
)
```

## Arguments

- label:

  Character vector of strings to measure, or a rich label from
  [`vl_md()`](https://r-vellum.github.io/vellum/reference/vl_md.md) (or
  a list of them). Rich labels are measured with the same run
  composition the renderer draws, so super/subscripts and bold runs are
  accounted for; `fontfamily`/`fontface`/`fontsize` then supply the
  *base* style the label's runs are relative to.

- fontfamily:

  Font family (e.g. `"sans"`, `"serif"`, `"mono"`, or a specific family
  name), as
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)'s
  `fontfamily`. `""` uses the system default.

- fontface:

  One of `"plain"`, `"bold"`, `"italic"`, `"bold.italic"`, or a number
  from 1 to 4 for them, as in
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md).

- fontsize:

  Font size in points, positive. Recycled over `label`.

- cex:

  Multiplier applied to `fontsize`, positive.

- units:

  Output unit: one of `"in"`, `"pt"`, `"mm"`, `"cm"`, named as
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)'s
  `units` is.

- features:

  OpenType features as a named vector of four-character tags (e.g.
  `c(tnum = 1)`), matching
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)'s
  `features`. Measurement must use the same features as drawing, or
  reserved space will not match.

- fontweight:

  Font weight, `100` to `900` or a CSS weight name, as in
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md).
  `NULL` (default) uses the weight `fontface` implies.

- family:

  **\[deprecated\]** Use `fontfamily`.

- unit:

  **\[deprecated\]** Use `units`.

- lineheight:

  Distance between the baselines of a multi-line label, as a multiple of
  the font size, as
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)'s
  `lineheight`. `NULL` (default) uses 1.2, the spacing text is drawn at
  when its gp sets none. A multi-line label measures as the stacked
  block it draws as, the same height
  [`vl_grob_height()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)
  reports for it.

## Value

A numeric vector (one per `label`) of widths/heights in `units`.

## Examples

``` r
vl_strwidth(c("short", "a longer label"), fontsize = 14)
#> [1] 0.499566 1.332248
```

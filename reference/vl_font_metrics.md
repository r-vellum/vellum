# Font metrics

`vl_font_metrics()` reports the vertical metrics of a font as vellum
draws it: the font is resolved and shaped exactly as a text grob with
the same `fontfamily`, `fontface`, `fontweight` and size is, so the
numbers describe the line box drawn text sits in. Use it to place things
relative to a baseline, or to size a box on the font's ascent rather
than on the whole line box.

## Usage

``` r
vl_font_metrics(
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

  Font size in points: one positive number, or several to get the
  metrics of each.

- cex:

  Multiplier applied to `fontsize`, positive; recycled with it.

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

- lineheight:

  Distance between the baselines of a multi-line label, as a multiple of
  the font size, as
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)'s
  `lineheight`. `NULL` (default) uses 1.2, the spacing text is drawn at
  when its gp sets none.

- family:

  **\[deprecated\]** Use `fontfamily`.

- unit:

  **\[deprecated\]** Use `units`.

## Value

A data frame in `units`, one row per size, in order (one row for a
single size), with these columns:

- `ascent`: from the baseline up to the top of the line box.

- `descent`: from the baseline down to the bottom of the line box
  (positive).

- `line_height`: the distance between the baselines of consecutive
  lines.

- `cap_height`: the height of a capital letter ("H") above the baseline.

- `x_height`: the height of a lowercase "x" above the baseline.

- `descender`: how far the letters of `"gjpqyQ"` reach below the
  baseline (positive), the ink depth of descending letters.

## Details

A single line of text is `ascent + descent` tall: that is what
[`vl_strheight()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
and
[`vl_grob_height()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)
report for it, with the baseline `descent` above the bottom of the box.
Lines of a multi-line label are `line_height` apart, baseline to
baseline.

grid measures text differently: its height of a one-line string is the
height of a capital letter, so it corresponds to `cap_height`, not
`ascent` (Helvetica at 8 pt: grid 2.026 mm, `cap_height` 2.026 mm,
`ascent` 2.172 mm). ggplot2 4.0's
[`geom_label()`](https://ggplot2.tidyverse.org/reference/geom_text.html)
sizes its box on that height, and lifts the text by half the ink depth
of `"gjpqyQ"` below the baseline, which corresponds to `descender`, not
to the line box's `descent`.

## Examples

``` r
vl_font_metrics(fontsize = 8, units = "mm")
#>     ascent   descent line_height cap_height x_height descender
#> 1 2.618273 0.6669705    3.386667     2.0574 1.543756 0.5870222
# One line of text is ascent + descent tall
m <- vl_font_metrics(fontfamily = "serif", fontsize = 20, units = "pt")
m[["ascent"]] + m[["descent"]]
#> [1] 23.28125
vl_strheight("Text", fontfamily = "serif", fontsize = 20, units = "pt")
#> [1] 23.28125
# One row per size
vl_font_metrics(fontsize = c(8, 10, 12), units = "mm")
#>     ascent   descent line_height cap_height x_height descender
#> 1 2.618273 0.6669705    3.386667    2.05740 1.543756 0.5870222
#> 2 3.274219 0.8323351    4.233333    2.57175 1.929694 0.7337778
#> 3 3.930165 0.9976997    5.080000    3.08610 2.315633 0.8805333
```

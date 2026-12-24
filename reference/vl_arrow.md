# Arrowheads

Describe arrowheads to draw on the ends of a
[`vl_lines_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
or
[`vl_segments_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
(pass as their `arrow =` argument).

## Usage

``` r
vl_arrow(
  angle = 30,
  length = vl_unit(0.25, "in"),
  ends = c("last", "first", "both"),
  type = c("open", "closed"),
  fill = NULL
)
```

## Arguments

- angle:

  Half-angle of the head at the tip, in degrees, strictly between 0 and
  180 (default 30).

- length:

  Head length as a single, non-negative absolute
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  (`mm`/`cm`/`in`/`pt`; a bare number is inches). Default
  `vl_unit(0.25, "in")`.

- ends:

  Which ends get a head: `"last"` (default), `"first"`, or `"both"`.

- type:

  `"open"` (a two-barb V) or `"closed"` (a filled triangle).

- fill:

  The fill of closed heads. `NULL` (default) fills each head with its
  line's colour. Otherwise one colour, or one per element of a
  [`vl_segments_grob()`](https://r-vellum.github.io/vellum/reference/grob.md),
  [`vl_sector_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  or
  [`vl_loop_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  (a
  [`vl_lines_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  takes one); `NA` leaves a head hollow. The head is outlined in the
  line's colour and takes the line's `alpha`, as grid draws a closed
  head with the line's `fill`. Heads with a fill of their own are drawn
  element by element, so a later head covers an earlier one. Open heads
  have no fill.

## Value

A `vellum_arrow` object.

## Examples

``` r
vl_lines_grob(c(0.1, 0.9), c(0.1, 0.9), arrow = vl_arrow(type = "closed"))
#> <vellum::grob_lines>
#>  @ name       : NULL
#>  @ gp         : <vellum::vl_gpar>
#>  .. @ col       : NULL
#>  .. @ fill      : NULL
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
#>  @ vp         : NULL
#>  @ id         : NULL
#>  @ role       : NULL
#>  @ keys       : NULL
#>  @ meta       : NULL
#>  @ x          : unit [1:2] 0.1npc, 0.9npc
#>  @ y          : unit [1:2] 0.1npc, 0.9npc
#>  @ arrow      :List of 4
#>  .. $ angle : num 30
#>  .. $ length: unit [1:1] 0.25in
#>  .. $ ends  : chr "last"
#>  .. $ type  : chr "closed"
#>  .. - attr(*, "class")= chr "vellum_arrow"
#>  @ start_cap  : NULL
#>  @ end_cap    : NULL
#>  @ offset     : NULL
#>  @ sketch     : NULL
#>  @ lwd_profile: NULL
# hollow heads, and one fill per segment
vl_segments_grob(
  0.1, c(0.3, 0.7), 0.9, c(0.3, 0.7),
  arrow = vl_arrow(type = "closed", fill = c(NA, "gold"))
)
#> <vellum::grob_segments>
#>  @ name     : NULL
#>  @ gp       : <vellum::vl_gpar>
#>  .. @ col       : NULL
#>  .. @ fill      : NULL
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
#>  @ vp       : NULL
#>  @ id       : NULL
#>  @ role     : NULL
#>  @ keys     : NULL
#>  @ meta     : NULL
#>  @ x0       : unit [1:2] 0.1npc, 0.1npc
#>  @ y0       : unit [1:2] 0.3npc, 0.7npc
#>  @ x1       : unit [1:2] 0.9npc, 0.9npc
#>  @ y1       : unit [1:2] 0.3npc, 0.7npc
#>  @ arrow    :List of 5
#>  .. $ angle : num 30
#>  .. $ length: unit [1:1] 0.25in
#>  .. $ ends  : chr "last"
#>  .. $ type  : chr "closed"
#>  .. $ fill  : chr [1:2] NA "gold"
#>  .. - attr(*, "class")= chr "vellum_arrow"
#>  @ start_cap: NULL
#>  @ end_cap  : NULL
#>  @ offset   : NULL
#>  @ sketch   : NULL
#>  @ ecol     : NULL
#>  @ elwd     : NULL
#>  @ elty     : NULL
#>  @ ealpha   : NULL
```

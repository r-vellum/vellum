# Expand a stroked polyline into the outline of the stroke, as a fillable path.

Input and output are device pixels. `nper` gives the point count of each
sub-path in `x`/`y`. Returns `list(outline, too_fine)`: `outline` is
`c(n_subpaths, len1, len2, ..., x..., y...)`, the sub-path lengths
followed by the flattened coordinates, and `too_fine` whether a subpath
was left solid because its dash pattern would cut it into more than
100,000 dashes.

## Usage

``` r
rs_stroke_to_path(x, y, nper, closed, width, cap, join, miter, dash, phase)
```

## Details

tiny-skia already ships the stroker the rasterizer uses, so this is the
exact same expansion that drawing performs – not a reimplementation that
could drift from it.

`dash` is the line type's pattern in multiples of the line width (empty
for a solid line) and `phase` its start, in line widths. A dashed stroke
is cut into its dashes by the splitter
[`rs_stroke_to_path_var()`](https://r-vellum.github.io/vellum/reference/rs_stroke_to_path_var.md)
uses, a closed subpath round its whole ring, and each dash is stroked as
an open sub-path with the line's caps. A solid stroke takes the path it
always took.

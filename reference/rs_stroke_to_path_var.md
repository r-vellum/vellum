# Flatten a quadratic segment into line segments at roughly pixel accuracy. Expand a stroke whose width varies along it into a fillable outline.

Input and output are device pixels. Returns `list(outline, too_fine)`:
`outline` in the same flat encoding as
[`rs_stroke_to_path`](https://r-vellum.github.io/vellum/reference/rs_stroke_to_path.md),
`c(n_subpaths, len1, len2, ..., x..., y...)`, and `too_fine`, whether a
subpath was left solid because its dash pattern would cut it into more
than 100,000 dashes.

## Usage

``` r
rs_stroke_to_path_var(
  x,
  y,
  nper,
  closed,
  hw,
  cap,
  join,
  miter,
  arc,
  dash,
  phase
)
```

## Details

`hw` is the **half**-width at each vertex, parallel to `x`/`y`, so the
caller owns every question about how a width profile is positioned along
the line. `arc <= 0` means "auto" (about one point per pixel of arc).

`dash` is the line type's pattern in multiples of the line width (as
`.encode_lty()` gives it; empty for a solid line) and `phase` its start,
in line widths. A dashed stroke is cut into its dashes along each
subpath first, as a dashed `lwd_profile` line is drawn, and each dash
becomes an open ribbon of its own; a closed subpath is cut round its
whole ring, a dash across its first vertex turning there as at any other
corner. A subpath that cannot be cut (no length, or too fine a pattern)
is kept whole while the others are cut.

This is a separate entry point rather than a flag on `rs_stroke_to_path`
because the two are genuinely different generators – tiny-skia's stroker
versus our own offsetter (see `ribbon.rs`). Keeping them apart means a
scene with no width profile takes byte-for-byte the path it always took.

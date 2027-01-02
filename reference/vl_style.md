# Reusable style classes

A `vl_style()` bundles
[`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)
graphical parameters under an optional name so the same look can be
reused across many viewports or grobs. A style **is** a `gpar` — it
carries every graphical-parameter field and obeys the same inheritance
rules — with an added `name` for identification. It can therefore be
passed anywhere a `gp` is accepted.

## Usage

``` r
vl_style(
  col = NULL,
  fill = NULL,
  lwd = NULL,
  alpha = NULL,
  lty = NULL,
  lineend = NULL,
  linejoin = NULL,
  linemitre = NULL,
  fontfamily = NULL,
  fontface = NULL,
  fontsize = NULL,
  cex = NULL,
  lineheight = NULL,
  halo_col = NULL,
  halo_width = NULL,
  features = NULL,
  antialias = NULL,
  crisp = NULL,
  dash_phase = NULL,
  fontweight = NULL,
  name = NULL
)
```

## Arguments

- col:

  Stroke/text colour, or a gradient from
  [`vl_linear_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md)
  /
  [`vl_radial_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md)
  or a
  [`vl_pattern()`](https://r-vellum.github.io/vellum/reference/vl_pattern.md)
  to **stroke with a gradient or pattern** — the same paint model as
  `fill`, applied to the stroked region instead of the enclosed one. A
  gradient here affects stroked paths; text and markers fall back to its
  first stop, since a glyph run has no path to run a ramp along. A
  [`vl_hatch()`](https://r-vellum.github.io/vellum/reference/vl_hatch.md)
  is fill-only and is an error here.

- fill:

  Fill colour, or a gradient from
  [`vl_linear_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md)
  /
  [`vl_radial_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md).
  A colour (for `col` or `fill`) may be a vector, which the batched
  grobs take per element (see **Per-element style** in
  [grob](https://r-vellum.github.io/vellum/reference/grob.md)), but not
  an empty one: use `NA` for no paint or `NULL` to inherit.

- lwd:

  Line width (1 == 1/96 inch), non-negative; `0` draws no stroke. A
  vector is taken per element by the batched grobs, as a colour is.

- alpha:

  Opacity multiplier in `[0, 1]`. A vector is taken per element by the
  batched grobs, as a colour is.

- lty:

  Line type: a name (`"solid"`, `"dashed"`, `"dotted"`, `"dotdash"`,
  `"longdash"`, `"twodash"`), an integer code `0:6` (larger whole
  numbers cycle back through `1:6`, as in grid), a hex dash string (e.g.
  `"44"`), or a numeric vector of on/off dash lengths. Dash lengths
  scale with `lwd`. A character vector of several line types, or a list
  of them, is taken per element by the batched grobs.

- lineend:

  Line cap: `"round"` (default), `"butt"`, or `"square"`.

- linejoin:

  Line join: `"round"` (default), `"mitre"`, or `"bevel"`.

- linemitre:

  Mitre limit (\>= 1) for mitre joins; default 10.

- fontfamily:

  Font family (text grobs).

- fontface:

  One of `"plain"`, `"bold"`, `"italic"`, `"bold.italic"` (also
  `"oblique"`/`"bold.oblique"`), or grid's integer code `1:4` for the
  first four. Anything else is an error.

- fontsize:

  Font size in points (positive).

- cex:

  Multiplier applied to `fontsize` (grid semantics), so a theme can ask
  for a relative size without knowing the base one. `cex = 2` is exactly
  equivalent to doubling `fontsize`: it scales drawn text, `char`/`line`
  units, and
  [`vl_grob_width()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)/[`vl_grob_height()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)
  measurement alike. `NULL` (the default) means 1.

- lineheight:

  Line-height multiple: the distance between the baselines of a
  multi-line label's lines, as a multiple of the font size, as in grid.
  `NULL` (default) means 1.2; 0 draws the lines on top of each other, as
  grid does. A text grob's
  [`vl_grob_height()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)
  measures its lines at the same spacing they are drawn at.

- halo_col:

  Halo colour for text (a "shadowtext" outline drawn *under* the glyphs,
  so a label stays legible over dense marks or map imagery). `NULL`
  (default) means no halo. Needs `halo_width` to be visible.

- halo_width:

  Halo thickness in points – the visible width outside the glyph. `NULL`
  or `0` means no halo. A good starting point is roughly an eighth of
  `fontsize`.

- features:

  OpenType font features, as a named numeric vector of four-character
  feature tags – e.g. `c(tnum = 1)` for tabular (fixed-width) figures so
  axis labels stop jittering between ticks, `c(smcp = 1)` for small
  caps, `c(onum = 1)` for oldstyle figures, `c(liga = 0)` to switch
  ligatures off, or `c(kern = 0)` to disable kerning. `NULL` (default)
  uses the font's own defaults. A feature the font does not carry is
  silently ignored – that is HarfBuzz's behaviour, not something vellum
  can check for you.

- antialias:

  Anti-alias this element's edges? `NULL` (default) inherits; the root
  default is `TRUE`. `FALSE` gives hard pixel edges, which is what pixel
  art, QR codes, and heatmap cells that must tile without a seam want.

- crisp:

  Snap axis-parallel strokes onto the pixel grid? `NULL` (default)
  inherits; the root default is `FALSE`. A 1-px rule at a fractional
  coordinate straddles two pixel rows and renders as two grey ones
  rather than one solid — the reason gridlines look muddy on screen.
  `TRUE` snaps horizontal and vertical runs so they land on whole
  pixels. Diagonals are unaffected (there is no grid to snap them to),
  and it only applies to raster output — a vector format has no pixel
  grid.

- dash_phase:

  How far into the dash pattern a dashed line starts, as a multiple of
  `lwd` (so it scales with the line width exactly as the dash nibbles
  do). Use it to line up dashes across adjacent strokes, or animate it
  for marching ants. `NULL` (default) means 0. Ignored for a solid line.

- fontweight:

  Font weight, for families that ship more than regular and bold: a
  number from `100` to `900` in steps of 100 (CSS numbering: 300 is
  light, 400 regular, 600 semi-bold, 700 bold, 900 black), or one of the
  CSS names `"thin"`, `"extra-light"`, `"light"`,
  `"normal"`/`"regular"`, `"medium"`, `"semi-bold"`, `"bold"`,
  `"extra-bold"`, `"black"` (hyphens and spaces optional, so
  `"semibold"` works). It picks the face file through systemfonts; a
  family without that exact weight uses its nearest one (fonts added for
  the session with
  [`systemfonts::add_fonts()`](https://systemfonts.r-lib.org/reference/add_fonts.html)
  or
  [`systemfonts::require_font()`](https://systemfonts.r-lib.org/reference/require_font.html)
  included). When set it replaces the weight `fontface` implies; the
  italic part of `fontface` still applies, so
  `fontface = "italic", fontweight = 300` is light italic. A `**bold**`
  run in a rich label is drawn at least 700. `NULL` (default) keeps
  `fontface` alone.

- name:

  Optional style-class name, for identification only; it is ignored by
  rendering.

## Value

A `vl_style` object (a subclass of `gpar`).

## Details

Attaching a style to a viewport cascades its defaults to the whole
subtree via the ordinary gpar inheritance (more-specific overrides
less-specific), so a child grob's own `gp` still wins. This is the
reusable "style class" layer that sits below a grammar's themes: a theme
can compile *into* named styles rather than setting gpar fields ad hoc
on every element.

## Examples

``` r
accent <- vl_style(col = "firebrick", lwd = 2, name = "accent")
# Reuse it on a viewport; children inherit unless they override.
vl_viewport(gp = accent)
#> <vellum::class_viewport>
#>  @ x       : unit [1:1] 0.5npc
#>  @ y       : unit [1:1] 0.5npc
#>  @ width   : unit [1:1] 1npc
#>  @ height  : unit [1:1] 1npc
#>  @ xscale  : num [1:2] 0 1
#>  @ yscale  : num [1:2] 0 1
#>  @ angle   : num 0
#>  @ clip    : logi FALSE
#>  @ gp      : <vellum::vellum_style>
#>  .. @ col       : chr "firebrick"
#>  .. @ fill      : NULL
#>  .. @ lwd       : num 2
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
#>  .. @ name      : chr "accent"
#>  @ layout  : NULL
#>  @ row     : NULL
#>  @ col     : NULL
#>  @ rowspan : int 1
#>  @ colspan : int 1
#>  @ mask    : NULL
#>  @ alpha   : NULL
#>  @ blend   : NULL
#>  @ blur    : NULL
#>  @ shadow  : NULL
#>  @ name    : NULL
#>  @ meta    : NULL
#>  @ pannable: logi FALSE
#>  @ cache   : logi FALSE
```

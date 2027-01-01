# Units of measurement

A `unit` is a vectorised `(value, unit)` pair used for coordinates and
sizes. Each element carries its own unit, so a single `unit` vector can
mix coordinate systems and a primitive can use different units on the x
and y axes (e.g. `x` in `"native"`, `y` in `"npc"`).

## Usage

``` r
vl_unit(values, units = "npc", data = NULL)

vl_is_unit(x)
```

## Arguments

- values:

  Numeric vector of magnitudes.

- units:

  Character vector of unit names, recycled against `values`.

- data:

  Optional list supplying context for derived units: `label`,
  `fontfamily`, `fontface`, `fontweight`, `fontsize`, `cex`,
  `lineheight`. `label` and the font fields except `fontweight` are
  recycled to the length of `values` (each must have length 1 or that
  length), so each unit measures its own label in its own font, as in
  grid. Or a grob (or `list(grob = )`): `"grobwidth"` / `"grobheight"`
  measure it, and `"char"` / `"line"` take the font size, `cex` and
  `lineheight` of its own `gp` (the first element of a vector one). A
  [`vl_text_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  with a font size per label sizes them by its base size: the first of a
  `gp$fontsize` vector, or a single `gp$fontsize` given alongside a
  `fontsize` per label, else the default 12 pt (also when that first
  size is missing), never by a later label's size.

- x:

  An object.

## Value

A `unit` vector.

## Details

Supported units:

- `"npc"` — normalised parent coordinates (0 = bottom/left, 1 =
  top/right)

- `"native"` — the enclosing viewport's `xscale`/`yscale`

- `"mm"`, `"cm"`, `"in"`, `"pt"` — absolute lengths

- `"char"`, `"line"` — font-relative (need `fontsize`/`lineheight` via
  `data`)

- `"strwidth"`, `"strheight"` — size of a string (need `label` via
  `data`)

Font- and string-relative units are resolved to absolute millimetres at
construction (text metrics are available device-independently), so a
stored `unit` only ever holds one of the core backend units.

Arithmetic: `+` and `-` combine two units of the *same* code, or two
*absolute* units (`"mm"`/`"cm"`/`"in"`/`"pt"`), which resolve to `"mm"`
immediately (e.g. `vl_unit(10, "mm") + vl_unit(1, "in")` is `35.4mm`). A
position unit (`"npc"`/`"native"`) plus an absolute unit forms a
**compound** unit — a data/panel anchor plus an exact absolute offset —
e.g. `vl_unit(1, "native") + vl_unit(2, "mm")` is `1native+2mm`: it
resolves to the native position shifted right by exactly 2 mm at render,
at any scale or aspect. Mixing two *different* position bases (e.g.
`"npc"` and `"native"`) still errors, as it cannot be reduced to one
unit. `unit * scalar` scales the base value and the offset together.

Comparison: `==`, `<`, [`max()`](https://rdrr.io/r/base/Extremes.html),
[`sort()`](https://rdrr.io/r/base/sort.html) and friends compare
lengths. Absolute units compare in millimetres, so
`vl_unit(1, "in") == vl_unit(25.4, "mm")` is `TRUE` and
`max(vl_unit(c(20, 1), c("mm", "in")))` is `1in`. Units of one relative
kind (all `"npc"`, say) compare by value. Ordering units that mix
relative kinds, or a relative kind with absolute units, is an error:
they have no order until the unit is rendered. Such units are never
equal.

## Examples

``` r
vl_unit(1:3, "native")
#> <vellum_unit[3]>
#> [1] 1native 2native 3native
vl_unit(c(0.5, 1), c("npc", "in"))
#> <vellum_unit[2]>
#> [1] 0.5npc 1.0in 
```

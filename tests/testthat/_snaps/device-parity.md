# a negative pch is drawn as the Unicode character -pch

    Code
      s <- as_vellum(g, 1, 1, dpi = 100)
    Condition
      Warning:
      `as_vellum()` cannot draw `pch = -1`, a control character; it is left out.

# a tiling pattern fill is left empty with a warning

    Code
      s <- as_vellum(g, 1, 1, dpi = 20)
    Condition
      Warning:
      `as_vellum()` cannot draw <GridTilingPattern> fills; they are left empty.


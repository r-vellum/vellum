# per-element colours must have length 1 or one per element

    Code
      rect_grob(c(0.2, 0.5, 0.8), 0.5, 0.1, 0.1, fill = c("red", "blue"))
    Condition
      Error in `rect_grob()`:
      ! `fill` must have length 1 or 3 (one per element), not 2.
    Code
      points_grob(0.5, 0.5, col = "notacolour")
    Condition
      Error in `points_grob()`:
      ! `col` has invalid colour: "notacolour".

# a style of the wrong length is an error naming the argument

    Code
      points_grob(1:3, 1, gp = vl_gpar(lwd = c(1, 2)))
    Condition
      Error in `points_grob()`:
      ! `gp$lwd` must have length 1 or 3 (one per element), not 2.
    Code
      hexagon_grob(1:3, 1, alpha = c(0.5, 1))
    Condition
      Error in `hexagon_grob()`:
      ! `alpha` must have length 1 or 3 (one per element), not 2.
    Code
      segments_grob(0, 1:3, 1, 1:3, lty = c("solid", "dashed"))
    Condition
      Error in `segments_grob()`:
      ! `lty` must have length 1 or 3 (one per element), not 2.
    Code
      sector_grob(1:3, 1, gp = vl_gpar(col = c("red", "blue")))
    Condition
      Error in `sector_grob()`:
      ! `gp$col` must have length 1 or 3 (one per element), not 2.
    Code
      loop_grob(1:3, 1, lwd = c(1, 2))
    Condition
      Error in `loop_grob()`:
      ! `lwd` must have length 1 or 3 (one per element), not 2.
    Code
      points_grob(1:3, 1, lty = c("solid", "zigzag", "dashed"))
    Condition
      Error in `points_grob()`:
      ! `lty` must give one line type per element.
      i A line type is a name such as "dashed", a code `0:6`, a hex string such as "44", or (in a list) a numeric vector of dash lengths.
    Code
      rect_grob(alpha = 2)
    Condition
      Error in `rect_grob()`:
      ! `alpha` must lie in [0, 1].

# a grob that draws in one style rejects a style vector in gp

    Code
      lines_grob(c(0.2, 0.8), 0.5, gp = vl_gpar(col = c("red", "blue")))
    Condition
      Error in `lines_grob()`:
      ! `gp$col` must be a single value for `lines_grob()`, not 2.
      i Only the batched marks take one value per element: `rect_grob()`, `roundrect_grob()`, `circle_grob()`, `points_grob()`, `hexagon_grob()`, `sector_grob()`, `segments_grob()`, and `loop_grob()`.
    Code
      polygon_grob(c(0.1, 0.9, 0.5), c(0.1, 0.1, 0.9), gp = vl_gpar(fill = c("red",
        "blue")))
    Condition
      Error in `polygon_grob()`:
      ! `gp$fill` must be a single value for `polygon_grob()`, not 2.
      i Only the batched marks take one value per element: `rect_grob()`, `roundrect_grob()`, `circle_grob()`, `points_grob()`, `hexagon_grob()`, `sector_grob()`, `segments_grob()`, and `loop_grob()`.
    Code
      text_grob(c("a", "b"), c(0.2, 0.8), 0.5, gp = vl_gpar(lwd = c(1, 2)))
    Condition
      Error in `text_grob()`:
      ! `gp$lwd` must be a single value for `text_grob()`, not 2.
      i Only the batched marks take one value per element: `rect_grob()`, `roundrect_grob()`, `circle_grob()`, `points_grob()`, `hexagon_grob()`, `sector_grob()`, `segments_grob()`, and `loop_grob()`.

# a text style of the wrong length is an error naming the argument

    Code
      text_grob(c("a", "b", "c"), col = c("red", "blue"))
    Condition
      Error in `text_grob()`:
      ! `col` must have length 1 or 3 (one per element), not 2.
    Code
      text_grob(c("a", "b"), gp = vl_gpar(fontsize = c(8, 9, 10)))
    Condition
      Error in `text_grob()`:
      ! `gp$fontsize` must have length 1 or 2 (one per element), not 3.
    Code
      text_grob(c("a", "b"), fontface = c("bold", "heavy"))
    Condition
      Error in `text_grob()`:
      ! `fontface` must be one of "plain", "bold", "italic", "bold.italic", "oblique", or "bold.oblique" (or 1 to 4).
      x Not a font face: "heavy".
    Code
      text_grob(c("a", "b"), fontsize = c(8, -1))
    Condition
      Error in `text_grob()`:
      ! `fontsize` must lie in (0, Inf].
    Code
      text_grob(c("a", "b"), fontsize = c(8, 12), width = 20, fit = TRUE)
    Condition
      Error in `text_grob()`:
      ! `fit` picks one font size for every label, so `fontsize` must be a single value.
      i Give `fontsize` one value, or draw each style as its own `text_grob()`.


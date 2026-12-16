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


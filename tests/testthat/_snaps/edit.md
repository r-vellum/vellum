# a gp colour edit replaces per-element colours

    Code
      vl_edit_node(s, "pts", x = c(0.2, 0.5, 0.8))
    Condition
      Error in `vl_edit_node()`:
      ! `fill` must have length 1 or 3 (one per element), not 2.
      i This grob draws 3 elements.

# edited colours are checked like the constructors' colours

    Code
      vl_edit_node(s, "pts", fill = c("red", "nocolour"))
    Condition
      Error in `vl_edit_node()`:
      ! `fill` has invalid colour: "nocolour".
    Code
      vl_edit_node(s, "pts", efill = c("red", "nocolour"))
    Condition
      Error in `vl_edit_node()`:
      ! `fill` has invalid colour: "nocolour".
    Code
      vl_edit_node(s, "pts", fill = c("red", "blue", "green"))
    Condition
      Error in `vl_edit_node()`:
      ! `fill` must have length 1 or 2 (one per element), not 3.

# editing a viewport property on a viewport's name points to `vp =`

    Code
      vl_edit_node(s, "panel", width = 0.3)
    Condition
      Error in `vl_edit_node()`:
      ! `width` is not a property of <gtree>.
      i "panel" names a viewport: edit it with `vp = vl_viewport(...)`.

# editing a viewport property on a grob with its own viewport points to `vp =`

    Code
      vl_edit_node(s, "a", xscale = c(0, 2))
    Condition
      Error in `vl_edit_node()`:
      ! `xscale` is not a property of <grob_rect>.
      i "a" has its own viewport: edit it with `vp = vl_viewport(...)`.


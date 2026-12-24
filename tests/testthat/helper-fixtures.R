# Scene and grob fixtures shared across test files.

# A white page of `w` x `h` inches at `dpi`: the usual canvas for pixel probes.
white_scene <- function(w = 1, h = 1, dpi = 100, ...) {
  vl_scene(w, h, dpi = dpi, bg = "white", ...)
}

# A horizontal segment across the middle of the viewport, from `x0` to `x1`
# npc at height `y`; `...` goes to `vl_segments_grob()`.
hseg <- function(..., x0 = 0.1, x1 = 0.9, y = 0.5) {
  vl_segments_grob(x0, y, x1, y, ...)
}

# Raster probes over `vl_scene_raster()` output (channels x X x Y, 0-255). `x` is
# a scene or a raster already taken from one.

# An X x Y mask, TRUE where any of `channels` is darker than `thresh`.
ink_mask <- function(x, thresh = 200, channels = 1:3) {
  r <- if (is.array(x)) x else vl_scene_raster(x)
  m <- r[channels[1], , ] < thresh
  for (k in channels[-1]) {
    m <- m | r[k, , ] < thresh
  }
  m
}

# Number of inked pixels: the house idiom for "how much ink did this put down".
nonwhite <- function(x, thresh = 250, channels = 1:3) {
  sum(ink_mask(x, thresh, channels))
}

# Bounding box of the ink in pixels, c(x0, x1, y0, y1); all NA when blank.
ink_box <- function(x, thresh = 200, channels = 1:3) {
  m <- ink_mask(x, thresh, channels)
  cols <- which(apply(m, 1, any))
  rows <- which(apply(m, 2, any))
  if (!length(cols)) {
    return(c(x0 = NA, x1 = NA, y0 = NA, y1 = NA))
  }
  c(x0 = min(cols), x1 = max(cols), y0 = min(rows), y1 = max(rows))
}

# Inked (not white) pixels of a scene inside a region `vl_empty_region()`
# returned (npc, y up).
ink_inside <- function(s, r) {
  px <- vl_scene_raster(s)
  w <- dim(px)[2]
  h <- dim(px)[3]
  cols <- seq(floor(r[["x0"]] * w) + 1L, ceiling(r[["x1"]] * w))
  rows <- seq(floor((1 - r[["y1"]]) * h) + 1L, ceiling((1 - r[["y0"]]) * h))
  cols <- cols[cols >= 1L & cols <= w]
  rows <- rows[rows >= 1L & rows <= h]
  sum(px[1, cols, rows] < 255)
}

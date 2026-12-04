# Batched primitives (P1): one FFI call + one shared vl_gpar for rect/circle/points,
# with a raster sprite fast path for large uniform point clouds. Probes go through
# a compiled backend Scene in-memory.

px <- function(scene, x, y) .scene_to_backend(scene)$pixel(x, y)

test_that("a multi-element rect grob draws every rectangle", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(rect_grob(
      x = vl_unit(c(0.25, 0.75), "npc"),
      y = vl_unit(c(0.25, 0.75), "npc"),
      width = vl_unit(0.2, "npc"),
      height = vl_unit(0.2, "npc"),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  expect_equal(px(s, 25, 75)[1:3], c(255L, 0L, 0L)) # lower-left rect (y flips)
  expect_equal(px(s, 75, 25)[1:3], c(255L, 0L, 0L)) # upper-right rect
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L)) # gap between them
})

test_that("a multi-element circle grob draws every circle", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(circle_grob(
      x = vl_unit(c(0.3, 0.7), "npc"),
      y = vl_unit(c(0.5, 0.5), "npc"),
      r = vl_unit(0.1, "npc"),
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  expect_equal(px(s, 30, 50)[1:3], c(0L, 0L, 255L))
  expect_equal(px(s, 70, 50)[1:3], c(0L, 0L, 255L))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L))
})

test_that("batched rects with a stroke render fill and border", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.6,
      height = 0.6,
      gp = vl_gpar(fill = "red", col = "blue", lwd = 4)
    ))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L)) # centre: fill
  expect_equal(px(s, 50, 20)[1:3], c(0L, 0L, 255L)) # top edge (npc 0.8): border
})

test_that("a large uniform point cloud renders via the sprite path", {
  # > 10000 equal-radius solid markers triggers sprite stamping; a dense block
  # should paint its region and leave the corner as background.
  g <- expand.grid(
    x = seq(0.2, 0.8, length.out = 110),
    y = seq(0.2, 0.8, length.out = 110)
  )
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(points_grob(
      vl_unit(g$x, "npc"),
      vl_unit(g$y, "npc"),
      size = vl_unit(2, "mm"),
      gp = vl_gpar(fill = "darkgreen", col = NA)
    ))
  centre <- px(s, 50, 50)
  expect_true(centre[2] > 80L && centre[1] < 60L && centre[3] < 60L) # green-ish
  expect_equal(px(s, 3, 3)[1:3], c(255L, 255L, 255L)) # corner: background
})

test_that("points with a stroke fall back to per-element drawing", {
  g <- expand.grid(
    x = seq(0.2, 0.8, length.out = 110),
    y = seq(0.2, 0.8, length.out = 110)
  )
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(points_grob(
      vl_unit(g$x, "npc"),
      vl_unit(g$y, "npc"),
      size = vl_unit(2, "mm"),
      gp = vl_gpar(fill = "white", col = "black", lwd = 1)
    ))
  expect_no_error(.scene_to_backend(s)$pixel(50, 50))
})

test_that("a gradient-filled circle batch uses the per-element path", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(circle_grob(
      x = 0.5,
      y = 0.5,
      r = 0.4,
      gp = vl_gpar(col = NA, fill = radial_gradient(c("red", "yellow")))
    ))
  centre <- px(s, 50, 50)
  expect_true(centre[1] > 200L && centre[2] < 80L) # red core
})

test_that("the sprite path respects clipping", {
  g <- expand.grid(
    x = seq(0.05, 0.95, length.out = 110),
    y = seq(0.05, 0.95, length.out = 110)
  )
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    push(vl_viewport(width = 0.4, height = 0.4, clip = TRUE)) |>
    draw(points_grob(
      vl_unit(g$x, "npc"),
      vl_unit(g$y, "npc"),
      size = vl_unit(2, "mm"),
      gp = vl_gpar(fill = "darkgreen", col = NA)
    )) |>
    pop()
  # The viewport occupies the central 40%; outside it must stay background.
  expect_equal(px(s, 5, 5)[1:3], c(255L, 255L, 255L))
})

# FW2(a): point marker shapes.
test_that("point markers render distinct shapes; default circle keeps the fast path", {
  shp <- function(shape, gp) {
    vl_scene(1, 1, dpi = 100, bg = "white") |>
      draw(points_grob(
        vl_unit(0.5, "npc"),
        vl_unit(0.5, "npc"),
        size = vl_unit(0.4, "npc"),
        shape = shape,
        gp = gp
      ))
  }
  blue <- vl_gpar(fill = "blue", col = NA)
  # filled shapes paint the centre blue
  for (s in c("circle", "square", "triangle", "diamond")) {
    expect_equal(px(shp(s, blue), 50, 50)[1:3], c(0L, 0L, 255L), info = s)
  }
  # a corner: inside the square, outside the circle
  expect_equal(px(shp("square", blue), 12, 12)[1:3], c(0L, 0L, 255L))
  expect_equal(px(shp("circle", blue), 12, 12)[1:3], c(255L, 255L, 255L))
  # plus is stroke-only: centre inked, mid-quadrant empty
  pl <- shp("plus", vl_gpar(col = "black", lwd = 3))
  expect_lt(px(pl, 50, 50)[1], 128L)
  expect_equal(px(pl, 70, 30)[1:3], c(255L, 255L, 255L))
  # an unknown shape errors
  expect_error(points_grob(0.5, 0.5, shape = "hexagon"), "shape")
})

# VR-16: a large cloud of filled-and-stroked points (vellumplot's default
# point) is stamped from a sprite rasterised at 16x16 sub-pixel phases. It must
# match the exact per-element render, which a batch below the sprite threshold
# (10000) still takes, up to antialiasing at a 1/32 px placement step.
.stroked_cloud <- function(split, gp, clip = FALSE, n = 12000) {
  set.seed(7)
  x <- runif(n, 0.05, 0.95)
  y <- runif(n, 0.05, 0.95)
  s <- vl_scene(4, 3, dpi = 96, bg = "white")
  if (clip) {
    s <- push(s, vl_viewport(width = 0.6, height = 0.6, clip = TRUE))
  }
  parts <- if (split) {
    split(seq_len(n), rep(1:3, each = n / 3))
  } else {
    list(seq_len(n))
  }
  for (ix in parts) {
    s <- draw(s, points_grob(x[ix], y[ix], size = vl_unit(1.2, "mm"), gp = gp))
  }
  if (clip) {
    s <- pop(s)
  }
  s
}

.premul <- function(bytes) {
  a <- png::readPNG(bytes)
  if (dim(a)[3] == 3) {
    return(a)
  }
  for (k in 1:3) {
    a[,, k] <- a[,, k] * a[,, 4]
  }
  a
}

test_that("the stroked-point sprite matches the per-element render", {
  skip_if_not_installed("png")
  gps <- list(
    opaque = vl_gpar(fill = "#E69F00", col = "#E69F00", lwd = 1),
    two_tone = vl_gpar(fill = "white", col = "navy", lwd = 1.5),
    translucent = vl_gpar(fill = "steelblue", col = "black", alpha = 0.4),
    no_fill = vl_gpar(fill = NA, col = "firebrick", lwd = 1)
  )
  for (nm in names(gps)) {
    for (scale in c(1, 2)) {
      exact <- .premul(scene_png(
        .stroked_cloud(TRUE, gps[[nm]]),
        scale = scale
      ))
      fast <- .premul(scene_png(
        .stroked_cloud(FALSE, gps[[nm]]),
        scale = scale
      ))
      expect_identical(dim(fast), dim(exact))
      d <- abs(fast - exact)
      expect_lt(mean(d), 1.5 / 255, label = paste(nm, scale))
      expect_lt(max(d), 0.35, label = paste(nm, scale))
    }
  }
})

test_that("the stroked-point sprite respects clipping and the keyed layer", {
  skip_if_not_installed("png")
  gp <- vl_gpar(fill = "#56B4E9", col = "#56B4E9", lwd = 1)
  exact <- .premul(scene_png(.stroked_cloud(TRUE, gp, clip = TRUE)))
  fast <- .premul(scene_png(.stroked_cloud(FALSE, gp, clip = TRUE)))
  expect_lt(mean(abs(fast - exact)), 1 / 255)
  # Outside the clip (the outer 20% border) stays page background.
  h <- dim(fast)[1]
  w <- dim(fast)[2]
  expect_true(all(fast[seq_len(floor(0.19 * h)), , 1:3] == 1))
  expect_true(all(fast[, seq_len(floor(0.19 * w)), 1:3] == 1))
})

# VR-20: fill-only clouds take the same phased sprite (they used to snap each
# mark to a whole pixel), so they match the exact render as closely.
test_that("the fill-only point sprite matches the per-element render", {
  skip_if_not_installed("png")
  gps <- list(
    opaque = vl_gpar(fill = "#E69F00", col = NA),
    translucent = vl_gpar(fill = "steelblue", col = NA, alpha = 0.4)
  )
  for (nm in names(gps)) {
    for (scale in c(1, 2)) {
      exact <- .premul(scene_png(
        .stroked_cloud(TRUE, gps[[nm]]),
        scale = scale
      ))
      fast <- .premul(scene_png(
        .stroked_cloud(FALSE, gps[[nm]]),
        scale = scale
      ))
      expect_identical(dim(fast), dim(exact))
      d <- abs(fast - exact)
      # whole-pixel snapping gave a mean of 0.3-0.8/255 and a max of 64-192/255
      expect_lt(mean(d), 0.5 / 255, label = paste(nm, scale))
      expect_lt(max(d), 48 / 255, label = paste(nm, scale))
    }
  }
})

test_that("the fill-only point sprite respects clipping", {
  skip_if_not_installed("png")
  gp <- vl_gpar(fill = "#56B4E9", col = NA)
  fast <- .premul(scene_png(.stroked_cloud(FALSE, gp, clip = TRUE)))
  exact <- .premul(scene_png(.stroked_cloud(TRUE, gp, clip = TRUE)))
  expect_lt(mean(abs(fast - exact)), 0.5 / 255)
  h <- dim(fast)[1]
  w <- dim(fast)[2]
  expect_true(all(fast[seq_len(floor(0.19 * h)), , 1:3] == 1))
  expect_true(all(fast[, seq_len(floor(0.19 * w)), 1:3] == 1))
})

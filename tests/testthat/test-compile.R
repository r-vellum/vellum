# Compilation of a scene for the backend: resolution-aware path simplification,
# the glyph sprite cache, and batched marks.

# --- simplification ----------------------------------------------------------

dense_line <- function(n = 4000) {
  t <- seq(0, 1, length.out = n)
  vl_lines_grob(t, 0.5 + 0.3 * sin(30 * t), gp = vl_gpar(col = "steelblue"))
}
svg_of <- function(grob, tol, w = 6, h = 3) {
  withr::with_options(list(vellum.simplify = tol), {
    vl_clear_render_cache()
    vl_scene_svg(vl_scene(w, h, dpi = 100) |> vl_draw(grob))
  })
}

test_that("simplification shrinks a dense path", {
  full <- svg_of(dense_line(), 0)
  simp <- svg_of(dense_line(), 0.1)
  expect_lt(nchar(simp), nchar(full) * 0.9)
})

test_that("a path below the density threshold is byte-identical", {
  # Ordinary shapes must not be touched at all: every vertex was placed on
  # purpose and there is nothing to win.
  tri <- vl_polygon_grob(
    c(0.1, 0.9, 0.5),
    c(0.1, 0.1, 0.9),
    gp = vl_gpar(fill = "tomato")
  )
  expect_identical(svg_of(tri, 0), svg_of(tri, 0.1))
  expect_identical(svg_of(dense_line(200), 0), svg_of(dense_line(200), 0.1))
})

test_that("tolerance 0 disables it entirely", {
  expect_identical(svg_of(dense_line(), 0), svg_of(dense_line(), 0))
  full <- svg_of(dense_line(), 0)
  expect_gt(nchar(full), nchar(svg_of(dense_line(), 0.5)))
})

test_that("a larger tolerance removes more", {
  expect_gt(nchar(svg_of(dense_line(), 0.05)), nchar(svg_of(dense_line(), 0.5)))
})

test_that("simplification stays within its tolerance visually", {
  # The promise is sub-pixel: on a smooth path the rendered difference must be
  # small and confined to antialiased edges, not a visible change of shape.
  px <- function(tol) {
    withr::with_options(list(vellum.simplify = tol), {
      vl_clear_render_cache()
      vl_scene_raster(vl_scene(6, 3, dpi = 100) |> vl_draw(dense_line()))
    })
  }
  d <- abs(as.numeric(px(0)) - as.numeric(px(0.1)))
  expect_lt(mean(d), 2) # mean channel delta, out of 255
  expect_lt(mean(d > 0), 0.05) # under 5% of channels touched at all
})

test_that("NA gaps survive simplification", {
  # An NA breaks the polyline into sub-paths; simplifying must not merge them.
  n <- 3000
  t <- seq(0, 1, length.out = n)
  y <- 0.5 + 0.3 * sin(30 * t)
  y[1500] <- NA
  g <- vl_lines_grob(t, y, gp = vl_gpar(col = "black"))
  simp <- svg_of(g, 0.1)
  # Two sub-paths => two "M" move commands in the emitted path data.
  expect_equal(
    lengths(regmatches(simp, gregexpr("M", simp, fixed = TRUE)))[[1]],
    2L
  )
})

test_that("an invalid simplify option is rejected", {
  withr::with_options(list(vellum.simplify = -1), {
    expect_error(
      vl_scene_svg(vl_scene(1, 1) |> vl_draw(vl_circle_grob())),
      "vellum.simplify"
    )
  })
  withr::with_options(list(vellum.simplify = "a"), {
    expect_error(
      vl_scene_svg(vl_scene(1, 1) |> vl_draw(vl_circle_grob())),
      "vellum.simplify"
    )
  })
})


test_that("an unknown glyph_bitmap option is rejected, naming the modes", {
  s <- vl_scene(1, 1) |> vl_draw(vl_text_grob("a"))
  for (v in list("yes", TRUE, c("on", "off"), NA_character_)) {
    withr::with_options(list(vellum.glyph_bitmap = v), {
      expect_error(
        vl_scene_raster(s),
        "vellum\\.glyph_bitmap.*must\\s+be.*auto.*on.*off"
      )
    })
  }
  # unset means "auto"
  withr::with_options(list(vellum.glyph_bitmap = NULL), {
    expect_identical(.glyph_bitmap_code(), 1L)
  })
})

# Glyph-bitmap cache for high-distinct-label text. The raster backend rasterises
# each (glyph, size, colour, sub-pixel phase) once into a sprite and blits it,
# above a per-render glyph threshold. It is NOT byte-identical to the exact
# outline fill (phase quantisation), so it is gated: small/large/rotated text and
# all vector output stay exact. `rs_glyph_sprite_stats()` = c(hits, misses, resident).

# reset both the render cache (forces re-rasterisation) and the glyph/sprite cache
# (resets sprite stats and forces cold sprite builds).
reset <- function() {
  vl_clear_render_cache()
  rs_clear_glyph_cache()
}

# A deterministic scene of `n` distinct short labels (so the glyph alphabet is a
# small reused set) at random positions, one shared font/size/colour.
dense <- function(n = 800, size = 10, rot = 0, w = 6, h = 6, dpi = 100) {
  set.seed(1)
  vl_scene(w, h, dpi = dpi, bg = "white") |>
    vl_draw(vl_text_grob(
      format(seq_len(n)),
      x = runif(n),
      y = runif(n),
      rot = rot,
      gp = vl_gpar(fontsize = size, col = "black")
    ))
}

on_raster <- function(s) {
  withr::with_options(list(vellum.glyph_bitmap = "on"), vl_scene_raster(s))
}
off_raster <- function(s) {
  withr::with_options(list(vellum.glyph_bitmap = "off"), vl_scene_raster(s))
}
auto_raster <- function(s) {
  withr::with_options(list(vellum.glyph_bitmap = "auto"), vl_scene_raster(s))
}

test_that("below the threshold, auto mode is byte-identical to off (exact path)", {
  reset()
  s <- dense(n = 50) # ~150 glyphs, below the 2000 threshold
  a <- auto_raster(s)
  reset()
  o <- off_raster(s)
  expect_identical(a, o)
})

test_that("auto mode engages the sprite cache above the glyph threshold", {
  reset()
  auto_raster(dense(n = 1500, size = 9)) # ~5000 glyphs > threshold
  st <- rs_glyph_sprite_stats()
  expect_gt(st[1] + st[2], 0L) # sprites were used
  expect_gt(st[1], 0L) # and reused (distinct digits recur across labels)
})

test_that("large glyphs stay exact even above the threshold (size gate)", {
  reset()
  s <- dense(n = 800, size = 60) # >2000 glyphs, but each ~83px > SIZE_MAX
  a <- on_raster(s)
  reset()
  o <- off_raster(s)
  expect_identical(a, o)
  reset()
  on_raster(s)
  expect_equal(rs_glyph_sprite_stats()[1:2], c(0L, 0L)) # no sprites built
})

test_that("rotated text falls back to the exact path (no sprites)", {
  reset()
  s <- dense(n = 800, size = 10, rot = 90)
  a <- on_raster(s)
  reset()
  o <- off_raster(s)
  expect_identical(a, o)
  reset()
  on_raster(s)
  expect_equal(rs_glyph_sprite_stats()[1:2], c(0L, 0L)) # rot != 0 -> base not a pure translation
})

test_that("text in a rotated viewport falls back to the exact path", {
  reset()
  mk <- function() {
    set.seed(2)
    white_scene(6, 6) |>
      vl_push(vl_viewport(angle = 30)) |>
      vl_draw(vl_text_grob(
        format(1:800),
        x = runif(800),
        y = runif(800),
        gp = vl_gpar(fontsize = 10, col = "black")
      )) |>
      vl_pop()
  }
  a <- on_raster(mk())
  reset()
  o <- off_raster(mk())
  expect_identical(a, o) # rotated viewport -> base has rotation -> exact
})

test_that("text inside a luminance mask is unaffected by the glyph-bitmap mode", {
  reset()
  mk <- function() {
    m <- vl_as_mask(
      vl_text_grob("MASK", x = 0.5, y = 0.5, gp = vl_gpar(fontsize = 20)),
      type = "luminance"
    )
    vl_scene(4, 2, dpi = 100, bg = "black") |>
      vl_push(vl_viewport(mask = m)) |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "white", col = NA))) |>
      vl_pop()
  }
  on <- on_raster(mk())
  reset()
  off <- off_raster(mk())
  expect_identical(on, off) # mask backend never sprites -> luminance coverage unchanged
})

test_that("dense sprite render is deterministic and close to the exact fill", {
  reset()
  s <- dense(n = 1500, size = 9)
  cold <- on_raster(s) # builds sprites
  expect_gt(rs_glyph_sprite_stats()[1], 0L)
  vl_clear_render_cache() # drop the pixmap memo but keep sprites
  warm <- on_raster(s) # re-rasterise reusing sprites
  expect_identical(cold, warm) # sprite path is deterministic

  reset()
  exact <- off_raster(s)
  d <- abs(cold - exact)
  # Loose bounds: a gross positioning/sign bug gives max ~255 and mean in the
  # tens. Phase quantisation + AA-corner effects on heavily overlapped text
  # measure ~114 max / ~2.4 mean here; the vast majority of pixels are identical.
  expect_lt(max(d), 160L)
  expect_lt(mean(d), 6.0)
})

test_that("descenders and caps place correctly under the y-flip", {
  reset()
  s <- white_scene(3, 1) |>
    vl_draw(vl_text_grob(
      "gjpqyTHE",
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 24, col = "black")
    ))
  on <- on_raster(s) # forced on (one label, below threshold)
  vl_clear_render_cache()
  off <- off_raster(s)
  d <- abs(on - off)
  expect_lt(max(d), 100L) # a y-flip sign error would misplace glyphs -> ~255 diff, huge mean
  expect_lt(mean(d), 1.0) # measured ~64 max / ~0.17 mean for this clean single label
})

test_that("rs_clear_glyph_cache resets the sprite cache and stats", {
  reset()
  on_raster(dense(n = 1500, size = 9))
  expect_gt(rs_glyph_sprite_stats()[3], 0L)
  rs_clear_glyph_cache()
  expect_equal(rs_glyph_sprite_stats(), c(0L, 0L, 0L))
})

# Batched primitives: one FFI call + one shared vl_gpar for rect/circle/points,
# with a raster sprite fast path for large uniform point clouds. Probes go through
# a compiled backend Scene in-memory.

test_that("a multi-element rect grob draws every rectangle", {
  s <- white_scene() |>
    vl_draw(vl_rect_grob(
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
  s <- white_scene() |>
    vl_draw(vl_circle_grob(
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
  s <- white_scene() |>
    vl_draw(vl_rect_grob(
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
  s <- white_scene() |>
    vl_draw(vl_points_grob(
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
  s <- white_scene() |>
    vl_draw(vl_points_grob(
      vl_unit(g$x, "npc"),
      vl_unit(g$y, "npc"),
      size = vl_unit(2, "mm"),
      gp = vl_gpar(fill = "white", col = "black", lwd = 1)
    ))
  expect_no_error(.scene_to_backend(s)$pixel(50, 50))
})

test_that("a gradient-filled circle batch uses the per-element path", {
  s <- white_scene() |>
    vl_draw(vl_circle_grob(
      x = 0.5,
      y = 0.5,
      r = 0.4,
      gp = vl_gpar(col = NA, fill = vl_radial_gradient(c("red", "yellow")))
    ))
  centre <- px(s, 50, 50)
  expect_true(centre[1] > 200L && centre[2] < 80L) # red core
})

test_that("the sprite path respects clipping", {
  g <- expand.grid(
    x = seq(0.05, 0.95, length.out = 110),
    y = seq(0.05, 0.95, length.out = 110)
  )
  s <- white_scene() |>
    vl_push(vl_viewport(width = 0.4, height = 0.4, clip = TRUE)) |>
    vl_draw(vl_points_grob(
      vl_unit(g$x, "npc"),
      vl_unit(g$y, "npc"),
      size = vl_unit(2, "mm"),
      gp = vl_gpar(fill = "darkgreen", col = NA)
    )) |>
    vl_pop()
  # The viewport occupies the central 40%; outside it must stay background.
  expect_equal(px(s, 5, 5)[1:3], c(255L, 255L, 255L))
})

# Point marker shapes.
test_that("point markers render distinct shapes; default circle keeps the fast path", {
  shp <- function(shape, gp) {
    white_scene() |>
      vl_draw(vl_points_grob(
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
  expect_error(vl_points_grob(0.5, 0.5, shape = "hexagon"), "shape")
})

# A large cloud of filled-and-stroked points (vellumplot's default
# point) is stamped from a sprite rasterised at 16x16 sub-pixel phases. It must
# match the exact per-element render, which a batch below the sprite threshold
# (10000) still takes, up to antialiasing at a 1/32 px placement step.
.stroked_cloud <- function(split, gp, clip = FALSE, n = 12000) {
  set.seed(7)
  x <- runif(n, 0.05, 0.95)
  y <- runif(n, 0.05, 0.95)
  s <- white_scene(4, 3, dpi = 96)
  if (clip) {
    s <- vl_push(s, vl_viewport(width = 0.6, height = 0.6, clip = TRUE))
  }
  parts <- if (split) {
    split(seq_len(n), rep(1:3, each = n / 3))
  } else {
    list(seq_len(n))
  }
  for (ix in parts) {
    s <- vl_draw(
      s,
      vl_points_grob(x[ix], y[ix], size = vl_unit(1.2, "mm"), gp = gp)
    )
  }
  if (clip) {
    s <- vl_pop(s)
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
      exact <- .premul(vl_scene_png(
        .stroked_cloud(TRUE, gps[[nm]]),
        scale = scale
      ))
      fast <- .premul(vl_scene_png(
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
  exact <- .premul(vl_scene_png(.stroked_cloud(TRUE, gp, clip = TRUE)))
  fast <- .premul(vl_scene_png(.stroked_cloud(FALSE, gp, clip = TRUE)))
  expect_lt(mean(abs(fast - exact)), 1 / 255)
  # Outside the clip (the outer 20% border) stays page background.
  h <- dim(fast)[1]
  w <- dim(fast)[2]
  expect_true(all(fast[seq_len(floor(0.19 * h)), , 1:3] == 1))
  expect_true(all(fast[, seq_len(floor(0.19 * w)), 1:3] == 1))
})

# Fill-only clouds take the same phased sprite rather than snapping each
# mark to a whole pixel, so they match the exact render as closely.
test_that("the fill-only point sprite matches the per-element render", {
  skip_if_not_installed("png")
  gps <- list(
    opaque = vl_gpar(fill = "#E69F00", col = NA),
    translucent = vl_gpar(fill = "steelblue", col = NA, alpha = 0.4)
  )
  for (nm in names(gps)) {
    for (scale in c(1, 2)) {
      exact <- .premul(vl_scene_png(
        .stroked_cloud(TRUE, gps[[nm]]),
        scale = scale
      ))
      fast <- .premul(vl_scene_png(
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
  fast <- .premul(vl_scene_png(.stroked_cloud(FALSE, gp, clip = TRUE)))
  exact <- .premul(vl_scene_png(.stroked_cloud(TRUE, gp, clip = TRUE)))
  expect_lt(mean(abs(fast - exact)), 0.5 / 255)
  h <- dim(fast)[1]
  w <- dim(fast)[2]
  expect_true(all(fast[seq_len(floor(0.19 * h)), , 1:3] == 1))
  expect_true(all(fast[, seq_len(floor(0.19 * w)), 1:3] == 1))
})

# A styled batch is stamped from sprites as a whole: a run of one colour is
# often a single point, too few for the sprite path run by run.
test_that("a styled point cloud stamps the sprites a one-colour cloud does", {
  pal <- c("#e41a1c", "#377eb8", "#4daf4a", "#984ea3", NA)
  set.seed(3)
  # 250 x 200 grid, centres 5 px apart: no two circles touch, so paint order
  # cannot change a pixel. Each colour has the 10,000 points a one-colour
  # cloud needs for its sprite.
  x <- (rep(0:249, 200) + 0.5) / 250
  y <- (rep(0:199, each = 250) + 0.5) / 200
  g <- sample(rep(1:5, each = 10000))
  pts <- function(i, fill) {
    vl_points_grob(
      x[i],
      y[i],
      size = vl_unit(0.2, "mm"),
      shape = "circle",
      fill = fill,
      col = "black",
      gp = vl_gpar(lwd = 0.5)
    )
  }
  sc <- function(grobs) {
    Reduce(vl_draw, grobs, vl_scene(25 / 3, 20 / 3, dpi = 150))
  }
  withr::local_options(vellum.cache = FALSE)
  styled <- vl_scene_raster(sc(list(pts(seq_along(g), pal[g]))))
  per_colour <- vl_scene_raster(sc(lapply(1:5, function(k) {
    pts(which(g == k), pal[k])
  })))
  expect_identical(styled, per_colour)
})

# Many large sprites would take more memory than they save time, so a styled
# batch over the sprite byte budget draws run by run, as two batches below
# the sprite minimum do.
test_that("a styled cloud of many colours and large circles draws without sprites", {
  withr::local_options(vellum.cache = FALSE)
  set.seed(5)
  n <- 10000
  x <- runif(n)
  y <- runif(n)
  # 30 colours of 24 px circles: about 86 MB of sprites
  pal <- grDevices::hcl.colors(30)
  g <- sample(30, n, TRUE)
  pts <- function(i) {
    vl_points_grob(
      x[i],
      y[i],
      size = vl_unit(24 / 100 * 25.4, "mm"),
      shape = "circle",
      fill = pal[g[i]],
      col = "black",
      gp = vl_gpar(lwd = 0.5)
    )
  }
  scene <- function(...) Reduce(vl_draw, list(...), vl_scene(4, 4, dpi = 100))
  whole <- vl_scene_raster(scene(pts(seq_len(n))))
  halves <- vl_scene_raster(scene(pts(1:5000), pts(5001:n)))
  expect_identical(whole, halves)
})

test_that("a styled point cloud paints its points in element order", {
  withr::local_options(vellum.cache = FALSE)
  set.seed(4)
  n <- 10000
  x <- c(runif(n, 0, 0.4), 0.7, 0.7)
  y <- c(runif(n), 0.5, 0.5)
  centre <- function(last) {
    fill <- c(
      rep("grey50", n),
      if (last == "blue") c("red", "blue") else c("blue", "red")
    )
    g <- vl_points_grob(
      x,
      y,
      size = vl_unit(2, "mm"),
      shape = "circle",
      fill = fill,
      col = NA
    )
    r <- vl_scene_raster(vl_draw(vl_scene(2, 2, dpi = 100), g))
    r[1:3, 141, 101]
  }
  expect_equal(centre("blue"), c(0L, 0L, 255L))
  expect_equal(centre("red"), c(255L, 0L, 0L))
})

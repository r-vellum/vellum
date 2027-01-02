# --- spread / dynspread ------------------------------------------------

test_that("spread dilates a lone pixel over its neighbourhood", {
  # A 5x5 canvas with a single opaque black pixel at the centre.
  img <- matrix("transparent", 5, 5)
  img[3, 3] <- "#000000"
  g <- vl_raster_grob(img, interpolate = FALSE)
  alpha <- function(gr) {
    matrix(gr@rgba[c(FALSE, FALSE, FALSE, TRUE)], 5, 5, byrow = TRUE)
  }
  expect_equal(sum(alpha(g) > 0), 1L)

  sq <- vl_spread(g, px = 1, shape = "square")
  expect_equal(sum(alpha(sq) > 0), 9L) # full 3x3 block

  ci <- vl_spread(g, px = 1, shape = "circle")
  expect_equal(sum(alpha(ci) > 0), 5L) # plus-shaped: centre + 4 edge neighbours
})

test_that("spread grows coverage and dynspread picks a bounded radius", {
  set.seed(11)
  n <- 1500
  g <- vl_datashade_segments(
    rnorm(n),
    rnorm(n),
    rnorm(n),
    rnorm(n),
    width = 80,
    height = 80
  )
  alpha_n <- function(gr) sum(gr@rgba[c(FALSE, FALSE, FALSE, TRUE)] > 0)
  base <- alpha_n(g)
  sp <- vl_spread(g, px = 2)
  expect_gt(alpha_n(sp), base) # spreading only adds ink
  dy <- vl_dynspread(g, max_px = 3)
  expect_gte(alpha_n(dy), base) # dynspread grows (or leaves) coverage
  expect_lte(alpha_n(dy), alpha_n(vl_spread(g, px = 3)))
})

test_that("spread / dynspread are no-ops on px 0 and refuse non-raster grobs", {
  g <- vl_datashade_segments(0, 0, 1, 1, width = 16, height = 16)
  expect_identical(vl_spread(g, px = 0)@rgba, g@rgba)
  r <- vl_rect_grob()
  expect_error(vl_spread(r), "`grob`\\s+must\\s+be\\s+a\\s+raster\\s+grob")
  expect_error(vl_dynspread(r), "`grob`\\s+must\\s+be\\s+a\\s+raster\\s+grob")
  expect_error(vl_spread("x"), "`grob`")
  expect_error(vl_spread(g, px = -1), "px")
  expect_error(vl_dynspread(g, threshold = 2), "threshold")
})

test_that("the spread= convenience arg matches the standalone functions", {
  set.seed(12)
  n <- 800
  args <- list(rnorm(n), rnorm(n), rnorm(n), rnorm(n), width = 60, height = 60)
  raw <- do.call(vl_datashade_segments, args)
  expect_identical(
    do.call(vl_datashade_segments, c(args, list(spread = 2L)))@rgba,
    vl_spread(raw, px = 2L)@rgba
  )
  expect_identical(
    do.call(vl_datashade_segments, c(args, list(spread = "auto")))@rgba,
    vl_dynspread(raw)@rgba
  )
  expect_error(
    do.call(vl_datashade_segments, c(args, list(spread = -1L))),
    "spread"
  )
})

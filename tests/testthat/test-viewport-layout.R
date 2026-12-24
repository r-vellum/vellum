test_that("a 2x2 null grid places a cell in the right quadrant", {
  s <- white_scene() |>
    vl_push(vl_viewport(
      layout = vl_grid_layout(
        vl_unit(c(1, 1), "null"),
        vl_unit(c(1, 1), "null")
      )
    )) |>
    vl_push(vl_viewport(row = 2, col = 2)) |> # bottom-right
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  expect_equal(px(s, 75, 75)[1:3], c(255L, 0L, 0L)) # bottom-right painted
  expect_equal(px(s, 25, 25)[1:3], c(255L, 255L, 255L)) # top-left empty
})

test_that("mixed absolute + null tracks size columns correctly", {
  # 4in wide at 100 dpi = 400px. Column 1 = 1in (100px) absolute; column 2 =
  # null, takes the remaining 300px.
  s <- vl_scene(width = 4, height = 1, dpi = 100, bg = "white") |>
    vl_push(vl_viewport(
      layout = vl_grid_layout(
        vl_unit(c(1, 1), c("in", "null")),
        vl_unit(1, "null")
      )
    )) |>
    vl_push(vl_viewport(row = 1, col = 1)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA))) |>
    vl_pop() |>
    vl_push(vl_viewport(row = 1, col = 2)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue", col = NA)))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L)) # within first 100px
  expect_equal(px(s, 250, 50)[1:3], c(0L, 0L, 255L)) # in the null column
})

test_that("a cell can span multiple columns", {
  s <- vl_scene(width = 3, height = 1, dpi = 100, bg = "white") |> # 300px, 3 cols of 100
    vl_push(vl_viewport(
      layout = vl_grid_layout(vl_unit(c(1, 1, 1), "null"), vl_unit(1, "null"))
    )) |>
    vl_push(vl_viewport(row = 1, col = 1, colspan = 2)) |> # first two cells
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L)) # col 1
  expect_equal(px(s, 150, 50)[1:3], c(255L, 0L, 0L)) # col 2 (spanned)
  expect_equal(px(s, 250, 50)[1:3], c(255L, 255L, 255L)) # col 3 empty
})

test_that("layout is resolution-independent (resize recompute)", {
  make <- function(dpi) {
    vl_scene(width = 1, height = 1, dpi = dpi, bg = "white") |>
      vl_push(vl_viewport(
        layout = vl_grid_layout(
          vl_unit(c(1, 1), "null"),
          vl_unit(c(1, 1), "null")
        )
      )) |>
      vl_push(vl_viewport(row = 1, col = 2)) |> # top-right
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  }
  lo <- make(100)
  hi <- make(200)
  # same fractional position is painted at both resolutions
  expect_equal(px(lo, 75, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(hi, 150, 50)[1:3], c(255L, 0L, 0L))
  # and the opposite quadrant is empty at both
  expect_equal(px(lo, 25, 75)[1:3], c(255L, 255L, 255L))
  expect_equal(px(hi, 50, 150)[1:3], c(255L, 255L, 255L))
})

# Blue panel bounding box (red channel < 100 = blue, not white bg).
.panel_bbox <- function(s) {
  red <- vl_scene_raster(s)[1, , ]
  b <- which(red < 100, arr.ind = TRUE)
  list(
    w = diff(range(b[, 1])),
    h = diff(range(b[, 1])) * 0 + diff(range(b[, 2])),
    ymin = min(b[, 2]),
    ymax = max(b[, 2])
  )
}

test_that("vl_grid_layout(respect = TRUE) locks the panel aspect from null weights", {
  # left gutter (abs) + panel col null weight 2; panel row null weight 1 + bottom
  # gutter (abs). respect=TRUE -> panel device aspect 2:1.
  mk <- function(respect, w = 4, h = 4) {
    vl_scene(w, h, dpi = 100, bg = "white") |>
      vl_push(vl_viewport(
        layout = vl_grid_layout(
          widths = vl_unit(c(0.5, 2), c("in", "null")),
          heights = vl_unit(c(1, 0.5), c("null", "in")),
          respect = respect
        )
      )) |>
      vl_push(vl_viewport(row = 1, col = 2)) |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue", col = NA)))
  }
  off <- .panel_bbox(mk(FALSE))
  on <- .panel_bbox(mk(TRUE))
  expect_lt(abs(off$w / off$h - 1), 0.1) # off: panel fills its (≈square) cell
  expect_lt(abs(on$w / on$h - 2), 0.15) # on: 2:1 from the null weights
})

test_that("respect centers the grid, keeping the gutter attached to the panel", {
  s <- white_scene(4, 4) |>
    vl_push(vl_viewport(
      layout = vl_grid_layout(
        widths = vl_unit(c(0.5, 2), c("in", "null")),
        heights = vl_unit(c(1, 0.5), c("null", "in")),
        respect = TRUE
      )
    )) |>
    vl_push(vl_viewport(row = 1, col = 2)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue", col = NA)))
  b <- .panel_bbox(s)
  H <- 400 # 4in * 100dpi
  top_margin <- b$ymin - 1
  bottom_margin <- H - (b$ymax + 50) # +50px = the 0.5in bottom gutter still attached
  expect_lt(abs(top_margin - bottom_margin), 4) # whole grid centered
})

test_that("respect re-applies at the device size (reflow keeps the aspect)", {
  asp <- function(w, h) {
    s <- vl_scene(w, h, dpi = 100, bg = "white") |>
      vl_push(vl_viewport(
        layout = vl_grid_layout(
          vl_unit(2, "null"),
          vl_unit(1, "null"),
          respect = TRUE
        )
      )) |>
      vl_push(vl_viewport(row = 1, col = 1)) |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue", col = NA)))
    b <- .panel_bbox(s)
    b$w / b$h
  }
  expect_lt(abs(asp(4, 4) - 2), 0.15) # square device
  expect_lt(abs(asp(6, 3) - 2), 0.15) # wide device -> still 2:1 (re-solved)
})

test_that("grid_layout respect is validated", {
  expect_error(vl_grid_layout(respect = "yes"), "respect")
  expect_error(vl_grid_layout(respect = c(TRUE, FALSE)), "respect")
})

# Faceting alignment spike (grammar-readiness).
#
# Proves that a faceted panel grid with content-sized axis gutters aligns purely
# R-side, using the public layout API (grid_layout + grobwidth/grobheight-measured
# tracks + null panel tracks) — no vellum/Rust change needed. This is also the
# reference skeleton the grammar package's panel layout will follow:
#
#   columns = [ y-axis-label gutter (measured) , panel (null) , panel (null) ]
#   rows    = [ panel (null) , panel (null) , x-axis-label gutter (measured) ]
#
# Panels are placed into the null cells; axis labels into the measured gutters.
# Because the gutter tracks are absolute (mm, from grobwidth/grobheight) and the
# panel tracks are equal-weight null, every panel is identical in size and the
# panel column/row boundaries align across the whole grid.

# Build a 2x2 facet skeleton; panels get four distinct colours so we can probe
# every cell boundary exactly.
facet_scene <- function(dpi = 100) {
  ylabs <- c("100", "200")
  xlabs <- c("A", "B")
  gutter_w <- vl_grob_width(
    vl_text_grob("200", gp = vl_gpar(fontsize = 12)),
    mult = 1.5
  )
  gutter_h <- vl_grob_height(
    vl_text_grob("A", gp = vl_gpar(fontsize = 12)),
    mult = 1.8
  )
  cols <- c(gutter_w, vl_unit(1, "null"), vl_unit(1, "null"))
  rows <- c(vl_unit(1, "null"), vl_unit(1, "null"), gutter_h)
  fills <- c("red", "green", "blue", "orange") # (r1c2, r1c3, r2c2, r2c3)

  s <- vl_scene(width = 4, height = 4, dpi = dpi, bg = "white") |>
    vl_push(vl_viewport(layout = vl_grid_layout(cols, rows)))
  k <- 0L
  for (r in 1:2) {
    for (cc in 2:3) {
      k <- k + 1L
      s <- s |>
        vl_push(vl_viewport(row = r, col = cc)) |>
        vl_draw(vl_rect_grob(gp = vl_gpar(fill = fills[k], col = NA))) |>
        vl_pop()
    }
  }
  # axis labels in the gutters (just exercises the gutter cells)
  for (r in 1:2) {
    s <- s |>
      vl_push(vl_viewport(row = r, col = 1)) |>
      vl_draw(vl_text_grob(ylabs[r], gp = vl_gpar(fontsize = 12))) |>
      vl_pop()
  }
  for (cc in 2:3) {
    s <- s |>
      vl_push(vl_viewport(row = 3, col = cc)) |>
      vl_draw(vl_text_grob(xlabs[cc - 1L], gp = vl_gpar(fontsize = 12))) |>
      vl_pop()
  }
  list(scene = s, gutter_w = gutter_w, dpi = dpi)
}

# First/last column index whose pixel matches an RGB triple (within tol).
runs <- function(row_rgb, rgb, tol = 30) {
  hit <- which(
    abs(row_rgb[1, ] - rgb[1]) < tol &
      abs(row_rgb[2, ] - rgb[2]) < tol &
      abs(row_rgb[3, ] - rgb[3]) < tol
  )
  if (!length(hit)) {
    return(NULL)
  }
  c(min(hit), max(hit))
}

test_that("a 2x2 facet grid with measured axis gutters aligns R-side", {
  f <- facet_scene()
  r <- vl_scene_raster(f$scene) # c(4, 400, 400)
  W <- dim(r)[2]

  # --- a horizontal scan through the FIRST panel row (red | green) ---
  yr1 <- 100
  row1 <- r[1:3, , yr1]
  red <- runs(row1, c(255, 0, 0))
  green <- runs(row1, c(0, 255, 0))
  expect_false(is.null(red))
  expect_false(is.null(green))
  expect_true(red[1] < red[2] && green[1] > red[2]) # red left of green

  # --- same scan through the SECOND panel row (blue | orange) ---
  yr2 <- 250
  row2 <- r[1:3, , yr2]
  blue <- runs(row2, c(0, 0, 255))
  orange <- runs(row2, c(255, 165, 0))
  expect_false(is.null(blue))
  expect_false(is.null(orange))

  # Column boundaries align across the two rows: red|green split == blue|orange split.
  expect_lt(abs(red[2] - blue[2]), 2) # left-panel right edge aligned
  expect_lt(abs(green[1] - orange[1]), 2) # right-panel left edge aligned

  # The two panel columns are equal width (the null tracks are equal weight).
  w_left <- red[2] - red[1]
  w_right <- green[2] - green[1]
  expect_lt(abs(w_left - w_right), 3)

  # The left gutter is content-sized: panels start at ~ the measured label width.
  gutter_px <- vctrs::field(f$gutter_w, "value") / 25.4 * f$dpi
  expect_lt(abs(red[1] - gutter_px), 6) # red panel begins just past the gutter

  # The right panels reach the page edge (no right gutter in this skeleton).
  expect_gt(green[2], W - 4)
})

test_that("facet panel rows are equal height and the x-axis gutter sits at the bottom", {
  f <- facet_scene()
  r <- vl_scene_raster(f$scene)
  H <- dim(r)[3]

  # vertical scan through the LEFT panel column (red over blue)
  xc <- 150
  col <- r[1:3, xc, ]
  red <- runs(col, c(255, 0, 0))
  blue <- runs(col, c(0, 0, 255))
  expect_false(is.null(red))
  expect_false(is.null(blue))
  expect_lt(red[2], blue[1]) # red row above blue row

  # equal panel heights
  expect_lt(abs((red[2] - red[1]) - (blue[2] - blue[1])), 3)

  # bottom rows are the x-label gutter -> background (white), not a panel colour
  expect_equal(r[1:3, xc, H - 2], c(255L, 255L, 255L))
})

test_that("a layout cell out of range (or with no layout) errors at render", {
  cell <- function(vp_layout, row, col) {
    s <- vl_scene(1, 1, dpi = 50)
    if (!is.null(vp_layout)) {
      s <- vl_push(s, vl_viewport(layout = vp_layout))
    }
    s <- s |>
      vl_push(vl_viewport(row = row, col = col)) |>
      vl_draw(vl_rect_grob())
    .scene_to_backend(s)$pixel(1, 1)
  }
  lay <- vl_grid_layout(vl_unit(c(1, 1), "null"), vl_unit(c(1, 1), "null"))
  expect_error(cell(lay, 5, 1), "out of range")
  expect_error(cell(NULL, 1, 1), "layout") # row/col without a layout
  expect_no_error(cell(lay, 2, 2))
})

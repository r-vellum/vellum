# Hatch as a paint kind. It is geometry, not a rasterised tile, and it
# is expanded in the scene walk into stroked spans -- so every backend gets it
# through primitives it already has.

hatched <- function(shape = "rect", ...) {
  g <- switch(
    shape,
    rect = vl_rect_grob(
      width = 0.8,
      height = 0.8,
      gp = vl_gpar(fill = vl_hatch(...), col = NA)
    ),
    circle = vl_circle_grob(
      r = 0.4,
      gp = vl_gpar(fill = vl_hatch(...), col = NA)
    ),
    hexagon = vl_hexagon_grob(
      size = vl_unit(10, "mm"),
      gp = vl_gpar(fill = vl_hatch(...), col = NA)
    ),
    sector = vl_sector_grob(
      r0 = 0.1,
      r1 = 0.4,
      theta0 = 0,
      theta1 = 4,
      gp = vl_gpar(fill = vl_hatch(...), col = NA)
    )
  )
  white_scene(2, 2) |> vl_draw(g)
}

test_that("a hatch inks part of the shape, not all of it", {
  solid <- white_scene(2, 2) |>
    vl_draw(vl_rect_grob(
      width = 0.8,
      height = 0.8,
      gp = vl_gpar(fill = "black", col = NA)
    ))
  h <- nonwhite(hatched("rect", angle = 0, spacing = 4))
  expect_gt(h, 0)
  expect_lt(h, nonwhite(solid) * 0.6) # ruled, not filled
})

test_that("spacing controls density", {
  fine <- nonwhite(hatched("rect", angle = 0, spacing = 2))
  coarse <- nonwhite(hatched("rect", angle = 0, spacing = 8))
  expect_gt(fine, coarse * 1.5)
})

test_that("angle changes the result", {
  a <- vl_scene_raster(hatched("rect", angle = 0, spacing = 4))
  b <- vl_scene_raster(hatched("rect", angle = 90, spacing = 4))
  expect_false(identical(as.numeric(a), as.numeric(b)))
})

test_that("hatch works on curved and batched shapes", {
  # Curves exercise the path flattening; hexagon/sector exercise the shared-paint
  # fallback on marks that normally carry a per-element fill colour.
  for (shape in c("circle", "hexagon", "sector")) {
    expect_gt(
      nonwhite(hatched(shape, angle = 45, spacing = 3)),
      0,
      label = shape
    )
  }
})

test_that("a per-element fill still beats the shared hatch", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_hexagon_grob(
      size = vl_unit(10, "mm"),
      fill = "black",
      gp = vl_gpar(fill = vl_hatch(0, 3), col = NA)
    ))
  solid <- white_scene(2, 2) |>
    vl_draw(vl_hexagon_grob(
      size = vl_unit(10, "mm"),
      fill = "black",
      gp = vl_gpar(col = NA)
    ))
  expect_equal(nonwhite(s), nonwhite(solid))
})

test_that("gradients reach batched hexagons and sectors", {
  # `gp$fill` reaches hexagons and sectors, so a gradient there draws rather
  # than silently drawing nothing.
  g <- white_scene(2, 2) |>
    vl_draw(vl_hexagon_grob(
      size = vl_unit(10, "mm"),
      gp = vl_gpar(fill = vl_linear_gradient(c("red", "blue")), col = NA)
    ))
  expect_gt(
    sum(vl_scene_raster(g)[3, , ] > 100 & vl_scene_raster(g)[1, , ] < 250),
    0
  )
})

test_that("bg paints behind the rules", {
  none <- nonwhite(hatched("rect", angle = 0, spacing = 6))
  with_bg <- nonwhite(hatched("rect", angle = 0, spacing = 6, bg = "grey80"))
  expect_gt(with_bg, none)
})

test_that("the angle turns the rules counter-clockwise from horizontal", {
  # the on-page slope (y up) of the first rule: the hatch is the one path
  # made of several move-line segments
  slope <- function(angle) {
    svg <- vl_scene_svg(hatched("rect", angle = angle, spacing = 4))
    num <- "(-?[0-9.]+)"
    m <- regmatches(
      svg,
      regexec(paste0("M", num, " ", num, " L", num, " ", num, " M"), svg)
    )[[1]]
    xy <- as.numeric(m[-1])
    -(xy[4] - xy[2]) / (xy[3] - xy[1])
  }
  expect_equal(slope(45), 1, tolerance = 0.02)
  expect_equal(slope(135), -1, tolerance = 0.02)
  expect_equal(slope(30), tan(pi / 6), tolerance = 0.02)
})

test_that("the hatch is real geometry in SVG, not an embedded image", {
  svg <- vl_scene_svg(hatched("rect", angle = 45, spacing = 4))
  expect_false(grepl("<image", svg, fixed = TRUE))
  expect_match(svg, "stroke=")
})

test_that("a hatch renders in PDF without a degradation warning", {
  f <- withr::local_tempfile(fileext = ".pdf")
  vl_clear_render_cache()
  expect_no_warning(vl_render(hatched("rect", angle = 45, spacing = 4), f))
  expect_gt(file.size(f), 0)
})

test_that("hatch scales with dpi, so it keeps its proportions", {
  # spacing is in points; doubling dpi must not double the number of rules.
  n_at <- function(dpi) {
    s <- vl_scene(2, 2, dpi = dpi, bg = "white") |>
      vl_draw(vl_rect_grob(
        width = 0.8,
        height = 0.8,
        gp = vl_gpar(fill = vl_hatch(0, 6), col = NA)
      ))
    # Count inked rows in a central column.
    v <- vl_scene_raster(s)[1, dpi, ] < 250
    sum(diff(c(FALSE, v)) == 1)
  }
  expect_equal(n_at(100), n_at(200), tolerance = 1)
})

test_that("vl_hatch validates its arguments", {
  expect_error(vl_hatch(spacing = 0), "positive")
  expect_error(vl_hatch(spacing = -1), "positive")
  expect_error(vl_hatch(width = 0), "positive")
  expect_error(vl_hatch(angle = c(1, 2)), "single number")
})

test_that("printing a hatch is informative", {
  out <- paste(
    capture.output(print(vl_hatch(45, 3)), type = "message"),
    collapse = " "
  )
  expect_match(out, "45")
})

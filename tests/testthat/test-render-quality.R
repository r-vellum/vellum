# CVD simulation, anti-aliasing / crisp control, and group effects.
# All three are opt-in, so the first thing each block checks is that the feature
# absent leaves output exactly as it was.

# --- CVD simulation ----------------------------------------------------------

swatches <- function() {
  white_scene(3, 1) |>
    vl_draw(vl_rect_grob(
      x = 0.17,
      width = 0.3,
      gp = vl_gpar(fill = "#D62728", col = NA)
    )) |>
    vl_draw(vl_rect_grob(
      x = 0.50,
      width = 0.3,
      gp = vl_gpar(fill = "#2CA02C", col = NA)
    )) |>
    vl_draw(vl_rect_grob(
      x = 0.83,
      width = 0.3,
      gp = vl_gpar(fill = "#1F77B4", col = NA)
    ))
}
mid_cols <- function(cvd = "none") {
  r <- vl_scene_raster(swatches(), cvd = cvd)
  list(red = r[1:3, 50, 50], green = r[1:3, 150, 50], blue = r[1:3, 250, 50])
}

test_that("cvd = 'none' is the default and leaves colours untouched", {
  a <- mid_cols()
  expect_equal(a$red, c(214L, 39L, 40L))
  expect_equal(a$green, c(44L, 160L, 44L))
})

test_that("deuteranopia collapses red and green toward each other", {
  plain <- mid_cols()
  sim <- mid_cols("deuteranopia")
  # The point of the simulation: a red/green encoding stops being separable.
  sep_plain <- sum(abs(plain$red - plain$green))
  sep_sim <- sum(abs(sim$red - sim$green))
  expect_lt(sep_sim, sep_plain / 3)
})

test_that("achromatopsia produces pure greys", {
  sim <- mid_cols("achromatopsia")
  for (ch in sim) {
    expect_equal(ch[1], ch[2], tolerance = 1)
  }
  for (ch in sim) {
    expect_equal(ch[2], ch[3], tolerance = 1)
  }
})

test_that("a simulation is never written into the render cache", {
  # The cache key does not include `cvd`, so a simulated pixmap must not be
  # stored -- otherwise a later plain render would be served the simulation.
  before <- mid_cols()
  invisible(mid_cols("deuteranopia"))
  expect_equal(mid_cols()$red, before$red)
})

test_that("cvd on a vector target warns and leaves the file unsimulated", {
  s <- swatches()
  expect_warning(sim <- render_md5(s, "svg", cvd = "deuteranopia"), "raster")
  expect_identical(sim, render_md5(s, "svg"))
})

test_that("an unknown cvd kind is rejected", {
  expect_error(vl_scene_raster(swatches(), cvd = "nope"))
})

# --- anti-aliasing and crisp edges -------------------------------------------

test_that("crisp snaps a fractional axis-parallel rule onto one pixel row", {
  rule <- function(...) {
    white_scene(2, 0.6) |>
      vl_draw(vl_segments_grob(
        0.05,
        0.5013,
        0.95,
        0.5013,
        gp = vl_gpar(col = "black", lwd = 1, ...)
      ))
  }
  col <- function(s) vl_scene_raster(s)[1, 100, ]
  muddy <- col(rule())
  sharp <- col(rule(crisp = TRUE))
  # Default: the stroke straddles two rows, so neither reaches full black.
  expect_gt(min(muddy), 0)
  expect_length(which(muddy < 250), 2)
  # Crisp: one row, fully inked.
  expect_equal(min(sharp), 0)
  expect_length(which(sharp < 250), 1)
})

test_that("crisp leaves diagonals alone", {
  diag <- function(...) {
    white_scene() |>
      vl_draw(vl_segments_grob(
        0.1,
        0.1,
        0.9,
        0.9,
        gp = vl_gpar(col = "black", ...)
      ))
  }
  expect_identical(render_md5(diag()), render_md5(diag(crisp = TRUE)))
})

test_that("antialias = FALSE gives hard edges", {
  tri <- function(aa) {
    white_scene() |>
      vl_draw(vl_polygon_grob(
        c(0.1, 0.9, 0.5),
        c(0.1, 0.1, 0.9),
        gp = vl_gpar(fill = "black", col = NA, antialias = aa)
      ))
  }
  greys <- function(s) length(unique(as.vector(vl_scene_raster(s)[1, , ])))
  expect_gt(greys(tri(TRUE)), 2)
  expect_equal(greys(tri(FALSE)), 2) # black and white only
})

test_that("antialias inherits from a viewport", {
  s <- white_scene() |>
    vl_push(vl_viewport(gp = vl_gpar(antialias = FALSE))) |>
    vl_draw(vl_polygon_grob(
      c(0.1, 0.9, 0.5),
      c(0.1, 0.1, 0.9),
      gp = vl_gpar(fill = "black", col = NA)
    )) |>
    vl_pop()
  expect_equal(length(unique(as.vector(vl_scene_raster(s)[1, , ]))), 2)
})

test_that("a non-logical antialias/crisp is rejected", {
  s <- function(v) {
    vl_scene(1, 1) |> vl_draw(vl_rect_grob(gp = vl_gpar(antialias = v)))
  }
  expect_error(vl_scene_raster(s("yes")), "antialias")
  expect_error(vl_scene_raster(s(NA)), "antialias")
})

# --- group effects -----------------------------------------------------------

boxed <- function(...) {
  white_scene(2, 2) |>
    vl_push(vl_viewport(width = 0.4, height = 0.4, ...)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "steelblue", col = NA))) |>
    vl_pop()
}

test_that("blur softens the edge and preserves the centre", {
  plain <- vl_scene_raster(boxed())
  blurred <- vl_scene_raster(boxed(blur = 4))
  # Centre stays the fill colour; the edge picks up intermediate values.
  expect_equal(blurred[1:3, 100, 100], plain[1:3, 100, 100], tolerance = 4)
  edge_plain <- length(unique(plain[3, , 100]))
  edge_blur <- length(unique(blurred[3, , 100]))
  expect_gt(edge_blur, edge_plain)
})

test_that("a shadow darkens pixels outside the shape, offset from it", {
  plain <- vl_scene_raster(boxed())
  shadowed <- vl_scene_raster(boxed(
    shadow = vl_shadow(dx = 6, dy = 6, blur = 2)
  ))
  # The 0.4-npc box on a 200x200 px page spans 60..140; a dx/dy of 6 puts the
  # shadow at 66..146. Probe at 143: outside the box, inside the shadow.
  bg_before <- plain[1, 143, 143]
  bg_after <- shadowed[1, 143, 143]
  expect_equal(bg_before, 255L)
  expect_lt(bg_after, 255L)
})

test_that("effects are opt-in: no blur and no shadow renders unchanged", {
  expect_identical(
    render_md5(boxed()),
    render_md5(boxed(blur = 0, shadow = NULL))
  )
})

test_that("SVG emits native filter primitives rather than rasterising", {
  svg <- vl_scene_svg(boxed(blur = 3))
  expect_match(svg, "feGaussianBlur")
  svg2 <- vl_scene_svg(boxed(shadow = vl_shadow()))
  expect_match(svg2, "feDropShadow")
})

test_that("PDF reports the effect it cannot honour", {
  vl_clear_render_cache()
  expect_warning(render_file(boxed(blur = 3), "pdf"), "blur/shadow")
})

test_that("vl_shadow validates its arguments", {
  expect_error(vl_shadow(blur = -1), "non-negative")
  expect_error(vl_shadow(dx = c(1, 2)), "single number")
  expect_error(
    vl_scene_raster(
      vl_scene(1, 1) |> vl_push(vl_viewport(shadow = "black")) |> vl_pop()
    ),
    "vl_shadow"
  )
})

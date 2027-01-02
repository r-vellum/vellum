test_that("scene dimensions follow size and dpi", {
  s <- vl_scene(width = 2, height = 1, dpi = 100)
  expect_equal(scene_dim(s), c(200L, 100L))
})

test_that("background colour fills the page", {
  s <- vl_scene(width = 1, height = 1, dpi = 50, bg = "white")
  expect_equal(px(s, 0, 0), c(255L, 255L, 255L, 255L))
  expect_equal(px(s, 25, 25), c(255L, 255L, 255L, 255L))

  s2 <- vl_scene(width = 1, height = 1, dpi = 50, bg = "red")
  expect_equal(px(s2, 25, 25), c(255L, 0L, 0L, 255L))
})

test_that("primitives accumulate in the scene", {
  s0 <- vl_scene(width = 1, height = 1, dpi = 50)
  expect_equal(scene_len(s0), 0L)
  s <- s0 |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue"))) |>
    vl_draw(vl_circle_grob(gp = vl_gpar(fill = "green")))
  expect_equal(scene_len(s), 2L)
})

test_that("a filled rect paints the centre and leaves the corner as background", {
  s <- white_scene() |>
    # centred rect covering the middle half of the page
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  expect_equal(px(s, 50, 50), c(255L, 0L, 0L, 255L)) # centre: red
  expect_equal(px(s, 5, 5), c(255L, 255L, 255L, 255L)) # corner: white
})

test_that("native coordinates map through the viewport scale", {
  s <- white_scene() |>
    vl_push(vl_viewport(xscale = c(0, 10), yscale = c(0, 10))) |>
    # a rect centred at native (5, 5) spanning 4 native units = middle 40%
    vl_draw(vl_rect_grob(
      x = vl_unit(5, "native"),
      y = vl_unit(5, "native"),
      width = vl_unit(4, "native"),
      height = vl_unit(4, "native"),
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  expect_equal(px(s, 50, 50), c(0L, 0L, 255L, 255L)) # native (5,5) -> centre
  expect_equal(px(s, 10, 10), c(255L, 255L, 255L, 255L)) # outside the rect
})

test_that("y axis points up (R convention), not down", {
  s <- white_scene() |>
    # small rect near the TOP of the page (npc y = 0.9)
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.9,
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  # top of the image (small device y) should be red; bottom should be white
  expect_equal(px(s, 50, 10)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 50, 90)[1:3], c(255L, 255L, 255L))
})

test_that("alpha is applied to fills", {
  s <- vl_scene(width = 1, height = 1, dpi = 50, bg = "white") |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "black", col = NA, alpha = 0.5)))
  p <- px(s, 25, 25)
  # 50% black composited over opaque white -> opaque mid-grey
  expect_equal(p[4], 255L)
  expect_true(all(abs(p[1:3] - 127L) <= 2L))
})

test_that("vl_render() writes a PNG file", {
  s <- vl_scene(width = 1, height = 1, dpi = 50, bg = "white") |>
    vl_draw(vl_circle_grob(gp = vl_gpar(fill = "steelblue")))
  path <- render_file(s, "png")
  expect_true(file.exists(path))
  expect_gt(file.size(path), 0)
  # PNG magic bytes
  expect_equal(readBin(path, "raw", 4), as.raw(c(0x89, 0x50, 0x4e, 0x47)))
})

# --- in-memory output and vl_render(scale=) --------------------------

test_that("vl_scene_png()/vl_scene_pdf() return the same bytes as writing a file", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_circle_grob(gp = vl_gpar(fill = "steelblue")))
  for (ext in c("png", "pdf")) {
    vl_clear_render_cache()
    f <- render_file(s, ext)
    bytes <- if (ext == "png") vl_scene_png(s) else vl_scene_pdf(s)
    expect_identical(bytes, readBin(f, "raw", file.size(f)), label = ext)
  }
})

test_that("vl_scene_png()/vl_scene_pdf() return well-formed documents", {
  s <- vl_scene(1, 1, dpi = 72) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red")))
  png <- vl_scene_png(s)
  expect_true(is.raw(png))
  expect_identical(rawToChar(png[2:4]), "PNG")
  pdf <- vl_scene_pdf(s)
  expect_true(is.raw(pdf))
  expect_identical(rawToChar(pdf[1:5]), "%PDF-")
})

test_that("vl_render(scale=) multiplies device pixels but not physical size", {
  s <- vl_scene(4, 3, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = vl_unit(2, "in"),
      height = vl_unit(1, "in"),
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  blue_frac <- function(scale) {
    vl_clear_render_cache()
    i <- png::readPNG(render_file(s, "png", scale = scale))
    list(dim = dim(i)[1:2], frac = mean(i[,, 1] < 0.5 & i[,, 3] > 0.5))
  }
  skip_if_not_installed("png")
  a <- blue_frac(1)
  b <- blue_frac(2)
  expect_identical(b$dim, a$dim * 2L)
  # A 2x1in rect on a 4x3in page is exactly one sixth of the area, at any scale.
  expect_equal(a$frac, 1 / 6, tolerance = 1e-6)
  expect_equal(b$frac, 1 / 6, tolerance = 1e-6)
})

test_that("scale = 1 is the default and changes nothing", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_circle_grob(gp = vl_gpar(fill = "grey")))
  expect_identical(vl_scene_png(s), vl_scene_png(s, scale = 1))
})

test_that("an invalid scale is rejected", {
  s <- vl_scene(1, 1)
  f <- withr::local_tempfile(fileext = ".png")
  expect_error(vl_render(s, f, scale = 0), "scale")
  expect_error(vl_render(s, f, scale = -2), "scale")
  expect_error(vl_render(s, f, scale = c(1, 2)), "scale")
  expect_error(vl_render(s, f, scale = NA), "scale")
})

# Probe a compiled S7 scene at the pixel level (px() lives in helper-probe.R).

test_that("a filled rect renders via the S7 API", {
  s <- white_scene() |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 5, 5)[1:3], c(255L, 255L, 255L))
})

test_that("vectorised circle_grob draws N circles", {
  s <- vl_scene(width = 2, height = 1, dpi = 100, bg = "white") |>
    vl_draw(vl_circle_grob(
      x = c(0.25, 0.75),
      y = 0.5,
      r = vl_unit(6, "mm"),
      gp = vl_gpar(fill = "darkgreen", col = NA)
    ))
  # both centres (device x 50 and 150) are green
  expect_equal(px(s, 50, 50)[1:3], c(0L, 100L, 0L))
  expect_equal(px(s, 150, 50)[1:3], c(0L, 100L, 0L))
})

test_that("grid_layout places a cell viewport", {
  s <- white_scene() |>
    vl_push(vl_viewport(
      layout = vl_grid_layout(
        widths = vl_unit(c(1, 1), "null"),
        heights = vl_unit(c(1, 1), "null")
      )
    )) |>
    vl_push(vl_viewport(row = 2, col = 2)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  expect_equal(px(s, 75, 75)[1:3], c(255L, 0L, 0L)) # bottom-right cell
  expect_equal(px(s, 25, 25)[1:3], c(255L, 255L, 255L))
})

test_that("vl_gpar inherits from an enclosing viewport", {
  s <- white_scene() |>
    vl_push(vl_viewport(gp = vl_gpar(fill = "red"))) |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(col = NA)
    )) # fill NULL -> inherit red
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L))
})

test_that("vl_describe() sets the SVG id prefix with id_prefix", {
  s <- vl_scene(2, 2) |> vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red")))
  svg <- vl_scene_svg(vl_describe(
    s,
    title = "T",
    desc = "D",
    id_prefix = "fig1"
  ))
  expect_match(svg, 'aria-labelledby="fig1-t fig1-d"', fixed = TRUE)
  expect_match(svg, '<title id="fig1-t">T</title>', fixed = TRUE)
  # Without one, the prefix comes from the content and is stable.
  plain <- vl_describe(s, title = "T")
  expect_identical(vl_scene_svg(plain), vl_scene_svg(plain))
  expect_no_match(vl_scene_svg(plain), "fig1", fixed = TRUE)
  # Describing a rendered scene again with a new prefix renders the new one.
  expect_match(
    vl_scene_svg(vl_describe(plain, title = "T", id_prefix = "fig2")),
    'aria-labelledby="fig2-t"',
    fixed = TRUE
  )
})

test_that("an id_prefix that is not a valid id start is rejected", {
  s <- vl_scene(1, 1)
  for (bad in list("", "a b", "1abc", "fig.1", c("a", "b"), 1, NA_character_)) {
    expect_error(vl_describe(s, id_prefix = bad), "id_prefix")
    expect_error(vl_scene(1, 1, id_prefix = bad), "id_prefix")
  }
  expect_no_error(vl_describe(s, id_prefix = "_fig-1"))
})

test_that("vl_describe() keeps the fields it is not given", {
  s <- vl_scene(2, 2, title = "Keep", desc = "Also kept") |>
    vl_describe(id_prefix = "fig1")
  expect_identical(s@title, "Keep")
  expect_identical(s@desc, "Also kept")
  expect_match(vl_scene_svg(s), '<title id="fig1-t">Keep</title>', fixed = TRUE)
  s <- vl_describe(s, title = "New")
  expect_identical(s@a11y_prefix, "fig1")
  expect_identical(s@desc, "Also kept")
  # NULL removes a field.
  expect_null(vl_describe(s, desc = NULL)@desc)
})

test_that("vl_scene() sets the SVG id prefix with id_prefix", {
  s <- vl_scene(2, 2, title = "T", id_prefix = "fig1")
  expect_match(vl_scene_svg(s), 'aria-labelledby="fig1-t"', fixed = TRUE)
  expect_identical(
    vl_scene_svg(s),
    vl_scene_svg(vl_scene(2, 2) |> vl_describe(title = "T", id_prefix = "fig1"))
  )
})

test_that("vl_push() refuses anything that is not a viewport", {
  s <- vl_scene(2, 2)
  expect_error(vl_push(s, "foo"), "`vp`\\s+must\\s+be\\s+a\\s+viewport")
  expect_error(vl_push(s, vl_rect_grob()), "`vp`")
})

test_that("the builders refuse anything that is not a scene", {
  msg <- "`scene`\\s+must\\s+be\\s+a\\s+scene"
  expect_error(vl_draw(list(), vl_rect_grob()), msg)
  expect_error(vl_push(1, vl_viewport()), msg)
  expect_error(vl_pop("x"), msg)
})

test_that("the builders coerce an object with an as_vellum_scene() method", {
  g <- grid::rectGrob(gp = grid::gpar(fill = "red"))
  s <- vl_draw(g, vl_rect_grob())
  expect_true(S7::S7_inherits(s, vellum_scene))
  expect_true(S7::S7_inherits(vl_pop(g), vellum_scene))
})

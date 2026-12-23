# grobwidth / grobheight units (grob sizing). Extents resolve eagerly to mm.

mm <- function(u) vctrs::field(u, "value")
code <- function(u) vctrs::field(u, "unit")

test_that("grobwidth/grobheight resolve to an mm unit", {
  u <- vl_grob_width(vl_text_grob("hi"))
  expect_true(vl_is_unit(u))
  expect_equal(code(u), 2L) # mm
})

test_that("grobwidth of text matches strwidth of its label", {
  g <- vl_grob_width(vl_text_grob("Wide label", gp = vl_gpar(fontsize = 20)))
  s <- vl_unit(1, "strwidth", data = list(label = "Wide label", fontsize = 20))
  expect_equal(mm(g), mm(s), tolerance = 1e-6)
})

test_that("text extent scales with font size", {
  big <- mm(vl_grob_width(vl_text_grob("Label", gp = vl_gpar(fontsize = 20))))
  small <- mm(vl_grob_width(vl_text_grob("Label", gp = vl_gpar(fontsize = 10))))
  expect_gt(big, small)
  expect_gt(
    mm(vl_grob_height(vl_text_grob("Ag", gp = vl_gpar(fontsize = 20)))),
    0
  )
})

test_that("an absolute-sized grob measures (device-independently) to its size", {
  r <- vl_rect_grob(width = vl_unit(20, "mm"), height = vl_unit(8, "mm"))
  expect_true(abs(mm(vl_grob_width(r)) - 20) < 2) # ~20mm (AA edge tolerance)
  expect_true(abs(mm(vl_grob_height(r)) - 8) < 2) # ~8mm
})

test_that("mult scales the measured extent", {
  r <- vl_rect_grob(width = vl_unit(20, "mm"))
  expect_equal(
    mm(vl_grob_width(r, mult = 2)),
    mm(vl_grob_width(r)) * 2,
    tolerance = 1e-9
  )
})

test_that("the generic vl_unit() form works, with a grob or list(grob=)", {
  r <- vl_rect_grob(width = vl_unit(20, "mm"))
  expect_equal(
    mm(vl_unit(1, "grobwidth", data = r)),
    mm(vl_grob_width(r)),
    tolerance = 1e-9
  )
  expect_equal(
    mm(vl_unit(1, "grobwidth", data = list(grob = r))),
    mm(vl_grob_width(r)),
    tolerance = 1e-9
  )
})

test_that("grobwidth without a grob errors clearly", {
  expect_error(vl_unit(1, "grobwidth", data = list(label = "x")), "need a grob")
  expect_error(vl_unit(1, "grobwidth"), "need a grob")
})

test_that("a viewport sized by grobwidth holds a box matching the label", {
  lab <- vl_text_grob("MMMM", gp = vl_gpar(fontsize = 30))
  s <- white_scene(4, 2) |>
    vl_push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = vl_grob_width(lab),
      height = vl_grob_height(lab)
    )) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA))) |>
    vl_pop()
  # the red box is centred; its half-width in px ~ grobwidth/2 mm * dpi/25.4
  half_w <- mm(vl_grob_width(lab)) / 2 / 25.4 * 100
  expect_equal(px(s, 200, 100)[1:3], c(255L, 0L, 0L)) # centre: in the box
  expect_equal(px(s, round(200 + half_w + 8), 100)[1:3], c(255L, 255L, 255L)) # past the box edge
})

test_that("text extent is rotation-aware (90 degrees swaps width and height)", {
  g <- vl_text_grob("Wide label", gp = vl_gpar(fontsize = 20))
  g90 <- vl_text_grob("Wide label", rot = 90, gp = vl_gpar(fontsize = 20))
  w0 <- mm(vl_grob_width(g))
  h0 <- mm(vl_grob_height(g))
  expect_equal(mm(vl_grob_width(g90)), h0, tolerance = 1e-6) # rotated width = upright height
  expect_equal(mm(vl_grob_height(g90)), w0, tolerance = 1e-6) # rotated height = upright width
})

test_that("a 45-degree label has a larger bounding box than upright", {
  g <- vl_text_grob("Wide label", gp = vl_gpar(fontsize = 20))
  g45 <- vl_text_grob("Wide label", rot = 45, gp = vl_gpar(fontsize = 20))
  expect_gt(mm(vl_grob_height(g45)), mm(vl_grob_height(g))) # slanted text is taller
})

test_that("a width-constrained text grob measures its wrapped height, not one line", {
  # `vl_grob_height()` honours the wrapping `width`. Without it, a track sized by it
  # would reserve a single line for text that draws as several, and the wrapped
  # label would overrun whatever sits above it.
  long <- paste(rep("word", 40), collapse = " ")
  g0 <- vl_text_grob(long, gp = vl_gpar(fontsize = 10))
  gw <- vl_text_grob(
    long,
    width = vl_unit(60, "mm"),
    gp = vl_gpar(fontsize = 10)
  )
  # wrapping to 60 mm makes the box that wide and stacks many lines
  expect_equal(mm(vl_grob_width(gw)), 60, tolerance = 1e-6)
  expect_gt(mm(vl_grob_height(gw)), 4 * mm(vl_grob_height(g0))) # several lines tall
})

test_that("auto-fit shrinks a text grob to its box, and the extent reflects it", {
  long <- paste(rep("word", 40), collapse = " ")
  big <- vl_text_grob(
    long,
    width = vl_unit(60, "mm"),
    gp = vl_gpar(fontsize = 10)
  )
  fit <- vl_text_grob(
    long,
    width = vl_unit(60, "mm"),
    height = vl_unit(10, "mm"),
    fit = TRUE,
    gp = vl_gpar(fontsize = 10)
  )
  # fitting into a 10 mm box shrinks the font, so the measured block is shorter
  # and fits the height it was given
  expect_lt(mm(vl_grob_height(fit)), mm(vl_grob_height(big)))
  expect_lte(mm(vl_grob_height(fit)), 10 + 1e-6)
})

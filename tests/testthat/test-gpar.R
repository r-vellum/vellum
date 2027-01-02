test_that("vl_gpar() with no arguments is the empty gpar, shared between calls", {
  a <- vl_gpar()
  expect_identical(a, vl_gpar(col = NULL, fill = NULL, fontsize = NULL))
  expect_identical(S7::props(a), S7::props(vl_gpar(lwd = NULL)))
  expect_true(all(vapply(S7::props(a), is.null, logical(1))))
  # setting a property on one copy leaves the next default untouched
  a@col <- "red"
  b <- vl_gpar()
  expect_null(b@col)
  expect_identical(vl_rect_grob()@gp, b)
  expect_identical(vl_viewport()@gp, b)
})

test_that("vl_gpar() refuses a bad value for every field, naming the field", {
  bad <- list(
    lineend = "foo",
    linejoin = "foo",
    lty = "foo",
    antialias = "yes",
    crisp = NA,
    cex = "a",
    alpha = "a",
    dash_phase = "a",
    linemitre = "a",
    features = 1,
    fontfamily = 1,
    halo_width = "a"
  )
  for (f in names(bad)) {
    call <- as.call(c(quote(vl_gpar), bad[f]))
    err <- expect_error(eval(call), class = "rlang_error")
    expect_match(conditionMessage(err), paste0("`", f, "`"), label = f)
    expect_match(deparse(conditionCall(err))[1], "^vl_gpar\\(", label = f)
  }
})

test_that("vl_gpar() range errors are cli errors naming the field", {
  expect_error(
    vl_gpar(alpha = 2),
    "`alpha`\\s+must\\s+lie",
    class = "rlang_error"
  )
  expect_error(vl_gpar(cex = -1), "`cex`\\s+must\\s+lie", class = "rlang_error")
  expect_error(
    vl_gpar(halo_width = -1),
    "`halo_width`\\s+must\\s+lie",
    class = "rlang_error"
  )
  expect_error(vl_gpar(linemitre = 0.5), "`linemitre`\\s+must\\s+lie")
})

test_that("vl_gpar() refuses a line type code that is not a whole number >= 0", {
  expect_error(vl_gpar(lty = 2.5), "`lty`")
  expect_error(vl_gpar(lty = -1), "`lty`")
  expect_error(vl_gpar(lty = Inf), "`lty`")
  expect_error(vl_gpar(lty = list("dashed", 7.5)), "`lty`")
})

test_that("a line type code above 6 cycles back through 1 to 6, as in grid", {
  line <- function(lty) {
    vl_scene(2, 1, dpi = 50) |>
      vl_draw(vl_lines_grob(
        c(0.1, 0.9),
        c(0.5, 0.5),
        gp = vl_gpar(col = "black", lwd = 4, lty = lty)
      )) |>
      vl_scene_svg()
  }
  expect_identical(line(8), line(2))
  expect_identical(line(7), line(1))
  expect_identical(line(12), line(6))
  expect_no_error(vl_gpar(lty = list("dashed", 99)))
})

test_that("vl_gpar() keeps accepting every documented value", {
  expect_no_error(vl_gpar(lty = 0))
  expect_no_error(vl_gpar(lty = 6L))
  expect_no_error(vl_gpar(lty = "44"))
  expect_no_error(vl_gpar(lty = c(2, 1)))
  expect_no_error(vl_gpar(lty = c("dashed", "dotted")))
  expect_no_error(vl_gpar(lty = list("dashed", c(2, 1))))
  expect_no_error(vl_gpar(lineend = "butt", linejoin = "miter"))
  expect_no_error(vl_gpar(lineend = 1L, linejoin = 2L))
  expect_no_error(vl_gpar(alpha = c(0, 0.5, NA), lwd = NA))
  expect_no_error(vl_gpar(alpha = NA))
  expect_no_error(vl_gpar(antialias = FALSE, crisp = TRUE))
  expect_no_error(vl_gpar(features = c(tnum = 1, liga = 0)))
  expect_no_error(vl_gpar(dash_phase = -1.5, linemitre = 1, cex = 0))
  expect_no_error(vl_gpar(fontfamily = c("serif", NA)))
})

test_that("a gpar changed after construction is checked as the constructor checks it", {
  gp <- vl_gpar()
  expect_error(gp@alpha <- 2, "`alpha`\\s+must\\s+lie\\s+in\\s+\\[0,\\s+1\\]")
  expect_error(gp@linemitre <- 0, "`linemitre`\\s+must\\s+lie")
  bad <- list(
    lineend = "foo",
    linejoin = "foo",
    lty = "foo",
    antialias = "yes",
    crisp = NA,
    cex = "a",
    dash_phase = "a",
    features = 1,
    fontfamily = 1,
    col = "notacolour",
    fontface = "bogus",
    fontsize = -1
  )
  for (f in names(bad)) {
    err <- expect_error(S7::prop(gp, f) <- bad[[f]], class = "rlang_error")
    expect_match(conditionMessage(err), paste0("`", f, "`"), label = f)
  }
  gp@lineend <- "butt"
  expect_identical(gp@lineend, "butt")
})

test_that("an all-NA value inherits, as NULL does", {
  for (f in c(
    "lwd",
    "alpha",
    "cex",
    "halo_width",
    "linemitre",
    "dash_phase",
    "fontfamily"
  )) {
    expect_no_error(do.call(vl_gpar, stats::setNames(list(NA), f)))
  }
  text <- function(gp) {
    vl_scene(2, 1, dpi = 50) |>
      vl_draw(vl_text_grob("Hi", gp = gp)) |>
      vl_scene_svg()
  }
  expect_identical(
    text(vl_gpar(cex = NA, fontsize = 20)),
    text(vl_gpar(fontsize = 20))
  )
  expect_identical(
    vl_gpar(cex = NA, fontsize = 20) |> .gp_fontsize(),
    20
  )
})

test_that("vl_gpar() keeps the vectors and NA elements it rendered before", {
  expect_no_error(vl_gpar(linemitre = c(2, 3)))
  expect_no_error(vl_gpar(dash_phase = c(1, NA)))
  expect_no_error(vl_gpar(cex = c(1, NA)))
  expect_no_error(vl_gpar(halo_width = c(1, NA)))
  expect_no_error(vl_gpar(lty = NA))
})

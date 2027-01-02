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
  expect_error(vl_gpar(linemitre = 0.5), "`linemitre`\\s+must\\s+be\\s+>=")
})

test_that("vl_gpar() refuses a line type code outside 0 to 6", {
  expect_error(vl_gpar(lty = 99), "`lty`")
  expect_error(vl_gpar(lty = 2.5), "`lty`")
  expect_error(vl_gpar(lty = -1), "`lty`")
  expect_error(vl_gpar(lty = list("dashed", 7)), "`lty`")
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

test_that("a gpar changed after construction is refused in cli wording", {
  gp <- vl_gpar()
  expect_error(gp@alpha <- 2, "`alpha`\\s+must\\s+lie\\s+in\\s+\\[0,\\s+1\\]")
  expect_error(gp@linemitre <- 0, "`linemitre`\\s+must\\s+be\\s+at\\s+least")
})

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

test_that("every S7 property default is a scalar, an empty vector or a quoted call", {
  # S7 warns at class definition about any other default, and will refuse it
  ns <- asNamespace("vellum")
  classes <- Filter(
    function(x) inherits(x, "S7_class"),
    mget(ls(ns, all.names = TRUE), envir = ns)
  )
  expect_gt(length(classes), 10L)
  bad <- character()
  for (nm in names(classes)) {
    for (p in names(classes[[nm]]@properties)) {
      d <- classes[[nm]]@properties[[p]]$default
      if (!(is.null(d) || is.language(d) || length(d) <= 1L)) {
        bad <- c(bad, paste0(nm, "@", p))
      }
    }
  }
  expect_identical(bad, character())
})

test_that("the quoted defaults give the values they always gave", {
  dflt <- function(cls, p) eval(cls@properties[[p]]$default)
  expect_identical(dflt(vellum:::class_viewport, "xscale"), c(0, 1))
  expect_identical(dflt(vellum:::class_viewport, "yscale"), c(0, 1))
  expect_identical(vl_viewport()@xscale, c(0, 1))
  expect_identical(dflt(vellum:::grob_text, "just"), c("centre", "centre"))
  expect_identical(dflt(vellum:::grob_textpath, "just"), c("centre", "centre"))
})

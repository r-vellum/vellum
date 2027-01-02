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

test_that("double keys are written without an exponent or float noise", {
  g <- vl_points_grob(
    c(0.2, 0.5, 0.8),
    0.5,
    key = c(1e5, 100001, 0.1 + 0.2)
  )
  want <- c("100000", "100001", "0.3")
  expect_identical(g@keys, want)
  sc <- vl_scene(2, 2, dpi = 50) |> vl_draw(g)
  svg <- vl_scene_svg(sc)
  keys <- regmatches(svg, gregexpr('data-key="[^"]*"', svg))[[1]]
  expect_identical(unique(keys), sprintf('data-key="%s"', want))
  expect_identical(vl_scene_model(sc)$elements$key, want)
  expect_identical(
    vellum:::.key_text(c(-0, NA, NaN, 2^40, 2^53)),
    c("0", NA, "NaN", "1099511627776", "9007199254740992")
  )
  # 16-digit whole keys stay distinct
  expect_identical(
    vellum:::.key_text(c(1234567890123456, 1234567890123457)),
    c("1234567890123456", "1234567890123457")
  )
})

test_that("a double key set by editing a node is written like a constructed one", {
  sc <- vl_scene(2, 2, dpi = 50) |>
    vl_draw(vl_points_grob(0.5, 0.5, name = "p")) |>
    vl_edit_node("p", keys = 1e5)
  svg <- vl_scene_svg(sc)
  expect_match(svg, 'data-key="100000"', fixed = TRUE)
  expect_false(grepl("1e+05", svg, fixed = TRUE))
  expect_identical(vl_scene_model(sc)$elements$key, "100000")
})

test_that("a grob or viewport gp must be a vl_gpar()", {
  expect_error(vl_rect_grob(gp = list()), "vl_gpar")
  expect_error(vl_viewport(gp = list()), "vl_gpar")
  g <- vl_rect_grob()
  expect_error(g@gp <- "red", "vl_gpar")
})

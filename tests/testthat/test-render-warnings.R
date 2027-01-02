# Render warnings (a font family that is not installed) show once per render,
# cache hits included, and once per session outside a render.

# The messages of the warnings `expr` raises, muffled.
warnings_of <- function(expr) {
  msgs <- character()
  withCallingHandlers(
    expr,
    warning = function(w) {
      msgs <<- c(msgs, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  msgs
}

missing_font_scene <- function(family, n = 2) {
  vl_scene(3, 1, bg = "white") |>
    vl_draw(vl_text_grob(
      as.character(seq_len(n)),
      x = seq(0.1, 0.9, length.out = n),
      gp = vl_gpar(fontfamily = family)
    ))
}

test_that("each render of a scene in a missing font warns once, cache hits included", {
  s <- missing_font_scene("VellumNoSuchFamilyRepeat")
  for (ext in c(".png", ".png", ".svg")) {
    w <- warnings_of(vl_render(s, withr::local_tempfile(fileext = ext)))
    expect_length(w, 1L)
    expect_match(w, "VellumNoSuchFamilyRepeat.*not installed")
  }
  expect_length(warnings_of(vl_scene_svg(s)), 1L)
  expect_length(warnings_of(vl_scene_png(s)), 1L)
  expect_length(warnings_of(vl_scene_raster(s)), 1L)
  expect_length(warnings_of(vl_pdf_pages(list(s, s))), 1L)
  withr::local_options(vellum.cache = FALSE)
  expect_length(
    warnings_of(vl_render(s, withr::local_tempfile(fileext = ".png"))),
    1L
  )
})

test_that("queries on a rendered scene do not repeat its warnings", {
  s <- missing_font_scene("VellumNoSuchFamilyQuery")
  expect_length(
    warnings_of(vl_render(s, withr::local_tempfile(fileext = ".png"))),
    1L
  )
  expect_no_warning(vl_hit_test(s, 0.5, 0.5))
  expect_no_warning(vl_nearest(s, 0.5, 0.5))
  expect_no_warning(vl_scene_model(s))
  expect_no_warning(vl_strwidth("x", fontfamily = "VellumNoSuchFamilyQuery"))
})

test_that("a render that looks up a missing font many times warns once", {
  s <- missing_font_scene("VellumNoSuchFamilyMany", n = 40)
  w <- warnings_of(vl_render(s, withr::local_tempfile(fileext = ".png")))
  expect_length(w, 1L)
})

test_that("outside a render a missing font warns once per session", {
  fam <- "VellumNoSuchFamilyMeasure"
  expect_warning(
    vl_strwidth("a", fontfamily = fam),
    class = "vellum_font_missing"
  )
  expect_no_warning(vl_strwidth("b", fontfamily = fam))
  # a render still shows it
  expect_length(
    warnings_of(vl_render(
      missing_font_scene(fam),
      withr::local_tempfile(fileext = ".png")
    )),
    1L
  )
})

test_that("vl_render_scope() makes the work around a render part of it", {
  fam <- "VellumNoSuchFamilyScope"
  s <- missing_font_scene(fam)
  path <- withr::local_tempfile(fileext = ".png")
  for (i in 1:2) {
    w <- warnings_of(vl_render_scope({
      vl_strwidth("measured first", fontfamily = fam)
      vl_render(s, path)
    }))
    expect_length(w, 1L)
  }
  # the warning keeps its class
  expect_warning(
    vl_render_scope(vl_render(s, path)),
    class = "vellum_font_missing"
  )
  # it returns the value of its code, and an error still shows the warnings
  # raised before it
  expect_identical(vl_render_scope(1 + 1), 2)
  expect_visible(vl_render_scope(1 + 1))
  expect_invisible(vl_render_scope(invisible(2)))
  expect_invisible(suppressWarnings(vl_render(s, path)))
  expect_invisible(vl_render_scope(vl_render_scope(invisible(2))))
  w <- character()
  expect_error(
    withCallingHandlers(
      vl_render_scope({
        vl_render(s, path)
        stop("after the render")
      }),
      warning = function(cnd) {
        w <<- c(w, conditionMessage(cnd))
        invokeRestart("muffleWarning")
      }
    ),
    "after the render"
  )
  expect_length(w, 1L)
})

test_that("a missing math glyph warns once per render", {
  s <- vl_scene(2, 1) |> vl_draw(vl_text_grob(vl_tex("a\u65e5")))
  path <- withr::local_tempfile(fileext = ".png")
  for (i in 1:2) {
    w <- warnings_of(vl_render(s, path))
    expect_length(grep("no glyph", w), 1L)
  }
})

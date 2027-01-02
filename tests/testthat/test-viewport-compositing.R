# vl_viewport(blend=): group blend modes. The viewport's contents composite as one
# isolated layer, blended against the backdrop below.

test_that("group blend 'multiply' composites against the backdrop", {
  # yellow (255,255,0) * cyan (0,255,255) = green (0,255,0)
  s <- white_scene(1, 1, dpi = 50) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "yellow", col = NA))) |>
    vl_push(vl_viewport(blend = "multiply")) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "cyan", col = NA))) |>
    vl_pop()
  expect_equal(vl_scene_raster(s)[1:3, 25, 25], c(0L, 255L, 0L))
})

test_that("default (normal) blend just draws the top layer over the backdrop", {
  s <- white_scene(1, 1, dpi = 50) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "yellow", col = NA))) |>
    vl_push(vl_viewport()) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "cyan", col = NA))) |>
    vl_pop()
  expect_equal(vl_scene_raster(s)[1:3, 25, 25], c(0L, 255L, 255L)) # cyan on top
})

test_that("blend is validated", {
  expect_error(vl_viewport(blend = "bogus"), "must be one of")
})

test_that("SVG emits mix-blend-mode for a blended group", {
  s <- white_scene(1, 1, dpi = 50) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "yellow", col = NA))) |>
    vl_push(vl_viewport(blend = "screen")) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "cyan", col = NA))) |>
    vl_pop()
  svg <- svg_text(s)
  expect_match(svg, "mix-blend-mode:screen", fixed = TRUE)
})

test_that("PDF applies the blend mode (rasterized check)", {
  skip_if(unname(Sys.which("pdftoppm")) == "", "pdftoppm not available")
  skip_if_not_installed("png")
  s <- white_scene(1, 1, dpi = 72) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "yellow", col = NA))) |>
    vl_push(vl_viewport(blend = "multiply")) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "cyan", col = NA))) |>
    vl_pop()
  f <- render_file(s, "pdf")
  stem <- withr::local_tempfile()
  system2("pdftoppm", c("-png", "-r", "72", shQuote(f), shQuote(stem)))
  out <- paste0(stem, "-1.png")
  skip_if(!file.exists(out), "pdftoppm produced no output")
  a <- png::readPNG(out)
  expect_lt(a[10, 10, 1], 0.1) # low red
  expect_gt(a[10, 10, 2], 0.9) # high green  (yellow * cyan = green)
  expect_lt(a[10, 10, 3], 0.1) # low blue
})

# PDF rasterised by pdftoppm next to the PNG backend, at the same size.
pdf_vs_png <- function(s) {
  f <- withr::local_tempfile(fileext = ".pdf", .local_envir = parent.frame())
  vl_render(s, f)
  stem <- withr::local_tempfile(.local_envir = parent.frame())
  system2("pdftoppm", c("-png", "-r", "72", shQuote(f), shQuote(stem)))
  out <- paste0(stem, "-1.png")
  if (!file.exists(out)) {
    return(NULL)
  }
  list(pdf = png::readPNG(out), png = png::readPNG(vl_scene_png(s)))
}

test_that("PDF blends a group as a unit: overlapping marks inside composite first", {
  skip_if(unname(Sys.which("pdftoppm")) == "", "pdftoppm not available")
  skip_if_not_installed("png")
  # two overlapping squares in one multiply group over grey: where they
  # overlap the later one covers the earlier (normal, inside the group), and
  # only that result multiplies with the grey
  s <- white_scene(1, 1, dpi = 72) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey50", col = NA))) |>
    vl_push(vl_viewport(blend = "multiply")) |>
    vl_draw(vl_rect_grob(
      0.35,
      0.5,
      0.5,
      0.5,
      gp = vl_gpar(fill = "#ff8080", col = NA)
    )) |>
    vl_draw(vl_rect_grob(
      0.65,
      0.5,
      0.5,
      0.5,
      gp = vl_gpar(fill = "#80c0ff", col = NA)
    )) |>
    vl_pop()
  r <- pdf_vs_png(s)
  skip_if(is.null(r), "pdftoppm produced no output")
  centre_rgb <- function(a) a[36, 36, 1:3] # the middle: inside both squares
  expect_equal(centre_rgb(r$pdf), centre_rgb(r$png), tolerance = 0.03)
  # grey x the blue square, not grey x red x blue
  expect_gt(centre_rgb(r$pdf)[3], 0.4)
})

test_that("PDF nests blend groups as PNG does", {
  skip_if(unname(Sys.which("pdftoppm")) == "", "pdftoppm not available")
  skip_if_not_installed("png")
  # a multiply group inside a screen group: its yellow multiplies with the
  # screen group's own (transparent) backdrop, not with the page's grey
  s <- white_scene(1, 1, dpi = 72) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey50", col = NA))) |>
    vl_push(vl_viewport(blend = "screen")) |>
    vl_draw(vl_rect_grob(
      0.25,
      0.5,
      0.5,
      1,
      gp = vl_gpar(fill = "darkred", col = NA)
    )) |>
    vl_push(vl_viewport(blend = "multiply")) |>
    vl_draw(vl_rect_grob(
      0.75,
      0.5,
      0.5,
      1,
      gp = vl_gpar(fill = "yellow", col = NA)
    )) |>
    vl_pop() |>
    vl_pop()
  r <- pdf_vs_png(s)
  skip_if(is.null(r), "pdftoppm produced no output")
  yellow_rgb <- function(a) a[36, 60, 1:3] # inside the yellow, outside the dark red
  expect_equal(yellow_rgb(r$pdf), yellow_rgb(r$png), tolerance = 0.03)
})

# vl_viewport(alpha=): group opacity. The subtree composites as one isolated layer,
# so overlaps do NOT accumulate (unlike per-element vl_gpar(alpha=)).

test_that("group alpha fades the whole layer and overlaps do not compound", {
  s <- white_scene(2, 2) |>
    vl_push(vl_viewport(alpha = 0.5)) |>
    vl_draw(vl_rect_grob(
      x = 0.45,
      width = 0.4,
      height = 0.8,
      gp = vl_gpar(fill = "black", col = NA)
    )) |>
    vl_draw(vl_rect_grob(
      x = 0.55,
      width = 0.4,
      height = 0.8,
      gp = vl_gpar(fill = "black", col = NA)
    )) |>
    vl_pop()
  red <- vl_scene_raster(s)[1, , ]
  single <- red[60, 100] # only one rect here
  overlap <- red[100, 100] # both rects overlap here
  expect_lt(abs(single - 127), 12) # ~50% of black over white
  expect_lt(abs(overlap - single), 3) # group composited once -> no double-darkening
})

test_that("per-element alpha DOES compound on overlap (contrast with group alpha)", {
  # Same geometry, opacity via vl_gpar instead of the viewport: the overlap is darker.
  s <- white_scene(2, 2) |>
    vl_draw(vl_rect_grob(
      x = 0.45,
      width = 0.4,
      height = 0.8,
      gp = vl_gpar(fill = "black", col = NA, alpha = 0.5)
    )) |>
    vl_draw(vl_rect_grob(
      x = 0.55,
      width = 0.4,
      height = 0.8,
      gp = vl_gpar(fill = "black", col = NA, alpha = 0.5)
    ))
  red <- vl_scene_raster(s)[1, , ]
  expect_lt(red[100, 100], red[60, 100] - 20) # overlap noticeably darker than single
})

test_that("alpha is validated", {
  expect_error(vl_viewport(alpha = 1.5), "alpha")
  expect_error(vl_viewport(alpha = c(0.2, 0.3)), "alpha")
})

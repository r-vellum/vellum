test_that("vl_render() writes a valid PDF", {
  s <- vl_scene(2, 1, dpi = 100) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA))) |>
    vl_draw(vl_text_grob("hello"))
  f <- render_file(s, "pdf")
  bytes <- readBin(f, "raw", file.size(f))
  expect_equal(rawToChar(bytes[1:5]), "%PDF-")
  expect_gt(length(bytes), 500)
})

test_that("PDF clipping and nested viewports render without error", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_push(vl_viewport(
      width = 0.5,
      height = 0.5,
      clip = TRUE,
      xscale = c(0, 10),
      yscale = c(0, 10)
    )) |>
    vl_draw(vl_circle_grob(
      vl_unit(5, "native"),
      vl_unit(5, "native"),
      r = 0.9,
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  expect_pdf_renders(s)
})

test_that("PDF soft masks clip content (rasterized check)", {
  skip_if(unname(Sys.which("pdftoppm")) == "", "pdftoppm not available")
  skip_if_not_installed("png")
  # Orange page rect masked to a centred r=0.4npc circle over a black background.
  s <- vl_scene(2, 2, dpi = 90, bg = "black") |>
    vl_push(vl_viewport(
      mask = vl_as_mask(vl_circle_grob(
        r = 0.4,
        gp = vl_gpar(fill = "white", col = NA)
      ))
    )) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "orange", col = NA))) |>
    vl_pop()
  f <- render_file(s, "pdf")

  stem <- withr::local_tempfile()
  system2("pdftoppm", c("-png", "-r", "90", shQuote(f), shQuote(stem)))
  png <- paste0(stem, "-1.png")
  skip_if(!file.exists(png), "pdftoppm produced no output")
  img <- png::readPNG(png) # h x w x 3, 0..1
  h <- dim(img)[1]
  w <- dim(img)[2]
  corner <- img[3, 3, 1:3]
  centre <- img[round(h / 2), round(w / 2), 1:3]
  expect_lt(max(corner), 0.1) # masked-out corner is (near) black
  expect_gt(centre[1], 0.8) # centre is orange: high red...
  expect_lt(centre[3], 0.2) # ...low blue
  # the lit area approximates the mask circle: pi * 0.4^2 ~= 0.50 of the page
  lit <- mean(img[,, 1] > 0.5)
  expect_gt(lit, 0.4)
  expect_lt(lit, 0.6)
})

test_that("PDF text is embedded and selectable", {
  skip_if(unname(Sys.which("pdftotext")) == "", "pdftotext not available")
  s <- vl_scene(3, 1, dpi = 100) |>
    vl_draw(vl_text_grob(
      "VellumPDF",
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 24)
    ))
  f <- render_file(s, "pdf")
  txt <- paste(
    system2("pdftotext", c(shQuote(f), "-"), stdout = TRUE),
    collapse = " "
  )
  expect_match(txt, "VellumPDF")
})

test_that("PDF text of a right-to-left label extracts in logical order", {
  skip_if(unname(Sys.which("pdftotext")) == "", "pdftotext not available")
  hebrew <- "\u05e9\u05dc\u05d5\u05dd"
  # without a font covering Hebrew, the label is drawn with missing glyphs
  skip_if(
    any(textshaping::shape_text(hebrew)$shape$index == 0),
    "no font with Hebrew glyphs"
  )
  extract <- function(label) {
    s <- vl_scene(3, 1, dpi = 100) |>
      vl_draw(vl_text_grob(label, gp = vl_gpar(fontsize = 24)))
    txt <- system2(
      "pdftotext",
      c(shQuote(render_file(s, "pdf")), "-"),
      stdout = TRUE
    )
    txt <- enc2utf8(paste(txt, collapse = " "))
    # drop the directional marks poppler wraps right-to-left runs in
    trimws(gsub("[\u200e\u200f\u202a-\u202e\f]", "", txt, perl = TRUE))
  }
  expect_identical(extract(hebrew), hebrew)
  expect_identical(extract(paste(hebrew, hebrew)), paste(hebrew, hebrew))
  # left-to-right text keeps its per-glyph mapping
  expect_identical(extract("hello world"), "hello world")
})

# A missing marker size or radius must not reach krilla as a NaN scale: krilla
# panics, and the panic unwinds through a destructor that asserts, aborting the
# whole R process. Missing elements are skipped, as in the PNG backend, so the
# page equals one drawn without them. The renders
# run in a child process (`run_vellum_child()`), so a crash fails this
# test instead of killing the test run.
test_that("PDF skips markers and circles with a missing size", {
  res <- run_vellum_child(c(
    "scene <- function(size, r) {",
    "  x <- vl_unit(seq(0.2, 0.8, length.out = length(size)), 'npc')",
    "  gp <- vl_gpar(fill = 'red', col = 'black')",
    "  vl_scene(2, 2, dpi = 72) |>",
    "    vl_draw(vl_points_grob(x, vl_unit(0.6, 'npc'), size = vl_unit(size, 'mm'), gp = gp)) |>",
    "    vl_draw(vl_points_grob(x, vl_unit(0.4, 'npc'), size = vl_unit(size, 'mm'),",
    "      shape = 'square', gp = gp)) |>",
    "    vl_draw(vl_circle_grob(vl_unit(seq(0.2, 0.8, length.out = length(r)), 'npc'),",
    "      vl_unit(0.2, 'npc'), r = r, gp = vl_gpar(fill = 'blue', col = 'black')))",
    "}",
    "bytes <- function(s) {",
    "  f <- tempfile(fileext = '.pdf')",
    "  vl_render(s, f)",
    "  readBin(f, 'raw', file.size(f))",
    "}",
    "ok <- bytes(scene(c(2, 3), c(0.05, 0.1)))",
    "for (bad in c(NA, NaN, Inf)) {",
    "  cat(identical(bytes(scene(c(2, bad, 3), c(0.05, bad, 0.1))), ok), '\\n')",
    "}"
  ))
  expect_identical(res$status, 0L)
  expect_identical(trimws(tail(res$output, 3)), rep("TRUE", 3))
})

test_that("a krilla failure is an R error, not a crash", {
  # At 36 dpi the page scale enlarges a box near the float limit past it
  # inside krilla; the walk skips it, so the page renders.
  res <- run_vellum_child(c(
    "s <- vl_scene(3, 3, dpi = 36) |>",
    "  vl_draw(vl_rect_grob(x = vl_unit(3.3e38, 'pt'), width = vl_unit(3.3e38, 'pt'),",
    "    gp = vl_gpar(fill = 'red')))",
    "f <- tempfile(fileext = '.pdf')",
    "vl_render(s, f)",
    "cat(rawToChar(readBin(f, 'raw', 5)), '\\n')"
  ))
  expect_identical(res$status, 0L)
  expect_identical(trimws(tail(res$output, 1)), "%PDF-")
})

test_that("geometry and hit testing leave out the discs that are not drawn", {
  s <- vl_scene(2, 2) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.6),
      c(0.5, 0.5),
      size = vl_unit(c(2, NA), "mm"),
      key = c("a", "b")
    )) |>
    vl_draw(vl_circle_grob(c(0.3, 0.6), 0.2, r = c(0.1, NA), key = c("c", "d")))
  expect_setequal(vl_element_geometry(s)$key, c("a", "c"))
  # nothing is drawn where the missing point would be
  expect_null(vl_hit_test(s, 0.6, 0.5))
  expect_false(is.null(vl_hit_test(s, 0.3, 0.5)))
})

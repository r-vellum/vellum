# Render helpers. `svg_lines()` and `svg_text()` give the SVG a scene renders
# to through `render()` and a file, as lines or as one string joined by
# `collapse`.
svg_lines <- function(scene) {
  f <- withr::local_tempfile(fileext = ".svg")
  render(scene, f)
  readLines(f, warn = FALSE)
}

svg_text <- function(scene, collapse = "") {
  paste(svg_lines(scene), collapse = collapse)
}

# Render `scene` to a PDF file, which must start with the PDF header.
expect_pdf_renders <- function(scene) {
  f <- withr::local_tempfile(fileext = ".pdf")
  expect_no_error(render(scene, f))
  expect_equal(rawToChar(readBin(f, "raw", 5)), "%PDF-")
}

# Render `scene` to a PNG, an SVG and a PDF file; each must be non-empty.
expect_renders_everywhere <- function(scene) {
  for (ext in c("png", "svg", "pdf")) {
    f <- withr::local_tempfile(fileext = paste0(".", ext))
    render(scene, f)
    expect_gt(file.size(f), 0)
  }
}

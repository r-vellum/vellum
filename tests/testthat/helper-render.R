# Render helpers.

# Render `scene` through `vl_render()` to a temporary `.ext` file and return its
# path. The file lives until the calling test (or function) exits.
render_file <- function(scene, ext, ..., .env = parent.frame()) {
  f <- withr::local_tempfile(fileext = paste0(".", ext), .local_envir = .env)
  vl_render(scene, f, ...)
  f
}

# The SVG a scene renders to through `vl_render(scene, file, ...)`, as lines or as
# one string joined by `collapse`.
svg_lines <- function(scene, ...) {
  readLines(render_file(scene, "svg", ...), warn = FALSE)
}

svg_text <- function(scene, collapse = "", ...) {
  paste(svg_lines(scene, ...), collapse = collapse)
}

# Render `scene` to a PDF file, which must start with the PDF header.
expect_pdf_renders <- function(scene) {
  f <- withr::local_tempfile(fileext = ".pdf")
  expect_no_error(vl_render(scene, f))
  expect_equal(rawToChar(readBin(f, "raw", 5)), "%PDF-")
}

# Render `scene` to a PNG, an SVG and a PDF file; each must be non-empty.
expect_renders_everywhere <- function(scene) {
  for (ext in c("png", "svg", "pdf")) {
    expect_gt(file.size(render_file(scene, ext)), 0)
  }
}

# The md5 of the `.ext` file `scene` renders to from a cold render cache, for
# byte-identity checks.
render_md5 <- function(scene, ext = "png", ...) {
  vl_clear_render_cache()
  tools::md5sum(render_file(scene, ext, ...))[[1]]
}

# The decompressed content streams of the PDF at `path`, joined by newlines.
# Streams that do not decompress (or, with `text_only`, are not valid UTF-8
# text, such as embedded font programs) are dropped.
pdf_content <- function(path, text_only = FALSE) {
  r <- readBin(path, "raw", file.size(path))
  ends <- grepRaw("endstream", r, fixed = TRUE, all = TRUE)
  starts <- setdiff(grepRaw("stream", r, fixed = TRUE, all = TRUE), ends + 3L)
  txt <- vapply(
    starts,
    function(s) {
      b <- s + 6L
      if (r[b] == as.raw(13L)) {
        b <- b + 1L
      }
      if (r[b] == as.raw(10L)) {
        b <- b + 1L
      }
      e <- ends[ends > b][1] - 1L
      tryCatch(
        rawToChar(memDecompress(r[b:e], "gzip")),
        error = function(e) NA_character_
      )
    },
    character(1)
  )
  keep <- !is.na(txt)
  if (text_only) {
    keep <- keep & validUTF8(txt)
  }
  paste(txt[keep], collapse = "\n")
}

# Draw `scene` with `vl_display()` into a fresh `grDevices::png(f, ...)` device
# and return the PNG's path; the file lives until the caller exits.
display_png <- function(scene, ..., .env = parent.frame()) {
  f <- withr::local_tempfile(fileext = ".png", .local_envir = .env)
  grDevices::png(f, ...)
  on.exit(grDevices::dev.off())
  vl_display(scene)
  f
}

# Render an animation with `vl_render_animation()` to a temporary `.ext` file
# and return its path; the file lives until the caller exits.
animation_file <- function(
  keys,
  seg,
  frac,
  format = "svg",
  ...,
  ext = format,
  .env = parent.frame()
) {
  f <- withr::local_tempfile(fileext = paste0(".", ext), .local_envir = .env)
  vl_render_animation(keys, seg, frac, f, format = format, ...)
  f
}

# The first slide's XML of the PowerPoint file `scene` renders to, as one string.
pptx_slide <- function(scene) {
  f <- render_file(scene, "pptx")
  paste(readLines(unz(f, "ppt/slides/slide1.xml"), warn = FALSE), collapse = "")
}

# The `pHYs` chunk of a PNG (a path or raw bytes): `c(x, y, unit)` in pixels per
# unit (unit 1 = metre), or NULL when the file has none.
png_phys <- function(png) {
  bytes <- if (is.raw(png)) png else readBin(png, "raw", file.size(png))
  u32 <- function(at) sum(as.numeric(bytes[at:(at + 3L)]) * 256^(3:0))
  at <- 9L # past the signature
  while (at + 8L <= length(bytes)) {
    len <- u32(at)
    type <- rawToChar(bytes[(at + 4L):(at + 7L)])
    if (identical(type, "pHYs")) {
      return(c(u32(at + 8L), u32(at + 12L), as.integer(bytes[at + 16L])))
    }
    at <- at + 12L + len
  }
  NULL
}

# The tags of a little-endian TIFF's first IFD (raw bytes `b`): a data frame
# of `tag` and `value`, the value field read as a 32-bit integer (a single
# SHORT sits in its low bytes).
tiff_tags <- function(b) {
  u16 <- function(at) sum(as.integer(b[at:(at + 1L)]) * 256^(0:1))
  u32 <- function(at) sum(as.numeric(b[at:(at + 3L)]) * 256^(0:3))
  ifd <- u32(5) + 1
  e <- ifd + 2 + 12 * (seq_len(u16(ifd)) - 1L)
  data.frame(
    tag = vapply(e, u16, numeric(1)),
    value = vapply(e + 8, u32, numeric(1))
  )
}

# A TIFF's XResolution, in dots per inch.
tiff_dpi <- function(b) {
  u32 <- function(at) sum(as.numeric(b[at:(at + 3L)]) * 256^(0:3))
  tags <- tiff_tags(b)
  at <- tags$value[tags$tag == 282] + 1
  u32(at) / u32(at + 4)
}

# A JPEG's JFIF density unit and X density, and its frame's width and height
# (raw bytes `b`): `c(unit, density, width, height)`.
jpeg_info <- function(b) {
  u16 <- function(at) sum(as.integer(b[at:(at + 1L)]) * 256^(1:0))
  stopifnot(identical(rawToChar(b[7:10]), "JFIF"))
  # walk the marker segments to the baseline frame header (SOF0)
  at <- 3L
  while (b[at + 1L] != as.raw(0xC0)) {
    at <- at + 2L + u16(at + 2L)
  }
  c(as.integer(b[14]), u16(15), u16(at + 7L), u16(at + 5L))
}

# vl_tex(): math labels typeset by the native engine over the font's MATH table
#, drawn and measured through the same rich-label plumbing as vl_md().

test_that("vl_tex() builds a tex label; vectors give a list", {
  lab <- vl_tex("E = mc^2")
  expect_s3_class(lab, "vellum::vellum_tex_label")
  expect_s3_class(lab, "vellum::vellum_label")
  expect_equal(lab@tex, "E = mc^2")
  expect_false(lab@display)
  expect_true(vl_tex("x", display = TRUE)@display)
  labs <- vl_tex(c("a", "b^2"))
  expect_length(labs, 2L)
  expect_s3_class(labs[[2]], "vellum::vellum_tex_label")
  expect_equal(vl_tex(character(0)), list())
  # The plain-text seam (alt text) sees the source.
  expect_equal(.text_labels(lab), "E = mc^2")
  expect_error(vl_tex("x", display = NA), "display")
})

test_that("parse errors name the problem and its position", {
  expect_error(vl_tex("a + \\foo"), class = "vellum_tex_error")
  expect_snapshot(error = TRUE, {
    vl_tex("a + \\foo + b")
    vl_tex("\\frac{a}")
    vl_tex("x^")
    vl_tex("\\left( x")
    vl_tex("{a")
  })
  # Errors carry the 1-based position.
  e <- tryCatch(vl_tex("ab}"), error = identity)
  expect_match(conditionMessage(e), "position 3")
})

test_that("the measured box is the drawn box and holds all the ink", {
  lab <- vl_tex("\\sum_{i=1}^n \\frac{x_i^2}{\\sqrt{y}}", display = TRUE)
  ext <- vl_strwidth(lab, fontsize = 20, units = "pt")
  g <- .label_compose(lab, "", "plain", 20, "black")
  expect_equal(ext, g$w)
  expect_equal(vl_strheight(lab, fontsize = 20, units = "pt"), g$h)
  # Draw it bottom-left justified at a known point: this tall formula
  # extends the strut both ways, so its box is its ink vertically.
  dpi <- 288
  s <- vl_scene(3, 2, dpi = dpi, bg = "white") |>
    vl_draw(vl_text_grob(
      lab,
      x = vl_unit(36, "pt"),
      y = vl_unit(36, "pt"),
      just = c(0, 0),
      gp = vl_gpar(fontsize = 20)
    ))
  b <- ink_box(s)
  px <- dpi / 72
  h_ink <- (b[["y1"]] - b[["y0"]] + 1) / px
  expect_lt(abs(h_ink - g$h), 1)
  expect_lt(abs((2 * 72 - 36) - (b[["y1"]] + 1) / px), 1)
  w_ink <- (b[["x1"]] - b[["x0"]] + 1) / px
  expect_lt(w_ink, g$w + 1)
  expect_gt(w_ink, g$w - 3)
  # grobwidth/grobheight agree with the composer (pt -> mm).
  gr <- vl_text_grob(lab, gp = vl_gpar(fontsize = 20))
  expect_equal(.grob_extent(gr), c(g$w, g$h) / 72 * 25.4)
})

test_that("ordinary tex labels share the baseline and box of plain/md labels", {
  comp <- function(l) .label_compose(l, "", "plain", 14, "black")
  ref <- comp(vl_md("a"))
  for (l in list(vl_tex("a"), vl_tex("b"), vl_tex("x+1"))) {
    g <- comp(l)
    expect_equal(g$h, ref$h)
    expect_equal(g$baseline, ref$gy[1])
  }
  # A descender keeps the height above the baseline. Whether it fits in the
  # strut depends on the text font: the math font's "y" reaches below Arial's
  # descent (the default font on Windows) but not Helvetica's, so the box
  # extends downward only as far as the ink reaches.
  f <- .math_font()
  ink <- rs_math_layout("y", f$path, f$index, 14, FALSE)
  g <- comp(vl_tex("y"))
  expect_equal(g$h - g$baseline, ref$h - ref$gy[1])
  expect_equal(g$baseline, max(ref$gy[1], ink$depth))
  # Ink taller than the strut extends the box upward only; the baseline
  # stays put.
  tall <- comp(vl_tex("\\frac{a}{b}", display = TRUE))
  expect_gt(tall$h, ref$h)
  # Drawn in a row under vjust 1 and vjust 0, the baselines line up: the
  # lowest ink row of "a", "b" (no descender) and md "a" coincide.
  for (vj in c(0, 1)) {
    bottoms <- vapply(
      list(vl_tex("a"), vl_tex("b"), vl_md("a"), vl_tex("x")),
      function(l) {
        s <- white_scene(1, 1, dpi = 200) |>
          vl_draw(vl_text_grob(
            l,
            y = 0.5,
            just = c(0.5, vj),
            gp = vl_gpar(fontsize = 40)
          ))
        ink_box(s)[["y1"]]
      },
      numeric(1)
    )
    expect_lte(max(bottoms) - min(bottoms), 2)
  }
})

# Rule paths in an SVG: straight-sided closed paths (glyph outlines of these
# formulas all have curves, and sit in <defs>). A filled rule carries its
# colour; a halo's stroked rule inherits the stroke of its halo group.
svg_rect_paths <- function(txt, stroke = FALSE) {
  pat <- if (stroke) {
    '<g fill="none" stroke=[^>]*>(<use [^>]*/>)*<path d="M[^"CQ]*Z"/>'
  } else {
    '<path d="M[^"CQ]*Z" fill="#'
  }
  lengths(regmatches(txt, gregexpr(pat, txt)))
}
one <- function(l, ...) {
  vl_scene(2, 1, dpi = 96) |>
    vl_draw(vl_text_grob(l, gp = vl_gpar(fontsize = 16, ...)))
}

test_that("tex labels render to png, svg and pdf, rules included", {
  s <- one(
    vl_tex("x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}", display = TRUE),
    col = "navy"
  )
  for (ext in c("png", "svg", "pdf")) {
    f <- expect_no_error(render_file(s, ext))
    expect_gt(file.size(f), 100)
  }
  # One rule per bar, in the SVG, in the label colour.
  expect_equal(svg_rect_paths(svg_text(one(vl_tex("\\frac{a}{b}")))), 1L)
  expect_equal(
    svg_rect_paths(svg_text(one(vl_tex("\\frac{a}{\\overline{b}}")))),
    2L
  )
  expect_equal(svg_rect_paths(svg_text(one(vl_tex("ab")))), 0L)
  expect_match(
    svg_text(one(vl_tex("\\frac{a}{b}"), col = "navy")),
    'Z" fill="#000080"'
  )
})

test_that("labels made only of rules draw in every backend", {
  # (\\frac{}{} has a zero-width bar, invisible in LaTeX too.)
  for (src in c(
    "\\overline{\\quad}",
    "\\underline{~}",
    "\\frac{\\quad}{\\quad}"
  )) {
    s <- one(vl_tex(src))
    # PNG: some ink.
    expect_true(any(vl_scene_raster(s)[1, , ] < 128), info = src)
    # SVG: the rule is there.
    expect_equal(svg_rect_paths(svg_text(s)), 1L, info = src)
    # PDF: the rule is drawn (rasterised when poppler is around; else the
    # file must at least differ from the same label without its rule).
    f <- render_file(s, "pdf")
    g <- render_file(one(vl_tex("\\quad")), "pdf")
    expect_false(
      identical(readBin(f, "raw", 1e6), readBin(g, "raw", 1e6)),
      info = src
    )
    if (nzchar(Sys.which("pdftoppm"))) {
      png <- withr::local_tempfile()
      system2("pdftoppm", c("-r", "72", "-png", "-singlefile", f, png))
      px <- png::readPNG(paste0(png, ".png"))
      expect_true(any(px[,, 1] < 0.5), info = src)
    }
  }
})

test_that("a fraction bar is drawn in the raster", {
  # \frac{}{} of two dots: the bar is the only wide, thin ink.
  s <- white_scene(1, 1, dpi = 200) |>
    vl_draw(vl_text_grob(
      vl_tex("\\frac{\\cdot}{\\cdot}"),
      gp = vl_gpar(fontsize = 60)
    ))
  r <- vl_scene_raster(s)
  ink <- r[1, , ] < 128
  widest <- max(colSums(ink)) # longest dark row
  expect_gt(widest, 30)
})

test_that("a rotated tex label rotates glyphs and rules together", {
  mk <- function(rot) {
    white_scene(1.5, 1.5, dpi = 150) |>
      vl_draw(vl_text_grob(
        vl_tex("\\frac{a}{b}"),
        rot = rot,
        gp = vl_gpar(fontsize = 48)
      ))
  }
  b0 <- ink_box(mk(0))
  b90 <- ink_box(mk(90))
  w0 <- b0[["x1"]] - b0[["x0"]]
  h0 <- b0[["y1"]] - b0[["y0"]]
  w90 <- b90[["x1"]] - b90[["x0"]]
  h90 <- b90[["y1"]] - b90[["y0"]]
  expect_lt(abs(w90 - h0), 3)
  expect_lt(abs(h90 - w0), 3)
  # The bar turns vertical: a long dark column exists.
  ink <- vl_scene_raster(mk(90))[1, , ] < 128
  expect_gt(max(rowSums(ink)), 0.6 * h90)
  # grobwidth/height of a rotated label swap too.
  g <- vl_text_grob(
    vl_tex("\\frac{a}{b}"),
    rot = 90,
    gp = vl_gpar(fontsize = 48)
  )
  e0 <- .grob_extent(vl_text_grob(
    vl_tex("\\frac{a}{b}"),
    gp = vl_gpar(fontsize = 48)
  ))
  expect_equal(.grob_extent(g), rev(e0))
})

test_that("a haloed tex label strokes its rules too", {
  s <- vl_scene(1.5, 1, dpi = 150, bg = "black") |>
    vl_draw(vl_text_grob(
      vl_tex("\\frac{\\cdot}{\\cdot}"),
      gp = vl_gpar(
        fontsize = 48,
        col = "black",
        halo_col = "white",
        halo_width = 1.5
      )
    ))
  # SVG: the bar is stroked in the halo colour under its fill.
  expect_equal(svg_rect_paths(svg_text(s), stroke = TRUE), 1L)
  # PNG: the white halo spans the bar's width, far wider than the two dots.
  r <- vl_scene_raster(s)
  white <- r[1, , ] > 200
  cols <- which(apply(white, 1, any))
  g <- .label_compose(
    vl_tex("\\frac{\\cdot}{\\cdot}"),
    "",
    "plain",
    48,
    "black"
  )
  bar_px <- g$rw * 150 / 72
  expect_gt(diff(range(cols)), bar_px)
  # PDF: the same, rasterised when poppler is around.
  f <- expect_no_error(render_file(s, "pdf"))
  if (nzchar(Sys.which("pdftoppm"))) {
    png <- withr::local_tempfile()
    system2("pdftoppm", c("-r", "150", "-png", "-singlefile", f, png))
    px <- png::readPNG(paste0(png, ".png"))
    wcols <- which(apply(px[,, 1] > 0.8, 2, any))
    expect_gt(diff(range(wcols)), bar_px)
  }
})

test_that("options(vellum.math_font) with a non-math font fails clearly", {
  withr::local_options(vellum.math_font = "Helvetica")
  .math_font_reset()
  s <- vl_scene(1, 1) |> vl_draw(vl_text_grob(vl_tex("x")))
  expect_error(
    render_file(s, "png"),
    class = "vellum_math_font_error"
  )
  expect_error(vl_strwidth(vl_tex("x")), "MATH table")
  # A file path that is not a font at all.
  bad <- withr::local_tempfile(fileext = ".otf")
  writeLines("not a font", bad)
  withr::local_options(vellum.math_font = bad)
  expect_error(vl_strwidth(vl_tex("x")), class = "vellum_math_font_error")
  # Something that looks like a path but isn't there.
  withr::local_options(vellum.math_font = "/no/such/font.otf")
  expect_error(
    vl_strwidth(vl_tex("x")),
    "doesn't exist",
    class = "vellum_math_font_error"
  )
  withr::local_options(vellum.math_font = "missing.ttf")
  expect_error(vl_strwidth(vl_tex("x")), "doesn't exist")
})

test_that("very deep nesting is a parse error, not a crash", {
  expect_error(
    vl_tex(paste0(strrep("{", 5000), "x", strrep("}", 5000))),
    class = "vellum_tex_error"
  )
  expect_error(vl_tex(strrep("{", 10000)), "nested too deeply")
  expect_error(
    vl_tex(paste0(strrep("x^{", 10000), "x", strrep("}", 10000))),
    "nested too deeply"
  )
  expect_s3_class(
    vl_tex(paste0(strrep("{", 50), "x", strrep("}", 50))),
    "vellum::vellum_tex_label"
  )
})

test_that("characters the math font lacks warn and still draw", {
  expect_warning(
    vl_strwidth(vl_tex("a\u65e5\\text{\u672c}")),
    class = "vellum_tex_missing_glyph"
  )
})

test_that("queries see the TeX source; the PDF keeps per-glyph text", {
  s <- vl_scene(2, 1) |> vl_draw(vl_text_grob(vl_tex("E = mc^2")))
  nodes <- as.data.frame(.scene_to_backend(s)$lint_table())
  expect_equal(nodes$label[nodes$kind == "text"], "E = mc^2")
})

test_that("options(vellum.math_font) accepts a math font file", {
  stix <- system.file("fonts", "STIXTwoMath-Regular.otf", package = "vellum")
  w0 <- vl_strwidth(vl_tex("x^2"), units = "pt")
  withr::local_options(vellum.math_font = stix)
  expect_equal(vl_strwidth(vl_tex("x^2"), units = "pt"), w0)
})

test_that("scenes with tex labels round-trip through the scene spec", {
  s <- vl_scene(2, 1) |>
    vl_draw(vl_text_grob(vl_tex("\\alpha^2", display = TRUE), x = 0.3)) |>
    vl_draw(vl_text_grob(vl_tex(c("a", "b_1")), x = c(0.6, 0.8), y = 0.5))
  spec <- vl_as_scene_spec(s)
  back <- vl_from_scene_spec(spec)
  expect_identical(vl_as_scene_spec(back), spec)
  expect_identical(svg_lines(s), svg_lines(back))
})

test_that("per-datum tex labels draw one formula per position", {
  s <- vl_scene(3, 1) |>
    vl_draw(vl_text_grob(
      vl_tex(c("x^2", "\\frac{1}{2}", "\\sqrt{3}")),
      x = c(0.2, 0.5, 0.8),
      y = 0.5,
      key = c("p", "q", "r")
    ))
  expect_no_error(vl_scene_raster(s))
  m <- vl_scene_model(s)$elements
  expect_setequal(m$key, c("p", "q", "r"))
  # Each keyed box is its own formula's extent: the fraction is tallest.
  expect_equal(m$key[which.max(m$h)], "q")
  expect_length(unique(round(m$w, 3)), 3L)
  # vl_text_grob() keeps a list of tex labels rather than coercing it to text.
  expect_type(vl_text_grob(vl_tex(c("a", "b")))@label, "list")
})

test_that("vl_md() labels are untouched by the generic composer", {
  lab <- vl_md("R^2^ = **0.9**")
  a <- .label_compose(lab, "", "plain", 12, "black")
  b <- .md_compose(lab, "", "plain", 12, "black")
  expect_identical(a[names(b)], b)
  expect_length(a$rx, 0L)
  expect_equal(a$text, lab@text)
})

test_that("the compressed math font decompresses to the committed font", {
  # A source tarball ships only the .xz, which tools/config.R unpacks at
  # install, while load_all() and the Rust tests read the committed .otf, so
  # the two copies must hold the same bytes.
  otf <- system.file("fonts", "STIXTwoMath-Regular.otf", package = "vellum")
  xz <- system.file("fonts", "STIXTwoMath-Regular.otf.xz", package = "vellum")
  skip_if(
    !nzchar(otf) || !nzchar(xz),
    "only one copy of the math font is present"
  )
  packed <- readBin(xz, "raw", file.size(xz))
  expect_identical(
    memDecompress(packed, type = "xz"),
    readBin(otf, "raw", file.size(otf))
  )
})

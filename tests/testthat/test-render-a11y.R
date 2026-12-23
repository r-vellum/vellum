# Accessibility: a scene title/description makes the SVG an accessible image
# (role="img" + <title>/<desc> + aria-labelledby). Additive — no title/desc
# leaves the output byte-identical.

test_that("a titled scene emits role=img + aria-labelledby + <title>/<desc>", {
  s <- vl_scene(
    2,
    2,
    bg = "white",
    title = "Two dots",
    desc = "Two red points."
  ) |>
    vl_draw(vl_points_grob(c(0.3, 0.7), 0.5, gp = vl_gpar(fill = "red")))
  svg <- vl_scene_svg(s)
  expect_match(svg, 'role="img"', fixed = TRUE)
  expect_match(svg, "aria-labelledby=")
  expect_match(svg, '<title id="vl[0-9a-f]{8}-t">Two dots</title>')
  expect_match(svg, '<desc id="vl[0-9a-f]{8}-d">Two red points.</desc>')
  # the aria-labelledby ids reference the emitted title + desc
  ids <- sub('.*aria-labelledby="([^"]*)".*', "\\1", svg)
  expect_length(strsplit(ids, " ")[[1]], 2L)
})

test_that("a scene with no title/desc emits no accessibility markup", {
  s <- vl_scene(2, 2, bg = "white") |>
    vl_draw(vl_points_grob(c(0.3, 0.7), 0.5, gp = vl_gpar(fill = "red")))
  svg <- vl_scene_svg(s)
  expect_no_match(svg, "role=", fixed = TRUE)
  expect_no_match(svg, "<title", fixed = TRUE)
  expect_no_match(svg, "<desc", fixed = TRUE)
  expect_no_match(svg, "aria-", fixed = TRUE)
})

test_that("desc-only or title-only still labels the image", {
  s <- vl_scene(2, 2) |>
    vl_draw(vl_points_grob(0.5, 0.5, gp = vl_gpar(fill = "red"))) |>
    vl_describe(desc = "A single red point.")
  svg <- vl_scene_svg(s)
  expect_match(svg, 'role="img"', fixed = TRUE)
  expect_match(svg, "<desc")
  expect_no_match(svg, "<title", fixed = TRUE)
})

test_that("title/desc are XML-escaped (no markup injection)", {
  s <- vl_scene(2, 2) |>
    vl_draw(vl_points_grob(0.5, 0.5, gp = vl_gpar(fill = "red"))) |>
    vl_describe(title = "a < b & c", desc = "x > y")
  svg <- vl_scene_svg(s)
  expect_match(svg, "a &lt; b &amp; c", fixed = TRUE)
  expect_match(svg, "x &gt; y", fixed = TRUE)
})

test_that("a described scene renders a tagged PDF (structure tree + Alt)", {
  has <- function(f, s) {
    length(grepRaw(
      charToRaw(s),
      readBin(f, "raw", file.info(f)$size),
      fixed = TRUE
    )) >
      0
  }
  f <- withr::local_tempfile(fileext = ".pdf")
  s <- vl_scene(
    2,
    2,
    bg = "white",
    title = "Dots",
    desc = "Two red points on white."
  ) |>
    vl_draw(vl_points_grob(c(0.3, 0.7), 0.5, gp = vl_gpar(fill = "red")))
  vl_render(s, f)
  expect_true(has(f, "StructTreeRoot")) # tagged (has a structure tree)
  expect_true(has(f, "MarkInfo"))
  expect_true(has(f, "Figure")) # the chart is a Figure
  expect_true(has(f, "Two red points on white.")) # the Alt text

  # an undescribed scene is an ordinary, untagged PDF
  f2 <- withr::local_tempfile(fileext = ".pdf")
  vl_render(
    vl_scene(2, 2, bg = "white") |>
      vl_draw(vl_points_grob(0.5, 0.5, gp = vl_gpar(fill = "red"))),
    f2
  )
  expect_false(has(f2, "StructTreeRoot"))
})

test_that("vl_describe() sets accessibility on an existing scene", {
  base <- vl_scene(2, 2) |>
    vl_draw(vl_points_grob(0.5, 0.5, gp = vl_gpar(fill = "red")))
  expect_no_match(vl_scene_svg(base), "role=", fixed = TRUE)
  labelled <- vl_describe(base, title = "T", desc = "D")
  expect_match(vl_scene_svg(labelled), 'role="img"', fixed = TRUE)
  # the drawn geometry is unchanged (a11y is additive metadata only)
  expect_equal(vl_scene_raster(base), vl_scene_raster(labelled))
})

# Tagged PDF output and reproducible font resolution.

# A PDF is binary, so search it as bytes. `rawToChar()` on a whole PDF fails on
# embedded nuls and on bytes that are invalid in the session locale -- searching
# the raw vector sidesteps both, and checks the file rather than checking that
# our own code ran.
has_bytes <- function(pdf, what) {
  length(grepRaw(what, pdf, fixed = TRUE, all = FALSE)) > 0L
}
# All `/Alt(...)` and `/T(...)` strings in a PDF, as text. Structure entries are
# not in compressed streams here, so a byte scan finds them.
pdf_labels <- function(pdf) {
  hits <- grepRaw("/Alt(", pdf, fixed = TRUE, all = TRUE)
  hits <- c(hits, grepRaw("/T(", pdf, fixed = TRUE, all = TRUE))
  vapply(
    hits,
    function(at) {
      tail <- pdf[at:min(length(pdf), at + 200L)]
      close <- grepRaw(")", tail, fixed = TRUE, all = FALSE)
      rawToChar(tail[seq_len(close)])
    },
    character(1)
  )
}

marked_scene <- function() {
  white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = "grey95"),
      role = "presentation",
      name = "panel"
    )) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.7),
      c(0.4, 0.6),
      name = "observations",
      role = "img"
    )) |>
    vl_draw(vl_text_grob(
      "Sales by region",
      y = 0.9,
      name = "Sales by region",
      role = "heading"
    ))
}

test_that("per-mark metadata produces a PDF structure tree", {
  pdf <- vl_scene_pdf(marked_scene())
  expect_true(has_bytes(pdf, "StructTreeRoot"))
  expect_true(has_bytes(pdf, "/Marked"))
  # The role mapping reached the file: a heading became H1, a mark a Figure.
  expect_true(has_bytes(pdf, "/Figure"))
  expect_true(has_bytes(pdf, "/H1"))
})

test_that("alt text comes from the mark's name", {
  expect_true(any(grepl(
    "observations",
    pdf_labels(vl_scene_pdf(marked_scene())),
    fixed = TRUE
  )))
})

test_that("vl_describe() supplies the figure's alt text", {
  s <- vl_describe(
    marked_scene(),
    title = "Regional sales",
    desc = "A scatter of sales by region."
  )
  expect_true(has_bytes(vl_scene_pdf(s), "A scatter of sales by region."))
})

test_that("a scene with no metadata is untagged and unchanged", {
  # The whole point of gating on metadata: an ordinary plot's PDF must be
  # byte-for-byte what it was before tagging existed.
  plain <- function() {
    white_scene(4, 3, dpi = 96) |>
      vl_draw(vl_points_grob(c(0.3, 0.7), c(0.4, 0.6))) |>
      vl_draw(vl_text_grob("hello", y = 0.9))
  }
  pdf <- vl_scene_pdf(plain())
  expect_false(has_bytes(pdf, "StructTreeRoot"))
  expect_identical(pdf, vl_scene_pdf(plain()))
})

test_that("a described but unmarked scene keeps the single-figure tagging", {
  # Per-mark tagging and the whole-content span are mutually exclusive (PDF
  # forbids nesting tagged spans), so this path must still work on its own.
  s <- vl_describe(
    white_scene(3, 2, dpi = 96) |> vl_draw(vl_points_grob(0.5, 0.5)),
    title = "One point",
    desc = "A single point."
  )
  pdf <- vl_scene_pdf(s)
  expect_true(has_bytes(pdf, "StructTreeRoot"))
  expect_true(has_bytes(pdf, "A single point."))
})

test_that("decorative marks are artifacts, not structure entries", {
  # A gridline announced by a screen reader is noise. `role = "presentation"`
  # must not contribute an /Alt.
  deco <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = "grey95"),
      role = "presentation",
      name = "background panel"
    )) |>
    vl_draw(vl_points_grob(0.5, 0.5, name = "the point", role = "img"))
  alts <- paste(pdf_labels(vl_scene_pdf(deco)), collapse = " ")
  expect_true(grepl("the point", alts, fixed = TRUE))
  expect_false(grepl("background panel", alts, fixed = TRUE))
})

test_that("an all-decorative described scene still gets its single figure", {
  # vellumplot#145: every mark is decorative (`role = "presentation"`) but
  # still carries a provenance `id`. If the per-mark path fired on those ids
  # alone it would suppress the whole-content span and, since decorative marks
  # are artifacts rather than structure entries, leave the scene with NO Figure
  # and no Alt at all. Decorative metadata must not
  # count as per-mark metadata: the page stays one Figure carrying the
  # description, with the marks as its (artifact) content.
  s <- vl_describe(
    white_scene(3, 2, dpi = 96) |>
      vl_draw(vl_points_grob(
        c(0.3, 0.7),
        c(0.5, 0.5),
        id = "layer-1-point",
        role = "presentation"
      )) |>
      vl_draw(vl_text_grob(
        "peak",
        y = 0.9,
        name = "repel:panel-1-1:2:0",
        role = "presentation"
      )),
    title = "One figure",
    desc = "A described chart."
  )
  pdf <- vl_scene_pdf(s)
  expect_true(has_bytes(pdf, "StructTreeRoot"))
  expect_true(has_bytes(pdf, "/Figure"))
  # The description is the figure's alt text ...
  expect_true(has_bytes(pdf, "A described chart."))
  # ... and no internal id / repel handle ever surfaces as an /Alt.
  alts <- paste(pdf_labels(pdf), collapse = " ")
  expect_false(grepl("layer-1-point", alts, fixed = TRUE))
  expect_false(grepl("repel:", alts, fixed = TRUE))
})

test_that("tagging does not disturb the rendered pixels", {
  # Structure is metadata. The raster of a marked scene must equal the raster of
  # the same scene without the marks.
  marked <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.7),
      c(0.5, 0.5),
      name = "pts",
      role = "img"
    ))
  bare <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_points_grob(c(0.3, 0.7), c(0.5, 0.5)))
  expect_identical(vl_scene_raster(marked), vl_scene_raster(bare))
  expect_identical(vl_scene_png(marked), vl_scene_png(bare))
})

test_that("many marks all reach the tree", {
  s <- white_scene(4, 3, dpi = 96)
  for (i in 1:8) {
    s <- vl_draw(
      s,
      vl_points_grob(i / 9, 0.5, name = paste0("mark_", i), role = "img")
    )
  }
  alts <- paste(pdf_labels(vl_scene_pdf(s)), collapse = " ")
  for (i in 1:8) {
    expect_true(grepl(paste0("mark_", i), alts, fixed = TRUE))
  }
})

test_that("SVG output keeps its metadata attributes alongside PDF tagging", {
  # `begin_node()` carries the whole `NodeMeta`, which both the SVG attributes
  # and the PDF structure tree are written from.
  svg <- vl_scene_svg(marked_scene())
  expect_true(grepl('data-vellum-name="observations"', svg, fixed = TRUE))
  expect_true(grepl('role="img"', svg, fixed = TRUE))
})

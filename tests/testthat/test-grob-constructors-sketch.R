# SK1-SK6: hand-drawn ("sketch") rendering. The generator lives in
# src/rust/src/sketch.rs; these tests exercise the R surface + wiring.

test_that("vl_sketch() validates its arguments", {
  expect_error(vl_sketch(roughness = -1), "roughness")
  expect_error(vl_sketch(fill_style = "scribble"))
  s <- vl_sketch()
  expect_s3_class(s, "vellum_sketch")
})

test_that("a sketched rect renders and differs from crisp", {
  mk <- function(sk) {
    white_scene() |>
      vl_draw(vl_rect_grob(
        width = 0.6,
        height = 0.6,
        gp = vl_gpar(fill = "steelblue", col = "black", lwd = 2),
        sketch = sk
      ))
  }
  crisp <- mk(NULL)
  drawn <- mk(vl_sketch(seed = 1))
  expect_gt(nonwhite(drawn, thresh = 255), 0)
  # the wobbly render differs from the crisp one
  expect_false(identical(vl_scene_raster(crisp), vl_scene_raster(drawn)))
})

test_that("NULL sketch is byte-identical to a plain grob", {
  a <- white_scene() |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey50")))
  b <- white_scene() |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey50"), sketch = NULL))
  expect_identical(vl_scene_raster(a), vl_scene_raster(b))
})

test_that("sketch is deterministic given a seed", {
  mk <- function() {
    white_scene() |>
      vl_draw(vl_circle_grob(
        r = 0.4,
        gp = vl_gpar(fill = "tomato", col = "black"),
        sketch = vl_sketch(seed = 42)
      ))
  }
  expect_identical(vl_scene_raster(mk()), vl_scene_raster(mk()))
})

test_that("different seeds give different output", {
  mk <- function(seed) {
    white_scene() |>
      vl_draw(vl_polygon_grob(
        c(0.2, 0.8, 0.5),
        c(0.2, 0.3, 0.9),
        gp = vl_gpar(fill = "gold", col = "black"),
        sketch = vl_sketch(seed = seed)
      ))
  }
  expect_false(identical(vl_scene_raster(mk(1)), vl_scene_raster(mk(2))))
})

test_that("all fill styles produce ink", {
  for (fs in c("solid", "hachure", "crosshatch", "zigzag", "dots")) {
    s <- white_scene() |>
      vl_draw(vl_rect_grob(
        width = 0.8,
        height = 0.8,
        gp = vl_gpar(fill = "steelblue", col = "black"),
        sketch = vl_sketch(fill_style = fs, seed = 3)
      ))
    expect_gt(nonwhite(s, thresh = 255), 50) # some fill work reached the canvas
  }
})

test_that("sketch works on every supported grob", {
  base <- function(g) {
    s <- white_scene() |> vl_draw(g)
    expect_gt(nonwhite(s, thresh = 255), 0)
  }
  base(vl_rect_grob(
    width = 0.6,
    height = 0.6,
    gp = vl_gpar(fill = "steelblue", col = "black"),
    sketch = vl_sketch(seed = 1)
  ))
  base(vl_circle_grob(
    r = 0.4,
    gp = vl_gpar(fill = "tomato", col = "black"),
    sketch = vl_sketch(seed = 1)
  ))
  base(vl_polygon_grob(
    c(0.2, 0.8, 0.5),
    c(0.2, 0.3, 0.9),
    gp = vl_gpar(fill = "gold", col = "black"),
    sketch = vl_sketch(seed = 1)
  ))
  base(vl_lines_grob(
    c(0.1, 0.5, 0.9),
    c(0.1, 0.8, 0.2),
    gp = vl_gpar(col = "seagreen", lwd = 2),
    sketch = vl_sketch(seed = 1)
  ))
  base(vl_path_grob(
    c(0.2, 0.8, 0.8, 0.2),
    c(0.2, 0.2, 0.8, 0.8),
    gp = vl_gpar(fill = "plum", col = "black"),
    sketch = vl_sketch(seed = 1)
  ))
  # SK7-SK10:
  base(vl_segments_grob(
    c(0.1, 0.2),
    c(0.1, 0.9),
    c(0.9, 0.8),
    c(0.9, 0.1),
    gp = vl_gpar(col = "grey30", lwd = 2),
    sketch = vl_sketch(seed = 1)
  ))
  base(vl_sector_grob(
    x = 0.5,
    y = 0.5,
    r0 = 0,
    r1 = 0.4,
    theta0 = 0,
    theta1 = 4,
    fill = "tomato",
    gp = vl_gpar(col = "black"),
    sketch = vl_sketch(seed = 1)
  ))
  base(vl_roundrect_grob(
    width = 0.6,
    height = 0.5,
    r = 0.1,
    gp = vl_gpar(fill = "mediumpurple", col = "black"),
    sketch = vl_sketch(seed = 1)
  ))
  for (shp in c("square", "triangle", "diamond", "plus", "cross")) {
    base(vl_points_grob(
      0.5,
      0.5,
      size = vl_unit(6, "mm"),
      shape = shp,
      gp = vl_gpar(fill = "seagreen", col = "black", lwd = 1.5),
      sketch = vl_sketch(seed = 1)
    ))
  }
})

test_that("sketched gridlines wobble (segments != crisp)", {
  mk <- function(sk) {
    white_scene() |>
      vl_draw(vl_segments_grob(
        x0 = rep(0.1, 3),
        y0 = c(0.2, 0.5, 0.8),
        x1 = rep(0.9, 3),
        y1 = c(0.2, 0.5, 0.8),
        gp = vl_gpar(col = "black", lwd = 2),
        sketch = sk
      ))
  }
  expect_false(identical(
    vl_scene_raster(mk(NULL)),
    vl_scene_raster(mk(vl_sketch(roughness = 2, seed = 1)))
  ))
})

test_that("sketch renders on all three backends", {
  scene <- white_scene(2, 2) |>
    vl_draw(vl_rect_grob(
      width = 0.6,
      height = 0.6,
      gp = vl_gpar(fill = "steelblue", col = "black"),
      sketch = vl_sketch(fill_style = "hachure", seed = 7)
    ))
  expect_renders_everywhere(scene)
})

test_that("a tiny hachure_gap is floored, not walked scanline-by-scanline", {
  # A caller-supplied hachure_gap is floored. Unclamped, the scanline loop would
  # run ~extent/gap times (millions of span allocations for gap = 1e-6).
  el <- system.time({
    s <- white_scene() |>
      vl_draw(vl_rect_grob(
        width = 0.8,
        height = 0.8,
        gp = vl_gpar(fill = "steelblue", col = "black"),
        sketch = vl_sketch(fill_style = "hachure", hachure_gap = 1e-6, seed = 1)
      ))
    r <- vl_scene_raster(s)
  })[["elapsed"]]
  expect_lt(el, 5)
  expect_gt(nonwhite(s, thresh = 255), 0) # the fill still renders
})

# Six vertical segments, red/thin on the left and blue/thick on the right, with
# a shared grey `gp` the per-element style must override.
sketched_styled_segments <- function(sk = vl_sketch(seed = 1)) {
  x <- seq(0.1, 0.9, length.out = 6)
  white_scene(4, 1) |>
    vl_draw(vl_segments_grob(
      x,
      0.2,
      x,
      0.8,
      col = rep(c("red", "blue"), each = 3),
      lwd = rep(c(1, 8), each = 3),
      gp = vl_gpar(col = "grey20", lwd = 4),
      sketch = sk
    ))
}

test_that("sketched segments keep their per-element colour and width in PNG", {
  r <- vl_scene_raster(sketched_styled_segments())
  # The raster is channel x column x row.
  half <- dim(r)[2] / 2
  left <- seq_len(half)
  right <- seq(half + 1, dim(r)[2])
  red <- r[1, , ] > 200 & r[2, , ] < 80 & r[3, , ] < 80
  blue <- r[3, , ] > 200 & r[1, , ] < 80 & r[2, , ] < 80
  ink <- r[1, , ] < 200 | r[3, , ] < 200

  expect_gt(sum(red[left, ]), 0)
  expect_equal(sum(red[right, ]), 0)
  expect_gt(sum(blue[right, ]), 0)
  expect_equal(sum(blue[left, ]), 0)
  # Width 8 against width 1: the right half carries several times the ink.
  expect_gt(sum(ink[right, ]), 3 * sum(ink[left, ]))
})

test_that("sketched segments keep their per-element colour and width in SVG", {
  svg <- svg_text(sketched_styled_segments())
  paths <- regmatches(svg, gregexpr("<path [^>]*>", svg))[[1]]
  strokes <- sub('.*stroke="([^"]+)".*', "\\1", paths)
  widths <- as.numeric(sub('.*stroke-width="([^"]+)".*', "\\1", paths))

  expect_setequal(unique(strokes), c("#ff0000", "#0000ff"))
  expect_true(all(widths[strokes == "#ff0000"] < widths[strokes == "#0000ff"]))
})

test_that("sketched and crisp segments take the same per-element styles", {
  styles <- function(sk) {
    svg <- svg_text(sketched_styled_segments(sk))
    paths <- regmatches(svg, gregexpr("<path [^>]*>", svg))[[1]]
    unique(sub('.*(stroke="[^"]+" stroke-width="[^"]+").*', "\\1", paths))
  }
  expect_setequal(styles(vl_sketch(seed = 1)), styles(NULL))
})

test_that("sketched segments keep their per-element colour and width in PDF and PowerPoint", {
  s <- sketched_styled_segments()
  pdf <- pdf_content(render_file(s, "pdf"))
  expect_match(pdf, "1 0 0 RG")
  expect_match(pdf, "0 0 1 RG")
  expect_no_match(pdf, "0.2 0.2 0.2 RG")

  slide <- pptx_slide(s)
  expect_match(slide, 'srgbClr val="FF0000"')
  expect_match(slide, 'srgbClr val="0000FF"')
  expect_no_match(slide, 'srgbClr val="333333"')
})

test_that("a sketched transparent segment still draws as a keyed hit target", {
  x <- seq(0.1, 0.9, length.out = 4)
  s <- white_scene(3, 1) |>
    vl_draw(vl_segments_grob(
      x,
      0.2,
      x,
      0.8,
      key = letters[1:4],
      gp = vl_gpar(col = "transparent", lwd = 3),
      sketch = vl_sketch(seed = 1)
    ))
  expect_equal(vl_scene_display_list(s)$n, 4)
  svg <- svg_text(s)
  keys <- regmatches(svg, gregexpr('data-key="[a-d]"', svg))[[1]]
  expect_setequal(unique(keys), sprintf('data-key="%s"', letters[1:4]))
})

test_that("a sketched segment with an NA per-element colour is dropped", {
  x <- seq(0.1, 0.9, length.out = 4)
  s <- white_scene(3, 1) |>
    vl_draw(vl_segments_grob(
      x,
      0.2,
      x,
      0.8,
      col = c("red", NA, "red", NA),
      key = letters[1:4],
      gp = vl_gpar(col = "black", lwd = 3),
      sketch = vl_sketch(seed = 1)
    ))
  svg <- svg_text(s)
  keys <- unique(regmatches(svg, gregexpr('data-key="[a-d]"', svg))[[1]])
  expect_setequal(keys, c('data-key="a"', 'data-key="c"'))
})

test_that("a sketched per-element lwd draws when the shared lwd is 0", {
  x <- seq(0.1, 0.9, length.out = 3)
  s <- white_scene(3, 1) |>
    vl_draw(vl_segments_grob(
      x,
      0.2,
      x,
      0.8,
      lwd = 3,
      gp = vl_gpar(col = "black", lwd = 0),
      sketch = vl_sketch(seed = 1)
    ))
  svg <- svg_text(s)
  paths <- regmatches(svg, gregexpr('<path [^>]*stroke="#000000"[^>]*>', svg))[[
    1
  ]]
  expect_gt(length(paths), 0)
})

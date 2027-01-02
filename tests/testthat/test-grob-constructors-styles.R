# Per-element `col`, `fill`, `lwd`, `lty` and `alpha` on the batched marks:
# vl_rect_grob(), vl_roundrect_grob(), vl_circle_grob(), vl_points_grob(), vl_hexagon_grob(),
# vl_sector_grob(), vl_segments_grob() and vl_loop_grob(); and per-label `col`,
# `alpha`, `fontsize`, `fontface` and `fontfamily` on vl_text_grob().

test_that("per-element fills paint overlapping circles in row order", {
  g <- vl_circle_grob(
    c(0.3, 0.6, 0.6),
    0.5,
    r = c(0.2, 0.2, 0.1),
    fill = c("red", "blue", "red"),
    gp = vl_gpar(col = NA)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), g)
  expect_length(.node_children(.materialize(s)), 1L)
  # the third (red) circle lies on the second (blue) one
  expect_equal(px(s, 60, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 66, 25)[1:3], c(0L, 0L, 255L))
  expect_equal(px(s, 30, 25)[1:3], c(255L, 0L, 0L))
})

test_that("rects and points take per-element fill and col", {
  r <- vl_rect_grob(
    c(0.25, 0.75),
    0.5,
    0.4,
    0.8,
    fill = c("red", "blue"),
    gp = vl_gpar(col = NA)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), r)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 25)[1:3], c(0L, 0L, 255L))
  p <- vl_points_grob(
    c(0.25, 0.75),
    0.5,
    size = 8,
    shape = "square",
    col = c("red", "blue"),
    fill = c("blue", "red"),
    gp = vl_gpar(lwd = 8)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), p)
  # each square's centre has its fill, its edge its col
  expect_equal(px(s, 25, 25)[1:3], c(0L, 0L, 255L))
  expect_equal(px(s, 75, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 25, 10)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 10)[1:3], c(0L, 0L, 255L))
})

test_that("a colour vector in gp is taken per element", {
  g <- vl_points_grob(
    c(0.25, 0.75),
    0.5,
    size = 6,
    gp = vl_gpar(fill = c("red", "blue"), col = NA)
  )
  expect_equal(g@efill, c("red", "blue"))
  expect_null(g@gp@fill)
  s <- vl_draw(white_scene(2, 1, dpi = 50), g)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 25)[1:3], c(0L, 0L, 255L))
  # segments take a gp col vector the same way
  g <- vl_segments_grob(
    0.1,
    c(0.3, 0.7),
    0.9,
    c(0.3, 0.7),
    gp = vl_gpar(col = c("red", "blue"), lwd = 6)
  )
  expect_equal(g@ecol, c("red", "blue"))
  s <- vl_draw(white_scene(1, 1, dpi = 50), g)
  expect_equal(px(s, 25, 35)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 25, 15)[1:3], c(0L, 0L, 255L))
})

test_that("one colour is stored in gp and draws as it always has", {
  a <- vl_circle_grob(c(0.3, 0.7), 0.5, 0.2, fill = "red", col = "black")
  b <- vl_circle_grob(
    c(0.3, 0.7),
    0.5,
    0.2,
    gp = vl_gpar(fill = "red", col = "black")
  )
  expect_null(a@efill)
  expect_null(a@ecol)
  expect_identical(a@gp, b@gp)
  expect_identical(
    vl_scene_svg(vl_draw(white_scene(), a)),
    vl_scene_svg(vl_draw(white_scene(), b))
  )
  # a gradient goes to gp too
  grad <- vl_linear_gradient(c("red", "blue"))
  r <- vl_rect_grob(fill = grad)
  expect_null(r@efill)
  expect_true(.is_paint(r@gp@fill))
})

test_that("gp alpha and a viewport's alpha fade per-element colours", {
  g <- vl_rect_grob(
    c(0.25, 0.75),
    0.5,
    0.4,
    0.8,
    fill = c("black", "black"),
    gp = vl_gpar(col = NA, alpha = 0.5)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), g)
  expect_lte(abs(px(s, 25, 25)[1] - 128L), 2L)
  s <- white_scene(2, 1, dpi = 50) |>
    vl_push(vl_viewport(gp = vl_gpar(alpha = 0.5))) |>
    vl_draw(g)
  expect_lte(abs(px(s, 25, 25)[1] - 191L), 2L)
})

test_that("an NA colour paints nothing for that element", {
  g <- vl_circle_grob(
    c(0.25, 0.75),
    0.5,
    0.2,
    fill = c("red", NA),
    gp = vl_gpar(col = NA)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), g)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 25)[1:3], c(255L, 255L, 255L))
})

test_that("per-element colours must have length 1 or one per element", {
  expect_snapshot(error = TRUE, {
    vl_rect_grob(c(0.2, 0.5, 0.8), 0.5, 0.1, 0.1, fill = c("red", "blue"))
    vl_points_grob(0.5, 0.5, col = "notacolour")
  })
})

test_that("a styled batch keeps each element's key and geometry", {
  g <- vl_points_grob(
    c(0.2, 0.5, 0.8),
    0.5,
    size = 3,
    fill = c("red", "blue", "red"),
    key = c("a", "b", "c")
  )
  s <- vl_draw(white_scene(3, 1, dpi = 50), g)
  # each recorded element is at its own place, under its own key
  geo <- vl_element_geometry(s)
  expect_equal(geo$key, c("a", "b", "c"))
  expect_equal(geo$x, c(30, 75, 120))
  svg <- vl_scene_svg(s)
  expect_match(svg, '<circle data-key="b"[^>]*fill="#0000ff"')
})

test_that("per-element colours draw alike on every backend", {
  set.seed(1)
  n <- 60
  g <- vl_points_grob(
    runif(n),
    runif(n),
    size = 3,
    shape = rep(c("circle", "square", "triangle"), length.out = n),
    fill = sample(c("red", "blue", "darkgreen"), n, TRUE),
    col = sample(c("black", "orange"), n, TRUE)
  )
  r <- vl_rect_grob(
    runif(10),
    runif(10),
    0.1,
    0.1,
    fill = sample(c("purple", "gold"), 10, TRUE),
    col = "black"
  )
  s <- vl_draw(vl_draw(white_scene(2, 2, dpi = 72), r), g)
  expect_backend_parity(s, dpi = 72, label = "per-element colours")
})

test_that("every batched mark takes width, line type and opacity per element", {
  # the right rect's thick black edge reaches its top, the left one has none
  r <- vl_rect_grob(
    c(0.25, 0.75),
    0.5,
    0.4,
    0.8,
    lwd = c(0, 20),
    gp = vl_gpar(fill = "red", col = "black")
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), r)
  expect_equal(px(s, 25, 9)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 9)[1:3], c(0L, 0L, 0L))
  # a half-transparent circle beside an opaque one
  c2 <- vl_circle_grob(
    c(0.25, 0.75),
    0.5,
    0.2,
    alpha = c(1, 0.5),
    gp = vl_gpar(fill = "blue", col = NA)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), c2)
  expect_equal(px(s, 25, 25)[1:3], c(0L, 0L, 255L))
  expect_lte(abs(px(s, 75, 25)[1] - 128L), 2L)
  # a blank line type strokes nothing
  sg <- vl_segments_grob(
    0.1,
    c(0.3, 0.7),
    0.9,
    c(0.3, 0.7),
    gp = vl_gpar(col = "black", lwd = 6, lty = c("solid", "blank"))
  )
  s <- vl_draw(white_scene(1, 1, dpi = 50), sg)
  expect_equal(px(s, 25, 35)[1:3], c(0L, 0L, 0L))
  expect_equal(px(s, 25, 15)[1:3], c(255L, 255L, 255L))
  # hexagons and sectors take a stroke per element along with their fill
  h <- vl_hexagon_grob(
    c(0.25, 0.75),
    0.5,
    size = 8,
    fill = c("red", "blue"),
    col = c("red", "black"),
    lwd = c(1, 30)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), h)
  # inside the right hexagon's edge lies its thick stroke
  expect_equal(px(s, 25, 15)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 15)[1:3], c(0L, 0L, 0L))
  sc <- vl_sector_grob(
    c(0.25, 0.75),
    0.5,
    0,
    0.4,
    fill = "red",
    alpha = c(1, 0.5),
    gp = vl_gpar(col = NA)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), sc)
  expect_equal(px(s, 30, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 80, 25)[1:3], c(255L, 127L, 127L), tolerance = 2)
  # loops and rounded rects too
  l <- vl_loop_grob(
    c(0.25, 0.75),
    0.5,
    size = 10,
    col = c("red", "blue"),
    lwd = 3
  )
  svg <- vl_scene_svg(vl_draw(white_scene(2, 1, dpi = 50), l))
  expect_match(svg, "#ff0000")
  expect_match(svg, "#0000ff")
  rr <- vl_roundrect_grob(
    c(0.25, 0.75),
    0.5,
    0.4,
    0.8,
    fill = c("red", "blue"),
    gp = vl_gpar(col = NA)
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), rr)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 25)[1:3], c(0L, 0L, 255L))
})

test_that("segments of one style draw as one path unless another style lies between", {
  paths <- function(s) {
    svg <- vl_scene_svg(s)
    lengths(regmatches(svg, gregexpr("<path", svg)))
  }
  # four apart segments in two alternating colours: one path per colour
  apart <- white_scene(2, 1) |>
    vl_draw(vl_segments_grob(
      c(0.1, 0.3, 0.5, 0.7),
      0.5,
      c(0.2, 0.4, 0.6, 0.8),
      0.5,
      col = c("red", "blue", "red", "blue"),
      gp = vl_gpar(lwd = 4)
    ))
  expect_equal(paths(apart), 2L)
  expect_equal(px(apart, 30, 50)[1:3], c(255L, 0L, 0L))
  expect_equal(px(apart, 70, 50)[1:3], c(0L, 0L, 255L))
  # a red segment crossing a blue one listed before it still paints over it
  crossed <- white_scene(1, 1) |>
    vl_draw(vl_segments_grob(
      c(0.1, 0.5, 0.1),
      c(0.2, 0.1, 0.5),
      c(0.2, 0.5, 0.9),
      c(0.2, 0.9, 0.5),
      col = c("red", "blue", "red"),
      gp = vl_gpar(lwd = 6)
    ))
  expect_equal(paths(crossed), 3L)
  expect_equal(px(crossed, 50, 50)[1:3], c(255L, 0L, 0L))
  # crossing translucent segments of one style are each stroked on their
  # own, as grid draws them: the crossing shows the colour twice
  crossing <- white_scene(1, 1) |>
    vl_draw(vl_segments_grob(
      c(0.1, 0.5),
      c(0.5, 0.1),
      c(0.9, 0.5),
      c(0.5, 0.9),
      alpha = c(0.5, 0.5),
      gp = vl_gpar(col = "black", lwd = 6)
    ))
  expect_equal(px(crossing, 50, 50)[1:3], c(64L, 64L, 64L), tolerance = 1)
  expect_equal(paths(crossing), 2L)
})

test_that("rounded rects with a style per element draw as one grob per style does", {
  x <- c(0.2, 0.4, 0.6, 0.8)
  styled <- white_scene(2, 1) |>
    vl_draw(vl_roundrect_grob(
      x,
      0.5,
      0.3,
      0.6,
      r = vl_unit(2, "mm"),
      alpha = c(0.3, 0.9, 0.3, 0.9),
      lty = c("solid", "dashed", "solid", "dashed"),
      gp = vl_gpar(fill = "steelblue", lwd = 2)
    ))
  split <- white_scene(2, 1)
  for (i in seq_along(x)) {
    split <- vl_draw(
      split,
      vl_roundrect_grob(
        x[i],
        0.5,
        0.3,
        0.6,
        r = vl_unit(2, "mm"),
        gp = vl_gpar(
          fill = "steelblue",
          lwd = 2,
          alpha = c(0.3, 0.9)[(i - 1) %% 2 + 1],
          lty = c("solid", "dashed")[(i - 1) %% 2 + 1]
        )
      )
    )
  }
  expect_identical(vl_scene_raster(styled), vl_scene_raster(split))
  expect_identical(vl_scene_svg(styled), vl_scene_svg(split))
})

test_that("a width, line type or opacity vector in gp is taken per element", {
  g <- vl_points_grob(
    1:3 / 4,
    0.5,
    gp = vl_gpar(
      lwd = c(1, 2, 3),
      alpha = c(1, 0.5, 1),
      lty = c("solid", "dashed", "solid")
    )
  )
  expect_equal(g@elwd, c(1, 2, 3))
  expect_equal(g@ealpha, c(1, 0.5, 1))
  expect_equal(g@elty, list("solid", "dashed", "solid"))
  expect_null(g@gp@lwd)
  expect_null(g@gp@alpha)
  expect_null(g@gp@lty)
  # a numeric gp lty is one dash pattern, not one line type per element
  d <- vl_points_grob(1:3 / 4, 0.5, gp = vl_gpar(lty = c(4, 2)))
  expect_null(d@elty)
  expect_equal(d@gp@lty, c(4, 2))
  # an explicit lty list holds a dash pattern per element
  l <- vl_segments_grob(0, 0:1, 1, 0:1, lty = list(c(4, 2), "solid"))
  expect_equal(l@elty, list(c(4, 2), "solid"))
})

test_that("one style is stored in gp and draws as gp alone does", {
  marks <- list(
    function(...) vl_rect_grob(c(0.25, 0.75), 0.5, 0.4, 0.8, ...),
    function(...) vl_roundrect_grob(c(0.25, 0.75), 0.5, 0.4, 0.8, ...),
    function(...) vl_circle_grob(c(0.25, 0.75), 0.5, 0.2, ...),
    function(...) vl_points_grob(c(0.25, 0.75), 0.5, ...),
    function(...) vl_hexagon_grob(c(0.25, 0.75), 0.5, size = 8, ...),
    function(...) vl_sector_grob(c(0.25, 0.75), 0.5, 0, 0.4, ...)
  )
  for (mk in marks) {
    a <- mk(col = "navy", fill = "gold", lwd = 3, lty = "dashed", alpha = 0.7)
    b <- mk(
      gp = vl_gpar(
        col = "navy",
        fill = "gold",
        lwd = 3,
        lty = "dashed",
        alpha = 0.7
      )
    )
    expect_identical(a@gp, b@gp)
    expect_null(a@efill)
    expect_null(a@elty)
    expect_identical(
      vl_scene_svg(vl_draw(white_scene(2, 1), a)),
      vl_scene_svg(vl_draw(white_scene(2, 1), b))
    )
  }
  for (mk in list(
    function(...) vl_segments_grob(0.1, c(0.3, 0.7), 0.9, c(0.3, 0.7), ...),
    function(...) vl_loop_grob(c(0.25, 0.75), 0.5, size = 10, ...)
  )) {
    b <- mk(gp = vl_gpar(col = "navy", lwd = 3, lty = "dashed", alpha = 0.7))
    expect_null(b@ecol)
    expect_null(b@elwd)
  }
})

test_that("a style of the wrong length is an error naming the argument", {
  expect_snapshot(error = TRUE, {
    vl_points_grob(1:3, 1, gp = vl_gpar(lwd = c(1, 2)))
    vl_hexagon_grob(1:3, 1, alpha = c(0.5, 1))
    vl_segments_grob(0, 1:3, 1, 1:3, lty = c("solid", "dashed"))
    vl_sector_grob(1:3, 1, gp = vl_gpar(col = c("red", "blue")))
    vl_loop_grob(1:3, 1, lwd = c(1, 2))
    vl_points_grob(1:3, 1, lty = c("solid", "zigzag", "dashed"))
    vl_rect_grob(alpha = 2)
  })
})

test_that("a grob that draws in one style rejects a style vector in gp", {
  expect_snapshot(error = TRUE, {
    vl_lines_grob(c(0.2, 0.8), 0.5, gp = vl_gpar(col = c("red", "blue")))
    vl_polygon_grob(
      c(0.1, 0.9, 0.5),
      c(0.1, 0.1, 0.9),
      gp = vl_gpar(fill = c("red", "blue"))
    )
    vl_text_grob(c("a", "b"), c(0.2, 0.8), 0.5, gp = vl_gpar(lwd = c(1, 2)))
  })
})

test_that("a hexagon or sector without a fill does not inherit one", {
  h <- vl_hexagon_grob(0.5, 0.5, size = 8, gp = vl_gpar(col = NA))
  s <- white_scene(1, 1, dpi = 50) |>
    vl_push(vl_viewport(gp = vl_gpar(fill = "red"))) |>
    vl_draw(h)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 255L, 255L))
})

test_that("a viewport's alpha fades a hexagon's per-element fill", {
  h <- vl_hexagon_grob(
    c(0.25, 0.75),
    0.5,
    size = 8,
    fill = c("black", "black"),
    gp = vl_gpar(col = NA)
  )
  s <- white_scene(2, 1, dpi = 50) |>
    vl_push(vl_viewport(gp = vl_gpar(alpha = 0.5))) |>
    vl_draw(h)
  expect_lte(abs(px(s, 25, 25)[1] - 128L), 2L)
})

test_that("a large point cloud with per-element widths strokes each width", {
  n <- 12000
  g <- vl_circle_grob(
    c(0.25, 0.75, rep(-1, n - 2)),
    0.5,
    vl_unit(4, "mm"),
    lwd = c(0, 40, rep(1, n - 2)),
    gp = vl_gpar(fill = "white", col = "black")
  )
  s <- vl_draw(white_scene(2, 1, dpi = 50), g)
  # the left circle has no stroke, the right one a thick one inside its edge
  expect_equal(px(s, 25, 19)[1:3], c(255L, 255L, 255L))
  expect_equal(px(s, 75, 19)[1:3], c(0L, 0L, 0L))
})

test_that("vl_edit_node() takes width, line type and opacity per element", {
  s <- vl_draw(white_scene(), vl_points_grob(c(0.25, 0.75), 0.5, name = "p"))
  e <- vl_get_node(
    vl_edit_node(s, "p", lwd = c(1, 3), lty = "dashed", alpha = 0.5),
    "p"
  )
  expect_equal(e@elwd, c(1, 3))
  expect_equal(e@gp@lty, "dashed")
  expect_equal(e@gp@alpha, 0.5)
  # a gp value replaces the per-element one
  e2 <- vl_get_node(
    vl_edit_node(s, "p", lwd = c(1, 3)) |>
      vl_edit_node("p", gp = vl_gpar(lwd = 2)),
    "p"
  )
  expect_null(e2@elwd)
  expect_equal(e2@gp@lwd, 2)
  expect_error(vl_edit_node(s, "p", alpha = c(1, 0.5, 1)), "length 1 or 2")
})

test_that("a scene spec from before hexagons took a style per element still reads", {
  h <- vl_hexagon_grob(c(0.25, 0.75), 0.5, size = 8, fill = c("red", "blue"))
  spec <- vl_as_scene_spec(vl_draw(white_scene(2, 1, dpi = 50), h))
  hx <- spec$root$children$items[[1]]
  # the older form: the per-element fill under `fill`, all of the style slots
  # absent
  hx$fill <- hx$efill
  hx$efill <- NULL
  spec$root$children$items[[1]] <- hx
  s <- vl_from_scene_spec(spec)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 25)[1:3], c(0L, 0L, 255L))
})

# The `<text>` elements of a scene's SVG, in paint order.
svg_texts <- function(scene) {
  svg <- vl_scene_svg(scene)
  regmatches(svg, gregexpr("<text [^>]*>", svg))[[1]]
}

# An attribute of each tag, or `default` where the tag omits it.
svg_attr <- function(tags, name, default = NA_character_) {
  pat <- paste0(".* ", name, "=\"([^\"]*)\".*")
  ifelse(grepl(paste0(" ", name, "=\""), tags), sub(pat, "\\1", tags), default)
}

test_that("vl_text_grob() takes colour, opacity and font size per label", {
  g <- vl_text_grob(
    c("a", "b", "c"),
    x = c(0.2, 0.5, 0.8),
    col = c("red", "blue", "green"),
    alpha = c(1, 0.5, NA),
    fontsize = c(10, 20, 30)
  )
  expect_equal(g@ecol, c("red", "blue", "green"))
  expect_equal(g@ealpha, c(1, 0.5, NA))
  expect_equal(g@efontsize, c(10, 20, 30))
  expect_null(g@gp@col)
  tags <- svg_texts(vl_draw(white_scene(3, 1, dpi = 72), g))
  # one <text> per label, in label order
  expect_equal(svg_attr(tags, "fill"), c("#ff0000", "#0000ff", "#00ff00"))
  expect_equal(as.numeric(svg_attr(tags, "font-size")), c(10, 20, 30))
  expect_equal(
    # an opaque label omits fill-opacity, whose SVG default is 1
    as.numeric(svg_attr(tags, "fill-opacity", default = "1")),
    c(1, 0.5, 1),
    tolerance = 0.01
  )
})

test_that("a colour, opacity or font vector in gp is taken per label", {
  g <- vl_text_grob(
    c("a", "b"),
    gp = vl_gpar(
      col = c("red", "blue"),
      alpha = c(0.5, 1),
      fontsize = c(8, 16),
      fontface = c(2, 1),
      fontfamily = c("serif", "sans")
    )
  )
  expect_equal(g@ecol, c("red", "blue"))
  expect_equal(g@ealpha, c(0.5, 1))
  expect_equal(g@efontsize, c(8, 16))
  expect_equal(g@efontface, c("bold", "plain"))
  expect_equal(g@efontfamily, c("serif", "sans"))
  expect_null(g@gp@col)
  # the first size stays in gp as the grob's base size, for char units
  expect_equal(g@gp@fontsize, 8)
  expect_null(g@gp@fontface)
})

test_that("one text style is stored in gp and draws as gp alone does", {
  a <- vl_text_grob(
    c("a", "b"),
    c(0.3, 0.7),
    col = "navy",
    alpha = 0.7,
    fontsize = 14,
    fontface = "bold",
    fontfamily = "serif"
  )
  b <- vl_text_grob(
    c("a", "b"),
    c(0.3, 0.7),
    gp = vl_gpar(
      col = "navy",
      alpha = 0.7,
      fontsize = 14,
      fontface = "bold",
      fontfamily = "serif"
    )
  )
  expect_identical(a@gp, b@gp)
  expect_null(a@ecol)
  expect_null(a@efontsize)
  expect_identical(
    vl_scene_svg(vl_draw(white_scene(2, 1), a)),
    vl_scene_svg(vl_draw(white_scene(2, 1), b))
  )
})

test_that("labels of different fonts draw and measure as each font alone", {
  mixed <- vl_text_grob(
    c("Wide label", "x"),
    fontsize = c(8, 24),
    fontface = c("plain", "bold")
  )
  small <- vl_text_grob("Wide label", gp = vl_gpar(fontsize = 8))
  big <- vl_text_grob("x", gp = vl_gpar(fontsize = 24, fontface = "bold"))
  mm <- function(u) vctrs::field(u, "value")
  expect_equal(
    mm(vl_grob_width(mixed)),
    max(mm(vl_grob_width(small)), mm(vl_grob_width(big)))
  )
  expect_equal(mm(vl_grob_height(mixed)), mm(vl_grob_height(big)))
  # each label's glyphs are the ones it gets drawn alone
  one <- function(g) svg_texts(vl_draw(white_scene(2, 1), g))
  tags <- one(mixed)
  expect_equal(tags[[1]], one(small))
  expect_equal(tags[[2]], one(big))
  # gp$cex scales a per-label size as it scales gp$fontsize
  cexed <- vl_text_grob(c("a", "b"), fontsize = c(8, 24), gp = vl_gpar(cex = 2))
  expect_equal(
    as.numeric(svg_attr(
      svg_texts(vl_draw(white_scene(2, 1), cexed)),
      "font-size"
    )),
    c(16, 48) * 100 / 72,
    tolerance = 1e-4 # the SVG writes font sizes to four decimals
  )
})

test_that("a label with a missing colour or size draws nothing", {
  g <- vl_text_grob(
    c("a", "b", "c"),
    x = c(0.2, 0.5, 0.8),
    col = c("red", NA, "blue"),
    fontsize = c(10, 10, NA)
  )
  tags <- svg_texts(vl_draw(white_scene(2, 1), g))
  expect_length(tags, 1L)
  expect_equal(svg_attr(tags, "fill"), "#ff0000")
})

test_that("per-label colours draw on the raster backend and for rich labels", {
  big <- function(lab) {
    vl_text_grob(
      lab,
      x = c(0.25, 0.75),
      col = c("red", "blue"),
      gp = vl_gpar(fontsize = 60, fontface = "bold")
    )
  }
  for (lab in list(
    c("\u2588", "\u2588"),
    list(vl_md("\u2588"), vl_md("\u2588"))
  )) {
    s <- vl_draw(white_scene(2, 1, dpi = 50), big(lab))
    expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
    expect_equal(px(s, 75, 25)[1:3], c(0L, 0L, 255L))
  }
})

test_that("a list of rich labels counts one element per label", {
  g <- vl_text_grob(list(vl_md("**a**"), vl_md("b")), x = 0.5, y = 0.5)
  expect_equal(.batch_n(g), 2L)
  # a style per label then matches the label count
  g <- vl_text_grob(
    list(vl_md("\u2588"), vl_md("\u2588")),
    x = 0.5,
    y = 0.5,
    col = c("red", "blue"),
    gp = vl_gpar(fontsize = 60)
  )
  expect_equal(g@ecol, c("red", "blue"))
  # both labels draw at the one position, the second over the first
  s <- vl_draw(white_scene(1, 1, dpi = 50), g)
  expect_equal(px(s, 25, 25)[1:3], c(0L, 0L, 255L))
  # one rich label is still drawn at every position
  expect_equal(.batch_n(vl_text_grob(vl_md("a"), x = c(0.2, 0.8))), 2L)
  # a list whose length disagrees with the positions is an error
  expect_error(
    vl_text_grob(list(vl_md("a"), vl_md("b")), x = c(0.1, 0.5, 0.9)),
    "compatible lengths"
  )
})

test_that("a text style of the wrong length is an error naming the argument", {
  expect_snapshot(error = TRUE, {
    vl_text_grob(c("a", "b", "c"), col = c("red", "blue"))
    vl_text_grob(c("a", "b"), gp = vl_gpar(fontsize = c(8, 9, 10)))
    vl_text_grob(c("a", "b"), fontface = c("bold", "heavy"))
    vl_text_grob(c("a", "b"), fontsize = c(8, -1))
    vl_text_grob(c("a", "b"), fontsize = c(8, 12), width = 20, fit = TRUE)
  })
})

test_that("a scene spec with per-label text style is version 2 and reads back", {
  g <- vl_text_grob(c("a", "b"), col = c("red", "blue"), fontsize = c(8, 12))
  spec <- vl_as_scene_spec(vl_draw(white_scene(), g))
  expect_identical(spec$version, 2L)
  expect_identical(vl_as_scene_spec(vl_from_scene_spec(spec)), spec)
  plain <- vl_as_scene_spec(vl_draw(white_scene(), vl_text_grob(c("a", "b"))))
  expect_identical(plain$version, 1L)
})

test_that("vl_edit_node() takes colour, opacity and font per label", {
  s <- vl_draw(white_scene(), vl_text_grob(c("a", "b"), name = "t"))
  e <- vl_get_node(
    vl_edit_node(s, "t", col = c("red", "blue"), fontsize = 9),
    "t"
  )
  expect_equal(e@ecol, c("red", "blue"))
  expect_equal(e@gp@fontsize, 9)
  e2 <- vl_get_node(
    vl_edit_node(s, "t", col = c("red", "blue")) |>
      vl_edit_node("t", gp = vl_gpar(col = "black")),
    "t"
  )
  expect_null(e2@ecol)
  expect_equal(e2@gp@col, "black")
  expect_error(vl_edit_node(s, "t", alpha = c(1, 0.5, 1)), "length 1 or 2")
})

test_that("vl_lint() judges each label by its own opacity", {
  lint <- function(alpha) {
    s <- vl_draw(
      white_scene(2, 1),
      vl_text_grob(c("a", "b"), c(0.2, 0.8), alpha = alpha)
    )
    vl_lint(s)$rule
  }
  expect_equal(sum(lint(c(0, 0)) == "invisible"), 2L)
  expect_equal(sum(lint(c(0, 1)) == "invisible"), 1L)
})

test_that("a fitted label tells native-text SVG the size it was fitted to", {
  g <- vl_text_grob(
    "a fairly long label that needs to be fitted into a box",
    0.5,
    0.5,
    width = vl_unit(1, "in"),
    height = vl_unit(0.3, "in"),
    fit = TRUE
  )
  s <- vl_draw(vl_scene(3, 2, dpi = 100, bg = "white"), g)
  # one <text> per wrapped line, all at one size
  size <- unique(as.numeric(svg_attr(svg_texts(s), "font-size")))
  expect_length(size, 1L)
  # shrunk from the default 12 pt (16.67 px at 100 dpi), to the size its glyphs
  # are drawn at
  expect_lt(size, 12 * 100 / 72)
  glyph <- unique(vellum:::.scene_to_backend(s)$lint_table()$font_px)
  expect_equal(size, glyph, tolerance = 1e-4) # written to four decimals
})

test_that("every batched mark orders its trailing style arguments the same way", {
  trailing <- c("key", "meta", "col", "fill", "lwd", "lty", "alpha")
  for (fn in .styled_marks) {
    args <- names(formals(getExportedValue("vellum", fn)))
    expect_identical(args[length(args)], "default_units", label = fn)
    own <- args[args %in% trailing]
    expect_identical(own, trailing[trailing %in% own], label = fn)
    # the style arguments come after the shared grob arguments
    expect_gt(min(match(own, args)), match("role", args), label = fn)
  }
})

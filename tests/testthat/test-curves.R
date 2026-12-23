# Arrows (b) and curves (c).
# 2x1in @ 100dpi = 200x100px; line y=0.5 -> device y=50, x 0.1..0.9 -> 20..180.
# An 8mm/30deg closed head at the right end fills roughly x in [153,180].
test_that("a closed arrowhead fills a triangle off the line; open does not", {
  closed <- white_scene(2, 1) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      arrow = vl_arrow(type = "closed", length = vl_unit(8, "mm")),
      gp = vl_gpar(col = "black", lwd = 2)
    ))
  open <- white_scene(2, 1) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      arrow = vl_arrow(type = "open", length = vl_unit(8, "mm")),
      gp = vl_gpar(col = "black", lwd = 2)
    ))
  # A point inside the head triangle, above the centre line.
  expect_lt(px(closed, 165, 44)[1], 128L) # closed: filled there
  expect_equal(px(open, 165, 44)[1:3], c(255L, 255L, 255L)) # open: empty there
})

test_that("arrow ends control which end gets a head", {
  head_dark <- function(ends, xq) {
    s <- white_scene(2, 1) |>
      vl_draw(vl_lines_grob(
        c(0.1, 0.9),
        c(0.5, 0.5),
        arrow = vl_arrow(
          type = "closed",
          ends = ends,
          length = vl_unit(8, "mm")
        ),
        gp = vl_gpar(col = "black", lwd = 2)
      ))
    px(s, xq, 44)[1] < 128L # filled head ink above the line at xq
  }
  expect_true(head_dark("last", 165)) # head at the right
  expect_false(head_dark("last", 35)) # not at the left
  expect_true(head_dark("first", 35)) # head at the left
  expect_true(head_dark("both", 165) && head_dark("both", 35))
})

# A closed 8mm head at the right end of a line at device y = 50, filled with
# `fill`.
head_scene <- function(fill, col = "black", alpha = 1) {
  white_scene(2, 1) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      arrow = vl_arrow(type = "closed", length = vl_unit(8, "mm"), fill = fill),
      gp = vl_gpar(col = col, lwd = 2, alpha = alpha)
    ))
}

test_that("a closed arrowhead takes the arrow's fill, outlined in the line colour", {
  s <- head_scene("red")
  expect_equal(px(s, 165, 44)[1:3], c(255L, 0L, 0L)) # inside the head
  expect_equal(px(s, 179, 50)[1:3], c(0L, 0L, 0L)) # on the line, at the tip
  # the outline closes the head: its base edge is drawn in the line colour
  base <- vapply(140:160, function(x) px(s, x, 44)[1] < 64L, logical(1))
  expect_true(any(base))
  # no fill keeps the line colour, exactly as before the argument existed
  expect_identical(
    vl_scene_svg(head_scene(NULL)),
    vl_scene_svg(
      white_scene(2, 1) |>
        vl_draw(vl_lines_grob(
          c(0.1, 0.9),
          c(0.5, 0.5),
          arrow = vl_arrow(type = "closed", length = vl_unit(8, "mm")),
          gp = vl_gpar(col = "black", lwd = 2)
        ))
    )
  )
})

test_that("a closed arrowhead is outlined along all three edges in raster", {
  # A wide outline shows the outer half of each edge. The reference draws the
  # same head as a polygon, filled and outlined in the line colour.
  tip <- c(0.9, 0.7) * 144
  dir <- tip - c(0.1, 0.3) * 144
  dir <- dir / sqrt(sum(dir^2))
  barb <- function(a) {
    r <- matrix(c(cos(a), sin(a), -sin(a), cos(a)), 2)
    tip - 36 * drop(r %*% dir)
  }
  b1 <- barb(pi / 6)
  b2 <- barb(-pi / 6)
  line <- vl_segments_grob(0.1, 0.3, 0.9, 0.7, gp = vl_gpar(lwd = 10))
  head <- vl_scene(2, 2, dpi = 72) |>
    vl_draw(line) |>
    vl_draw(vl_segments_grob(
      0.1,
      0.3,
      0.9,
      0.7,
      arrow = vl_arrow(type = "closed", length = vl_unit(0.5, "in")),
      gp = vl_gpar(lwd = 10)
    ))
  ref <- vl_scene(2, 2, dpi = 72) |>
    vl_draw(line) |>
    vl_draw(vl_polygon_grob(
      vl_unit(c(tip[1], b1[1], b2[1]) / 72, "in"),
      vl_unit(c(tip[2], b1[2], b2[2]) / 72, "in"),
      gp = vl_gpar(lwd = 10, fill = "black", linejoin = "round")
    ))
  a <- vl_scene_raster(head)[1, , ]
  b <- vl_scene_raster(ref)[1, , ]
  expect_lt(sum(abs(a - b) > 64), 10)
})

test_that("an arrow fill of NA leaves a closed head hollow", {
  s <- head_scene(NA)
  expect_equal(px(s, 165, 44)[1:3], c(255L, 255L, 255L))
  expect_equal(px(s, 179, 50)[1:3], c(0L, 0L, 0L))
  # the head is outlined, not filled
  svg <- vl_scene_svg(s)
  expect_false(grepl('Z" fill="#', svg, fixed = TRUE))
  expect_true(grepl('Z" fill="none" stroke="#000000"', svg, fixed = TRUE))
})

test_that("an arrow fill takes the line's alpha", {
  s <- head_scene("red", alpha = 0.5)
  expect_equal(px(s, 165, 44)[1:3], c(255L, 128L, 128L), tolerance = 2)
})

test_that("an arrow fill takes one colour per segment, sector or loop", {
  segs <- function(...) {
    white_scene(2, 1) |>
      vl_draw(vl_segments_grob(
        0.1,
        c(0.3, 0.7),
        0.9,
        c(0.3, 0.7),
        arrow = vl_arrow(
          type = "closed",
          length = vl_unit(8, "mm"),
          fill = c("red", "blue")
        ),
        gp = vl_gpar(lwd = 2),
        ...
      ))
  }
  # a shared pen, and a colour per segment
  for (s in list(segs(), segs(col = c("black", "grey40")))) {
    expect_equal(px(s, 165, 64)[1:3], c(255L, 0L, 0L))
    expect_equal(px(s, 165, 24)[1:3], c(0L, 0L, 255L))
  }
  # a fill per sector and per loop is drawn on each one's own head
  fills <- function(g) {
    svg <- vl_scene_svg(vl_draw(white_scene(2, 2), g))
    regmatches(svg, gregexpr('fill="#(ff0000|0000ff)"', svg))[[1]]
  }
  arrow <- vl_arrow(type = "closed", fill = c("red", "blue"))
  expect_equal(
    fills(vl_sector_grob(
      c(0.3, 0.7),
      0.5,
      0.2,
      0.2,
      theta0 = 0,
      theta1 = 2,
      arrow = arrow
    )),
    c('fill="#ff0000"', 'fill="#0000ff"')
  )
  expect_equal(
    fills(vl_loop_grob(c(0.3, 0.7), 0.5, size = 10, arrow = arrow)),
    c('fill="#ff0000"', 'fill="#0000ff"')
  )
  # and survives a colour per sector, which draws the batch in runs
  expect_equal(
    fills(vl_sector_grob(
      c(0.3, 0.7),
      0.5,
      0.2,
      0.2,
      theta0 = 0,
      theta1 = 2,
      arrow = arrow,
      col = c("black", "grey40")
    )),
    c('fill="#ff0000"', 'fill="#0000ff"')
  )
})

test_that("heads with their own fill paint in element order where they overlap", {
  s <- white_scene(2, 1) |>
    vl_draw(vl_segments_grob(
      0.1,
      c(0.5, 0.47),
      0.9,
      c(0.5, 0.47),
      arrow = vl_arrow(
        type = "closed",
        length = vl_unit(8, "mm"),
        fill = c("red", "blue")
      ),
      gp = vl_gpar(col = "black", lwd = 2)
    ))
  # inside both heads the later one shows
  expect_equal(px(s, 165, 52)[1:3], c(0L, 0L, 255L))
  # and it covers the earlier head's lower edge, as grid paints them
  expect_equal(px(s, 165, 59)[1:3], c(0L, 0L, 255L))
})

test_that("an arrow fill is one colour, or one per element", {
  expect_error(vl_arrow(fill = list("red")), "colour")
  expect_error(
    vl_lines_grob(0:1, 0:1, arrow = vl_arrow(fill = c("red", "blue"))),
    "single colour"
  )
  expect_error(
    vl_segments_grob(0, 1:3 / 4, 1, 1:3 / 4, arrow = vl_arrow(fill = 1:2)),
    "arrow$fill",
    fixed = TRUE
  )
  s <- vl_draw(
    vl_scene(2, 1),
    vl_segments_grob(
      0,
      1:2 / 3,
      1,
      1:2 / 3,
      arrow = vl_arrow(fill = 1:2),
      name = "segs"
    )
  )
  expect_error(
    vl_edit_node(s, "segs", arrow = vl_arrow(fill = c("red", "blue", "green"))),
    "arrow$fill",
    fixed = TRUE
  )
  expect_null(vl_arrow()$fill)
  expect_false("fill" %in% names(vl_arrow()))
})

test_that("a line end next to a missing point gets no arrowhead", {
  # the last point stands alone after an NA: grid draws no head there
  s <- white_scene(3, 2, dpi = 72) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.5, NA, 0.8),
      c(0.3, 0.35, 0.4, 0.3),
      arrow = vl_arrow(
        type = "closed",
        ends = "both",
        length = vl_unit(0.3, "in")
      ),
      gp = vl_gpar(lwd = 2)
    ))
  r <- vl_scene_raster(s)
  expect_equal(sum(r[1, 160:216, 90:110] < 250), 0)
  # the first end, with its neighbour, keeps its head
  expect_gt(sum(r[1, 20:45, 85:110] < 128), 20)
})

test_that("a line whose first or last point is missing gets no head at that end", {
  head_ink <- function(x, y) {
    s <- white_scene(3, 2, dpi = 72) |>
      vl_draw(vl_lines_grob(
        x,
        y,
        arrow = vl_arrow(
          type = "closed",
          ends = "both",
          length = vl_unit(0.3, "in")
        ),
        gp = vl_gpar(lwd = 2)
      ))
    r <- vl_scene_raster(s)
    # dark pixels off the line, where a head would spread
    c(
      left = sum(r[1, 20:60, 60:80] < 128) + sum(r[1, 20:60, 92:115] < 128),
      right = sum(r[1, 150:180, 60:80] < 128) + sum(r[1, 150:180, 92:115] < 128)
    )
  }
  trail <- head_ink(c(0.1, 0.5, 0.8, NA), c(0.4, 0.4, 0.4, 0.4))
  expect_equal(unname(trail["right"]), 0)
  expect_gt(unname(trail["left"]), 20)
  lead <- head_ink(c(NA, 0.1, 0.5, 0.8), c(0.4, 0.4, 0.4, 0.4))
  expect_equal(unname(lead["left"]), 0)
  expect_gt(unname(lead["right"]), 20)
})

test_that("a Bezier bows away from the straight chord", {
  # Control points pull the curve up; its midpoint sits well above the chord.
  s <- white_scene() |>
    vl_draw(vl_bezier_grob(
      c(0.1, 0.5, 0.9),
      c(0.2, 0.9, 0.2),
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  # On the chord line (y = 0.2 -> device y = 80) at the middle x: no ink (curve bowed up)
  expect_equal(px(s, 50, 80)[1:3], c(255L, 255L, 255L))
  # Above the chord, near the curve's apex, there is ink
  inked <- any(vapply(20:60, function(yy) px(s, 50, yy)[1] < 128L, logical(1)))
  expect_true(inked)
})

test_that("a smooth spline passes through its control points", {
  s <- white_scene() |>
    vl_draw(vl_spline_grob(
      c(0.2, 0.5, 0.8),
      c(0.5, 0.5, 0.5),
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  expect_lt(px(s, 50, 50)[1], 128L) # ink along the (here straight) spline
  # curve/spline coords on one axis must share a unit
  expect_error(
    vl_bezier_grob(vl_unit(c(0, 1), c("npc", "native")), c(0, 1)),
    "single unit"
  )
})

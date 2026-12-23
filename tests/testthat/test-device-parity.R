# as_vellum() against grid's own rendering of the same grobs and plots. Each
# case draws on R's raster device and through vellum and compares the ink
# masks (see helper-grid-parity.R). Coordinates use npc: a bare number is a
# native unit, and the root viewport's native scale is the device's own.

npc <- function(v) grid::unit(v, "npc")

# Basic shapes.

test_that("rects, circles and polygons land where grid draws them", {
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(
        npc(0.3),
        npc(0.7),
        npc(0.3),
        npc(0.2),
        gp = grid::gpar(fill = "red", col = "black", lwd = 2)
      ),
      grid::circleGrob(
        npc(0.7),
        npc(0.3),
        npc(0.15),
        gp = grid::gpar(fill = "blue", col = NA)
      ),
      grid::polygonGrob(
        npc(c(0.1, 0.4, 0.25)),
        npc(c(0.1, 0.1, 0.4)),
        gp = grid::gpar(fill = "darkgreen", col = NA)
      )
    )
  )
  expect_grid_parity(g, label = "shapes")
})

test_that("an npc radius fits the shorter side of a non-square viewport", {
  g <- grid::circleGrob(
    r = npc(c(0.4, 0.2)),
    gp = grid::gpar(fill = c("red", "blue"), col = NA),
    vp = grid::viewport(width = 0.8, height = 0.4)
  )
  expect_grid_parity(g, width = 3, height = 2, label = "npc circle")
  # a negative radius draws as its size
  g$r <- npc(c(-0.4, -0.2))
  expect_grid_parity(g, width = 3, height = 2, label = "negative radius")
})

test_that("lines, polylines and segments keep grid's width, ends and dashes", {
  g <- grid::gTree(
    children = grid::gList(
      grid::linesGrob(
        npc(c(0.1, 0.5, 0.9)),
        npc(c(0.8, 0.6, 0.8)),
        gp = grid::gpar(lwd = 6, col = "navy")
      ),
      grid::polylineGrob(
        npc(c(0.1, 0.9, 0.1, 0.9)),
        npc(c(0.45, 0.45, 0.35, 0.35)),
        id = c(1, 1, 2, 2),
        gp = grid::gpar(lwd = 3, col = c("red", "darkgreen"))
      ),
      grid::segmentsGrob(
        npc(0.1),
        npc(0.15),
        npc(0.9),
        npc(0.15),
        gp = grid::gpar(lwd = 4, lty = "dashed", lineend = "butt")
      )
    )
  )
  expect_grid_parity(g, label = "lines")
})

test_that("segments recycle their start and end points, as grid does", {
  # one end shared by three segments, at either end
  g <- grid::segmentsGrob(
    npc(c(0.1, 0.1, 0.1)),
    npc(c(0.2, 0.5, 0.8)),
    npc(0.9),
    npc(0.5),
    gp = grid::gpar(lwd = 4)
  )
  expect_grid_parity(g, label = "shared end")
  g <- grid::segmentsGrob(
    npc(0.1),
    npc(0.5),
    npc(0.9),
    npc(c(0.2, 0.5, 0.8)),
    gp = grid::gpar(lwd = 4)
  )
  expect_grid_parity(g, label = "shared start")
})

test_that("closed arrowheads take each line's own fill, as grid's do", {
  head <- grid::arrow(type = "closed", length = grid::unit(0.3, "in"))
  # one fill per segment, outlined in the shared colour
  g <- grid::segmentsGrob(
    npc(0.1),
    npc(c(0.2, 0.5, 0.8)),
    npc(0.8),
    npc(c(0.2, 0.5, 0.8)),
    arrow = head,
    gp = grid::gpar(col = "black", fill = c("red", "green", "blue"), lwd = 2)
  )
  cmp <- expect_grid_parity(g, width = 3, label = "segment fills")
  expect_lt(cmp$colour, 15)
  s <- as_vellum(g, 3, 2, dpi = 72)
  # inside each head, behind its tip
  expect_equal(px(s, 163, 115)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 163, 29)[1:3], c(0L, 0L, 255L))
  # with no fill a closed head is filled with the page background
  g <- grid::linesGrob(
    npc(c(0.1, 0.8)),
    npc(0.5),
    arrow = grid::arrow(
      type = "closed",
      ends = "both",
      length = grid::unit(0.4, "in")
    ),
    gp = grid::gpar(col = "red")
  )
  expect_grid_parity(g, width = 3, label = "hollow heads")
  # the line runs to the tip, under the head: a transparent or translucent
  # head shows it
  for (fill in c("transparent", "#FF000080")) {
    g <- grid::linesGrob(
      npc(c(0.1, 0.75)),
      npc(0.5),
      arrow = grid::arrow(
        type = "closed",
        length = grid::unit(0.6, "in"),
        angle = 35
      ),
      gp = grid::gpar(fill = fill, lwd = 4)
    )
    expect_grid_parity(g, label = paste("line under a", fill, "head"))
  }
  expect_equal(
    px(as_vellum(g, 2, 2, dpi = 72), 95, 72)[1:3],
    c(128L, 0L, 0L),
    tolerance = 0.05
  )
  # a segment with a missing coordinate draws no line and no head
  g <- grid::segmentsGrob(
    npc(c(0.1, NA, 0.1)),
    npc(c(0.2, 0.5, 0.8)),
    npc(0.8),
    npc(c(0.2, 0.5, 0.8)),
    arrow = grid::arrow(type = "closed"),
    gp = grid::gpar(fill = "red")
  )
  expect_grid_parity(g, label = "missing coordinate")
  # so over a grey rect such a head shows white, as grid's does
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(gp = grid::gpar(fill = "grey50", col = NA)),
      grid::segmentsGrob(
        npc(0.1),
        npc(0.5),
        npc(0.8),
        npc(0.5),
        arrow = grid::arrow(type = "closed", length = grid::unit(0.4, "in")),
        gp = grid::gpar(col = "black", lwd = 2)
      )
    )
  )
  expect_grid_parity(g, width = 3, label = "head over a rect")
  expect_equal(
    px(as_vellum(g, 3, 2, dpi = 72), 160, 72)[1:3],
    c(255L, 255L, 255L)
  )
  # overlapping heads paint one after the other, as grid's do: a translucent
  # overlap shows twice, and the later head covers the earlier one's outline
  for (fill in c("#FF000080", "red")) {
    g <- grid::segmentsGrob(
      npc(c(0.1, 0.1)),
      npc(c(0.5, 0.53)),
      npc(c(0.75, 0.82)),
      npc(c(0.5, 0.53)),
      arrow = grid::arrow(
        type = "closed",
        length = grid::unit(0.6, "in"),
        angle = 35
      ),
      gp = grid::gpar(fill = fill, col = "black", lwd = 4)
    )
    cmp <- expect_grid_parity(g, label = paste("overlapping heads", fill))
    expect_lt(cmp$colour, if (fill == "red") 6 else 14)
  }
  # where both translucent heads cover the page, off the lines, it is red
  # painted twice
  g$gp$fill <- "#FF000080"
  expect_equal(
    px(as_vellum(g, 2, 2, dpi = 72), 95, 77)[1:3],
    c(255L, 64L, 64L),
    tolerance = 0.05
  )
  # per-line fill, angle and colour on a polyline
  g <- grid::polylineGrob(
    npc(c(0.1, 0.8, 0.1, 0.8)),
    npc(c(0.3, 0.3, 0.7, 0.7)),
    id = c(1, 1, 2, 2),
    arrow = grid::arrow(
      angle = c(20, 40),
      type = "closed",
      length = grid::unit(0.4, "in")
    ),
    gp = grid::gpar(col = c("black", "grey40"), fill = c("orange", "purple"))
  )
  expect_grid_parity(g, width = 3, label = "polyline heads")
  # a line end next to a missing point is a lone point, with no head
  g <- grid::linesGrob(
    npc(c(0.1, 0.5, NA, 0.8)),
    npc(c(0.3, 0.35, 0.4, 0.3)),
    arrow = grid::arrow(
      type = "closed",
      ends = "both",
      length = grid::unit(0.3, "in")
    ),
    gp = grid::gpar(lwd = 2, fill = "orange")
  )
  expect_grid_parity(g, width = 3, label = "head beside a missing point")
  r <- vl_scene_raster(as_vellum(g, 3, 2, dpi = 72))
  expect_equal(sum(r[1, 160:216, 90:110] < 250), 0)
  # nor does a line whose first or last point is missing, at that end
  for (fill in list(NULL, "orange")) {
    for (xy in list(
      list(x = c(0.1, 0.5, 0.8, NA), y = c(0.3, 0.35, 0.3, 0.3)),
      list(x = c(NA, 0.1, 0.5, 0.8), y = c(0.3, 0.3, 0.35, 0.3))
    )) {
      g <- grid::linesGrob(
        npc(xy$x),
        npc(xy$y),
        arrow = grid::arrow(
          type = "closed",
          ends = "both",
          length = grid::unit(0.3, "in")
        ),
        gp = grid::gpar(lwd = 2, fill = fill)
      )
      expect_grid_parity(g, width = 3, label = "head beside a missing end")
    }
  }
  # a later segment's line crosses an earlier segment's head, as in grid,
  # when the two heads take different fills
  g <- grid::segmentsGrob(
    npc(c(0.1, 0.7)),
    npc(c(0.5, 0.1)),
    npc(c(0.8, 0.7)),
    npc(c(0.5, 0.9)),
    arrow = grid::arrow(type = "closed", length = grid::unit(0.6, "in")),
    gp = grid::gpar(col = c("black", "blue"), fill = c("red", "green"), lwd = 3)
  )
  r <- vl_scene_raster(as_vellum(g, 2, 2, dpi = 72))
  expect_equal(r[1:3, 102, 76], c(0L, 0L, 255L))
})

test_that("a later segment's line crosses an earlier head of the same fill, as in grid", {
  seg <- function(col, fill) {
    grid::segmentsGrob(
      npc(c(0.1, 0.7)),
      npc(c(0.5, 0.1)),
      npc(c(0.8, 0.7)),
      npc(c(0.5, 0.9)),
      arrow = grid::arrow(type = "closed", length = grid::unit(0.6, "in")),
      gp = grid::gpar(col = col, fill = fill, lwd = 3)
    )
  }
  # one fill for both heads, the lines in two colours
  g <- seg(c("black", "blue"), "red")
  r <- vl_scene_raster(as_vellum(g, 2, 2, dpi = 72))
  expect_equal(r[1:3, 102, 76], c(0L, 0L, 255L))
  expect_grid_parity(g, label = "line over a head of the same fill")
  # one colour, the heads filled in another
  g <- seg("blue", "red")
  r <- vl_scene_raster(as_vellum(g, 2, 2, dpi = 72))
  expect_equal(r[1:3, 102, 76], c(0L, 0L, 255L))
  # default heads in one colour paint the same in either order, so their
  # segments stay one batch
  s <- as_vellum(seg("blue", "blue"), 2, 2, dpi = 72)
  expect_length(.node_children(.materialize(s)), 1L)
  # hundreds of lines through earlier heads keep one batch rather than
  # one node per segment
  th <- seq(0, 2 * pi, length.out = 300)
  g <- grid::segmentsGrob(
    npc(0.5 + 0.4 * cos(th)),
    npc(0.5 + 0.4 * sin(th)),
    npc(rep(0.5, 300)),
    npc(rep(0.5, 300)),
    arrow = grid::arrow(type = "closed", length = grid::unit(0.05, "in")),
    gp = grid::gpar(col = "black", fill = "red")
  )
  expect_length(.node_children(.materialize(as_vellum(g, 2, 2))), 1L)
})

test_that("arrows in one colour given once per segment stay one batch", {
  # ggplot2 repeats a single colour once per segment
  th <- seq(0, 2 * pi, length.out = 30)
  seg <- function(col) {
    grid::segmentsGrob(
      npc(0.5 + 0.4 * cos(th)),
      npc(0.5 + 0.4 * sin(th)),
      npc(0.5),
      npc(0.5),
      arrow = grid::arrow(type = "closed"),
      gp = grid::gpar(col = col, fill = col)
    )
  }
  s <- as_vellum(seg(rep("black", 30)), 2, 2, dpi = 72)
  expect_length(.node_children(.materialize(s)), 1L)
  expect_identical(
    vl_scene_svg(s),
    vl_scene_svg(as_vellum(seg("black"), 2, 2, dpi = 72))
  )
  skip_if_not_installed("ggplot2")
  d <- data.frame(x = cos(th), y = sin(th))
  p <- ggplot2::ggplot(d) +
    ggplot2::geom_segment(
      ggplot2::aes(x, y, xend = 0, yend = 0),
      arrow = grid::arrow(type = "closed")
    )
  find_segments <- function(x) {
    if (inherits(x, "segments")) {
      return(x)
    }
    kids <- if (inherits(x, "gtable")) x$grobs else x$children
    for (k in kids) {
      hit <- find_segments(k)
      if (!is.null(hit)) return(hit)
    }
    NULL
  }
  segs <- find_segments(ggplot2::ggplotGrob(p))
  expect_length(segs$gp$col, 30L)
  expect_length(.node_children(.materialize(as_vellum(segs, 2, 2))), 1L)
})

test_that("segments with arrows and missing or infinite ends do not stop as_vellum()", {
  g <- grid::segmentsGrob(
    npc(c(0.1, NA, 0.2, Inf)),
    npc(c(0.2, 0.5, 0.8, 0.3)),
    npc(c(0.9, 0.5)),
    npc(c(0.5, 0.1)),
    arrow = grid::arrow(type = "closed"),
    gp = grid::gpar(col = c("black", "blue"), fill = "red")
  )
  expect_type(vl_scene_svg(as_vellum(g, 2, 2)), "character")
})

# Viewports and clipping.

test_that("nested viewports place their children as grid does", {
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(gp = grid::gpar(fill = "orange", col = NA)),
      grid::gTree(
        children = grid::gList(
          grid::circleGrob(
            npc(0.25),
            npc(0.75),
            npc(0.2),
            gp = grid::gpar(fill = "purple", col = NA)
          )
        ),
        vp = grid::viewport(npc(0.75), npc(0.25), npc(0.4), npc(0.4))
      )
    ),
    vp = grid::viewport(width = 0.8, height = 0.6, xscale = c(0, 10))
  )
  expect_grid_parity(g, label = "viewports")
})

test_that("a gTree's childrenvp is entered only through a vpPath, as in grid", {
  corner <- grid::viewport(npc(0.25), npc(0.25), npc(0.5), npc(0.5))
  # a child without a vp draws in the gTree's viewport, not the childrenvp
  g <- grid::gTree(
    childrenvp = grid::editViewport(corner, name = "corner"),
    children = grid::gList(
      grid::rectGrob(
        npc(0.75),
        npc(0.75),
        npc(0.3),
        npc(0.3),
        gp = grid::gpar(fill = "red", col = NA)
      ),
      grid::rectGrob(
        vp = grid::vpPath("corner"),
        gp = grid::gpar(fill = "blue", col = NA)
      )
    )
  )
  expect_grid_parity(g, label = "childrenvp")
  # a path into a tree of children's viewports
  g <- grid::gTree(
    childrenvp = grid::vpTree(
      grid::viewport(npc(0.5), npc(0.5), npc(0.8), npc(0.8), name = "outer"),
      grid::vpList(grid::editViewport(corner, name = "inner"))
    ),
    children = grid::gList(
      grid::rectGrob(
        vp = grid::vpPath("outer", "inner"),
        gp = grid::gpar(fill = "purple", col = NA)
      )
    )
  )
  expect_grid_parity(g, label = "childrenvp tree")
})

test_that("a vpPath restores the gpar stored with the viewport, as grid does", {
  # grid stores the gTree's gpar with its childrenvp; navigating there brings
  # back green fill, not the yellow of the gTree in between
  g <- grid::gTree(
    gp = grid::gpar(fill = "green"),
    childrenvp = grid::viewport(
      npc(0.25),
      npc(0.25),
      npc(0.5),
      npc(0.5),
      name = "corner",
      gp = grid::gpar(col = NA)
    ),
    children = grid::gList(
      grid::gTree(
        gp = grid::gpar(fill = "yellow", lwd = 8),
        children = grid::gList(grid::rectGrob(vp = grid::vpPath("corner")))
      )
    )
  )
  expect_grid_parity(g, label = "stored gpar")
  expect_equal(px(as_vellum(g, 2, 2, dpi = 72), 36, 108)[1:3], c(0L, 255L, 0L))
})

test_that("a vpPath finds the gpar of the viewport that replaced an earlier one", {
  # "x" is pushed with blue fill and gets a child "y"; a later gTree pushes a
  # new "x" with a "y" of its own, under green fill. grid's x and y are the
  # new ones, so the rect drawn in x::y is green.
  y_in_x <- grid::gTree(
    gp = grid::gpar(fill = "blue"),
    childrenvp = grid::viewport(name = "y"),
    vp = grid::vpPath("x")
  )
  g <- grid::gTree(
    children = grid::gList(
      grid::gTree(
        childrenvp = grid::viewport(name = "x"),
        children = grid::gList(y_in_x)
      ),
      grid::gTree(
        gp = grid::gpar(fill = "green"),
        childrenvp = grid::vpTree(
          grid::viewport(name = "x"),
          grid::vpList(grid::viewport(name = "y"))
        )
      ),
      grid::rectGrob(
        width = 0.5,
        height = 0.5,
        vp = grid::vpPath("x", "y"),
        gp = grid::gpar(col = NA)
      )
    )
  )
  expect_grid_parity(g, label = "replaced viewport")
  expect_equal(px(as_vellum(g, 2, 2, dpi = 72), 72, 72)[1:3], c(0L, 255L, 0L))
})

test_that("a clip = 'on' viewport clips its children as grid does", {
  big <- function(fill) {
    grid::rectGrob(width = 3, height = 0.5, gp = grid::gpar(fill = fill))
  }
  g <- grid::gTree(
    children = grid::gList(
      # clipped to the left half
      grid::gTree(
        children = grid::gList(
          big("red"),
          # "inherit" keeps the left half's region
          grid::gTree(
            children = grid::gList(big("blue")),
            vp = grid::viewport(y = 0.8, height = 0.2)
          ),
          # "on" replaces the region rather than intersecting it
          grid::gTree(
            children = grid::gList(big("darkgreen")),
            vp = grid::viewport(x = 1, y = 0.2, height = 0.2, clip = "on")
          ),
          # "off" clears it
          grid::gTree(
            children = grid::gList(big("orange")),
            vp = grid::viewport(y = 0.5, height = 0.1, clip = "off")
          )
        ),
        vp = grid::viewport(x = 0.25, width = 0.5, clip = "on")
      )
    )
  )
  expect_grid_parity(g, label = "clipping")
})

test_that("a viewport turned by 90 or 270 degrees clips as grid does", {
  for (angle in c(90, 270, 180)) {
    g <- grid::gTree(
      children = grid::gList(
        grid::rectGrob(
          width = 3,
          height = 0.3,
          gp = grid::gpar(fill = "blue")
        )
      ),
      vp = grid::viewport(
        x = 0.4,
        width = 0.5,
        height = 0.8,
        angle = angle,
        clip = "on"
      )
    )
    # grid cannot clip at 180 degrees: it warns and draws unclipped
    if (angle == 180) {
      suppressWarnings(expect_grid_parity(g, label = "no clip at 180"))
    } else {
      expect_grid_parity(g, label = paste("clip at", angle))
    }
  }
})

test_that("data outside a ggplot panel is clipped to the panel", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::ggplot(data.frame(x = c(0, 10), y = 5), ggplot2::aes(x, y)) +
    ggplot2::geom_line(linewidth = 3) +
    ggplot2::coord_cartesian(xlim = c(3, 5), expand = FALSE) +
    ggplot2::theme_void() +
    ggplot2::theme(plot.margin = ggplot2::margin(36, 36, 36, 36))
  expect_grid_parity(p, width = 3, height = 2, label = "ggplot panel")
  # the line stops at the panel edge, half an inch in from the page edge
  s <- as_vellum(p, 3, 2, dpi = 72)
  expect_equal(px(s, 10, 72)[1:3], c(255L, 255L, 255L))
  expect_equal(px(s, 100, 72)[1:3], c(0L, 0L, 0L))
})

# Markers.

test_that("every numeric pch is drawn at grid's size and shape", {
  for (pch in 0:25) {
    g <- grid::pointsGrob(
      npc(0.5),
      npc(0.5),
      pch = pch,
      size = grid::unit(48, "pt"),
      gp = grid::gpar(col = "navy", fill = "orange", lwd = 2)
    )
    expect_grid_parity(g, 1, 1, dpi = 96, label = paste("pch", pch))
  }
})

test_that("a solid circle covers grid's area, not 1.8 times it", {
  g <- grid::pointsGrob(
    npc(0.5),
    npc(0.5),
    pch = 16,
    size = grid::unit(60, "pt"),
    gp = grid::gpar(col = "red")
  )
  s <- as_vellum(g, 3, 3, dpi = 96)
  # radius 0.375 * 60 pt = 30 px at 96 dpi
  expect_equal(nonwhite(s, thresh = 128), pi * 30^2, tolerance = 0.03)
})

test_that("ggplot2's shapes keep their solid fill and size", {
  skip_if_not_installed("ggplot2")
  df <- data.frame(x = 1:5, y = 1:5, s = c(1, 16, 19, 21, 24))
  p <- ggplot2::ggplot(df, ggplot2::aes(x, y, shape = s)) +
    ggplot2::geom_point(size = 6, colour = "darkred", fill = "gold") +
    ggplot2::scale_shape_identity() +
    ggplot2::scale_x_continuous(expand = ggplot2::expansion(add = 0.5)) +
    ggplot2::scale_y_continuous(expand = ggplot2::expansion(add = 0.5)) +
    ggplot2::theme_void()
  expect_grid_parity(p, 3, 2, label = "ggplot shapes")
})

test_that("a character pch is drawn as that character, a dot as a dot", {
  g <- grid::pointsGrob(
    npc(c(0.3, 0.7)),
    npc(c(0.5, 0.5)),
    pch = ".",
    size = grid::unit(48, "pt")
  )
  s <- as_vellum(g, 1, 1, dpi = 100)
  expect_lte(nonwhite(s), 8)
  expect_gt(nonwhite(s), 0)
  g <- grid::pointsGrob(
    npc(0.5),
    npc(0.5),
    pch = "M",
    gp = grid::gpar(fontsize = 40)
  )
  ink <- nonwhite(as_vellum(g, 1, 1, dpi = 100))
  # an M of 40 pt, not a marker of the point size
  expect_gt(ink, 400)
  expect_identical(
    nonwhite(as_vellum(grid::editGrob(g, pch = 77L), 1, 1, dpi = 100)),
    ink
  )
})

test_that("a dot grows with cex but stays at least a pixel", {
  g <- grid::pointsGrob(
    npc(c(0.3, 0.7)),
    npc(c(0.5, 0.5)),
    pch = ".",
    gp = grid::gpar(cex = 10)
  )
  # cairo snaps the dot to whole pixels, vellum antialiases its edges, so
  # only the edge pixels differ in colour
  expect_grid_parity(g, colour = 64, label = "dot at cex 10")
  # 0.01 inch at 50 dpi is half a pixel: it is drawn a pixel across
  g <- grid::pointsGrob(npc(0.5), npc(0.5), pch = ".")
  ink <- nonwhite(as_vellum(g, 1, 1, dpi = 50))
  expect_gt(ink, 0)
  expect_lte(ink, 4)
  # each dot takes its own cex
  g <- grid::pointsGrob(
    npc(c(0.3, 0.7)),
    npc(c(0.5, 0.5)),
    pch = ".",
    size = grid::unit(2, "mm"),
    gp = grid::gpar(cex = c(1, 12))
  )
  expect_grid_parity(g, colour = 64, label = "dots with their own cex")
  # so does each character symbol, a negative pch among them
  g <- grid::pointsGrob(
    npc(c(0.3, 0.7)),
    npc(c(0.5, 0.5)),
    pch = -0x41L,
    size = grid::unit(2, "mm"),
    gp = grid::gpar(cex = c(1, 4))
  )
  s <- as_vellum(g, 2, 1, dpi = 72)
  sizes <- vapply(
    .node_children(.materialize(s)),
    function(k) k@gp@fontsize,
    numeric(1)
  )
  expect_equal(sort(sizes), c(12, 48))
})

test_that("a negative pch is drawn as the Unicode character -pch", {
  g <- grid::pointsGrob(
    npc(0.5),
    npc(0.5),
    pch = -0x41L,
    gp = grid::gpar(fontsize = 40)
  )
  ink <- nonwhite(as_vellum(g, 1, 1, dpi = 100))
  expect_gt(ink, 200)
  expect_identical(
    nonwhite(as_vellum(grid::editGrob(g, pch = "A"), 1, 1, dpi = 100)),
    ink
  )
  # a control character has no glyph: left out, with one warning
  g <- grid::pointsGrob(npc(c(0.3, 0.7)), npc(c(0.5, 0.5)), pch = c(-1, -130))
  expect_snapshot(s <- as_vellum(g, 1, 1, dpi = 100))
  expect_equal(nonwhite(s), 0)
})

# Graphical parameters inherited down the tree.

test_that("nested alpha and lex multiply as grid's do", {
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(
        npc(0.3),
        width = npc(0.4),
        height = npc(0.8),
        gp = grid::gpar(alpha = 0.5, fill = "black", col = NA)
      ),
      grid::linesGrob(
        npc(c(0.6, 0.95)),
        npc(c(0.5, 0.5)),
        gp = grid::gpar(lwd = 3, lex = 2, alpha = 1)
      )
    ),
    gp = grid::gpar(alpha = 0.5, lex = 2)
  )
  expect_grid_parity(g, label = "alpha and lex")
  s <- as_vellum(g, 2, 2, dpi = 72)
  # 0.5 * 0.5 alpha black over white
  expect_lte(abs(px(s, 43, 72)[1] - 191L), 3L)
  # lwd 3 * lex 2 * lex 2 = 12, at 1/96 inch each 9 px at 72 dpi
  col <- vl_scene_raster(s)[1, 115, ]
  expect_equal(sum(col < 128), 9, tolerance = 0.15)
})

test_that("a viewport's gpar reaches its children as grid's does", {
  g <- grid::gTree(
    children = grid::gList(
      # fill and lwd from the viewport
      grid::rectGrob(npc(0.3), npc(0.7), npc(0.4), npc(0.4)),
      # the grob's own fill wins over the viewport's
      grid::rectGrob(
        npc(0.75),
        npc(0.7),
        npc(0.3),
        npc(0.3),
        gp = grid::gpar(fill = "blue")
      ),
      # lex and alpha multiply through the viewport
      grid::linesGrob(
        npc(c(0.1, 0.9)),
        npc(c(0.2, 0.2)),
        gp = grid::gpar(lex = 2, alpha = 0.5)
      )
    ),
    vp = grid::viewport(gp = grid::gpar(fill = "red", lwd = 4, alpha = 0.8)),
    gp = grid::gpar(lex = 1.5)
  )
  expect_grid_parity(g, label = "viewport gpar")
  s <- as_vellum(g, 2, 2, dpi = 72)
  # 0.8 alpha red over white
  expect_equal(px(s, 43, 43)[1:3], c(255L, 51L, 51L), tolerance = 0.02)
  # each viewport of a stack brings its gpar, the inner one last
  g <- grid::rectGrob(
    vp = grid::vpStack(
      grid::viewport(gp = grid::gpar(fill = "darkgreen", col = "red")),
      grid::viewport(width = 0.5, height = 0.5, gp = grid::gpar(col = NA))
    )
  )
  expect_grid_parity(g, label = "viewport stack gpar")
  # a viewport's cex scales the points and text inside it once
  g <- grid::gTree(
    children = grid::gList(
      grid::pointsGrob(
        npc(c(0.3, 0.7)),
        npc(c(0.5, 0.5)),
        pch = c(16, 1),
        size = grid::unit(1, "char"),
        gp = grid::gpar(cex = 1.5)
      )
    ),
    vp = grid::viewport(gp = grid::gpar(cex = 2, fontsize = 6))
  )
  expect_grid_parity(g, label = "viewport cex")
  g <- grid::textGrob(
    "MMM",
    vp = grid::viewport(gp = grid::gpar(cex = 2, fontsize = 20))
  )
  box <- ink_box(as_vellum(g, 4, 2, dpi = 72))
  # 40 pt capitals stand about 0.7 * 40 pt tall; 20 pt ones half that
  expect_gt(box[["y1"]] - box[["y0"]], 24)
})

test_that("nested cex multiplies the font size", {
  g <- grid::gTree(
    children = grid::gList(
      grid::textGrob("MMM", gp = grid::gpar(cex = 2))
    ),
    gp = grid::gpar(cex = 2, fontsize = 10)
  )
  s <- as_vellum(g, 4, 2, dpi = 72)
  # 40 pt capitals stand about 0.7 * 40 pt tall; 20 pt ones half that
  box <- ink_box(s)
  expect_gt(box[["y1"]] - box[["y0"]], 24)
})

test_that("font-relative units on shapes follow the grob's inherited font", {
  # a string width and line height under a gTree's fontsize
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(
        width = grid::stringWidth("WWWWWWWW"),
        height = grid::unit(2, "lines"),
        gp = grid::gpar(fill = "red", col = NA)
      )
    ),
    gp = grid::gpar(fontsize = 20)
  )
  expect_grid_parity(g, width = 4, label = "inherited fontsize")
  # char units under the grob's own fontsize and cex, inside a viewport
  # that sets cex as well
  g <- grid::rectGrob(
    width = grid::unit(10, "char"),
    height = npc(0.3),
    gp = grid::gpar(fill = "blue", col = NA, cex = 2, fontsize = 10),
    vp = grid::viewport(gp = grid::gpar(cex = 0.5))
  )
  expect_grid_parity(g, width = 4, label = "own fontsize and cex")
})

test_that("a gTree's makeContent() converts units under the gTree's own font", {
  # grid sets a gTree's gpar before it calls makeContent(), so a "char"
  # converted there is a 20 pt character, not the page's 12 pt one
  registerS3method(
    "makeContent",
    "vellum_test_char_tree",
    function(x) {
      w <- grid::convertWidth(grid::unit(4, "char"), "in")
      grid::setChildren(
        x,
        grid::gList(
          grid::rectGrob(width = w, height = w, gp = grid::gpar(col = NA))
        )
      )
    },
    envir = asNamespace("grid")
  )
  g <- grid::gTree(
    gp = grid::gpar(fontsize = 20, fill = "red"),
    cl = "vellum_test_char_tree"
  )
  expect_grid_parity(g, label = "makeContent under the gTree's font")
  box <- ink_box(as_vellum(g, 2, 2, dpi = 72))
  expect_equal(box[["x1"]] - box[["x0"]], 80, tolerance = 0.03)
})

test_that("a gTree's makeContent() under its own font sees grid's viewport tree", {
  # the font is set without a viewport of its own, so makeContent() can
  # navigate into the gTree's childrenvp, read its viewport's layout and
  # find the viewport path grid gives it
  rect <- function(w) {
    grid::rectGrob(
      width = w,
      height = grid::unit(0.3, "in"),
      gp = grid::gpar(col = NA)
    )
  }
  registerS3method(
    "makeContent",
    "vellum_test_down_tree",
    function(x) {
      grid::downViewport("panel")
      w <- grid::convertWidth(grid::unit(1, "npc"), "in")
      grid::upViewport()
      grid::setChildren(x, grid::gList(rect(w)))
    },
    envir = asNamespace("grid")
  )
  registerS3method(
    "makeContent",
    "vellum_test_layout_tree",
    function(x) {
      lay <- grid::current.viewport()$layout
      w <- grid::unit(if (is.null(lay)) 0.2 else 1.2, "in")
      grid::setChildren(x, grid::gList(rect(w)))
    },
    envir = asNamespace("grid")
  )
  registerS3method(
    "makeContent",
    "vellum_test_path_tree",
    function(x) {
      w <- grid::unit(if (is.null(grid::current.vpPath())) 1 else 0.3, "in")
      grid::setChildren(x, grid::gList(rect(w)))
    },
    envir = asNamespace("grid")
  )
  font <- grid::gpar(fontsize = 20, fill = "red")
  g <- grid::gTree(
    gp = font,
    childrenvp = grid::viewport(name = "panel", width = 0.5),
    cl = "vellum_test_down_tree"
  )
  expect_grid_parity(g, label = "makeContent navigating into childrenvp")
  g <- grid::gTree(
    vp = grid::viewport(layout = grid::grid.layout(2, 2)),
    children = grid::gList(grid::gTree(
      gp = font,
      cl = "vellum_test_layout_tree"
    ))
  )
  expect_grid_parity(g, label = "makeContent reading the layout")
  g <- grid::gTree(gp = font, cl = "vellum_test_path_tree")
  expect_grid_parity(g, label = "makeContent reading the viewport path")
})

# Paint order.

test_that("overlapping elements paint in row order, whatever their style", {
  g <- grid::gTree(
    children = grid::gList(
      grid::circleGrob(
        npc(c(0.2, 0.5, 0.5)),
        npc(c(0.75, 0.75, 0.75)),
        r = grid::unit(c(10, 10, 6), "pt"),
        gp = grid::gpar(fill = c("red", "blue", "red"), col = NA)
      ),
      grid::rectGrob(
        npc(c(0.4, 0.5, 0.6)),
        npc(0.3),
        npc(0.2),
        npc(0.2),
        gp = grid::gpar(fill = c("red", "blue", "red"), col = NA)
      )
    )
  )
  expect_grid_parity(g, label = "paint order")
  s <- as_vellum(g, 2, 2, dpi = 72)
  # the third (red) circle lies on the second (blue) one
  expect_equal(px(s, 72, 36)[1:3], c(255L, 0L, 0L))
  # the third (red) rect overlaps the second (blue) one's right half
  expect_equal(px(s, 76, 101)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 67, 101)[1:3], c(0L, 0L, 255L))
  # points too: the third (red) point is drawn over the second (blue)
  g <- grid::pointsGrob(
    npc(c(0.2, 0.5, 0.5)),
    npc(c(0.5, 0.5, 0.5)),
    pch = 16,
    size = grid::unit(20, "pt"),
    gp = grid::gpar(col = c("red", "blue", "red"))
  )
  s <- as_vellum(g, 2, 1, dpi = 72)
  expect_equal(px(s, 72, 36)[1:3], c(255L, 0L, 0L))
})

test_that("a colour-mapped scatter is one grob in row order", {
  set.seed(1)
  n <- 400
  g <- grid::pointsGrob(
    npc(runif(n)),
    npc(runif(n)),
    pch = rep(c(16, 21, 17), length.out = n),
    size = grid::unit(8, "pt"),
    gp = grid::gpar(
      col = sample(c("red", "blue", "darkgreen", "orange"), n, TRUE),
      fill = sample(c("gold", "purple"), n, TRUE)
    )
  )
  expect_grid_parity(g, label = "colour-mapped scatter")
  # with one pch, the colours ride along per point in one grob
  g$pch <- 21
  expect_grid_parity(g, label = "colour-mapped filled scatter")
  expect_length(.node_children(.materialize(as_vellum(g, 2, 2))), 1L)
  g <- grid::rectGrob(
    npc(runif(50)),
    npc(runif(50)),
    npc(0.1),
    npc(0.1),
    gp = grid::gpar(fill = sample(c("red", "blue"), 50, TRUE), col = "black")
  )
  expect_grid_parity(g, label = "colour-mapped rects")
  expect_length(.node_children(.materialize(as_vellum(g, 2, 2))), 1L)
})

# Other grobs.

test_that("rounded rects, X-splines and Bezier curves are drawn", {
  g <- grid::gTree(
    children = grid::gList(
      grid::roundrectGrob(
        npc(0.3),
        npc(0.7),
        npc(0.4),
        npc(0.3),
        r = grid::unit(6, "pt"),
        gp = grid::gpar(fill = "gold", lwd = 2)
      ),
      grid::xsplineGrob(
        npc(c(0.55, 0.7, 0.95)),
        npc(c(0.55, 0.95, 0.55)),
        shape = 1,
        gp = grid::gpar(lwd = 4, col = "navy")
      ),
      grid::xsplineGrob(
        npc(c(0.1, 0.25, 0.4, 0.25)),
        npc(c(0.25, 0.4, 0.25, 0.1)),
        shape = -1,
        open = FALSE,
        gp = grid::gpar(fill = "darkgreen", col = NA)
      ),
      grid::bezierGrob(
        npc(c(0.55, 0.65, 0.85, 0.95)),
        npc(c(0.1, 0.45, 0.45, 0.1)),
        gp = grid::gpar(lwd = 3, col = "red")
      )
    )
  )
  expect_no_warning(expect_grid_parity(g, label = "other grobs"))
})

test_that("an X-spline with its own viewport is drawn in it once", {
  g <- grid::xsplineGrob(
    npc(c(0.1, 0.4, 0.6, 0.9)),
    npc(c(0.2, 0.8, 0.2, 0.8)),
    shape = 1,
    gp = grid::gpar(lwd = 3),
    vp = grid::viewport(width = 0.5, height = 0.5)
  )
  expect_grid_parity(g, label = "X-spline in a viewport")
})

test_that("a path's fill rule keeps its holes", {
  ring <- function(cx, r, clockwise) {
    t <- seq(0, 2 * pi, length.out = 41)[-41]
    if (clockwise) {
      t <- rev(t)
    }
    list(x = cx + r * cos(t), y = 0.5 + r * sin(t))
  }
  path <- function(cx, rule, clockwise) {
    outer <- ring(cx, 0.2, FALSE)
    inner <- ring(cx, 0.1, clockwise)
    grid::pathGrob(
      npc(c(outer$x, inner$x)),
      npc(c(outer$y, inner$y)),
      id = rep(1:2, each = 40),
      rule = rule,
      gp = grid::gpar(fill = "black", col = NA)
    )
  }
  g <- grid::gTree(
    children = grid::gList(
      path(0.25, "evenodd", FALSE), # hole
      path(0.75, "winding", FALSE) # no hole: both rings turn the same way
    )
  )
  expect_grid_parity(g, 2, 1, label = "path holes")
  s <- as_vellum(g, 2, 1, dpi = 72)
  expect_equal(px(s, 36, 36)[1:3], c(255L, 255L, 255L))
  expect_equal(px(s, 108, 36)[1:3], c(0L, 0L, 0L))
  # paths with a pathId are drawn one path each
  g <- grid::pathGrob(
    npc(c(0.1, 0.4, 0.4, 0.1, 0.6, 0.9, 0.9, 0.6)),
    npc(c(0.1, 0.1, 0.9, 0.9, 0.1, 0.1, 0.9, 0.9)),
    pathId = rep(1:2, each = 4),
    gp = grid::gpar(fill = c("red", "blue"), col = NA)
  )
  expect_grid_parity(g, 2, 1, label = "path ids")
})

# ggplot2.

test_that("a text-free ggplot matches grid's rendering", {
  skip_if_not_installed("ggplot2")
  df <- data.frame(x = c(1, 3, 2), y = c(1, 2, 3), g = c("a", "b", "c"))
  p <- ggplot2::ggplot(df, ggplot2::aes(x, y, fill = g)) +
    ggplot2::geom_tile(width = 0.8, height = 0.8) +
    ggplot2::geom_path(ggplot2::aes(group = 1), linewidth = 1.5) +
    ggplot2::theme_void() +
    ggplot2::theme(legend.position = "none")
  expect_grid_parity(p, width = 3, height = 2, label = "ggplot")
})

test_that("an arrow with per-segment ends and type is drawn as grid draws it", {
  g <- grid::segmentsGrob(
    npc(0.1),
    npc(c(0.3, 0.7)),
    npc(0.8),
    npc(c(0.3, 0.7)),
    arrow = grid::arrow(
      ends = c("last", "both"),
      type = c("open", "closed"),
      length = grid::unit(0.3, "in")
    ),
    gp = grid::gpar(fill = "black")
  )
  expect_grid_parity(g, width = 3, label = "per-segment arrows")
  skip_if_not_installed("ggplot2")
  # ggplot2 repeats the arrow once per segment of a colour-mapped path
  df <- data.frame(x = 1:10, y = sin(1:10))
  p <- ggplot2::ggplot(df, ggplot2::aes(x, y, colour = y)) +
    ggplot2::geom_path(arrow = grid::arrow(type = "closed")) +
    ggplot2::theme_void() +
    ggplot2::theme(legend.position = "none")
  expect_grid_parity(p, width = 4, height = 3, label = "ggplot path arrow")
  d <- data.frame(x = 1:3, y = 1:3, xend = 2:4, yend = c(3, 1, 2))
  p <- ggplot2::ggplot(d) +
    ggplot2::geom_curve(
      ggplot2::aes(x, y, xend = xend, yend = yend),
      arrow = grid::arrow()
    ) +
    ggplot2::theme_void()
  expect_grid_parity(p, width = 4, height = 3, label = "ggplot curve arrows")
})

test_that("a ggplot2 gradient fill spans each bar as grid's does", {
  skip_if_not_installed("ggplot2")
  skip_if(getRversion() < "4.1.0")
  df <- data.frame(x = c("a", "b"), y = c(1, 2))
  p <- ggplot2::ggplot(df, ggplot2::aes(x, y)) +
    ggplot2::geom_col(fill = grid::linearGradient(c("red", "blue"))) +
    ggplot2::theme_void()
  expect_grid_parity(p, 3, 2, colour = 5, label = "ggplot gradient")
})

# Gradient fills.

test_that("linear and radial gradients resolve over the grob's box", {
  skip_if(getRversion() < "4.1.0")
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(
        npc(0.3),
        npc(0.5),
        npc(0.4),
        npc(0.8),
        gp = grid::gpar(
          fill = grid::linearGradient(c("red", "blue")),
          col = NA
        )
      ),
      grid::circleGrob(
        npc(0.75),
        npc(0.5),
        grid::unit(0.3, "in"),
        gp = grid::gpar(
          fill = grid::radialGradient(
            c("gold", "darkgreen"),
            cx1 = 0.3,
            cy1 = 0.7
          ),
          col = NA
        )
      ),
      # a gradient on a grob that fills nothing is ignored
      grid::linesGrob(
        npc(c(0.1, 0.9)),
        npc(0.05),
        gp = grid::gpar(fill = grid::linearGradient(), lwd = 2)
      )
    )
  )
  expect_grid_parity(g, 3, 2, colour = 8, label = "gradients")
})

test_that("a tiling pattern fill is left empty with a warning", {
  skip_if(getRversion() < "4.1.0")
  tile <- grid::pattern(
    grid::circleGrob(r = 0.2, gp = grid::gpar(fill = "black")),
    width = 0.1,
    height = 0.1
  )
  g <- grid::rectGrob(gp = grid::gpar(fill = tile, col = "red"))
  expect_snapshot(s <- as_vellum(g, 1, 1, dpi = 20))
  expect_equal(px(s, 10, 10)[1:3], c(255L, 255L, 255L))
})

test_that("a gradient fills a path and a closed X-spline as grid's does", {
  skip_if(getRversion() < "4.1.0")
  g <- grid::gTree(
    children = grid::gList(
      grid::pathGrob(
        npc(c(0.05, 0.45, 0.45, 0.05, 0.15, 0.35, 0.35, 0.15)),
        npc(c(0.1, 0.1, 0.9, 0.9, 0.3, 0.3, 0.7, 0.7)),
        id = rep(1:2, each = 4),
        rule = "evenodd",
        gp = grid::gpar(fill = grid::linearGradient(c("red", "blue")), col = NA)
      ),
      grid::xsplineGrob(
        npc(c(0.55, 0.75, 0.95, 0.75)),
        npc(c(0.5, 0.9, 0.5, 0.1)),
        shape = -1,
        open = FALSE,
        gp = grid::gpar(
          fill = grid::linearGradient(c("gold", "darkgreen"), x2 = 0, y2 = 1),
          col = NA
        )
      )
    )
  )
  expect_grid_parity(g, 3, 2, colour = 8, label = "path and X-spline gradients")
})

# Rotated viewports.

test_that("rects and rasters turn with a rotated viewport", {
  img <- matrix(c("red", "blue", "gold", "darkgreen"), 2, 2)
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(
        npc(0.3),
        npc(0.5),
        npc(0.3),
        npc(0.15),
        just = c(0.2, 0.7),
        gp = grid::gpar(fill = "navy", col = NA)
      ),
      grid::rasterGrob(
        img,
        npc(0.7),
        npc(0.5),
        npc(0.3),
        npc(0.3),
        interpolate = FALSE
      )
    ),
    vp = grid::viewport(angle = 30)
  )
  expect_grid_parity(g, label = "rotated viewport")
})

test_that("a gradient turns with a rotated viewport", {
  lin <- grid::linearGradient(c("red", "blue"))
  rad <- grid::radialGradient(c("yellow", "darkgreen"), cx1 = 0.2)
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(
        npc(0.3),
        width = npc(0.35),
        height = npc(0.6),
        gp = grid::gpar(fill = lin, col = NA)
      ),
      grid::polygonGrob(
        npc(c(0.55, 0.9, 0.9)),
        npc(c(0.2, 0.2, 0.8)),
        gp = grid::gpar(fill = lin, col = NA)
      ),
      grid::circleGrob(
        npc(0.5),
        npc(0.85),
        npc(0.12),
        gp = grid::gpar(fill = rad, col = NA)
      )
    ),
    vp = grid::viewport(width = 0.7, height = 0.7, angle = 45)
  )
  expect_grid_parity(g, colour = 8, label = "turned gradients")
})

test_that("text turns with a rotated viewport", {
  g <- grid::textGrob(
    "WWWWWWWW",
    gp = grid::gpar(fontsize = 20),
    vp = grid::viewport(angle = 90)
  )
  box <- ink_box(as_vellum(g, 2, 2, dpi = 72))
  # set upright it would be wide and short; turned it is tall and narrow
  expect_gt(box[["y1"]] - box[["y0"]], 2 * (box[["x1"]] - box[["x0"]]))
})

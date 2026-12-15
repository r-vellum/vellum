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

# Markers.

# Graphical parameters inherited down the tree.

# Paint order.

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

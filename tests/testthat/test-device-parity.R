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

# Graphical parameters inherited down the tree.

# Paint order.

# Other grobs.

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

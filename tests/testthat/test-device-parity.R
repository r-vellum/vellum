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
  col <- scene_raster(s)[1, 115, ]
  expect_equal(sum(col < 128), 9, tolerance = 0.15)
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

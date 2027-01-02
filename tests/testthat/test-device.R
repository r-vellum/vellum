# Grid -> vellum translation (render grid/ggplot through vellum).

test_that("as_vellum translates core grid grobs (with a viewport) faithfully", {
  g <- grid::gTree(
    children = grid::gList(
      grid::rectGrob(gp = grid::gpar(fill = "white", col = NA)),
      grid::rectGrob(
        x = 0.3,
        y = 0.7,
        width = 0.2,
        height = 0.2,
        gp = grid::gpar(fill = "red", col = NA)
      ),
      grid::circleGrob(
        x = 0.7,
        y = 0.3,
        r = 0.12,
        gp = grid::gpar(fill = "blue", col = NA)
      )
    ),
    vp = grid::viewport(width = 0.8, height = 0.8)
  )
  s <- as_vellum(g, width = 4, height = 4, dpi = 100, bg = "white")
  # the 0.8 vp maps page npc 0.1..0.9; child rect at vp-npc(0.3,0.7) -> page ~ (0.34, 0.66)
  expect_equal(
    px(s, round(0.34 * 400), round((1 - 0.66) * 400))[1:3],
    c(255L, 0L, 0L)
  )
  expect_equal(
    px(s, round(0.66 * 400), round((1 - 0.34) * 400))[1:3],
    c(0L, 0L, 255L)
  )
})

test_that("per-element (vector) colours stay in one batched vellum grob", {
  # three points, three colours -> one marker grob with per-point colours.
  g <- grid::pointsGrob(
    c(0.25, 0.5, 0.75),
    c(0.5, 0.5, 0.5),
    pch = 19,
    gp = grid::gpar(col = c("red", "green", "blue"))
  )
  s <- as_vellum(g, width = 3, height = 1, dpi = 100, bg = "white")
  expect_gt(px(s, 75, 50)[1], 150L) # red point (x=0.25*300)
  expect_gt(px(s, 150, 50)[2], 100L) # green point
  expect_gt(px(s, 225, 50)[3], 150L) # blue point
  expect_length(.node_children(.materialize(s)), 1L)
})

test_that("near-equal continuous styles are not merged into one group", {
  # two points with sizes differing below format()'s precision must stay distinct
  # (exact grouping), so each keeps its own style.
  g <- grid::pointsGrob(
    c(0.3, 0.7),
    c(0.5, 0.5),
    pch = 19,
    size = grid::unit(c(2, 2 + 1e-7), "mm"),
    gp = grid::gpar(col = c("red", "blue"))
  )
  s <- as_vellum(g, 3, 1, dpi = 100)
  expect_equal(length(s@bstate$build$kids), 2L) # two marker grobs, not one
})

test_that("same-style elements batch together unless that reorders an overlap", {
  key <- c(1L, 2L, 1L, 2L)
  apart <- .gv_bbox(c(1, 2, 3, 4), 1, 0.1)
  # nothing overlaps: one batch per style, in order of first appearance
  expect_equal(.gv_batches(key, apart), c(1L, 2L, 1L, 2L))
  # the third element lies on the second: it may not join the first batch
  stacked <- .gv_bbox(c(1, 2, 2, 4), 1, 0.1)
  expect_equal(.gv_batches(key, stacked), c(1L, 2L, 3L, 2L))
  # without extents only consecutive runs batch
  g <- .gv_groups(list(col = c("a", "b", "a", "a")), 4L)
  expect_equal(g, list(1L, 2L, 3:4))
})

test_that("pch maps to the right vellum marker shape", {
  shape <- function(pch) .gv_pch_specs[[as.character(pch)]]$parts[[1]]$shape
  style <- function(pch) .gv_pch_specs[[as.character(pch)]]$style
  # down-pointing triangles map to triangle_down (not the up-triangle fallback)
  expect_equal(shape(6), "triangle_down")
  expect_equal(shape(25), "triangle_down")
  expect_equal(style(25), "filled") # 21-25 use gp$fill, not col-as-fill
  # up-triangles still map to triangle
  expect_equal(shape(2), "triangle")
  expect_equal(shape(24), "triangle")
  # every symbol R draws has a spec
  expect_setequal(names(.gv_pch_specs), as.character(0:25))
})

test_that("a grob it cannot draw is left out with one warning per class", {
  odd <- grid::grob(name = "odd", cl = "oddgrob")
  g <- grid::gTree(
    children = grid::gList(
      odd,
      grid::editGrob(odd, name = "odd2"),
      grid::rectGrob(gp = grid::gpar(fill = "red"))
    )
  )
  expect_snapshot(s <- as_vellum(g, 1, 1, dpi = 20))
  expect_equal(px(s, 10, 10)[1:3], c(255L, 0L, 0L))
  # an empty grob is not a missing one
  expect_no_warning(as_vellum(grid::nullGrob(), 1, 1, dpi = 20))
  skip_if(getRversion() < "4.2.0")
  # a compositing group is left out rather than drawn without its operator
  grp <- grid::groupGrob(grid::rectGrob(gp = grid::gpar(fill = "blue")))
  expect_warning(s <- as_vellum(grp, 1, 1, dpi = 20), "GridGroup")
  expect_equal(px(s, 10, 10)[1:3], c(255L, 255L, 255L))
})

test_that("a ggplot renders through vellum without error", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg, colour = factor(cyl))) +
    ggplot2::geom_point() +
    ggplot2::geom_smooth(method = "lm", se = FALSE, formula = y ~ x)
  f <- withr::local_tempfile(fileext = ".png")
  expect_no_error(vl_render_grid(p, f, width = 6, height = 4, dpi = 100))
  expect_gt(file.size(f), 0)
})

test_that("labels with a size and a colour each stay one text grob", {
  x <- seq(0.1, 0.9, length.out = 8)
  g <- grid::textGrob(
    LETTERS[1:8],
    x = x,
    gp = grid::gpar(fontsize = 8:15, cex = 1.5, col = rainbow(8))
  )
  s <- as_vellum(g, 4, 1, dpi = 72)
  expect_length(.node_children(.materialize(s)), 1L)
  # drawn as one label per grob at its own size and colour
  ref <- vl_scene(4, 1, dpi = 72, bg = "white")
  for (i in 1:8) {
    ref <- vl_draw(
      ref,
      vl_text_grob(
        LETTERS[i],
        vl_unit(x[i] * 4, "in"),
        vl_unit(0.5, "in"),
        gp = vl_gpar(fontsize = (7 + i) * 1.5, col = rainbow(8)[i])
      )
    )
  }
  expect_identical(vl_scene_raster(s), vl_scene_raster(ref))
})

test_that("text keeps grid's bold and italic faces", {
  g <- grid::textGrob(
    c("a", "b", "c", "d"),
    x = c(0.2, 0.4, 0.6, 0.8),
    gp = grid::gpar(fontface = c("plain", "bold", "italic", "bold.italic"))
  )
  s <- as_vellum(g, 3, 1, dpi = 72)
  faces <- vapply(
    .node_children(.materialize(s)),
    function(k) k@gp@fontface %||% "plain",
    character(1)
  )
  expect_equal(faces, c("plain", "bold", "italic", "bold.italic"))
  # a face set on a parent reaches its children
  g <- grid::gTree(
    children = grid::gList(grid::textGrob("a")),
    gp = grid::gpar(fontface = "bold")
  )
  s <- as_vellum(g, 1, 1, dpi = 72)
  expect_equal(.node_children(.materialize(s))[[1]]@gp@fontface, "bold")
})

test_that("functions that take a scene take a ggplot or a grid grob", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  f <- withr::local_tempfile(fileext = ".png")
  vl_render(p, f)
  expect_true(file.exists(f))
  expect_identical(vl_scene_svg(p), vl_scene_svg(as_vellum(p)))
  g <- grid::rectGrob(
    width = 0.2,
    height = 0.2,
    gp = grid::gpar(fill = "red", col = NA)
  )
  # the hit grob is unnamed (NA); nothing is drawn in the corner (NULL)
  expect_identical(vl_hit_test(g, 0.5, 0.5), NA_character_)
  expect_null(vl_hit_test(g, 0.05, 0.05))
  expect_identical(vl_scene_svg(g), vl_scene_svg(as_vellum(g)))
  expect_s3_class(vl_display(g), "vellum::vellum_scene")
})

test_that("a ggplot's data_id and tooltip columns key the marks drawn per row", {
  skip_if_not_installed("ggplot2")
  d <- data.frame(
    g = c("a", "b", "c", "d"),
    v = c(1, 3, 2, 4),
    am = c(0, 0, 1, 1)
  )
  p <- ggplot2::ggplot(
    d,
    ggplot2::aes(g, v, data_id = g, tooltip = paste("value", v))
  ) +
    ggplot2::geom_col() +
    ggplot2::geom_point(shape = 11) +
    ggplot2::geom_text(ggplot2::aes(label = g)) +
    ggplot2::geom_line(ggplot2::aes(group = 1)) +
    ggplot2::facet_wrap(~am)
  el <- vl_scene_model(p)$elements
  keyed <- el[!is.na(el$key), ]
  expect_setequal(unique(keyed$mark), c("rect", "path", "text"))
  for (m in c("rect", "path", "text")) {
    expect_setequal(keyed$key[keyed$mark == m], d$g)
  }
  tips <- vapply(keyed$meta, function(r) r$tooltip, "")
  expect_identical(tips, paste("value", d$v[match(keyed$key, d$g)]))
  expect_match(vl_scene_svg(p), 'data-key="b"', fixed = TRUE)
  # the plot the user holds is unchanged
  expect_identical(p$layers[[1]]$geom, ggplot2::GeomCol)
})

test_that("a layer's own data_id keys its points, under polar coordinates too", {
  skip_if_not_installed("ggplot2")
  d <- data.frame(x = 1:3, y = c(2, 1, 3), id = c("a", "b", "c"))
  p <- ggplot2::ggplot(d, ggplot2::aes(x, y)) +
    suppressWarnings(ggplot2::geom_point(ggplot2::aes(data_id = id))) +
    ggplot2::geom_line()
  el <- vl_scene_model(p)$elements
  expect_setequal(el$key[!is.na(el$key)], d$id)
  el <- vl_scene_model(p + ggplot2::coord_polar())$elements
  expect_setequal(el$key[!is.na(el$key)], d$id)
})

test_that("a ggplot without identity columns draws as before", {
  skip_if_not_installed("ggplot2")
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) + ggplot2::geom_point()
  expect_true(all(is.na(vl_scene_model(as_vellum(p))$elements$key)))
})

test_that("as_vellum() leaves the user's active graphics device current", {
  f1 <- withr::local_tempfile(fileext = ".png")
  f2 <- withr::local_tempfile(fileext = ".png")
  grDevices::png(f1)
  d1 <- grDevices::dev.cur()
  grDevices::png(f2)
  d2 <- grDevices::dev.cur()
  on.exit(
    {
      grDevices::dev.off(d2)
      grDevices::dev.off(d1)
    },
    add = TRUE
  )
  grDevices::dev.set(d2)
  as_vellum(grid::rectGrob())
  expect_identical(grDevices::dev.cur(), d2)
  grDevices::dev.set(d1)
  as_vellum(grid::rectGrob())
  expect_identical(grDevices::dev.cur(), d1)
})

test_that("as_vellum() of a ggplot opens no device and writes no Rplots.pdf", {
  skip_if_not_installed("ggplot2")
  withr::local_dir(withr::local_tempdir())
  before <- grDevices::dev.list()
  p <- ggplot2::ggplot(mtcars, ggplot2::aes(wt, mpg)) +
    ggplot2::geom_point()
  as_vellum(p)
  expect_identical(grDevices::dev.list(), before)
  expect_false(file.exists("Rplots.pdf"))
})

test_that("a grid line type above 6 cycles back through 1 to 6, as in R", {
  line <- function(lty) {
    grid::linesGrob(
      x = c(0.1, 0.9),
      y = c(0.5, 0.5),
      gp = grid::gpar(col = "black", lwd = 4, lty = lty)
    )
  }
  expect_identical(
    vl_scene_svg(as_vellum(line(8), width = 2, height = 1)),
    vl_scene_svg(as_vellum(line(2), width = 2, height = 1))
  )
})

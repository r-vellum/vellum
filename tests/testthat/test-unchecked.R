test_that("new_vl_gpar() builds the object vl_gpar() builds", {
  expect_identical(new_vl_gpar(), vl_gpar())
  expect_identical(
    new_vl_gpar(col = "red", fontsize = 10, fontface = "bold", lty = 2),
    vl_gpar(col = "red", fontsize = 10, fontface = "bold", lty = 2)
  )
  expect_identical(
    new_vl_gpar(fontface = 3, fontweight = "semibold", features = c(tnum = 1L)),
    vl_gpar(fontface = 3, fontweight = "semibold", features = c(tnum = 1L))
  )
  g <- new_vl_gpar(fill = vl_linear_gradient(c("red", "blue")), alpha = 0.5)
  expect_identical(
    g,
    vl_gpar(fill = vl_linear_gradient(c("red", "blue")), alpha = 0.5)
  )
  expect_identical(g@alpha, 0.5)
})

test_that("new_vl_unit() builds the unit vl_unit() builds", {
  expect_identical(new_vl_unit(c(0.1, 0.5)), vl_unit(c(0.1, 0.5)))
  expect_identical(
    new_vl_unit(c(1, 2, 3), c("mm", "npc", "native")),
    vl_unit(c(1, 2, 3), c("mm", "npc", "native"))
  )
  expect_identical(new_vl_unit(c(a = 1), "pt"), vl_unit(c(a = 1), "pt"))
  # what it does not build itself, vl_unit() does
  expect_identical(new_vl_unit(2, "cm"), vl_unit(2, "cm"))
  expect_identical(new_vl_unit(1:2, "mm"), vl_unit(1:2, "mm"))
  expect_identical(new_vl_unit(double(), "mm"), vl_unit(double(), "mm"))
})

test_that("new_vl_viewport() builds the viewport vl_viewport() builds", {
  expect_identical(new_vl_viewport(), vl_viewport())
  expect_identical(
    new_vl_viewport(
      x = 0.25,
      width = vl_unit(30, "mm"),
      xscale = c(1L, 10L),
      row = 2,
      col = 1,
      clip = TRUE,
      gp = vl_gpar(col = "grey"),
      name = "panel-1",
      blend = "multiply",
      default_units = "mm"
    ),
    vl_viewport(
      x = 0.25,
      width = vl_unit(30, "mm"),
      xscale = c(1L, 10L),
      row = 2,
      col = 1,
      clip = TRUE,
      gp = vl_gpar(col = "grey"),
      name = "panel-1",
      blend = "multiply",
      default_units = "mm"
    )
  )
})

test_that("new_vl_text_grob() builds the grob vl_text_grob() builds", {
  gp <- vl_gpar(fontsize = 9, col = "grey30", features = c(tnum = 1L))
  expect_identical(new_vl_text_grob("a"), vl_text_grob("a"))
  expect_identical(
    new_vl_text_grob(
      c("1", "2", "3"),
      x = c(0.1, 0.5, 0.9),
      y = vl_unit(2, "mm"),
      just = c("centre", "top"),
      rot = 90L,
      gp = gp,
      name = "ticks",
      align = "center"
    ),
    vl_text_grob(
      c("1", "2", "3"),
      x = c(0.1, 0.5, 0.9),
      y = vl_unit(2, "mm"),
      just = c("centre", "top"),
      rot = 90L,
      gp = gp,
      name = "ticks",
      align = "center"
    )
  )
  expect_identical(new_vl_text_grob(1:2), vl_text_grob(1:2))
  expect_identical(
    new_vl_text_grob(vl_md("**a**")),
    vl_text_grob(vl_md("**a**"))
  )
  # set in a box, styled per label or keyed: built by vl_text_grob()
  expect_identical(
    new_vl_text_grob("a b c", width = vl_unit(5, "mm"), align = "right"),
    vl_text_grob("a b c", width = vl_unit(5, "mm"), align = "right")
  )
  expect_identical(
    new_vl_text_grob(c("a", "b"), col = c("red", "blue"), key = c("k1", "k2")),
    vl_text_grob(c("a", "b"), col = c("red", "blue"), key = c("k1", "k2"))
  )
  per <- vl_gpar(fontsize = c(8, 12))
  expect_identical(
    new_vl_text_grob(c("a", "b"), gp = per),
    vl_text_grob(c("a", "b"), gp = per)
  )
})

test_that("new_vl_lines_grob() builds the grob vl_lines_grob() builds", {
  gp <- vl_gpar(col = "steelblue", lwd = 2, lty = "dashed", alpha = 0.5)
  expect_identical(new_vl_lines_grob(0:1, 0:1), vl_lines_grob(0:1, 0:1))
  expect_identical(
    new_vl_lines_grob(
      vl_unit(c(1, 2, 3), "native"),
      vl_unit(c(3, 1, 2), "native"),
      sketch = vl_sketch(seed = 2),
      gp = gp,
      name = "line-1",
      id = "series-a",
      key = "a"
    ),
    vl_lines_grob(
      vl_unit(c(1, 2, 3), "native"),
      vl_unit(c(3, 1, 2), "native"),
      sketch = vl_sketch(seed = 2),
      gp = gp,
      name = "line-1",
      id = "series-a",
      key = "a"
    )
  )
  expect_identical(
    new_vl_lines_grob(c(1, 2), c(3, 4), default_units = "mm"),
    vl_lines_grob(c(1, 2), c(3, 4), default_units = "mm")
  )
  # a summed unit, as a marker offset from a data position builds
  sx <- vl_unit(c(1, 2), "native") + vl_unit(c(0.5, -0.5), "mm")
  expect_identical(new_vl_lines_grob(sx, 1:2), vl_lines_grob(sx, 1:2))
  # a whole double key is written in full, as the checked constructor writes it
  expect_identical(
    new_vl_lines_grob(0:1, 0:1, key = 1e5),
    vl_lines_grob(0:1, 0:1, key = 1e5)
  )
  expect_identical(new_vl_lines_grob(0:1, 0:1, key = 1e5)@keys, "100000")
  # an arrow, a width profile or recycled coordinates: built by vl_lines_grob()
  expect_identical(
    new_vl_lines_grob(0:1, 0:1, arrow = vl_arrow()),
    vl_lines_grob(0:1, 0:1, arrow = vl_arrow())
  )
  expect_identical(
    new_vl_lines_grob(0:2, 0:2, lwd_profile = c(1, 2, 1)),
    vl_lines_grob(0:2, 0:2, lwd_profile = c(1, 2, 1))
  )
  expect_identical(new_vl_lines_grob(0:2, 0.5), vl_lines_grob(0:2, 0.5))
  expect_error(new_vl_lines_grob(0:2, 0:1), "same length")
})

test_that("new_vl_path_grob() builds the grob vl_path_grob() builds", {
  gp <- vl_gpar(col = "grey20", fill = NA)
  x <- c(0, 1, 1, 0.2, 0.8, 0.5)
  y <- c(0, 0, 1, 0.1, 0.1, 0.6)
  expect_identical(new_vl_path_grob(x, y), vl_path_grob(x, y))
  # sub-paths in order, and interleaved ones gathered
  for (pid in list(
    rep(1:2, each = 3),
    c(1, 2, 1, 2, 1, 2),
    c("b", "a", "b", "a", "a", "b")
  )) {
    expect_identical(
      new_vl_path_grob(x, y, path_id = pid, rule = "evenodd", gp = gp),
      vl_path_grob(x, y, path_id = pid, rule = "evenodd", gp = gp)
    )
  }
  sx <- vl_unit(rep(0.5, 6), "npc") + vl_unit(x, "mm")
  expect_identical(
    new_vl_path_grob(sx, y, path_id = rep(1:2, each = 3), key = "k"),
    vl_path_grob(sx, y, path_id = rep(1:2, each = 3), key = "k")
  )
  expect_identical(
    new_vl_path_grob(x, y, key = 1e5),
    vl_path_grob(x, y, key = 1e5)
  )
  # an id per point (the deprecated grouping) or a misfit path_id: checked
  expect_error(new_vl_path_grob(x, y, path_id = 1:2), "one value per point")
  expect_error(new_vl_path_grob(x, y, rule = "nonzero"), "rule")
})

test_that("scenes drawn from the unchecked constructors render as the checked ones", {
  mk <- function(gpar, viewport, text) {
    vl_scene(2, 1, dpi = 72) |>
      vl_push(viewport(
        x = 0.5,
        width = 0.8,
        xscale = c(0, 10),
        gp = gpar(col = "steelblue", fontsize = 11)
      )) |>
      vl_draw(text(
        c("1", "5", "9"),
        x = c(1, 5, 9),
        default_units = "native"
      )) |>
      vl_pop()
  }
  expect_identical(
    vl_scene_svg(mk(new_vl_gpar, new_vl_viewport, new_vl_text_grob)),
    vl_scene_svg(mk(vl_gpar, vl_viewport, vl_text_grob))
  )
})

test_that("lines and paths from the unchecked constructors render as the checked ones", {
  mk <- function(lines, path) {
    vl_scene(2, 1, dpi = 72) |>
      vl_push(vl_viewport(xscale = c(0, 10), yscale = c(0, 10))) |>
      vl_draw(lines(
        vl_unit(c(1, 4, 9), "native"),
        vl_unit(c(2, 8, 3), "native"),
        gp = vl_gpar(col = "steelblue", lwd = 2)
      )) |>
      vl_draw(path(
        vl_unit(rep(5, 6), "native") + vl_unit(c(0, 2, -2, 0, 2, -2), "mm"),
        vl_unit(rep(5, 6), "native") + vl_unit(c(2, -1, -1, -2, 1, 1), "mm"),
        path_id = rep(1:2, each = 3),
        gp = vl_gpar(col = "firebrick", fill = NA)
      )) |>
      vl_pop()
  }
  expect_identical(
    vl_scene_svg(mk(new_vl_lines_grob, new_vl_path_grob)),
    vl_scene_svg(mk(vl_lines_grob, vl_path_grob))
  )
})

test_that("the unchecked constructors store the attributes in the checked ones' order", {
  # identical() compares attributes as a set; the order shows in a
  # serialised scene and in hashes of it
  same_order <- function(a, b) {
    expect_identical(names(attributes(a)), names(attributes(b)))
  }
  same_order(new_vl_gpar(col = "red", lwd = 2), vl_gpar(col = "red", lwd = 2))
  same_order(new_vl_viewport(row = 1, col = 2), vl_viewport(row = 1, col = 2))
  same_order(new_vl_text_grob("a", rot = 90), vl_text_grob("a", rot = 90))
  same_order(new_vl_lines_grob(0:1, 0:1), vl_lines_grob(0:1, 0:1))
  same_order(
    new_vl_path_grob(0:2, 0:2, path_id = c(1, 1, 2)),
    vl_path_grob(0:2, 0:2, path_id = c(1, 1, 2))
  )
})

test_that("the unchecked constructors match the checked ones in this session", {
  local_mocked_bindings(.unchecked = new.env(parent = emptyenv()))
  expect_true(.unchecked_ok())
  expect_true(.unchecked$ok)
})

test_that("the unchecked constructors use the checked ones when they would differ", {
  local_mocked_bindings(.unchecked = new.env(parent = emptyenv()))
  # an S7 storage change makes the copied attributes describe another object
  local_mocked_bindings(
    .s7_build = function(cls, args) structure(list(), class = "not_s7")
  )
  expect_false(.unchecked_ok())
  # every constructor now checks its arguments and builds the S7 object
  expect_error(new_vl_gpar(lwd = -1), "lwd")
  expect_identical(new_vl_gpar(col = "red"), vl_gpar(col = "red"))
  expect_identical(new_vl_viewport(name = "a"), vl_viewport(name = "a"))
  expect_identical(new_vl_text_grob("a"), vl_text_grob("a"))
  expect_identical(new_vl_lines_grob(0:1, 0:1), vl_lines_grob(0:1, 0:1))
  expect_identical(new_vl_path_grob(0:2, 0:2), vl_path_grob(0:2, 0:2))
  expect_error(new_vl_unit(1, "furlong"))
  expect_identical(new_vl_unit(c(1, 2), "mm"), vl_unit(c(1, 2), "mm"))
  # the answer is kept for the session
  expect_false(.unchecked$ok)
})

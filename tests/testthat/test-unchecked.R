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

test_that("the unchecked constructors store the attributes in the checked ones' order", {
  # identical() compares attributes as a set; the order shows in a
  # serialised scene and in hashes of it
  same_order <- function(a, b) {
    expect_identical(names(attributes(a)), names(attributes(b)))
  }
  same_order(new_vl_gpar(col = "red", lwd = 2), vl_gpar(col = "red", lwd = 2))
  same_order(new_vl_viewport(row = 1, col = 2), vl_viewport(row = 1, col = 2))
  same_order(new_vl_text_grob("a", rot = 90), vl_text_grob("a", rot = 90))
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
  expect_error(new_vl_unit(1, "furlong"))
  expect_identical(new_vl_unit(c(1, 2), "mm"), vl_unit(c(1, 2), "mm"))
  # the answer is kept for the session
  expect_false(.unchecked$ok)
})

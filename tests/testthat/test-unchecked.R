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
  g <- new_vl_gpar(fill = linear_gradient(c("red", "blue")), alpha = 0.5)
  expect_identical(
    g,
    vl_gpar(fill = linear_gradient(c("red", "blue")), alpha = 0.5)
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

test_that("new_text_grob() builds the grob text_grob() builds", {
  gp <- vl_gpar(fontsize = 9, col = "grey30", features = c(tnum = 1L))
  expect_identical(new_text_grob("a"), text_grob("a"))
  expect_identical(
    new_text_grob(
      c("1", "2", "3"),
      x = c(0.1, 0.5, 0.9),
      y = vl_unit(2, "mm"),
      just = c("centre", "top"),
      rot = 90L,
      gp = gp,
      name = "ticks",
      align = "center"
    ),
    text_grob(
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
  expect_identical(new_text_grob(1:2), text_grob(1:2))
  expect_identical(new_text_grob(md("**a**")), text_grob(md("**a**")))
  # set in a box, styled per label or keyed: built by text_grob()
  expect_identical(
    new_text_grob("a b c", width = vl_unit(5, "mm"), align = "right"),
    text_grob("a b c", width = vl_unit(5, "mm"), align = "right")
  )
  expect_identical(
    new_text_grob(c("a", "b"), col = c("red", "blue"), key = c("k1", "k2")),
    text_grob(c("a", "b"), col = c("red", "blue"), key = c("k1", "k2"))
  )
  per <- vl_gpar(fontsize = c(8, 12))
  expect_identical(
    new_text_grob(c("a", "b"), gp = per),
    text_grob(c("a", "b"), gp = per)
  )
})

test_that("scenes drawn from the unchecked constructors render as the checked ones", {
  mk <- function(gpar, viewport, text) {
    vl_scene(2, 1, dpi = 72) |>
      push(viewport(
        x = 0.5,
        width = 0.8,
        xscale = c(0, 10),
        gp = gpar(col = "steelblue", fontsize = 11)
      )) |>
      draw(text(c("1", "5", "9"), x = c(1, 5, 9), default_units = "native")) |>
      pop()
  }
  expect_identical(
    scene_svg(mk(new_vl_gpar, new_vl_viewport, new_text_grob)),
    scene_svg(mk(vl_gpar, vl_viewport, text_grob))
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
  same_order(new_text_grob("a", rot = 90), text_grob("a", rot = 90))
})

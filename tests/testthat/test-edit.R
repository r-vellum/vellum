test_that("node_names lists named grobs", {
  s <- vl_scene() |>
    vl_draw(vl_rect_grob(name = "bg")) |>
    vl_draw(vl_circle_grob(name = "dot")) |>
    vl_draw(vl_rect_grob()) # unnamed
  expect_equal(vl_node_names(s), c("bg", "dot"))
})

test_that("scenes are immutable values: branching does not alias (copy-on-write)", {
  # Two grobs drawn onto the same base must not contaminate each other or the base.
  s1 <- vl_push(vl_scene(), vl_viewport(name = "vp1"))
  a <- vl_draw(s1, vl_rect_grob(name = "A"))
  b <- vl_draw(s1, vl_rect_grob(name = "B"))
  expect_equal(vl_node_names(s1), "vp1")
  expect_equal(vl_node_names(a), c("vp1", "A"))
  expect_equal(vl_node_names(b), c("vp1", "B"))
})

test_that("branching diverges correctly across push/pop", {
  base <- vl_scene() |>
    vl_draw(vl_rect_grob(name = "R0")) |>
    vl_push(vl_viewport(name = "P")) |>
    vl_draw(vl_rect_grob(name = "R1"))
  b1 <- base |>
    vl_draw(vl_rect_grob(name = "X")) |>
    vl_pop() |>
    vl_draw(vl_rect_grob(name = "topX"))
  b2 <- base |> vl_draw(vl_rect_grob(name = "Y"))
  expect_equal(vl_node_names(base), c("R0", "P", "R1"))
  expect_equal(vl_node_names(b1), c("R0", "P", "R1", "X", "topX"))
  expect_equal(vl_node_names(b2), c("R0", "P", "R1", "Y"))
  expect_equal(vl_node_names(base), c("R0", "P", "R1")) # base still intact after both branches
})

test_that("vl_pop(n) never ascends past the root and ignores n < 0", {
  s <- vl_scene() |>
    vl_push(vl_viewport(name = "p")) |>
    vl_pop(5) |>
    vl_draw(vl_rect_grob(name = "g"))
  expect_equal(vl_node_names(s), c("p", "g")) # 'g' lands at the root, not in a phantom frame
  expect_no_error(.scene_to_backend(
    vl_scene() |> vl_push(vl_viewport()) |> vl_pop(-1)
  ))
})

test_that("get_node returns the named grob; missing errors", {
  s <- vl_scene() |>
    vl_draw(vl_rect_grob(name = "bg", gp = vl_gpar(fill = "red")))
  expect_equal(vl_get_node(s, "bg")@gp@fill, "red")
  expect_error(vl_get_node(s, "nope"), "No node named")
})

test_that("edit_node changes a property and is reflected in the render", {
  s <- white_scene() |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = "red", col = NA),
      name = "box"
    ))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L))

  s2 <- vl_edit_node(s, "box", gp = vl_gpar(fill = "blue", col = NA))
  expect_equal(px(s2, 50, 50)[1:3], c(0L, 0L, 255L))
  # original scene is unchanged (immutability)
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L))
})

test_that("named viewports are found by name too", {
  s <- vl_scene() |>
    vl_push(vl_viewport(name = "panel")) |>
    vl_draw(vl_rect_grob(name = "inner"))
  expect_true(all(c("panel", "inner") %in% vl_node_names(s)))
})

test_that("an edit rebuilds nodes without dropping any property", {
  # `.modify_at()` and `.scene_with_root()` construct fresh objects (see the
  # comments there: writing into an existing one is O(tree)), so they have to
  # name every property. If gtree or vellum_scene gains one, this fails.
  s <- vl_scene(width = 3, height = 2, dpi = 123, bg = "#eeddcc") |>
    vl_describe(title = "t", desc = "d") |>
    vl_push(vl_viewport(
      name = "panel",
      xscale = c(0, 10),
      clip = TRUE,
      cache = TRUE
    )) |>
    vl_draw(vl_rect_grob(
      name = "box",
      gp = vl_gpar(fill = "red", col = NA),
      key = "k1",
      meta = list(list(a = 1)),
      id = "i1"
    )) |>
    vl_pop()
  s <- vl_edit_node(s, "box", gp = vl_gpar(fill = "grey", col = NA)) # materialise

  before <- vl_get_node(s, "panel")
  s2 <- vl_edit_node(s, "box", gp = vl_gpar(fill = "blue", col = NA))
  after <- vl_get_node(s2, "panel")

  # every gtree property survives the rebuild except `nid`, which is re-stamped
  keep <- setdiff(names(S7::props(before)), c("nid", "children"))
  expect_equal(S7::props(after)[keep], S7::props(before)[keep])
  expect_false(identical(after@nid, before@nid))
  expect_length(after@children, length(before@children))

  # ... and every scene property except `root`/`bstate`/`cid`
  keep <- setdiff(names(S7::props(s)), c("root", "bstate", "cid"))
  expect_equal(S7::props(s2)[keep], S7::props(s)[keep])
  expect_null(s2@bstate)
  expect_false(identical(s2@cid, s@cid))

  # the edit still lands, and untouched siblings keep their identity
  expect_equal(vl_get_node(s2, "box")@gp@fill, "blue")
  expect_equal(vl_get_node(s2, "box")@keys, vl_get_node(s, "box")@keys)
})

test_that("edit_node reads a bare number in the constructor's units", {
  s <- vl_scene() |>
    vl_draw(vl_points_grob(c(0.1, 0.9), 0.5, name = "p")) |>
    vl_draw(vl_rect_grob(name = "r"))
  p <- vl_get_node(vl_edit_node(s, "p", x = 0.3, size = 4), "p")
  expect_equal(p@x, vl_unit(c(0.3, 0.3), "npc"))
  # A point size is millimetres, as in vl_points_grob().
  expect_equal(p@size, vl_unit(c(4, 4), "mm"))
  r <- vl_get_node(vl_edit_node(s, "r", x = 2, default_units = "native"), "r")
  expect_equal(r@x, vl_unit(2, "native"))
})

test_that("edit_node makes the constructor's checks", {
  s <- vl_scene() |> vl_draw(vl_circle_grob(name = "c"))
  expect_error(vl_edit_node(s, "c", r = -1), "non-negative")
  expect_error(vl_edit_node(s, "c", x = "a"), "numeric")
  expect_error(vl_edit_node(s, "c", 0.5), "must be named")
  expect_error(vl_edit_node(s, "c", x = 0.2, all = NA), "TRUE")
})

test_that("edit_node checks the element count at the edit, not the render", {
  s <- vl_scene() |>
    vl_draw(vl_points_grob(c(0.1, 0.5, 0.9), c(0.2, 0.4, 0.6), name = "p"))
  expect_error(vl_edit_node(s, "p", x = c(0.1, 0.2)), "compatible lengths")
  # Changing the count with every varying property: the constant ones follow.
  s2 <- vl_edit_node(s, "p", x = c(0.1, 0.2), y = c(0.3, 0.4))
  p <- vl_get_node(s2, "p")
  expect_equal(length(p@size), 2L)
  expect_identical(p@shape, c("circle", "circle"))
  expect_no_error(.scene_to_backend(s2))
})

test_that("edit_node requires keys to follow a new element count", {
  s <- vl_scene() |>
    vl_draw(vl_points_grob(c(0.1, 0.9), 0.5, key = c("a", "b"), name = "p"))
  expect_error(vl_edit_node(s, "p", x = c(0.1, 0.5, 0.9)), "keys")
  s2 <- vl_edit_node(s, "p", x = c(0.1, 0.5, 0.9), keys = c("a", "b", "c"))
  expect_identical(vl_get_node(s2, "p")@keys, c("a", "b", "c"))
})

test_that("vl_edit_node(all = TRUE) edits every node with the name", {
  s <- vl_scene() |>
    vl_draw(vl_rect_grob(name = "box")) |>
    vl_push(vl_viewport(name = "inner")) |>
    vl_draw(vl_rect_grob(name = "box"))
  fills <- function(sc) {
    out <- character()
    walk <- function(n) {
      if (identical(.node_name(n), "box")) {
        out <<- c(out, n@gp@fill %||% NA)
      }
      lapply(.node_children(n), walk)
    }
    walk(.materialize(sc))
    out
  }
  one <- vl_edit_node(s, "box", gp = vl_gpar(fill = "red"))
  every <- vl_edit_node(s, "box", gp = vl_gpar(fill = "red"), all = TRUE)
  expect_identical(sum(fills(one) == "red", na.rm = TRUE), 1L)
  expect_identical(fills(every), c("red", "red"))
})

test_that("edit_node keeps a text path's offset a number of points", {
  s <- vl_scene() |>
    vl_draw(vl_text_path_grob("abc", c(0.1, 0.9), c(0.5, 0.5), name = "tp"))
  tp <- vl_get_node(vl_edit_node(s, "tp", offset = 3), "tp")
  expect_identical(tp@offset, 3)
})

test_that("edit_node reads a hexagon's width and height in default_units", {
  s <- vl_scene() |>
    vl_draw(vl_hexagon_grob(0.5, 0.5, width = 0.1, height = 0.1, name = "h"))
  h <- vl_get_node(vl_edit_node(s, "h", width = 0.2, height = 0.3), "h")
  expect_equal(h@width, vl_unit(0.2, "npc"))
  expect_equal(h@height, vl_unit(0.3, "npc"))
  h <- vl_get_node(
    vl_edit_node(s, "h", width = 2, default_units = "native"),
    "h"
  )
  expect_equal(h@width, vl_unit(2, "native"))
  expect_error(vl_edit_node(s, "h", width = -1), "non-negative")
})

test_that("edit_node reads a line's cap as millimetres", {
  s <- vl_scene() |>
    vl_draw(vl_lines_grob(c(0.1, 0.9), c(0.1, 0.9), name = "l"))
  l <- vl_get_node(vl_edit_node(s, "l", start_cap = 2), "l")
  expect_equal(l@start_cap, vl_unit(2, "mm"))
})

test_that("a gp colour edit replaces per-element colours", {
  s <- white_scene(2, 1, dpi = 50) |>
    vl_draw(vl_points_grob(
      c(0.25, 0.75),
      0.5,
      size = 6,
      fill = c("red", "blue"),
      gp = vl_gpar(col = NA),
      name = "pts"
    ))
  e <- vl_edit_node(s, "pts", gp = vl_gpar(fill = "green", col = NA))
  g <- vl_get_node(e, "pts")
  expect_null(g@efill)
  expect_equal(g@gp@fill, "green")
  expect_equal(px(e, 75, 25)[1:3], c(0L, 255L, 0L))
  # a colour vector in the new gp becomes the per-element colours
  e <- vl_edit_node(s, "pts", gp = vl_gpar(fill = c("black", "green")))
  expect_equal(vl_get_node(e, "pts")@efill, c("black", "green"))
  # a new element count needs as many colours
  expect_snapshot(
    vl_edit_node(s, "pts", x = c(0.2, 0.5, 0.8)),
    error = TRUE
  )
  e <- vl_edit_node(
    s,
    "pts",
    x = c(0.2, 0.5, 0.8),
    fill = c("red", "blue", "red")
  )
  expect_equal(vl_get_node(e, "pts")@efill, c("red", "blue", "red"))
  # or a colour vector in a new gp, counted against the new elements
  e <- vl_edit_node(
    s,
    "pts",
    x = c(0.2, 0.5, 0.8),
    gp = vl_gpar(fill = c("red", "blue", "green"))
  )
  expect_equal(vl_get_node(e, "pts")@efill, c("red", "blue", "green"))
})

test_that("edited colours are checked like the constructors' colours", {
  s <- white_scene(2, 1, dpi = 50) |>
    vl_draw(vl_points_grob(
      c(0.25, 0.75),
      0.5,
      fill = c("red", "blue"),
      name = "pts"
    )) |>
    vl_draw(vl_segments_grob(0.1, c(0.3, 0.7), 0.9, c(0.3, 0.7), name = "segs"))
  expect_snapshot(error = TRUE, {
    vl_edit_node(s, "pts", fill = c("red", "nocolour"))
    vl_edit_node(s, "pts", efill = c("red", "nocolour"))
    vl_edit_node(s, "pts", fill = c("red", "blue", "green"))
  })
  # one colour goes into the gpar, as in the constructor
  g <- vl_get_node(vl_edit_node(s, "pts", col = "navy"), "pts")
  expect_equal(g@gp@col, "navy")
  expect_null(g@ecol)
  # a segment's `col` strokes each segment, as in `vl_segments_grob()`
  g <- vl_get_node(vl_edit_node(s, "segs", col = "red"), "segs")
  expect_equal(g@ecol, c("red", "red"))
})

test_that("a node name that is not one string is an error, not a match on unnamed nodes", {
  s <- vl_scene() |>
    vl_draw(vl_rect_grob(name = "a")) |>
    vl_draw(vl_circle_grob())
  expect_error(vl_get_node(s, NULL), "`name` must be a single string")
  expect_error(vl_get_node(s, c("a", "b")), "`name` must be a single string")
  expect_error(vl_get_node(s, NA_character_), "`name` must be a single string")
  expect_error(
    vl_edit_node(s, NULL, all = TRUE, gp = vl_gpar(fill = "red")),
    "`name` must be a single string"
  )
  expect_error(vl_why_size(s, NULL), "`name` must be a single string")
})

test_that("editing a property a node does not have names the property", {
  s <- vl_scene() |>
    vl_push(vl_viewport(name = "vp")) |>
    vl_draw(vl_rect_grob(name = "a"))
  expect_error(
    vl_edit_node(s, "a", colr = "red"),
    "`colr` is not a property of <grob_rect>"
  )
  expect_error(
    vl_edit_node(s, "a", colr = "red", foo = 1),
    "`colr` and `foo` are not\\s+properties"
  )
  expect_error(vl_edit_node(s, "vp", wdth = 1), "`wdth` is not a property")
  expect_no_error(vl_edit_node(s, "a", col = "red"))
})

test_that("editing a viewport property on a viewport's name points to `vp =`", {
  s <- vl_scene() |>
    vl_push(vl_viewport(width = 0.5, name = "panel")) |>
    vl_draw(vl_rect_grob(name = "a")) |>
    vl_pop()
  expect_snapshot(vl_edit_node(s, "panel", width = 0.3), error = TRUE)
  # a name that is no viewport property gets no hint, nor does a viewport
  # property given to a grob
  hint <- function(expr) {
    grepl("names a viewport", conditionMessage(rlang::catch_cnd(expr)))
  }
  expect_false(hint(vl_edit_node(s, "panel", wdth = 1)))
  expect_false(hint(vl_edit_node(s, "a", xscale = c(0, 2))))
  edited <- vl_edit_node(
    s,
    "panel",
    vp = vl_viewport(width = 0.3, name = "panel")
  )
  expect_equal(vl_get_node(edited, "panel")@vp@width, vl_unit(0.3, "npc"))
})

test_that("editing a viewport property on a grob with its own viewport points to `vp =`", {
  s <- vl_scene() |>
    vl_draw(vl_rect_grob(name = "a", vp = vl_viewport(width = 0.5))) |>
    vl_draw(vl_rect_grob(name = "b"))
  expect_snapshot(vl_edit_node(s, "a", xscale = c(0, 2)), error = TRUE)
  # a name that is no viewport property gets no hint, nor does a grob without
  # a viewport of its own
  hint <- function(expr) {
    grepl("has its own viewport", conditionMessage(rlang::catch_cnd(expr)))
  }
  expect_false(hint(vl_edit_node(s, "a", wdth = 1)))
  expect_false(hint(vl_edit_node(s, "b", xscale = c(0, 2))))
  edited <- vl_edit_node(
    s,
    "a",
    vp = vl_viewport(width = 0.5, xscale = c(0, 2))
  )
  expect_equal(vl_get_node(edited, "a")@vp@xscale, c(0, 2))
})

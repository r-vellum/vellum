test_that("vl_scene_model() returns one row per element with key, mark, meta", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_points_grob(
      c(0.25, 0.75),
      c(0.5, 0.5),
      size = vl_unit(4, "mm"),
      gp = vl_gpar(fill = "red"),
      key = c("a", "b"),
      meta = list(list(lab = "A"), list(lab = "B")),
      id = "pts"
    ))
  m <- vl_scene_model(sc)
  expect_named(m, c("elements", "panels"))
  expect_equal(nrow(m$elements), 2L)
  expect_equal(m$elements$key, c("a", "b"))
  expect_equal(m$elements$mark, c("point", "point"))
  expect_equal(m$elements$id, c("pts", "pts"))
  expect_equal(m$elements$meta[[1]]$lab, "A")
  expect_equal(m$elements$meta[[2]]$lab, "B")
})

test_that("vl_scene_model() resolves device-px geometry (centre and size)", {
  # 2in x 100dpi = 200px; points at 0.25/0.75 npc -> x = 50/150, y = 100.
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_points_grob(
      c(0.25, 0.75),
      c(0.5, 0.5),
      size = vl_unit(4, "mm"),
      gp = vl_gpar(fill = "red"),
      key = c("a", "b")
    ))
  m <- vl_scene_model(sc)
  expect_equal(m$elements$x, c(50, 150))
  expect_equal(m$elements$y, c(100, 100))
  # bbox is consistent with centre/size
  expect_equal(m$elements$x, (m$elements$x0 + m$elements$x1) / 2)
  expect_equal(m$elements$w, m$elements$x1 - m$elements$x0)
})

test_that("vl_scene_model() attributes elements to their enclosing named panel", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "panel-1-1")) |>
    vl_draw(vl_points_grob(
      c(0.25, 0.75),
      0.5,
      gp = vl_gpar(fill = "red"),
      key = c("a", "b")
    )) |>
    vl_pop() |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.3,
      height = 0.3,
      gp = vl_gpar(fill = "blue"),
      key = "R"
    ))
  m <- vl_scene_model(sc)
  expect_equal(m$elements$panel, c("panel-1-1", "panel-1-1", NA))
  expect_equal(m$panels$name, "panel-1-1")
})

test_that("vl_scene_model() covers all keyable marks in paint order", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      x = 0.2,
      y = 0.5,
      width = 0.1,
      height = 0.1,
      key = "rect1"
    )) |>
    vl_draw(vl_segments_grob(
      0.1,
      0.1,
      0.9,
      0.9,
      gp = vl_gpar(col = "black", lwd = 1),
      key = "seg1"
    )) |>
    vl_draw(vl_points_grob(0.5, 0.5, gp = vl_gpar(fill = "red"), key = "pt1"))
  m <- vl_scene_model(sc)
  expect_equal(m$elements$mark, c("rect", "segment", "point"))
  expect_equal(m$elements$key, c("rect1", "seg1", "pt1"))
})

test_that("vl_scene_model() yields a geometry table even without keys/meta", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_points_grob(c(0.3, 0.6), 0.5, gp = vl_gpar(fill = "red")))
  m <- vl_scene_model(sc)
  expect_equal(nrow(m$elements), 2L)
  expect_true(all(is.na(m$elements$key)))
  expect_true(all(vapply(m$elements$meta, is.null, logical(1))))
})

test_that("vl_scene_model() includes keyed single-shape marks (path) but not unkeyed ones", {
  keyed <- vl_path_grob(
    c(0.2, 0.8, 0.8),
    c(0.2, 0.2, 0.8),
    gp = vl_gpar(fill = "red")
  )
  keyed@keys <- "county-a"
  keyed@meta <- list(list(tooltip = "County A"))
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(keyed) |>
    vl_draw(vl_path_grob(
      c(0.1, 0.3, 0.3),
      c(0.1, 0.1, 0.3),
      gp = vl_gpar(fill = "blue")
    )) # unkeyed
  m <- vl_scene_model(sc)
  kr <- m$elements[!is.na(m$elements$key), ]
  expect_equal(nrow(kr), 1L)
  expect_equal(kr$key, "county-a")
  expect_equal(kr$mark, "path")
  expect_equal(kr$meta[[1]]$tooltip, "County A")
  expect_true(kr$x1 > kr$x0 && kr$y1 > kr$y0) # a resolved bbox
})

test_that("vl_scene_model() keys a multi-box roundrect grob per element", {
  # A `vl_roundrect_grob()` is a batch (one box per element), keyed-only like text:
  # each keyed box is a row, and an unkeyed grob contributes nothing. This is the
  # backend's own accounting (`Node::RoundRect` is emitted per node under a
  # `key.is_some()` guard); the R walk must agree or `vl_scene_model()` aborts on the
  # count check. Classing roundrect as a single shape (one row per grob) would
  # undercount a 3-box keyed grob 1-against-3 and abort.
  keyed <- vl_roundrect_grob(
    x = c(0.2, 0.5, 0.8),
    y = 0.5,
    width = vl_unit(6, "mm"),
    height = vl_unit(4, "mm"),
    key = c("a", "b", "c"),
    meta = list(list(tooltip = "A"), list(tooltip = "B"), list(tooltip = "C"))
  )
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(keyed) |>
    # an unkeyed roundrect batch must stay out of the model entirely
    vl_draw(vl_roundrect_grob(
      x = c(0.3, 0.6),
      y = 0.9,
      width = vl_unit(6, "mm"),
      height = vl_unit(4, "mm")
    ))
  m <- vl_scene_model(sc)
  kr <- m$elements[!is.na(m$elements$key), ]
  expect_equal(nrow(kr), 3L)
  expect_equal(kr$mark, rep("roundrect", 3L))
  expect_equal(kr$key, c("a", "b", "c"))
  # keys and meta stay aligned per box (truncating to the first drops b/c)
  expect_equal(
    vapply(kr$meta, function(x) x$tooltip, character(1)),
    c("A", "B", "C")
  )
  expect_true(all(kr$x1 > kr$x0 & kr$y1 > kr$y0)) # resolved bboxes
})

test_that("vl_scene_model() of an empty scene has zero elements and panels", {
  m <- vl_scene_model(vl_scene(2, 2, dpi = 100))
  expect_equal(nrow(m$elements), 0L)
  expect_equal(nrow(m$panels), 0L)
})

# Multi-label vl_text_grob(): keys/meta recycle to the label count, not to
# length(x). Otherwise a scalar x with three labels keeps one key, and
# vl_scene_model() aborts with an element-count mismatch (1 from the walk, 3 from
# the backend).

test_that("scalar x + 3 labels + 3 keys gives 3 keyed text elements", {
  sc <- vl_scene(2, 2) |>
    vl_draw(vl_text_grob(c("a", "b", "c"), key = c("k1", "k2", "k3")))
  m <- vl_scene_model(sc)
  el <- m$elements[m$elements$mark == "text", ]
  expect_identical(el$key, c("k1", "k2", "k3"))
})

test_that("vector y + scalar x recycles keys to the y length", {
  sc <- vl_scene(2, 2) |>
    vl_draw(vl_text_grob("a", y = c(0.2, 0.5, 0.8), key = c("k1", "k2", "k3")))
  el <- vl_scene_model(sc)$elements
  el <- el[el$mark == "text", ]
  expect_identical(el$key, c("k1", "k2", "k3"))
  # y = 0.2 is lowest on the page, so largest in device px
  expect_true(all(diff(el$y) < 0))
})

test_that("text meta and a scalar key recycle to the label count", {
  g <- vl_text_grob(
    c("a", "b", "c"),
    key = "k",
    meta = list(list(v = 1))
  )
  expect_identical(g@keys, rep("k", 3L))
  expect_length(g@meta, 3L)
  el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g))$elements
  el <- el[el$mark == "text", ]
  expect_identical(el$key, rep("k", 3L))
  expect_identical(el$meta, rep(list(list(v = 1)), 3L))
  g2 <- vl_text_grob(
    c("a", "b"),
    key = c("p", "q"),
    meta = list(list(v = 1), list(v = 2))
  )
  el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g2))$elements
  expect_identical(el$meta, list(list(v = 1), list(v = 2)))
})

test_that("incompatible label/x/y lengths fail with a clear error", {
  expect_error(
    vl_text_grob(c("a", "b", "c"), x = c(0.1, 0.2)),
    "must have compatible lengths"
  )
  expect_snapshot(vl_text_grob(c("a", "b", "c"), x = c(0.1, 0.2)), error = TRUE)
})

# Batched marks with a scalar coordinate and a vector one: reading `length(x)`
# alone, a rect with scalar `x` and three `y`s would count one element against
# the backend's three and abort. The constructor, `compile()` and
# `vl_scene_model()` share `.batch_n()`.

batched_cases <- list(
  rect = function(x, y, key) {
    vl_rect_grob(x = x, y = y, width = 0.05, height = 0.05, key = key)
  },
  roundrect = function(x, y, key) {
    vl_roundrect_grob(x = x, y = y, width = 0.05, height = 0.05, key = key)
  },
  circle = function(x, y, key) {
    vl_circle_grob(x = x, y = y, r = 0.03, key = key)
  },
  point = function(x, y, key) vl_points_grob(x = x, y = y, key = key),
  hexagon = function(x, y, key) vl_hexagon_grob(x = x, y = y, key = key),
  sector = function(x, y, key) {
    vl_sector_grob(x = x, y = y, r1 = vl_unit(1, "mm"), key = key)
  },
  segment = function(x, y, key) {
    vl_segments_grob(x, y, vl_unit(x, "npc") + vl_unit(1, "mm"), y, key = key)
  }
)

test_that("scalar x + vector y with keys gives one keyed row per element", {
  for (mark in names(batched_cases)) {
    g <- batched_cases[[mark]](0.5, c(0.2, 0.5, 0.8), c("a", "b", "c"))
    expect_identical(g@keys, c("a", "b", "c"), label = mark)
    el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g))$elements
    expect_identical(el$mark, rep(mark, 3L), label = mark)
    expect_identical(el$key, c("a", "b", "c"), label = mark)
    # npc y up is device y down: keys follow the elements, in order.
    expect_true(all(diff(el$y) < 0), label = mark)
  }
})

test_that("vector x + scalar y with keys gives one keyed row per element", {
  for (mark in names(batched_cases)) {
    g <- batched_cases[[mark]](c(0.2, 0.5, 0.8), 0.5, c("a", "b", "c"))
    el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g))$elements
    expect_identical(el$key, c("a", "b", "c"), label = mark)
    expect_true(all(diff(el$x) > 0), label = mark)
  }
})

test_that("a scalar key recycles to every element", {
  for (mark in names(batched_cases)) {
    g <- batched_cases[[mark]](0.5, c(0.2, 0.5, 0.8), "k")
    el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g))$elements
    expect_identical(el$key, rep("k", 3L), label = mark)
  }
})

test_that("a key or meta of the wrong length is an error, not truncated", {
  for (mark in names(batched_cases)) {
    expect_error(
      batched_cases[[mark]](0.5, c(0.2, 0.5, 0.8), c("a", "b")),
      "`key` must have length 1 or 3",
      label = mark
    )
    expect_error(
      batched_cases[[mark]](0.5, c(0.2, 0.5, 0.8), letters[1:4]),
      "`key` must have length 1 or 3",
      label = mark
    )
  }
  expect_error(
    vl_rect_grob(y = c(0.2, 0.8), meta = list(1, 2, 3)),
    "`meta` must have length 1 or 2"
  )
  expect_error(vl_text_grob(c("a", "b"), key = letters[1:3]), "`key`")
  expect_error(vl_lines_grob(1:2, 1:2, key = c("a", "b")), "`key`")
  expect_snapshot(
    vl_rect_grob(y = c(0.2, 0.8), key = letters[1:3]),
    error = TRUE
  )
})

test_that("incompatible per-element lengths fail up front, naming the args", {
  expect_error(
    vl_rect_grob(x = c(0.1, 0.2), y = c(0.1, 0.2, 0.3)),
    "`x`, `y`, `width`, and `height` must have compatible lengths"
  )
  expect_error(
    vl_points_grob(0.5, 0.5, size = 1:2, shape = rep("circle", 3)),
    "compatible"
  )
  expect_error(vl_hexagon_grob(0.5, c(0.2, 0.8), size = 1:3), "compatible")
})

test_that("vl_scene_model() lists a meta-carrying panel that holds no element", {
  # Lines are not elements, yet a panel with only a line (no background rect)
  # is in `panels`, so a host keeps its geometry + scales.
  s <- vl_scene(4, 3) |>
    vl_push(vl_viewport(
      width = 0.8,
      height = 0.8,
      xscale = c(0, 10),
      yscale = c(0, 5),
      name = "panel-1-1",
      meta = list(scales = list(cartesian = TRUE))
    )) |>
    vl_draw(vl_lines_grob(
      vl_unit(c(1, 9), "native"),
      vl_unit(c(1, 4), "native")
    )) |>
    vl_pop()
  m <- vl_scene_model(s)
  expect_identical(m$panels$name, "panel-1-1")
  expect_true(is.na(m$panels$x0))
  expect_equal(m$panels$xscale_hi, 10)
  expect_true(isTRUE(m$panels$meta[[1]]$scales$cartesian))
  expect_equal(m$panels$px1 - m$panels$px0, 0.8 * 4 * 96, tolerance = 0.5)
  # a named viewport without meta is still not a panel
  s2 <- vl_scene(4, 3) |>
    vl_push(vl_viewport(name = "deco")) |>
    vl_draw(vl_lines_grob(c(0.1, 0.9), c(0.1, 0.9))) |>
    vl_pop()
  expect_identical(nrow(vl_scene_model(s2)$panels), 0L)
})

test_that("vl_scene_model() keeps every panel of a repeated name", {
  s <- vl_scene(4, 2, dpi = 100) |>
    vl_push(vl_viewport(
      x = 0.25,
      width = 0.5,
      name = "p",
      xscale = c(0, 1),
      meta = list(a = 1)
    )) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "a")) |>
    vl_pop() |>
    vl_push(vl_viewport(name = "q")) |>
    vl_draw(vl_points_grob(0.5, 0.9, key = "q")) |>
    vl_pop() |>
    vl_push(vl_viewport(
      x = 0.75,
      width = 0.5,
      name = "p",
      xscale = c(0, 2),
      meta = list(a = 2)
    )) |>
    vl_draw(vl_points_grob(c(0.2, 0.8), 0.5, key = c("b", "c"))) |>
    vl_pop()
  m <- vl_scene_model(s)
  expect_identical(m$elements$panel, c("p", "q", "p", "p"))
  expect_identical(m$elements$panel_instance, c(1L, 1L, 2L, 2L))
  p <- m$panels
  expect_identical(p$name, c("p", "q", "p"))
  expect_identical(p$instance, c(1L, 1L, 2L))
  # each viewport keeps its own rectangle, scales and meta
  expect_equal(p$px0[p$name == "p"], c(0, 200))
  expect_equal(p$px1[p$name == "p"], c(200, 400))
  expect_equal(p$xscale_hi[p$name == "p"], c(1, 2))
  expect_equal(p$meta[[3]]$a, 2)
  # element extents are per viewport, not merged across the name
  expect_lt(p$x1[1], 200)
  expect_gt(p$x0[3], 200)
  # instance k is the k-th <g data-vellum-panel="p"> of the SVG
  svg <- vl_scene_svg(s)
  expect_identical(
    lengths(regmatches(svg, gregexpr('data-vellum-panel="p"', svg))),
    2L
  )
})

test_that("vl_scene_model() counts a declared panel's repeats", {
  vp <- function(x, hi) {
    vl_viewport(
      x = x,
      width = 0.5,
      name = "panel-1-1",
      xscale = c(0, hi),
      meta = list(scales = list(cartesian = TRUE))
    )
  }
  s <- vl_scene(4, 2) |>
    vl_push(vp(0.25, 1)) |>
    vl_draw(vl_lines_grob(c(0.1, 0.9), c(0.1, 0.9))) |>
    vl_pop() |>
    vl_push(vp(0.75, 5)) |>
    vl_draw(vl_lines_grob(c(0.1, 0.9), c(0.1, 0.9))) |>
    vl_pop()
  p <- vl_scene_model(s)$panels
  expect_identical(p$instance, c(1L, 2L))
  expect_equal(p$xscale_hi, c(1, 5))
  expect_true(all(is.na(p$x0)))
})

test_that("a mask's named viewports are not panel instances", {
  mk <- vellum:::gtree(
    children = list(vl_rect_grob(gp = vl_gpar(fill = "black"))),
    vp = vl_viewport(name = "p", x = 0.75, width = 0.5)
  )
  s <- vl_scene(4, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "p", x = 0.25, width = 0.5)) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "a")) |>
    vl_pop() |>
    vl_push(vl_viewport(mask = mk)) |>
    vl_push(vl_viewport(name = "p", x = 0.75, width = 0.5)) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "b")) |>
    vl_pop() |>
    vl_pop()
  m <- vl_scene_model(s)
  expect_identical(m$elements$panel_instance, c(1L, 2L))
  expect_identical(m$panels$instance, c(1L, 2L))
  expect_equal(m$panels$px0, c(0, 200))
  # two panel groups in the SVG: the mask draws none
  svg <- vl_scene_svg(s)
  expect_identical(
    lengths(regmatches(svg, gregexpr('data-vellum-panel="p"', svg))),
    2L
  )
})

test_that("a leaf's own named viewport holds its elements", {
  s <- vl_scene(4, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "outer")) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "a")) |>
    vl_draw(vl_points_grob(
      0.5,
      0.5,
      key = "b",
      vp = vl_viewport(name = "leaf", x = 0.75, width = 0.5, xscale = c(0, 10))
    )) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "c")) |>
    vl_pop()
  m <- vl_scene_model(s)
  e <- m$elements
  expect_identical(e$panel, c("outer", "leaf", "outer"))
  p <- m$panels
  expect_identical(p$name, c("outer", "leaf"))
  expect_equal(p$px0, c(0, 200))
  expect_equal(p$xscale_hi[p$name == "leaf"], 10)
  # agrees with the SVG: each element's nearest panel group
  doc <- xml2::read_xml(vl_scene_svg(s))
  near <- vapply(
    c("a", "b", "c"),
    function(k) {
      n <- xml2::xml_find_first(doc, sprintf('//*[@data-key="%s"]', k))
      a <- xml2::xml_find_all(n, "ancestor::*[@data-vellum-panel]")
      xml2::xml_attr(a[length(a)], "data-vellum-panel")
    },
    character(1),
    USE.NAMES = FALSE
  )
  expect_identical(near, e$panel)
})

test_that("viewports inside a pattern tile are not panels", {
  tile <- vellum:::gtree(
    children = list(vl_rect_grob(gp = vl_gpar(fill = "red"))),
    vp = vl_viewport(name = "p", width = 0.5)
  )
  s <- vl_scene(4, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      x = 0.25,
      width = 0.4,
      gp = vl_gpar(fill = vl_pattern(tile))
    )) |>
    vl_push(vl_viewport(
      name = "p",
      x = 0.75,
      width = 0.5,
      xscale = c(0, 10)
    )) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "b")) |>
    vl_pop()
  p <- vl_scene_model(s)$panels
  expect_identical(p$name, "p")
  expect_identical(p$instance, 1L)
  expect_equal(c(p$px0, p$px1), c(200, 400))
  expect_equal(c(p$xscale_lo, p$xscale_hi), c(0, 10))
})

test_that("a pattern tile that fails still restores the capture", {
  reg <- new.env(parent = emptyenv())
  reg$items <- list()
  old <- vellum:::.debug_state$reg
  vellum:::.set_debug_reg(reg)
  withr::defer(vellum:::.set_debug_reg(old))
  # vl_gpar() and its validator refuse an infinite cex, so it is set
  # without the check, on the grob as well as on its gpar
  gp <- vl_gpar()
  S7::prop(gp, "cex", check = FALSE) <- Inf
  bad_tile <- vl_text_grob("x")
  S7::prop(bad_tile, "gp", check = FALSE) <- gp
  sc <- vellum:::Scene$new(2, 2, 72, c(0L, 0L, 0L, 0L))
  expect_error(vellum:::.encode_pattern(vl_pattern(bad_tile), sc), "finite")
  expect_identical(vellum:::.debug_state$reg, reg)
  expect_length(reg$items, 0L)
})

test_that("measuring a grob records none of its viewports", {
  reg <- new.env(parent = emptyenv())
  reg$items <- list()
  old <- vellum:::.debug_state$reg
  vellum:::.set_debug_reg(reg)
  withr::defer(vellum:::.set_debug_reg(old))
  g <- vl_rect_grob(height = vl_unit(5, "mm"), vp = vl_viewport(name = "p"))
  expect_equal(vl_convert(vl_grob_height(g), "mm"), 5, tolerance = 0.5)
  expect_length(reg$items, 0L)
  expect_identical(vellum:::.debug_state$reg, reg)
  # and a measured grob drawn into a scene does not invent a panel
  s <- vl_scene(4, 2) |>
    vl_draw(vl_rect_grob(height = vl_grob_height(g), key = "a"))
  expect_identical(nrow(vl_scene_model(s)$panels), 0L)
})

# Columnar element meta: a grob's `meta` may be a data frame, and
# `vl_scene_model(meta = "columns")` hands meta on as one column per field.

meta_scene <- function(m, swatch = TRUE) {
  sc <- vl_scene(2, 2, dpi = 72) |>
    vl_draw(vl_rect_grob(0.5, 0.5, 0.9, 0.9)) |>
    vl_draw(vl_points_grob(
      c(0.2, 0.4, 0.6, 0.8),
      0.5,
      key = c("p", "q", "r", "s"),
      meta = m
    ))
  if (swatch) {
    sc <- sc |>
      vl_draw(vl_points_grob(
        0.1,
        0.1,
        key = "sw",
        meta = list(list(legend_for = "color:x", tooltip = "swatch"))
      ))
  }
  sc
}

fct <- function(x) factor(x, levels = c("u", "w"))

mixed_records <- function() {
  list(
    list(tooltip = "a", legend = "color:x", v = 1, f = fct("u")),
    list(
      tooltip = "b",
      legend = c("color:y", "shape:z"),
      v = 2,
      f = fct("w")
    ),
    list(tooltip = NA_character_, v = 3, f = fct("u")),
    list(tooltip = "d", legend = character(0), v = 4, f = fct("w"))
  )
}

mixed_df <- function() {
  df <- data.frame(tooltip = c("a", "b", NA, "d"))
  df$legend <- list("color:x", c("color:y", "shape:z"), NULL, character(0))
  df$v <- c(1, 2, 3, 4)
  df$f <- factor(c("u", "w", "u", "w"))
  df
}

test_that("a data-frame meta gives the same records as the list form", {
  a <- vl_scene_model(meta_scene(mixed_records()))$elements$meta
  b <- vl_scene_model(meta_scene(mixed_df()))$elements$meta
  expect_identical(b, a)
  # the NULL list-column entry leaves `legend` out of the third record
  expect_named(b[[4]], c("tooltip", "v", "f"))
  expect_null(b[[1]]) # the unkeyed background rect
})

test_that("vl_scene_model(meta = 'columns') gives one column per field", {
  m <- vl_scene_model(meta_scene(mixed_df()), meta = "columns")
  el <- m$elements
  expect_s3_class(el$meta, "data.frame")
  expect_identical(nrow(el$meta), nrow(el))
  expect_named(el$meta, c("tooltip", "legend", "v", "f", "legend_for"))
  expect_identical(el$meta$tooltip, c(NA, "a", "b", NA, "d", "swatch"))
  expect_identical(el$meta$v, c(NA, 1, 2, 3, 4, NA))
  expect_identical(el$meta$f, c(NA, "u", "w", "u", "w", NA))
  expect_identical(el$meta$legend_for, c(rep(NA, 5), "color:x"))
  expect_type(el$meta$legend, "list")
  expect_identical(el$meta$legend[[3]], c("color:y", "shape:z"))
  expect_null(el$meta$legend[[4]])
  # rows subset with the table
  sub <- el[el$key %in% "q" & !is.na(el$key), ]
  expect_identical(sub$meta$legend[[1]], c("color:y", "shape:z"))
})

test_that("records and columns give the same columns", {
  a <- vl_scene_model(
    meta_scene(mixed_records()),
    meta = "columns"
  )$elements$meta
  b <- vl_scene_model(meta_scene(mixed_df()), meta = "columns")$elements$meta
  # from records a factor stays a (list-column) factor; from a data frame it is
  # character -- every other field agrees
  keep <- setdiff(names(a), "f")
  expect_identical(b[keep], a[keep])
})

test_that("records read as columns follow exact `[[` semantics", {
  recs <- list(
    list(tooltip = "a", tooltip = "dup", g = NULL),
    NULL,
    list(tooltip = 1L, 99, g = "x"),
    c(tooltip = "named-atomic"),
    "bare"
  )
  sc <- vl_scene(2, 2) |>
    vl_draw(vl_points_grob(
      seq(0.1, 0.9, length.out = 5),
      0.5,
      key = letters[1:5],
      meta = recs
    ))
  el <- vl_scene_model(sc, meta = "columns")$elements
  # mixed types -> a list-column; the first entry of a name wins
  expect_type(el$meta$tooltip, "list")
  expect_identical(el$meta$tooltip, list("a", NULL, 1L, "named-atomic", NULL))
  # a NULL value counts as absent
  expect_identical(el$meta$g, c(NA, NA, "x", NA, NA))
  # unnamed entries have no column
  expect_named(el$meta, c("tooltip", "g"))
})

test_that("a one-row data frame recycles; a wrong row count is an error", {
  one <- data.frame(tooltip = "all")
  g <- vl_points_grob(c(0.2, 0.5, 0.8), 0.5, key = c("a", "b", "c"), meta = one)
  expect_identical(nrow(g@meta), 3L)
  el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g), meta = "columns")$elements
  expect_identical(el$meta$tooltip, rep("all", 3L))
  expect_error(
    vl_points_grob(c(0.2, 0.5, 0.8), 0.5, meta = data.frame(t = 1:2)),
    "`meta` must have length 1 or 3"
  )
  bad <- data.frame(t = 1:3)
  bad$m <- matrix(1:6, 3)
  expect_error(
    vl_points_grob(c(0.2, 0.5, 0.8), 0.5, meta = bad),
    "vector or a list"
  )
})

test_that("a data frame set on the grob directly still recycles in vl_scene_model()", {
  g <- vl_points_grob(c(0.2, 0.5, 0.8), 0.5, key = c("a", "b", "c"))
  g@meta <- data.frame(tooltip = "x")
  el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g))$elements
  expect_identical(el$meta, rep(list(list(tooltip = "x")), 3L))
})

test_that("keyed-only batches and single shapes take their rows of a data frame", {
  # text: only keyed labels are elements, so the NA-keyed row is skipped
  g <- vl_text_grob(
    c("a", "b", "c"),
    x = c(0.2, 0.5, 0.8),
    key = c("ka", NA, "kc"),
    meta = data.frame(v = 1:3)
  )
  el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g), meta = "columns")$elements
  el <- el[el$mark == "text", ]
  expect_identical(el$key, c("ka", "kc"))
  expect_identical(el$meta$v, c(1L, 3L))
  rec <- vl_scene_model(vl_scene(2, 2) |> vl_draw(g))$elements
  expect_identical(
    rec$meta[rec$mark == "text"],
    list(list(v = 1L), list(v = 3L))
  )
  # a line is one element: its first row
  ln <- vl_lines_grob(
    c(0.1, 0.9),
    c(0.1, 0.9),
    key = "L",
    meta = data.frame(v = 7)
  )
  el <- vl_scene_model(vl_scene(2, 2) |> vl_draw(ln), meta = "columns")$elements
  expect_identical(el$meta$v, 7)
})

test_that("columns mode without any meta, and on an empty scene", {
  sc <- vl_scene(2, 2) |>
    vl_draw(vl_points_grob(c(0.2, 0.8), 0.5, key = c("a", "b")))
  el <- vl_scene_model(sc, meta = "columns")$elements
  expect_s3_class(el$meta, "data.frame")
  expect_identical(dim(el$meta), c(2L, 0L))
  empty <- vl_scene_model(vl_scene(2, 2), meta = "columns")$elements
  expect_identical(nrow(empty), 0L)
  expect_s3_class(empty$meta, "data.frame")
  expect_error(vl_scene_model(sc, meta = "rows"), "must be one of")
})

test_that("a columnar meta round-trips through records", {
  df <- mixed_df()
  df$f <- as.character(df$f)
  recs <- vl_scene_model(meta_scene(df, swatch = FALSE))$elements$meta[-1]
  back <- vl_scene_model(meta_scene(recs, swatch = FALSE), meta = "columns")
  cols <- back$elements$meta[-1, , drop = FALSE]
  expect_identical(cols$tooltip, df$tooltip)
  expect_identical(cols$v, df$v)
  expect_identical(cols$f, df$f)
  # `legend` is ragged: absent (NULL) stays absent, character(0) stays
  expect_identical(
    cols$legend,
    list("color:x", c("color:y", "shape:z"), NULL, character(0))
  )
})

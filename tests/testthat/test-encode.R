# A leaf grob's own viewport: pushed and popped around the grob, a named one
# opening a panel, and the cleanup surviving early returns and errors.

test_that("a leaf grob with a named viewport compiles", {
  vp <- vl_viewport(name = "p", x = 0.75, width = 0.5)
  s <- vl_scene(4, 2) |> vl_draw(vl_points_grob(0.5, 0.5, key = "a", vp = vp))
  svg <- vl_scene_svg(s)
  expect_match(svg, 'data-vellum-panel="p"', fixed = TRUE)
  expect_identical(vl_scene_model(s)$elements$panel, "p")
  # pannable is passed through, as for a gtree's viewport
  vp2 <- vl_viewport(name = "p", x = 0.75, width = 0.5, pannable = TRUE)
  s2 <- vl_scene(4, 2) |> vl_draw(vl_points_grob(0.5, 0.5, key = "a", vp = vp2))
  s3 <- vl_scene(4, 2) |>
    vl_push(vp2) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "a")) |>
    vl_pop()
  g <- function(svg) {
    regmatches(svg, regexpr("<g[^>]*data-vellum-panel[^>]*>", svg))
  }
  expect_identical(g(vl_scene_svg(s2)), g(vl_scene_svg(s3)))
})

# Draw `g`, then a keyed sibling rect at the root; the sibling must land where it
# does on its own, carry no metadata of `g`, and sit in no panel group.
expect_sibling_clean <- function(g) {
  after <- vl_rect_grob(0.5, 0.5, width = 0.2, height = 0.2, key = "after")
  s <- vl_scene(4, 2, dpi = 100) |> vl_draw(g) |> vl_draw(after)
  ref <- vl_scene(4, 2, dpi = 100) |> vl_draw(after)
  m <- vl_scene_model(s)$elements
  r <- vl_scene_model(ref)$elements
  expect_equal(m$x0[m$key == "after"], r$x0)
  expect_true(is.na(m$panel[m$key == "after"]))
  svg <- vl_scene_svg(s)
  tag <- regmatches(svg, regexpr('<[^>]*data-key="after"[^>]*>', svg))
  expect_no_match(tag, "data-id", fixed = TRUE)
  doc <- xml2::read_xml(svg)
  node <- xml2::xml_find_first(doc, '//*[@data-key="after"]')
  expect_length(xml2::xml_find_all(node, "ancestor::*[@data-vellum-panel]"), 0L)
}

test_that("every early return in a text grob still pops its viewport", {
  vp <- vl_viewport(name = "p", x = 0.75, width = 0.5, height = 0.5)
  # text path with fewer than two points
  expect_sibling_clean(vl_text_path_grob(
    "hi",
    x = 0.5,
    y = 0.5,
    vp = vp,
    id = "TP"
  ))
  # rich (md) label: its normal path returns from inside the body
  expect_sibling_clean(vl_text_grob(vl_md("**hi**"), vp = vp, id = "MD"))
  # rich label with no positions
  expect_sibling_clean(vl_text_grob(
    vl_md("hi"),
    x = numeric(0),
    y = numeric(0),
    vp = vp,
    id = "MD0"
  ))
  # plain label with no positions
  expect_sibling_clean(vl_text_grob(character(0), vp = vp, id = "T0"))
  # no viewport: only the metadata must not leak
  expect_sibling_clean(vl_text_grob(character(0), id = "EMPTY"))
  expect_sibling_clean(vl_text_grob(vl_md("hi"), id = "MDNOVP"))
  # the plain path, for comparison
  expect_sibling_clean(vl_text_grob("hi", vp = vp, id = "T"))
})

test_that(".with_vp() cleans up in order on return and on error", {
  log <- character()
  sc <- new.env()
  sc$set_meta <- function(...) {
    log <<- c(log, paste0("meta:", paste(c(...), collapse = "|")))
  }
  sc$push_viewport <- function(...) {
    log <<- c(log, "push")
    1L
  }
  sc$begin_panel <- function(name, pannable) {
    log <<- c(log, paste0("begin:", name))
  }
  sc$end_panel <- function() log <<- c(log, "end")
  sc$pop_viewport <- function(n) log <<- c(log, "pop")
  node <- vl_rect_grob(vp = vl_viewport(name = "p"), id = "R")
  f <- function() {
    vellum:::.with_vp(node, sc, {
      log <<- c(log, "body")
      return("early")
      log <<- c(log, "unreached")
    })
    "late"
  }
  expect_identical(f(), "early")
  expect_identical(
    log,
    c("meta:R||", "push", "begin:p", "body", "end", "pop", "meta:||")
  )
  log <- character()
  expect_error(vellum:::.with_vp(node, sc, stop("boom")), "boom")
  expect_identical(
    log,
    c("meta:R||", "push", "begin:p", "end", "pop", "meta:||")
  )
})

# --- group effects on a leaf's own viewport --------------------------

# A leaf drawn with its own viewport must render exactly as the same leaf drawn
# inside the same viewport pushed around it.
expect_leaf_as_pushed <- function(g, vp) {
  g_vp <- g
  g_vp@vp <- vp
  leaf <- white_scene(4, 2, dpi = 50) |> vl_draw(g_vp)
  pushed <- white_scene(4, 2, dpi = 50) |>
    vl_push(vp) |>
    vl_draw(g) |>
    vl_pop()
  expect_identical(vl_scene_png(leaf), vl_scene_png(pushed))
  expect_identical(vl_scene_svg(leaf), vl_scene_svg(pushed))
}

test_that("a leaf grob's own viewport keeps its group effects", {
  g <- vl_rect_grob(gp = vl_gpar(fill = "red", col = NA))
  plain <- white_scene(4, 2, dpi = 50) |> vl_draw(g)
  half <- white_scene(4, 2, dpi = 50) |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = "red", col = NA),
      vp = vl_viewport(alpha = 0.5)
    ))
  # the issue's reproducer rendered opaque and unmasked
  expect_false(identical(vl_scene_png(half), vl_scene_png(plain)))
  expect_leaf_as_pushed(g, vl_viewport(alpha = 0.5))
  expect_leaf_as_pushed(g, vl_viewport(mask = vl_rect_grob(width = 0.5)))
  expect_leaf_as_pushed(
    g,
    vl_viewport(alpha = 0.5, mask = vl_rect_grob(width = 0.5))
  )
  expect_leaf_as_pushed(g, vl_viewport(blend = "multiply"))
  expect_leaf_as_pushed(g, vl_viewport(blur = 2, width = 0.5))
  expect_leaf_as_pushed(g, vl_viewport(shadow = vl_shadow(), width = 0.5))
  # with a name, a panel, and metadata, too
  expect_leaf_as_pushed(
    vl_points_grob(0.5, 0.5, key = "a", id = "P"),
    vl_viewport(name = "p", alpha = 0.5, x = 0.75, width = 0.5)
  )
})

test_that("a leaf's own viewport without effects takes the plain path", {
  log <- character()
  sc <- new.env()
  sc$set_meta <- function(...) log <<- c(log, "meta")
  sc$push_viewport <- function(...) {
    log <<- c(log, "push")
    1L
  }
  sc$pop_viewport <- function(n) log <<- c(log, "pop")
  sc$group_start <- function(...) log <<- c(log, "group")
  for (vp in list(
    vl_viewport(),
    vl_viewport(alpha = 1),
    vl_viewport(blend = "normal"),
    vl_viewport(blur = 0)
  )) {
    log <- character()
    body <- function() log <<- c(log, "body")
    vellum:::.with_vp(vl_rect_grob(vp = vp), sc, body())
    expect_identical(log, c("meta", "push", "body", "pop", "meta"))
  }
})

test_that("a leaf's own blend viewport stops its parent caching", {
  blend_leaf <- vl_rect_grob(vp = vl_viewport(blend = "multiply"))
  expect_true(vellum:::.blend_reaches_out(list(blend_leaf)))
  expect_false(vellum:::.blend_reaches_out(list(vl_rect_grob(
    vp = vl_viewport()
  ))))
  expect_false(vellum:::.blend_reaches_out(list(vl_rect_grob())))
})

# --- compile(gtree) cleanup ------------------------------------------

# A mock scene that logs the calls compile(gtree) makes, and fails its `fail`-th
# rects() call.
mock_scene <- function(fail = Inf) {
  env <- new.env()
  env$log <- character()
  n_rects <- 0L
  lg <- function(x) env$log <- c(env$log, x)
  env$set_meta <- function(...) NULL
  env$push_viewport <- function(...) {
    lg("push")
    1L
  }
  env$pop_viewport <- function(n) lg("pop")
  env$begin_panel <- function(name, pannable) lg("begin")
  env$end_panel <- function() lg("end")
  env$subraster_start <- function(nid) lg("sub_start")
  env$subraster_end <- function() lg("sub_end")
  env$mask_begin <- function(code) {
    lg("mask_begin")
    0L
  }
  env$mask_end <- function() lg("mask_end")
  env$group_start <- function(...) lg("group_start")
  env$group_end <- function() lg("group_end")
  env$dpi <- function() 72
  env$rects <- function(...) {
    n_rects <<- n_rects + 1L
    if (n_rects >= fail) {
      stop("boom")
    }
    lg("rects")
  }
  env
}

fx_tree <- function() {
  vellum:::gtree(
    vp = vl_viewport(
      name = "p",
      alpha = 0.5,
      mask = vl_rect_grob(),
      cache = TRUE
    ),
    children = list(vl_rect_grob()),
    nid = 1L
  )
}

test_that("compile(gtree) cleans up in order, on success and on error", {
  ok <- mock_scene()
  vellum:::compile(fx_tree(), ok)
  setup <- c(
    "push",
    "begin",
    "sub_start",
    "mask_begin",
    "rects",
    "mask_end",
    "group_start"
  )
  teardown <- c("group_end", "sub_end", "end", "pop")
  expect_identical(ok$log, c(setup, "rects", teardown))
  # a child fails: the group, sub-raster, panel and viewport still close
  bad <- mock_scene(fail = 2L)
  expect_error(vellum:::compile(fx_tree(), bad), "boom")
  expect_identical(bad$log, c(setup, teardown))
  # the mask fails: the mask layer closes, then the rest
  bad_mask <- mock_scene(fail = 1L)
  expect_error(vellum:::compile(fx_tree(), bad_mask), "boom")
  expect_identical(
    bad_mask$log,
    c(
      "push",
      "begin",
      "sub_start",
      "mask_begin",
      "mask_end",
      "sub_end",
      "end",
      "pop"
    )
  )
})

test_that("a failing mask restores the debug capture's in-mask count", {
  reg <- new.env(parent = emptyenv())
  reg$items <- list()
  old <- vellum:::.debug_state$reg
  vellum:::.set_debug_reg(reg)
  withr::defer(vellum:::.set_debug_reg(old))
  expect_error(vellum:::compile(fx_tree(), mock_scene(fail = 1L)), "boom")
  expect_identical(reg$in_mask, 0L)
})

test_that("the colour memo stays within its cap", {
  .col_cache_reset()
  withr::defer(.col_cache_reset())
  cols <- sprintf("#%06X", seq_len(.col_cache_cap + 10L))
  for (col in cols) {
    .col2rgba(col)
  }
  expect_lte(length(.col_cache), .col_cache_cap)
  # A colour parsed after a refill is still right.
  expect_identical(.col2rgba(cols[[1]]), as.integer(col2rgb(cols[[1]], TRUE)))
})

test_that("vl_clear_render_cache() empties the colour memo", {
  .col2rgba("tomato")
  expect_gt(length(.col_cache), 0L)
  vl_clear_render_cache()
  expect_identical(length(.col_cache), 0L)
})

test_that("a palette index follows the current palette", {
  old <- grDevices::palette()
  withr::defer(grDevices::palette(old))
  grDevices::palette(c("black", "red"))
  expect_identical(.col2rgba(2L), c(255L, 0L, 0L, 255L))
  expect_identical(.col2rgba("2"), c(255L, 0L, 0L, 255L))
  grDevices::palette(c("black", "orange"))
  expect_identical(.col2rgba(2L), c(255L, 165L, 0L, 255L))
  expect_identical(.col2rgba(2), c(255L, 165L, 0L, 255L))
  expect_identical(.col2rgba("2"), c(255L, 165L, 0L, 255L))
})

# The ecosystem contract. vellum is the backend for vellumplot (grammar) and vellumwidget
# (widget); both bind to the shape of `vl_scene_model()` and the SVG attributes
# `vl_scene_svg()` emits. These tests pin that contract so a change here fails
# loudly (and forces a co-release) rather than silently breaking the layers
# above. The authoritative prose is `vignettes/articles/scene-contract.Rmd`.

test_that("vl_scene_model() returns the documented element and panel columns", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "panel-1-1")) |>
    vl_draw(vl_points_grob(
      c(0.25, 0.75),
      0.5,
      gp = vl_gpar(fill = "red"),
      key = c("a", "b"),
      meta = list(list(t = "A"), list(t = "B"))
    )) |>
    vl_pop()
  m <- vl_scene_model(sc)

  expect_named(m, c("elements", "panels"))
  expect_identical(
    names(m$elements),
    c(
      "key",
      "mark",
      "id",
      "name",
      "panel",
      "panel_instance",
      "x0",
      "y0",
      "x1",
      "y1",
      "x",
      "y",
      "w",
      "h",
      "meta"
    )
  )
  expect_identical(
    names(m$panels),
    c(
      "name",
      "instance",
      "x0",
      "y0",
      "x1",
      "y1",
      "px0",
      "py0",
      "px1",
      "py1",
      "xscale_lo",
      "xscale_hi",
      "yscale_lo",
      "yscale_hi",
      "meta"
    )
  )
  # meta is a list-column carried through untouched.
  expect_type(m$elements$meta, "list")
  expect_identical(m$elements$meta[[1]]$t, "A")
})

test_that("panels carry the panel viewport's pixel rect, native scale, and meta", {
  sc <- vl_scene(3, 2, dpi = 100) |>
    vl_push(vl_viewport(
      name = "panel-1-1",
      xscale = c(0, 10),
      yscale = c(0, 20),
      meta = list(scales = list(x = list(type = "continuous")))
    )) |>
    vl_draw(vl_points_grob(5, 10, gp = vl_gpar(fill = "red"), key = "k1")) |>
    vl_pop()
  p <- vl_scene_model(sc)$panels
  row <- p[p$name == "panel-1-1", ]
  expect_equal(nrow(row), 1L)
  # native ranges come straight from the viewport's xscale/yscale
  expect_equal(c(row$xscale_lo, row$xscale_hi), c(0, 10))
  expect_equal(c(row$yscale_lo, row$yscale_hi), c(0, 20))
  # a true device-px rectangle (not the element extent): finite, ordered, and
  # wider/taller than the single mark's bbox
  expect_true(is.finite(row$px0) && row$px1 > row$px0 && row$py1 > row$py0)
  expect_true(row$px1 - row$px0 > row$x1 - row$x0)
  # the opaque panel-level meta rides through untouched
  expect_identical(row$meta[[1]]$scales$x$type, "continuous")
})

test_that("vl_scene_model() warms the render cache so a following render need not recompile", {
  skip_if_not(isTRUE(getOption("vellum.cache", TRUE)), "render cache disabled")
  sc <- vl_scene(3, 2, dpi = 100) |>
    vl_push(vl_viewport(
      name = "panel-1-1",
      xscale = c(0, 10),
      yscale = c(0, 20)
    )) |>
    vl_draw(vl_points_grob(5, 10, gp = vl_gpar(fill = "red"), key = "k1")) |>
    vl_pop()
  cid <- .scene_cid(sc)
  skip_if(is.null(cid), "scene carries no cache id")
  vl_clear_render_cache()
  invisible(vl_scene_model(sc))
  key <- .render_key(cid, sc, .render_opts())
  expect_false(is.null(.render_cache_get(key)))
})

test_that("panels list named viewports that enclose elements, innermost first", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "empty")) |>
    vl_pop() |>
    vl_push(vl_viewport(name = "outer")) |>
    vl_push(vl_viewport(name = "inner", width = 0.5)) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "a")) |>
    vl_pop(2)
  m <- vl_scene_model(sc)
  expect_identical(m$panels$name, "inner")
  expect_identical(m$elements$panel, "inner")
})

test_that("a panel whose viewport carries no meta yields NULL meta (no delete gotcha)", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "panel-1-1")) |>
    vl_draw(vl_points_grob(0.5, 0.5, gp = vl_gpar(fill = "red"), key = "a")) |>
    vl_pop()
  p <- vl_scene_model(sc)$panels
  expect_equal(nrow(p), 1L)
  expect_null(p$meta[[1]])
})

test_that("the `mark` vocabulary is the documented set, in paint order", {
  # Every keyable constructor takes `key`. Batched kinds always emit a row;
  # roundrect/text emit one per keyed element; path/line/polygon emit one row
  # per grob when keyed.
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(0.2, 0.2, width = 0.1, height = 0.1, key = "rect")) |>
    vl_draw(vl_points_grob(
      0.3,
      0.3,
      gp = vl_gpar(fill = "red"),
      key = "point"
    )) |>
    vl_draw(vl_circle_grob(0.4, 0.4, r = vl_unit(3, "mm"), key = "circle")) |>
    vl_draw(vl_hexagon_grob(
      0.5,
      0.5,
      size = vl_unit(3, "mm"),
      key = "hexagon"
    )) |>
    vl_draw(vl_sector_grob(
      0.6,
      0.6,
      r0 = 0,
      r1 = 0.1,
      theta0 = 0,
      theta1 = pi,
      key = "sector"
    )) |>
    vl_draw(vl_segments_grob(
      0.1,
      0.1,
      0.9,
      0.9,
      gp = vl_gpar(col = "black"),
      key = "segment"
    )) |>
    vl_draw(vl_roundrect_grob(
      0.3,
      0.9,
      width = 0.1,
      height = 0.05,
      key = "roundrect"
    )) |>
    vl_draw(vl_text_grob("t", 0.5, 0.9, key = "text")) |>
    vl_draw(vl_path_grob(
      c(0.7, 0.8, 0.75),
      c(0.7, 0.7, 0.8),
      gp = vl_gpar(fill = "grey"),
      key = "path"
    )) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.2),
      c(0.8, 0.9),
      gp = vl_gpar(col = "blue"),
      key = "line"
    )) |>
    vl_draw(vl_polygon_grob(
      c(0.85, 0.95, 0.9),
      c(0.1, 0.1, 0.2),
      gp = vl_gpar(fill = "green"),
      key = "polygon"
    ))
  marks <- vl_scene_model(sc)$elements$mark

  vocab <- c(
    "rect",
    "point",
    "circle",
    "hexagon",
    "sector",
    "segment",
    "roundrect",
    "text",
    "path",
    "line",
    "polygon"
  )
  expect_true(all(marks %in% vocab))
  # paint order: the marks come out in the order drawn.
  expect_identical(marks, vocab)
  # Setting the `@keys` slot is equivalent to the `key` argument.
  g <- vl_lines_grob(c(0.1, 0.2), c(0.8, 0.9))
  g@keys <- "slot"
  expect_identical(
    vl_scene_model(vl_scene(1, 1) |> vl_draw(g))$elements$key,
    "slot"
  )
})

test_that("keyed-only and single-shape marks contribute rows only when keyed", {
  unkeyed <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_text_grob(c("a", "b"), c(0.3, 0.7), 0.5)) |>
    vl_draw(vl_roundrect_grob(0.5, 0.2, width = 0.2, height = 0.1)) |>
    vl_draw(vl_lines_grob(c(0.1, 0.9), c(0.1, 0.9))) |>
    vl_draw(vl_polygon_grob(c(0.1, 0.2, 0.15), c(0.8, 0.8, 0.9))) |>
    vl_draw(vl_path_grob(c(0.7, 0.8, 0.75), c(0.7, 0.7, 0.8)))
  expect_equal(nrow(vl_scene_model(unkeyed)$elements), 0L)
  # Within a keyed text grob, an NA key is skipped.
  part <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_text_grob(
      c("a", "b", "c"),
      c(0.2, 0.5, 0.8),
      0.5,
      key = c("a", NA, "c")
    ))
  expect_identical(vl_scene_model(part)$elements$key, c("a", "c"))
  # A batched mark always emits, keys NA when unkeyed.
  batch <- vl_scene(2, 2, dpi = 100) |> vl_draw(vl_rect_grob(c(0.3, 0.7), 0.5))
  expect_identical(vl_scene_model(batch)$elements$key, c(NA_character_, NA))
})

test_that("key and meta must have length 1 or the element count", {
  # Over-long key and meta are refused in test-validate.R.
  expect_error(vl_lines_grob(c(0, 1), c(0, 1), key = c("a", "b")), "`key`")
  shared <- vl_points_grob(
    c(0.2, 0.8),
    0.5,
    key = "k",
    meta = list(list(t = 1))
  )
  m <- vl_scene_model(vl_scene(1, 1) |> vl_draw(shared))$elements
  expect_identical(m$key, c("k", "k"))
  expect_identical(m$meta[[2]]$t, 1)
})

test_that("bare numbers are npc in every keyable constructor (default_units)", {
  # Inside a scaled panel, a bare 5 is half-way (npc), not native 5 of 0..100.
  at <- function(default_units) {
    sc <- vl_scene(2, 2, dpi = 100) |>
      vl_push(vl_viewport(xscale = c(0, 100), yscale = c(0, 100))) |>
      vl_draw(vl_points_grob(
        0.5,
        0.5,
        key = "p",
        default_units = default_units
      )) |>
      vl_pop()
    vl_scene_model(sc)$elements$x
  }
  expect_equal(at("npc"), 100, tolerance = 1)
  expect_lt(at("native"), 5)
})

test_that("keyed elements carry their key to the SVG `data-key` attribute", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_points_grob(
      c(0.25, 0.75),
      0.5,
      gp = vl_gpar(fill = "red"),
      key = c("a", "b")
    ))
  keys <- regmatches(
    vl_scene_svg(sc),
    gregexpr('data-key="[^"]*"', vl_scene_svg(sc))
  )[[1]]
  # A single element may be drawn as more than one SVG node (e.g. a marker's
  # fill and stroke sub-paths), so a key can repeat; the distinct set, in first
  # appearance, is the contract a host groups on.
  expect_identical(unique(keys), c('data-key="a"', 'data-key="b"'))
})

test_that("grob id/role/name and named panels surface as SVG attributes", {
  sc <- vl_scene(2, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "panel-1-1")) |>
    vl_draw(vl_rect_grob(
      0.5,
      0.5,
      width = 0.3,
      height = 0.3,
      gp = vl_gpar(fill = "red"),
      id = "el1",
      role = "img",
      name = "myrect"
    )) |>
    vl_pop()
  svg <- vl_scene_svg(sc)
  expect_match(svg, 'data-vellum-id="el1"', fixed = TRUE)
  expect_match(svg, 'role="img"', fixed = TRUE)
  expect_match(svg, 'data-vellum-name="myrect"', fixed = TRUE)
  expect_match(svg, 'data-vellum-panel="panel-1-1"', fixed = TRUE)
})

test_that("a pannable clipped panel emits outer(clip) > inner(data-vellum-pan) with one hoisted clip", {
  sc <- vl_scene(3, 2, dpi = 100) |>
    vl_push(vl_viewport(
      name = "panel-1-1",
      xscale = c(0, 10),
      yscale = c(0, 10),
      clip = TRUE,
      pannable = TRUE
    )) |>
    vl_draw(vl_points_grob(
      c(3, 7),
      5,
      gp = vl_gpar(fill = "red"),
      key = c("a", "b"),
      default_units = "native"
    )) |>
    vl_pop()
  svg <- vl_scene_svg(sc)
  # the panel group carries the clip; a nested pan group holds the content
  expect_match(svg, 'data-vellum-panel="panel-1-1"[^>]*clip-path=')
  expect_match(svg, 'data-vellum-pan="panel-1-1"', fixed = TRUE)
  # clip is hoisted once to the outer group, not repeated per element
  expect_equal(lengths(regmatches(svg, gregexpr("clip-path=", svg))), 1L)
})

test_that("the hoisted clip lands on the panel group even when the first element is in a node group", {
  # The first clipped element sits inside a per-node `<g data-vellum-id>`, as in
  # a vellumplot layer, or in a split-render layer whose panel background was
  # filtered out. The clip must still go on the outer panel group, never on the
  # transformable pan group.
  sc <- vl_scene(3, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "panel-1-1", clip = TRUE, pannable = TRUE)) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.7),
      0.5,
      gp = vl_gpar(fill = "red"),
      key = c("a", "b"),
      id = "layer-1-point"
    )) |>
    vl_pop()
  for (layer in c("all", "keyed")) {
    svg <- vl_scene_svg(sc, layer = layer)
    expect_match(
      svg,
      'data-vellum-panel="panel-1-1"[^>]*clip-path=',
      info = layer
    )
    expect_no_match(
      svg,
      'data-vellum-pan="panel-1-1"[^>]*clip-path=',
      info = layer
    )
    expect_equal(lengths(regmatches(svg, gregexpr("clip-path=", svg))), 1L)
  }
})

test_that("a non-pannable panel is unchanged (no pan group; per-element clips)", {
  sc <- vl_scene(3, 2, dpi = 100) |>
    vl_push(vl_viewport(name = "p", clip = TRUE)) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.7),
      0.5,
      gp = vl_gpar(fill = "red"),
      key = c("a", "b")
    )) |>
    vl_pop()
  svg <- vl_scene_svg(sc)
  expect_no_match(svg, 'data-vellum-pan="', fixed = TRUE)
  expect_match(svg, 'data-vellum-panel="p"', fixed = TRUE)
})

test_that("additivity: a scene with no keys/meta emits no data-key (byte-stable)", {
  plain <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_points_grob(c(0.25, 0.75), 0.5, gp = vl_gpar(fill = "red")))
  svg <- vl_scene_svg(plain)
  expect_no_match(svg, "data-key=", fixed = TRUE)
  # vl_scene_model() still yields a geometry table (keys NA).
  m <- vl_scene_model(plain)
  expect_equal(nrow(m$elements), 2L)
  expect_true(all(is.na(m$elements$key)))
})

test_that("vl_element_geometry() returns the documented columns and rule vocabulary", {
  keyed <- function(g, k) {
    g@keys <- k
    g
  }
  sc <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_segments_grob(0.1, 0.1, 0.4, 0.4, key = "seg")) |>
    vl_draw(vl_points_grob(0.5, 0.5, key = "pt")) |>
    vl_draw(keyed(
      vl_polygon_grob(c(0.6, 0.8, 0.7), c(0.1, 0.1, 0.3)),
      "poly"
    )) |>
    vl_draw(vl_path_grob(
      x = c(0.1, 0.4, 0.4, 0.1, 0.2, 0.3, 0.3, 0.2),
      y = c(0.6, 0.6, 0.9, 0.9, 0.7, 0.7, 0.8, 0.8),
      path_id = rep(1:2, each = 4),
      rule = "evenodd",
      key = "holed"
    ))
  g <- vl_element_geometry(sc)
  # Additive only: `rule` was appended after `x`/`y`, nothing renamed or moved.
  expect_identical(
    names(g),
    c("key", "kind", "vertex", "ring", "x", "y", "rule")
  )
  expect_type(g$rule, "character")
  expect_true(all(g$rule %in% c("nonzero", "evenodd", NA)))
  # One value per element, repeated on each of its rows.
  rule_of <- tapply(g$rule, g$key, function(r) unique(r))
  expect_true(all(lengths(rule_of) == 1L))
  expect_identical(rule_of[["holed"]], "evenodd")
  expect_identical(rule_of[["poly"]], "nonzero")
  expect_true(is.na(rule_of[["seg"]]) && is.na(rule_of[["pt"]]))
  # The empty result has the same columns.
  expect_identical(names(vl_element_geometry(vl_scene(1, 1))), names(g))
})

test_that("vl_element_geometry() kinds: boxes are nonzero, a circle reports as point", {
  sc <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(0.2, 0.2, width = 0.1, height = 0.1, key = "r")) |>
    vl_draw(vl_roundrect_grob(
      0.5,
      0.2,
      width = 0.1,
      height = 0.1,
      key = "rr"
    )) |>
    vl_draw(vl_text_grob("t", 0.8, 0.2, key = "t")) |>
    vl_draw(vl_circle_grob(0.5, 0.7, r = vl_unit(2, "mm"), key = "c"))
  g <- vl_element_geometry(sc)
  first <- g[!duplicated(g$key), ]
  kinds <- stats::setNames(first$kind, first$key)
  rules <- stats::setNames(first$rule, first$key)
  expect_identical(
    unname(kinds[c("r", "rr", "t", "c")]),
    c("rect", "roundrect", "text", "point")
  )
  expect_identical(unname(rules[c("r", "rr", "t")]), rep("nonzero", 3))
  expect_true(is.na(rules[["c"]]))
  expect_equal(sum(g$key == "r"), 2L) # two opposite corners
  expect_equal(sum(g$key == "t"), 4L) # the label box
})

test_that("a point in a hole is not a hit (containment follows the fill rule)", {
  sc <- vl_scene(4, 3, dpi = 100) |>
    vl_draw(vl_path_grob(
      x = c(0.1, 0.9, 0.9, 0.1, 0.4, 0.6, 0.6, 0.4),
      y = c(0.1, 0.1, 0.9, 0.9, 0.4, 0.4, 0.6, 0.6),
      path_id = rep(1:2, each = 4),
      rule = "evenodd",
      key = "donut"
    ))
  expect_gt(vl_nearest(sc, 0.5, 0.5)$dist, 0)
  expect_equal(vl_nearest(sc, 0.2, 0.5)$dist, 0)
  # vl_hit_test() follows the same rule: nothing under the hole, the path on the ring.
  expect_null(vl_hit_test(sc, 0.5, 0.5))
  expect_false(is.null(vl_hit_test(sc, 0.2, 0.5)))
})

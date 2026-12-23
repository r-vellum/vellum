# Element keys on every mark family, and true-geometry hit-testing.

# --- keys on the mark families that could not carry them ----------------------

test_that("lines, polygons, paths, roundrects and text can carry a key", {
  s <- white_scene(5, 3, dpi = 96) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.9),
      c(0.2, 0.8),
      name = "ln",
      key = "line-1"
    )) |>
    vl_draw(vl_polygon_grob(
      c(0.1, 0.3, 0.2),
      c(0.6, 0.6, 0.9),
      name = "pg",
      key = "poly-1"
    )) |>
    vl_draw(vl_path_grob(
      c(0.5, 0.7, 0.6),
      c(0.1, 0.1, 0.4),
      name = "pt",
      key = "path-1"
    )) |>
    vl_draw(vl_roundrect_grob(
      x = 0.8,
      y = 0.5,
      width = 0.15,
      height = 0.2,
      name = "rr",
      key = "rr-1"
    )) |>
    vl_draw(vl_text_grob(
      "hello",
      x = 0.5,
      y = 0.95,
      name = "tx",
      key = "text-1"
    ))
  el <- vl_scene_model(s)$elements
  expect_setequal(el$key, c("line-1", "poly-1", "path-1", "rr-1", "text-1"))
  expect_setequal(el$mark, c("line", "polygon", "path", "roundrect", "text"))
  # Every one has a real box, not a degenerate one.
  expect_true(all(el$x1 > el$x0))
  expect_true(all(el$y1 > el$y0))
})

test_that("keyed marks reach the SVG as data-key", {
  s <- white_scene(4, 2, dpi = 96) |>
    vl_draw(vl_lines_grob(c(0.1, 0.9), c(0.5, 0.5), key = "ln")) |>
    vl_draw(vl_text_grob("hi", x = 0.5, y = 0.8, key = "tx"))
  svg <- vl_scene_svg(s)
  expect_true(grepl('data-key="ln"', svg, fixed = TRUE))
  expect_true(grepl('data-key="tx"', svg, fixed = TRUE))
})

test_that("a vectorised text grob keys each label separately", {
  s <- white_scene(5, 2, dpi = 96) |>
    vl_draw(vl_text_grob(
      c("a", "b", "c"),
      x = c(0.2, 0.5, 0.8),
      y = 0.5,
      name = "lab",
      key = c("t1", "t2", "t3"),
      meta = list(list(v = 1), list(v = 2), list(v = 3))
    ))
  el <- vl_scene_model(s)$elements
  expect_equal(el$key, c("t1", "t2", "t3"))
  expect_equal(unlist(lapply(el$meta, `[[`, "v")), 1:3)
  # Each label's box is its own, and they run left to right.
  expect_true(all(diff(el$x0) > 0))
})

test_that("rich (markdown) labels can be keyed too", {
  s <- white_scene(4, 2, dpi = 96) |>
    vl_draw(vl_text_grob(
      list(vl_md("**a**"), vl_md("*b*")),
      x = c(0.3, 0.7),
      key = c("m1", "m2"),
      name = "rich"
    ))
  expect_equal(vl_scene_model(s)$elements$key, c("m1", "m2"))
})

test_that("loops, rasters, text paths, Béziers and splines can carry a key", {
  img <- matrix(c("red", "blue", "blue", "red"), 2)
  th <- seq(0, pi, length.out = 20)
  s <- white_scene(5, 3, dpi = 96) |>
    vl_draw(vl_loop_grob(
      c(0.2, 0.4),
      0.2,
      size = 8,
      key = c("loop-1", "loop-2"),
      meta = list(list(n = 1), list(n = 2)),
      name = "lp"
    )) |>
    vl_draw(vl_raster_grob(
      img,
      0.8,
      0.2,
      0.1,
      0.2,
      key = "img-1",
      meta = list(list(src = "m"))
    )) |>
    vl_draw(vl_text_path_grob(
      "along a curve",
      x = 0.5 + 0.2 * cos(th),
      y = 0.5 + 0.3 * sin(th),
      key = "tp-1"
    )) |>
    vl_draw(vl_bezier_grob(c(0.1, 0.3, 0.5), c(0.9, 0.6, 0.9), key = "bz-1")) |>
    vl_draw(vl_spline_grob(c(0.6, 0.7, 0.9), c(0.9, 0.7, 0.9), key = "sp-1"))
  el <- vl_scene_model(s)$elements
  expect_equal(el$key, c("loop-1", "loop-2", "img-1", "tp-1", "bz-1", "sp-1"))
  expect_equal(el$mark, c("loop", "loop", "raster", "textpath", "line", "line"))
  expect_equal(el$meta[[2]], list(n = 2))
  expect_equal(el$meta[[3]], list(src = "m"))
  expect_true(all(el$x1 > el$x0))
  # they reach the SVG, the pick table and the true-geometry queries
  svg <- vl_scene_svg(s)
  for (k in el$key) {
    expect_true(
      grepl(sprintf('data-key="%s"', k), svg, fixed = TRUE),
      label = k
    )
  }
  expect_setequal(vl_element_geometry(s)$key, el$key)
  expect_equal(vl_nearest(s, 0.8, 0.2)$key, "img-1")
  expect_equal(vl_nearest(s, 0.2, 0.2, max_dist = 40)$key, "loop-1")
  expect_equal(
    unique(vl_element_geometry(s)$kind),
    c("loop", "raster", "text", "line")
  )
})

test_that("unkeyed loops and rasters stay out of the element table", {
  s <- white_scene(4, 2, dpi = 96) |>
    vl_draw(vl_loop_grob(c(0.2, 0.4), 0.5, size = 8)) |>
    vl_draw(vl_raster_grob(matrix(c("red", "blue"), 1), 0.8, 0.5, 0.1, 0.2))
  expect_equal(nrow(vl_scene_model(s)$elements), 0L)
  expect_equal(nrow(vl_element_geometry(s)), 0L)
})

test_that("contour_grob keys each contour and takes an id", {
  g <- outer(
    seq(-3, 3, length.out = 40),
    seq(-3, 3, length.out = 40),
    function(x, y) {
      exp(-(x^2 + y^2) / 2)
    }
  )
  cl <- vl_contour(g, levels = c(0.3, 0.7))
  gs <- vl_contour_grob(
    cl,
    id = "iso",
    key = c("lo", "hi"),
    meta = list(list(level = 0.3), list(level = 0.7))
  )
  expect_length(gs, 2L)
  expect_equal(vapply(gs, function(x) x@keys, ""), c("lo", "hi"))
  expect_equal(gs[[2]]@meta, list(list(level = 0.7)))
  expect_equal(gs[[1]]@id, "iso")
  # the default reads the contours on the viewport's scales; another unit is
  # taken as asked
  expect_equal(
    vctrs::field(gs[[1]]@x, "unit")[1],
    vctrs::field(vl_unit(1, "native"), "unit")
  )
  npc <- vl_contour_grob(cl, default_units = "npc")
  expect_equal(
    vctrs::field(npc[[1]]@x, "unit")[1],
    vctrs::field(vl_unit(1, "npc"), "unit")
  )
  expect_error(vl_contour_grob(cl, key = c("a", "b", "c")), "length 1 or 2")
})

test_that("unkeyed marks stay out of the element table", {
  # A plot is full of unkeyed axis text and gridlines; they must not become
  # thousands of phantom elements.
  s <- white_scene(4, 2, dpi = 96) |>
    vl_draw(vl_text_grob("axis label")) |>
    vl_draw(vl_lines_grob(c(0.1, 0.9), c(0.5, 0.5))) |>
    vl_draw(vl_polygon_grob(c(0.1, 0.3, 0.2), c(0.6, 0.6, 0.9)))
  expect_equal(nrow(vl_scene_model(s)$elements), 0L)
})

test_that("partially keyed text keeps only the keyed labels", {
  s <- white_scene(5, 2, dpi = 96) |>
    vl_draw(vl_text_grob(
      c("a", "b", "c"),
      x = c(0.2, 0.5, 0.8),
      y = 0.5,
      key = c("t1", NA, "t3")
    ))
  expect_equal(vl_scene_model(s)$elements$key, c("t1", "t3"))
})

test_that("adding a key changes nothing that is drawn", {
  # Keys are metadata. The raster must be identical with and without them.
  mk <- function(...) {
    white_scene(4, 2, dpi = 96) |>
      vl_draw(vl_lines_grob(c(0.1, 0.9), c(0.2, 0.8), ...)) |>
      vl_draw(vl_text_grob("hi", x = 0.5, y = 0.9, ...))
  }
  expect_identical(vl_scene_raster(mk()), vl_scene_raster(mk(key = "k")))
  expect_identical(vl_scene_png(mk()), vl_scene_png(mk(key = "k")))
})

# --- true-geometry hit-testing ------------------------------------------------

diag_scene <- function() {
  white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_segments_grob(0.1, 0.1, 0.9, 0.9, key = "diagonal")) |>
    vl_draw(vl_points_grob(0.8, 0.2, key = "corner")) |>
    vl_draw(vl_polygon_grob(c(0.1, 0.4, 0.25), c(0.6, 0.6, 0.9), key = "tri"))
}

test_that("a diagonal is ranked by its geometry, not its bounding box", {
  # The whole point of the feature. The probe sits INSIDE the diagonal's bbox
  # but far from the diagonal itself, so a bbox-based nearest would return it.
  s <- diag_scene()
  bb <- vl_scene_model(s)$elements
  d <- bb[bb$key == "diagonal", ]
  probe <- c(0.8 * 384, (1 - 0.2) * 288) # device px
  expect_true(probe[1] > d$x0 && probe[1] < d$x1) # inside the box...
  expect_true(probe[2] > d$y0 && probe[2] < d$y1)

  near <- vl_nearest(s, 0.8, 0.2, n = 3)
  expect_equal(near$key[1], "corner") # ...but the point wins
  expect_gt(near$dist[near$key == "diagonal"], 100)
})

test_that("a point on a segment is at distance zero", {
  near <- vl_nearest(diag_scene(), 0.5, 0.5, n = 1)
  expect_equal(near$key, "diagonal")
  # The geometry is what the renderer drew, in its single-precision device
  # coordinates, so "zero" is zero to well under a thousandth of a pixel.
  expect_lt(near$dist, 1e-3)
})

test_that("a filled polygon contains its interior", {
  # Clicking the middle of a region should hit the region, not its nearest edge.
  near <- vl_nearest(diag_scene(), 0.25, 0.68, n = 1)
  expect_equal(near$key, "tri")
  expect_equal(near$dist, 0)
})

test_that("round marks measure to the disc, not the bounding square", {
  s <- white_scene(3, 3, dpi = 96) |>
    vl_draw(vl_points_grob(0.5, 0.5, size = vl_unit(10, "mm"), key = "big"))
  expect_equal(vl_nearest(s, 0.5, 0.5)$dist, 0) # centre
  # A point outside the disc is at (distance to centre - radius).
  far <- vl_nearest(s, 0.9, 0.5)
  expect_gt(far$dist, 0)
})

test_that("max_dist and n bound the result", {
  s <- diag_scene()
  expect_equal(nrow(vl_nearest(s, 0.5, 0.5, n = 2)), 2L)
  expect_equal(nrow(vl_nearest(s, 0.5, 0.5, max_dist = 1)), 1L)
  # A probe on empty canvas, far from everything, with a tight cutoff.
  expect_equal(nrow(vl_nearest(s, 0.95, 0.95, max_dist = 1)), 0L)
})

test_that("px and npc probes agree", {
  s <- diag_scene()
  a <- vl_nearest(s, 0.5, 0.5, units = "npc", n = 3)
  b <- vl_nearest(s, 0.5 * 384, (1 - 0.5) * 288, units = "px", n = 3)
  expect_equal(a, b)
})

test_that("only keyed elements are considered", {
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(0.5, 0.5)) |>
    vl_draw(vl_points_grob(0.9, 0.9, key = "keyed"))
  # The unkeyed point is nearer, but it is not addressable, so reporting it
  # would be no use to a host.
  expect_equal(vl_nearest(s, 0.5, 0.5)$key, "keyed")
})

test_that("an empty scene gives an empty answer", {
  s <- white_scene(2, 1, dpi = 96)
  expect_equal(nrow(vl_nearest(s, 0.5, 0.5)), 0L)
  expect_equal(nrow(vl_element_geometry(s)), 0L)
})

# --- element_geometry ---------------------------------------------------------

test_that("element_geometry returns the true vertices", {
  g <- vl_element_geometry(diag_scene())
  expect_setequal(unique(g$key), c("diagonal", "corner", "tri"))
  # A segment is two endpoints; a triangle is three vertices; a point is one.
  n <- table(g$key)
  expect_equal(as.integer(n[["diagonal"]]), 2L)
  expect_equal(as.integer(n[["tri"]]), 3L)
  expect_equal(as.integer(n[["corner"]]), 1L)
  expect_equal(g$vertex[g$key == "tri"], 1:3)
})

test_that("the geometry is the segment's endpoints, not its box corners", {
  # Both are two points, so this checks the values: the endpoints of a
  # bottom-left-to-top-right diagonal in device space (y down) go from low-x
  # high-y to high-x low-y. The box corners would both be at box extremes.
  g <- vl_element_geometry(diag_scene())
  d <- g[g$key == "diagonal", ]
  expect_equal(d$x, c(0.1, 0.9) * 384, tolerance = 1e-6)
  expect_equal(d$y, c(1 - 0.1, 1 - 0.9) * 288, tolerance = 1e-6)
})

test_that("element_geometry agrees with vl_nearest", {
  # Distance computed in R from the exported geometry must match the engine's.
  s <- diag_scene()
  g <- vl_element_geometry(s)
  d <- g[g$key == "diagonal", ]
  px <- 0.8 * 384
  py <- (1 - 0.2) * 288
  # Point-to-segment distance, done the way a client would.
  ab <- c(diff(d$x), diff(d$y))
  t <- max(0, min(1, sum((c(px, py) - c(d$x[1], d$y[1])) * ab) / sum(ab^2)))
  manual <- sqrt(sum((c(px, py) - (c(d$x[1], d$y[1]) + t * ab))^2))
  engine <- vl_nearest(s, 0.8, 0.2, n = 3)
  expect_equal(engine$dist[engine$key == "diagonal"], manual, tolerance = 1e-6)
})

# --- device px, not viewport-local -------------------------------------------
#
# Every other test in this file draws into the default full-page viewport, where
# the viewport transform is the identity and local == device. Such a fixture
# cannot tell local from device coordinates, so these use an OFF-ORIGIN
# viewport, where the two differ by the viewport's offset.

# A 4x3in scene at 100 dpi (400 x 300 device px) with one 160 x 120 px viewport
# whose top-left corner is at device (200, 30) -- nothing at the page origin.
offset_scene <- function() {
  white_scene(4, 3) |>
    vl_push(vl_viewport(x = 0.7, y = 0.7, width = 0.4, height = 0.4)) |>
    vl_draw(vl_segments_grob(0.1, 0.1, 0.9, 0.9, key = "diag")) |>
    vl_draw(vl_lines_grob(c(0.1, 0.5, 0.9), c(0.2, 0.8, 0.2), key = "ln")) |>
    vl_draw(vl_polygon_grob(c(0.2, 0.8, 0.5), c(0.2, 0.2, 0.8), key = "pg")) |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.2,
      height = 0.2,
      key = "rc"
    )) |>
    vl_draw(vl_points_grob(0.5, 0.9, size = vl_unit(3, "mm"), key = "dot")) |>
    vl_draw(vl_text_grob("hi", x = 0.5, y = 0.5, key = "tx"))
}

test_that("element_geometry reports device px in an off-origin viewport", {
  s <- offset_scene()
  g <- vl_element_geometry(s)
  el <- vl_scene_model(s)$elements
  el <- el[!is.na(el$key), ]
  # The geometry's extent must land inside the box `vl_scene_model()` reports for
  # the same element -- either the two are in one coordinate system or they are
  # not comparable at all. Local coordinates would sit ~200 px to the left.
  for (k in unique(g$key)) {
    gk <- g[g$key == k, ]
    bk <- el[el$key == k, ]
    expect_gte(min(gk$x), bk$x0 - 1e-6)
    expect_lte(max(gk$x), bk$x1 + 1e-6)
    expect_gte(min(gk$y), bk$y0 - 1e-6)
    expect_lte(max(gk$y), bk$y1 + 1e-6)
  }
  # The viewport starts at device x = 200, so no vertex may be left of it.
  expect_gte(min(g$x), 200 - 1e-6)
})

test_that("a segment's endpoints are its bbox corners, offset viewport", {
  g <- vl_element_geometry(offset_scene())
  d <- g[g$key == "diag", ]
  # (0.1, 0.1) -> (0.9, 0.9) npc in a 160 x 120 viewport at device (200, 30).
  # npc y is up and device y is down, so the first endpoint is the LOW one.
  expect_equal(d$x, c(216, 344), tolerance = 1e-6)
  expect_equal(d$y, c(138, 42), tolerance = 1e-6)
})

test_that("a round mark's centre and radius are both in device px", {
  s <- offset_scene()
  g <- vl_element_geometry(s)
  el <- vl_scene_model(s)$elements
  b <- el[!is.na(el$key) & el$key == "dot", ]
  centre <- g[g$key == "dot", ]
  expect_equal(centre$x, (b$x0 + b$x1) / 2, tolerance = 1e-6)
  expect_equal(centre$y, (b$y0 + b$y1) / 2, tolerance = 1e-6)
  # The radius rides the transform's scale, so a probe just inside the disc's
  # device edge is a hit.
  r <- (b$x1 - b$x0) / 2
  expect_lt(
    vl_nearest(s, centre$x + r * 0.9, centre$y, units = "px", n = 1)$dist,
    1e-6
  )
})

test_that("vl_nearest measures against device coordinates, offset viewport", {
  s <- offset_scene()
  # The exact midpoint of the diagonal, in device px. Comparing a device probe
  # against local geometry would return a different mark at distance 0.
  hit <- vl_nearest(s, 280, 90, units = "px", n = 1)
  expect_equal(hit$key, "diag")
  expect_lt(hit$dist, 1e-6)
  # A point inside the polygon is at distance zero (a fill, not an outline).
  pgk <- vl_element_geometry(s)
  pgk <- pgk[pgk$key == "pg", ]
  near <- vl_nearest(s, mean(pgk$x), mean(pgk$y), units = "px", n = 6)
  expect_lt(near$dist[near$key == "pg"], 1e-6)
})

test_that("geometry covers every keyed mark family", {
  s <- white_scene(5, 3, dpi = 96) |>
    vl_draw(vl_lines_grob(c(0.1, 0.5, 0.9), c(0.2, 0.4, 0.2), key = "ln")) |>
    vl_draw(vl_polygon_grob(c(0.1, 0.3, 0.2), c(0.6, 0.6, 0.9), key = "pg")) |>
    vl_draw(vl_rect_grob(x = 0.8, width = 0.1, height = 0.1, key = "rc")) |>
    vl_draw(vl_text_grob("hi", x = 0.5, y = 0.9, key = "tx")) |>
    vl_draw(vl_segments_grob(0.1, 0.1, 0.4, 0.15, key = "sg"))
  g <- vl_element_geometry(s)
  expect_setequal(
    unique(g$kind),
    c("line", "polygon", "rect", "text", "segment")
  )
  expect_equal(sum(g$key == "ln"), 3L) # all three vertices, not a box
})

# --- ring boundaries on a multi-ring path ------------------------------------
#
# `path` concatenates every ring's vertices, which on its own is lossy: a host
# that joins the whole run treats a polygon-with-a-hole as one closed ring and
# invents a phantom edge from each ring's end to the next ring's start. `ring`
# is what lets it reconstruct exactly what the engine measured against.

# A square with a square hole: ring 1 is the 4-vertex outer boundary, ring 2 the
# 4-vertex inner one, in one keyed path_grob.
holed_scene <- function() {
  white_scene(4, 3) |>
    vl_draw(vl_path_grob(
      x = c(0.1, 0.9, 0.9, 0.1, 0.4, 0.6, 0.6, 0.4),
      y = c(0.1, 0.1, 0.9, 0.9, 0.4, 0.4, 0.6, 0.6),
      path_id = rep(1:2, each = 4),
      rule = "evenodd",
      key = "holed"
    ))
}

test_that("element_geometry separates a path's rings", {
  g <- vl_element_geometry(holed_scene())
  p <- g[g$key == "holed", ]
  expect_equal(nrow(p), 8L)
  expect_equal(p$ring, rep(1:2, each = 4))
  # `vertex` stays 1-based within the ELEMENT (unchanged); `ring` is the new
  # grouping, so the two together locate a vertex without ambiguity.
  expect_equal(p$vertex, 1:8)
})

test_that("splitting on ring recovers the rings the engine measured", {
  g <- vl_element_geometry(holed_scene())
  p <- g[g$key == "holed", ]
  rings <- split(p[c("x", "y")], p$ring)
  expect_length(rings, 2L)
  # Ring 1 spans the outer square, ring 2 only the inner one -- which is exactly
  # what a phantom-edge-joined single ring would blur together.
  expect_equal(range(rings[["1"]]$x), c(0.1, 0.9) * 400, tolerance = 1e-6)
  expect_equal(range(rings[["2"]]$x), c(0.4, 0.6) * 400, tolerance = 1e-6)
})

test_that("a single-ring element reports ring 1 throughout", {
  g <- vl_element_geometry(diag_scene())
  expect_true(all(g$ring == 1L))
  o <- vl_element_geometry(offset_scene())
  expect_true(all(o$ring == 1L))
  expect_type(o$ring, "integer")
})

test_that("the ring column is present on an empty result", {
  s <- white_scene(2, 1, dpi = 96)
  g <- vl_element_geometry(s)
  expect_equal(nrow(g), 0L)
  expect_true("ring" %in% names(g))
  expect_type(g$ring, "integer")
})

test_that("a client can reproduce the engine's path distance from the rings", {
  # Hit-testing a multi-ring path locally, exactly: containment is decided once
  # across all the rings under the element's `rule` (even-odd parity here), so
  # the hole is outside. That needs the ring boundaries -- a single
  # phantom-edge ring gives a different answer near the hole -- and the rule.
  s <- holed_scene()
  p <- vl_element_geometry(s)
  p <- p[p$key == "holed", ]
  expect_identical(unique(p$rule), "evenodd")
  rings <- split(p[c("x", "y")], p$ring)
  crossings <- function(r, px, py) {
    n <- nrow(r)
    j <- c(n, seq_len(n - 1L))
    sum(
      (r$y > py) != (r$y[j] > py) &
        px < (r$x[j] - r$x) * (py - r$y) / (r$y[j] - r$y) + r$x
    )
  }
  inside <- function(px, py) {
    sum(vapply(rings, crossings, numeric(1), px, py)) %% 2 == 1
  }
  # centre of the hole, a point in the annulus, and a point outside the square
  probes <- list(c(0.5, 0.5), c(0.2, 0.5), c(0.95, 0.95))
  for (q in probes) {
    engine_zero <- vl_nearest(s, q[1], q[2])$dist == 0
    local_zero <- inside(q[1] * 400, (1 - q[2]) * 300)
    expect_identical(local_zero, engine_zero)
  }
})

# --- picking follows the fill rule --------------------------------------------

test_that("the centre of an even-odd donut's hole is not a hit", {
  s <- holed_scene()
  near <- vl_nearest(s, 0.5, 0.5)
  # The hole spans 0.4..0.6 of a 400 x 300 px page: its centre is 0.1 * 300 px
  # from the nearest inner edge (top/bottom), and the outer ring is further.
  expect_gt(near$dist, 0)
  expect_equal(near$dist, 0.1 * 300, tolerance = 1e-4)
  # The annulus is still filled, so a hit.
  expect_equal(vl_nearest(s, 0.2, 0.5)$dist, 0)
  # hit_test agrees: the hole is empty.
  named <- vl_scene(4, 3, dpi = 100) |>
    vl_draw(vl_path_grob(
      x = c(0.1, 0.9, 0.9, 0.1, 0.4, 0.6, 0.6, 0.4),
      y = c(0.1, 0.1, 0.9, 0.9, 0.4, 0.4, 0.6, 0.6),
      path_id = rep(1:2, each = 4),
      rule = "evenodd",
      name = "donut"
    ))
  expect_null(vl_hit_test(named, 0.5, 0.5))
  expect_equal(vl_hit_test(named, 0.2, 0.5), "donut")
})

test_that("a winding path is a hole only where its rings cancel", {
  ix <- c(0.4, 0.6, 0.6, 0.4)
  iy <- c(0.4, 0.4, 0.6, 0.6)
  donut <- function(inner_x, inner_y) {
    vl_scene(4, 3, dpi = 100) |>
      vl_draw(vl_path_grob(
        x = c(0.1, 0.9, 0.9, 0.1, inner_x),
        y = c(0.1, 0.1, 0.9, 0.9, inner_y),
        path_id = rep(1:2, each = 4),
        rule = "winding",
        key = "w"
      ))
  }
  # Inner ring in the same direction as the outer: winding 2, filled.
  same <- donut(ix, iy)
  expect_equal(vl_nearest(same, 0.5, 0.5)$dist, 0)
  expect_identical(unique(vl_element_geometry(same)$rule), "nonzero")
  # Inner ring reversed: winding 0, a hole.
  opp <- donut(rev(ix), rev(iy))
  expect_equal(vl_nearest(opp, 0.5, 0.5)$dist, 0.1 * 300, tolerance = 1e-4)
  expect_equal(vl_nearest(opp, 0.2, 0.5)$dist, 0)
})

test_that("a plain polygon picks by its interior, and open marks carry no rule", {
  s <- diag_scene()
  expect_equal(vl_nearest(s, 0.25, 0.68)$dist, 0) # inside the triangle
  g <- vl_element_geometry(s)
  expect_identical(unique(g$rule[g$kind == "polygon"]), "nonzero")
  expect_true(all(is.na(g$rule[g$kind %in% c("segment", "point")])))
  expect_type(g$rule, "character")
})

# --- one geometry source: every query agrees with what is drawn ----------------

test_that("a segment's offset and caps reach its geometry and its distance", {
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(hseg(
      offset = vl_unit(10, "mm"),
      start_cap = vl_unit(20, "mm"),
      key = "e"
    ))
  px_mm <- 96 / 25.4
  g <- vl_element_geometry(s)
  expect_equal(nrow(g), 2L)
  # Offset 10 mm along the segment's normal: the whole segment moves 10 mm
  # off the line it was given.
  expect_equal(abs(g$y - 0.5 * 288), rep(10 * px_mm, 2), tolerance = 1e-4)
  # The start is capped 20 mm inward; the end is untouched.
  expect_equal(g$x, c(0.1 * 384 + 20 * px_mm, 0.9 * 384), tolerance = 1e-4)

  # On the un-offset line, at its old start: ~38 px from the ink, not zero.
  near <- vl_nearest(s, 0.1, 0.5, units = "npc")
  expect_gt(near$dist, 30)
  # On the drawn segment: a hit.
  on <- vl_nearest(s, mean(g$x), g$y[1], units = "px")
  expect_lt(on$dist, 1e-3)
  # The element box is the drawn segment's too.
  el <- vl_scene_model(s)$elements
  expect_equal(
    c(el$x0, el$y0, el$x1, el$y1),
    c(min(g$x), g$y[1], max(g$x), g$y[1]),
    tolerance = 1e-4
  )
})

test_that("a line's offset and caps reach its geometry", {
  keyed <- function(g, k) {
    g@keys <- k
    g
  }
  plain <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(keyed(vl_lines_grob(c(0.1, 0.5, 0.9), c(0.5, 0.6, 0.5)), "l"))
  capped <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(keyed(
      vl_lines_grob(
        c(0.1, 0.5, 0.9),
        c(0.5, 0.6, 0.5),
        start_cap = vl_unit(10, "mm"),
        end_cap = vl_unit(10, "mm")
      ),
      "l"
    ))
  a <- vl_element_geometry(plain)
  b <- vl_element_geometry(capped)
  expect_equal(nrow(b), 3L)
  # Ends pulled inward; the interior vertex untouched.
  expect_gt(b$x[1], a$x[1] + 30)
  expect_lt(b$x[3], a$x[3] - 30)
  expect_equal(b[2, c("x", "y")], a[2, c("x", "y")], ignore_attr = TRUE)
})

test_that("keyed hexagons and sectors are pickable and have geometry", {
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_hexagon_grob(0.25, 0.5, size = vl_unit(8, "mm"), key = "hex")) |>
    vl_draw(vl_sector_grob(
      0.75,
      0.5,
      r0 = 0,
      r1 = vl_unit(15, "mm"),
      theta0 = 0,
      theta1 = pi / 2,
      key = "pie"
    ))
  g <- vl_element_geometry(s)
  expect_setequal(unique(g$key), c("hex", "pie"))
  expect_equal(sum(g$key == "hex"), 6L) # the six corners
  expect_identical(unique(g$kind[g$key == "hex"]), "hexagon")
  expect_identical(unique(g$kind[g$key == "pie"]), "sector")

  # The hexagon's centre is inside it; the sector picks by its wedge, not its
  # disc: the quadrant opposite the wedge is outside it.
  expect_equal(vl_nearest(s, 0.25, 0.5)$key, "hex")
  expect_equal(vl_nearest(s, 0.25, 0.5)$dist, 0)
  r <- 15 * 96 / 25.4
  inside <- vl_nearest(s, 0.75 * 384 + r / 3, 0.5 * 288 - r / 3, units = "px")
  expect_equal(inside$key, "pie")
  expect_equal(inside$dist, 0)
  outside <- vl_nearest(
    s,
    0.75 * 384 - r / 2,
    0.5 * 288 + r / 2,
    units = "px",
    n = 2
  )
  expect_gt(outside$dist[outside$key == "pie"], 0)
})

test_that("rotated text has a rotated box everywhere", {
  s <- white_scene(4, 4, dpi = 96) |>
    vl_draw(vl_text_grob(
      "A fairly long label",
      rot = 90,
      key = "t",
      name = "t"
    ))
  el <- vl_scene_model(s)$elements
  # Turned on end: taller than wide.
  expect_gt(el$h, el$w * 3)
  lt <- vellum:::.scene_to_backend(s)$lint_table()
  # The lint box is turned too: as wide as the line, and along the label as
  # long as its glyphs' advances, within the label's box (to the rounding of
  # the shaper's advances, a hundredth of a pixel).
  expect_equal(c(lt$x0, lt$x1), c(el$x0, el$x1))
  expect_gte(lt$y0, el$y0 - 0.05)
  expect_lte(lt$y1, el$y1 + 0.05)
  expect_equal(lt$y1 - lt$y0, el$h, tolerance = 0.02)
  # The geometry is the turned quad.
  g <- vl_element_geometry(s)
  expect_equal(nrow(g), 4L)
  expect_equal(diff(range(g$y)), el$h)
  # Where the unrotated box would have been, beside the label, nothing is hit.
  probe_x <- el$x1 + (el$h - el$w) / 4 # inside the old horizontal box only
  expect_gt(vl_nearest(s, probe_x, 0.5 * 384, units = "px")$dist, 0)
  expect_null(vl_hit_test(s, probe_x, 0.5 * 384, units = "px"))
  expect_equal(vl_hit_test(s, 0.5, 0.5), "t")
  expect_equal(vl_hit_test(s, 0.5, 0.5 + 0.1), "t") # along the turned label
})

test_that("a non-regular hexagon's width/height reach the lint box", {
  s <- white_scene(4, 4, dpi = 96) |>
    vl_draw(vl_hexagon_grob(
      0.5,
      0.5,
      width = vl_unit(40, "mm"),
      height = vl_unit(10, "mm"),
      key = "h"
    ))
  el <- vl_scene_model(s)$elements
  lt <- vellum:::.scene_to_backend(s)$lint_table()
  # The lint box is turned too: as wide as the line, and along the label as
  # long as its glyphs' advances, within the label's box (to the rounding of
  # the shaper's advances, a hundredth of a pixel).
  expect_equal(c(lt$x0, lt$x1), c(el$x0, el$x1))
  expect_gte(lt$y0, el$y0 - 0.05)
  expect_lte(lt$y1, el$y1 + 0.05)
  expect_equal(lt$y1 - lt$y0, el$h, tolerance = 0.02)
  expect_equal(lt$x1 - lt$x0, 40 * 96 / 25.4, tolerance = 1e-3)
  expect_equal(lt$y1 - lt$y0, 10 * 96 / 25.4, tolerance = 1e-3)
})

test_that("an invisible mark keeps its geometry (an unpainted hover target)", {
  s <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(hseg(gp = vl_gpar(col = NA), key = "ghost")) |>
    vl_draw(vl_rect_grob(
      0.5,
      0.2,
      0.2,
      0.1,
      gp = vl_gpar(col = NA, fill = NA),
      key = "box"
    ))
  expect_setequal(unique(vl_element_geometry(s)$key), c("ghost", "box"))
  expect_lt(vl_nearest(s, 0.5, 0.5)$dist, 1e-3)
  el <- vl_scene_model(s)$elements
  expect_true(all(is.finite(c(el$x0, el$y0, el$x1, el$y1))))
})

# Hit-testing / picking.

test_that("hit_test finds the named grob under a point, NULL when none", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_rect_grob(
      x = 0.25,
      y = 0.25,
      width = 0.3,
      height = 0.3,
      gp = vl_gpar(fill = "red", col = NA),
      name = "A"
    )) |>
    vl_draw(vl_circle_grob(
      x = 0.75,
      y = 0.75,
      r = 0.15,
      gp = vl_gpar(fill = "blue", col = NA),
      name = "B"
    )) |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "green", col = NA),
      name = "C"
    ))
  expect_equal(vl_hit_test(s, 0.25, 0.25), "A")
  expect_equal(vl_hit_test(s, 0.75, 0.75), "B")
  expect_equal(vl_hit_test(s, 0.5, 0.5), "C")
  expect_null(vl_hit_test(s, 0.05, 0.95)) # empty corner
  # outside the circle's radius but inside its bounding box -> no hit (exact shape)
  expect_null(vl_hit_test(s, 0.63, 0.63))
})

test_that("hit_test returns the topmost grob on overlap", {
  s <- white_scene() |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = "red", col = NA),
      name = "under"
    )) |>
    vl_draw(vl_rect_grob(
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(fill = "blue", col = NA),
      name = "over"
    ))
  expect_equal(vl_hit_test(s, 0.5, 0.5), "over") # centre: top grob
  expect_equal(vl_hit_test(s, 0.1, 0.1), "under") # corner: only the bottom grob
})

test_that("hit_test reports NA for an unnamed grob, and respects viewports/clips", {
  s <- white_scene() |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  expect_true(is.na(vl_hit_test(s, 0.5, 0.5)))

  nested <- white_scene() |>
    vl_push(vl_viewport(x = 0.75, y = 0.75, width = 0.4, height = 0.4)) |>
    vl_draw(vl_circle_grob(
      r = 0.4,
      gp = vl_gpar(fill = "purple", col = NA),
      name = "inner"
    ))
  expect_equal(vl_hit_test(nested, 0.75, 0.75), "inner")
  expect_null(vl_hit_test(nested, 0.25, 0.25))

  # a clipped viewport: drawing outside the clip is not hittable
  clipped <- white_scene() |>
    vl_push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.3,
      height = 0.3,
      clip = TRUE
    )) |>
    vl_draw(vl_circle_grob(
      r = 0.9,
      gp = vl_gpar(fill = "blue", col = NA),
      name = "big"
    ))
  expect_equal(vl_hit_test(clipped, 0.5, 0.5), "big") # inside the clip
  expect_null(vl_hit_test(clipped, 0.5, 0.9)) # circle reaches here but clipped away
})

test_that("hit_test accepts device-pixel coordinates", {
  s <- white_scene(2, 1) |> # 200x100
    vl_draw(vl_rect_grob(
      x = 0.25,
      y = 0.5,
      width = 0.2,
      height = 0.6,
      gp = vl_gpar(fill = "red", col = NA),
      name = "L"
    ))
  expect_equal(vl_hit_test(s, 50, 50, units = "px"), "L") # device (50,50)
  expect_null(vl_hit_test(s, 150, 50, units = "px"))
})

test_that("hit_test shares the render cache and misses after an edit", {
  vl_clear_render_cache()
  withr::defer(vl_clear_render_cache())
  s <- white_scene(2, 2, dpi = 72) |>
    vl_draw(vl_rect_grob(
      name = "bg",
      gp = vl_gpar(fill = "white", col = NA)
    )) |>
    vl_draw(vl_points_grob(
      0.5,
      0.5,
      size = vl_unit(20, "pt"),
      name = "dot",
      gp = vl_gpar(fill = "red", col = NA)
    ))
  # a drawn scene is not compiled again to be hit-tested
  vl_scene_raster(s)
  misses <- .render_cache$.misses
  expect_equal(vl_hit_test(s, 0.5, 0.5), "dot")
  expect_equal(vl_hit_test(s, 0.9, 0.9), "bg")
  expect_equal(.render_cache$.misses, misses)
  expect_equal(length(.render_cache$.order), 1L)

  # An edit is new content: a fresh compile, and the answer follows the edit.
  s2 <- vl_edit_node(s, "dot", x = vl_unit(0.1, "npc"))
  expect_equal(vl_hit_test(s2, 0.1, 0.5), "dot")
  expect_equal(vl_hit_test(s2, 0.5, 0.5), "bg")
  expect_equal(vl_hit_test(s, 0.5, 0.5), "dot") # the original is untouched
  expect_equal(.render_cache$.misses, misses + 1L)

  # A device-size change keeps the content id but must not reuse the backend.
  s3 <- S7::set_props(s, width = vl_unit(4, "in"))
  expect_equal(vl_hit_test(s3, 0.5, 0.5), "dot")
  expect_equal(.render_cache$.misses, misses + 2L)

  # vellum.cache = FALSE bypasses the cache.
  withr::local_options(vellum.cache = FALSE)
  expect_equal(vl_hit_test(s, 0.5, 0.5), "dot")
  expect_equal(.render_cache$.misses, misses + 2L)
})

test_that("hit_test, vl_nearest and vl_brush answer from one compile", {
  vl_clear_render_cache()
  withr::defer(vl_clear_render_cache())
  s <- white_scene(2, 2, dpi = 72) |>
    vl_draw(vl_points_grob(0.5, 0.5, size = 6, key = "k", name = "dot"))
  expect_equal(vl_hit_test(s, 0.5, 0.5), "dot")
  expect_equal(vl_nearest(s, 0.5, 0.5)$key, "k")
  expect_equal(vl_brush(s, 0.4, 0.6, 0.4, 0.6)$key, "k")
  expect_equal(.render_cache$.misses, 1L)
})

# The cached spatial index behind vl_nearest(), vl_brush() and vl_lasso().

# The full pick-table scan, kept here as the reference the spatial index
# behind vl_nearest() must reproduce.
ref_nearest <- function(s, x, y, n = 1L, max_dist = Inf) {
  b <- .scene_to_backend(s)
  d <- b$dim()
  t <- b$pick_table(x * d[1], (1 - y) * d[2])
  out <- data.frame(key = t$key, kind = t$kind, dist = t$dist)
  out <- out[out$dist <= max_dist, , drop = FALSE]
  out <- out[order(out$dist), , drop = FALSE]
  rownames(out) <- NULL
  utils::head(out, n)
}

sp_scene <- function() {
  set.seed(6)
  n <- 400
  vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(
      x = runif(n),
      y = runif(n),
      key = sprintf("p%03d", seq_len(n)),
      gp = vl_gpar(fill = "grey40", col = NA)
    )) |>
    vl_draw(vl_segments_grob(0.05, 0.05, 0.95, 0.95, key = "diag")) |>
    vl_draw(vl_polygon_grob(
      x = c(0.6, 0.9, 0.9, 0.6),
      y = c(0.1, 0.1, 0.3, 0.3),
      key = "box"
    ))
}

test_that("vl_nearest() from the index matches the full pick-table scan", {
  s <- sp_scene()
  set.seed(1)
  for (i in 1:60) {
    x <- runif(1, -0.1, 1.1)
    y <- runif(1, -0.1, 1.1)
    for (n in c(1L, 3L)) {
      got <- vl_nearest(s, x, y, n = n)
      rownames(got) <- NULL
      expect_equal(got, ref_nearest(s, x, y, n), info = paste(x, y, n))
    }
  }
  expect_equal(
    vl_nearest(s, 0.5, 0.5, n = 5, max_dist = 3),
    ref_nearest(s, 0.5, 0.5, 5, max_dist = 3),
    ignore_attr = TRUE
  )
  # more than there are elements: everything, nearest first
  all <- vl_nearest(s, 0.5, 0.5, n = 10000L)
  expect_identical(nrow(all), 402L)
  expect_false(is.unsorted(all$dist))
  expect_identical(nrow(vl_nearest(s, 0.5, 0.5, n = 0L)), 0L)
})

test_that("vl_nearest() on a scene with no keyed marks is empty", {
  s <- vl_scene(2, 2) |> vl_draw(vl_points_grob(0.5, 0.5))
  out <- vl_nearest(s, 0.5, 0.5)
  expect_identical(nrow(out), 0L)
  expect_named(out, c("key", "kind", "dist"))
})

test_that("vl_brush() selects by true geometry", {
  s <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_segments_grob(0.1, 0.1, 0.9, 0.9, key = "diagonal")) |>
    vl_draw(vl_points_grob(c(0.2, 0.8), c(0.8, 0.2), key = c("tl", "br")))
  # the diagonal's box covers this corner; the line does not reach it
  expect_identical(vl_brush(s, 0.7, 0.9, 0.1, 0.3)$key, "br")
  expect_identical(vl_brush(s, 0.4, 0.6, 0.4, 0.6)$key, "diagonal")
  # edges in either order
  expect_identical(vl_brush(s, 0.9, 0.7, 0.3, 0.1)$key, "br")
  # paint order, with kinds
  out <- vl_brush(s, 0, 1, 0, 1)
  expect_identical(out$key, c("diagonal", "tl", "br"))
  expect_identical(out$kind, c("segment", "point", "point"))
  # contain: the whole line must be inside
  expect_identical(nrow(vl_brush(s, 0.4, 0.6, 0.4, 0.6, mode = "contain")), 0L)
  expect_identical(
    vl_brush(s, 0, 1, 0, 1, mode = "contain")$key,
    c("diagonal", "tl", "br")
  )
  # px units: device px, y down
  d <- .scene_to_backend(s)$dim()
  expect_identical(
    vl_brush(
      s,
      0.7 * d[1],
      0.9 * d[1],
      0.7 * d[2],
      0.9 * d[2],
      units = "px"
    )$key,
    "br"
  )
})

test_that("contain and centre differ on a point the rectangle cuts", {
  # a 10 px-radius point centred at (50, 50) px (1 in at 100 dpi)
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_points_grob(0.5, 0.5, size = vl_unit(2.54, "mm"), key = "p"))
  cut <- function(mode) {
    vl_brush(s, 45, 70, 45, 70, units = "px", mode = mode)$key
  }
  expect_identical(cut("intersect"), "p")
  expect_identical(cut("centre"), "p")
  expect_identical(cut("contain"), character(0))
  expect_identical(
    vl_brush(s, 30, 70, 30, 70, units = "px", mode = "contain")$key,
    "p"
  )
})

test_that("a region in a polygon's hole does not meet the polygon", {
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_path_grob(
      x = c(10, 90, 90, 10, 40, 60, 60, 40) / 100,
      y = c(10, 10, 90, 90, 40, 40, 60, 60) / 100,
      path_id = rep(1:2, each = 4),
      rule = "evenodd",
      key = "donut"
    ))
  expect_identical(nrow(vl_brush(s, 45, 55, 45, 55, units = "px")), 0L)
  expect_identical(vl_brush(s, 15, 25, 15, 25, units = "px")$key, "donut")
  expect_identical(
    nrow(vl_lasso(s, c(45, 55, 50), c(45, 45, 55), units = "px")),
    0L
  )
  expect_identical(
    vl_lasso(s, c(15, 25, 20), c(15, 15, 25), units = "px")$key,
    "donut"
  )
})

test_that("vl_lasso() selects inside a polygon, even-odd", {
  s <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_segments_grob(0.1, 0.1, 0.9, 0.9, key = "diagonal")) |>
    vl_draw(vl_points_grob(c(0.2, 0.8), c(0.8, 0.2), key = c("tl", "br")))
  expect_identical(
    vl_lasso(s, c(0.05, 0.4, 0.05), c(0.6, 0.95, 0.95))$key,
    "tl"
  )
  # a triangle around the bottom-right point that the diagonal skirts
  expect_identical(
    vl_lasso(s, c(0.6, 0.95, 0.95), c(0.05, 0.05, 0.4))$key,
    "br"
  )
  # a lasso across the diagonal: intersects, does not contain
  lx <- c(0.4, 0.6, 0.6, 0.4)
  ly <- c(0.4, 0.4, 0.6, 0.6)
  expect_identical(vl_lasso(s, lx, ly)$key, "diagonal")
  expect_identical(nrow(vl_lasso(s, lx, ly, mode = "contain")), 0L)
  expect_identical(vl_lasso(s, lx, ly, mode = "centre")$key, "diagonal")
})

test_that("vl_brush() and vl_lasso() agree on a rectangle", {
  s <- sp_scene()
  set.seed(3)
  for (i in 1:20) {
    xs <- sort(runif(2))
    ys <- sort(runif(2))
    for (mode in c("intersect", "contain", "centre")) {
      expect_identical(
        vl_brush(s, xs[1], xs[2], ys[1], ys[2], mode = mode)$key,
        vl_lasso(s, xs[c(1, 2, 2, 1)], ys[c(1, 1, 2, 2)], mode = mode)$key,
        info = mode
      )
    }
  }
})

test_that("the index follows an edited scene", {
  s <- vl_scene(2, 2) |> vl_draw(vl_points_grob(0.2, 0.2, key = "a"))
  expect_identical(vl_nearest(s, 0.8, 0.8)$key, "a")
  s2 <- s |> vl_draw(vl_points_grob(0.8, 0.8, key = "b"))
  expect_identical(vl_nearest(s2, 0.8, 0.8)$key, "b")
  expect_identical(vl_brush(s2, 0.7, 0.9, 0.7, 0.9)$key, "b")
  # the original is untouched
  expect_identical(vl_nearest(s, 0.8, 0.8)$key, "a")
})

test_that("the backend drops its index when drawn into", {
  withr::local_options(vellum.cache = FALSE)
  b <- .scene_to_backend(
    vl_scene(2, 2) |> vl_draw(vl_points_grob(0.2, 0.2, key = "a"))
  )
  d <- b$dim()
  expect_identical(b$nearest_table(0.8 * d[1], 0.2 * d[2], 1L, Inf)$key, "a")
  compile(vl_points_grob(0.8, 0.8, key = "b"), b)
  expect_identical(b$nearest_table(0.8 * d[1], 0.2 * d[2], 1L, Inf)$key, "b")
})

test_that("region arguments are validated", {
  s <- vl_scene(2, 2) |> vl_draw(vl_points_grob(0.5, 0.5, key = "a"))
  expect_error(vl_brush(s, NA, 1, 0, 1), "xmin")
  expect_error(vl_brush(s, 0, 1, 0, 1, mode = "touch"))
  expect_error(vl_lasso(s, c(0, 1), c(0, 1)), "three")
  expect_error(vl_lasso(s, c(0, 1, 1), c(0, 1)), "same length")
  expect_error(vl_lasso(s, c(0, NA, 1), c(0, 1, 1)), "three finite")
})

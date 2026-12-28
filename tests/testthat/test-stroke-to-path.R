# --- vl_stroke_to_path() --------------------------------------------------------

# A zigzag polyline; the tests below expand its stroke.
zig <- function(lwd = 12, col = "black") {
  vl_lines_grob(
    c(0.1, 0.35, 0.6, 0.9),
    c(0.2, 0.8, 0.2, 0.8),
    gp = vl_gpar(col = col, lwd = lwd)
  )
}

test_that("stroke_to_path returns a fillable path", {
  o <- vl_stroke_to_path(zig(col = "steelblue"), width = 3, height = 2)
  expect_true(S7::S7_inherits(o, grob_path))
  expect_gt(length(vctrs::field(o@x, "value")), 4L)
  # Absolute units, because an outline is baked at one size.
  expect_true(all(vctrs::field(o@x, "unit") == .unit_codes[["mm"]]))
})

test_that("the outline covers roughly the area the stroke inked", {
  # Draw the line, and draw its outline filled; the inked area should match
  # closely (the outline is the region the stroke covered, by construction).
  ink <- function(g) {
    vl_clear_render_cache()
    r <- vl_scene_raster(white_scene(3, 2) |> vl_draw(g))
    mean(r[1, , ] < 250)
  }
  a <- ink(zig(col = "steelblue"))
  b <- ink(S7::set_props(
    vl_stroke_to_path(zig(col = "steelblue"), width = 3, height = 2),
    gp = vl_gpar(fill = "steelblue", col = NA)
  ))
  expect_equal(b, a, tolerance = 0.1)
})

test_that("a wider stroke gives a larger outline", {
  area <- function(lwd) {
    o <- vl_stroke_to_path(
      zig(col = "steelblue"),
      width = 3,
      height = 2,
      gp = vl_gpar(lwd = lwd, lineend = "round", linejoin = "round")
    )
    xs <- vctrs::field(o@x, "value")
    ys <- vctrs::field(o@y, "value")
    (max(xs) - min(xs)) * (max(ys) - min(ys))
  }
  expect_gt(area(24), area(6))
})

test_that("cap and join style reach the expansion", {
  pts <- function(cap) {
    o <- vl_stroke_to_path(
      zig(col = "steelblue"),
      width = 3,
      height = 2,
      gp = vl_gpar(lwd = 12, lineend = cap, linejoin = "mitre")
    )
    length(vctrs::field(o@x, "value"))
  }
  # A round cap needs flattened arcs; a butt cap is two corners.
  expect_gt(pts("round"), pts("butt"))
})

test_that("stroke_to_path rejects what it cannot expand", {
  expect_error(vl_stroke_to_path(vl_circle_grob()), "lines_grob")
  expect_error(vl_stroke_to_path(vl_rect_grob()), "lines_grob")
  expect_error(
    vl_stroke_to_path(vl_lines_grob(
      vl_unit(c(1, 2), "null"),
      vl_unit(c(1, 2), "null")
    )),
    "null"
  )
})

test_that("a closed shape expands too", {
  o <- vl_stroke_to_path(
    vl_polygon_grob(
      c(0.2, 0.8, 0.5),
      c(0.2, 0.2, 0.8),
      gp = vl_gpar(col = "black", lwd = 8)
    ),
    width = 3,
    height = 3
  )
  # An outlined closed triangle has an outer and an inner contour.
  expect_gte(length(unique(o@nper)), 1L)
  expect_gt(length(vctrs::field(o@x, "value")), 6L)
})

# Variable-width stroke expansion: `vl_stroke_to_path(lwd_profile =)`. The generator
# lives in src/rust/src/ribbon.rs and has its own unit tests; these exercise the
# R surface, the two parameterisations, and the wiring.

bar <- function(lwd = 20, y = 0.5) {
  vl_lines_grob(c(0.05, 0.95), c(y, y), gp = vl_gpar(col = "black", lwd = lwd))
}

filled <- function(o) S7::set_props(o, gp = vl_gpar(fill = "black", col = NA))

outline <- function(g, ..., w = 3, h = 2) {
  vl_stroke_to_path(g, width = w, height = h, ...)
}

# Fraction of dark pixels in the whole scene.
ink <- function(o, w = 3, h = 2) {
  vl_clear_render_cache()
  r <- vl_scene_raster(
    vl_scene(w, h, dpi = 100, bg = "white") |> vl_draw(filled(o))
  )
  mean(r[1, , ] < 250)
}

# Dark pixels in one column, addressed as a fraction of the width.
darkcol <- function(o, frac, w = 3, h = 2) {
  vl_clear_render_cache()
  r <- vl_scene_raster(
    vl_scene(w, h, dpi = 100, bg = "white") |> vl_draw(filled(o))
  )
  col <- max(1L, min(dim(r)[2], round(frac * dim(r)[2])))
  sum(r[1, col, ] < 250)
}

npoints <- function(o) length(vctrs::field(o@x, "value"))

test_that("an absent profile leaves the expansion untouched", {
  # The byte-identity gate: no profile must take the old kernel, unchanged. This
  # asserts it on the coordinates rather than on a picture.
  a <- outline(zig())
  b <- outline(zig(), lwd_profile = NULL)
  expect_identical(vctrs::field(a@x, "value"), vctrs::field(b@x, "value"))
  expect_identical(vctrs::field(a@y, "value"), vctrs::field(b@y, "value"))
  expect_identical(a@nper, b@nper)
})

test_that("a constant profile reproduces the plain expansion", {
  # Not expect_identical: a profile routes through vellum's own offsetter rather
  # than tiny-skia's stroker, so the two agree as pictures, not as bytes.
  expect_equal(
    ink(outline(zig(), lwd_profile = 1)),
    ink(outline(zig())),
    tolerance = 0.02
  )
})

test_that("a length-1 profile just scales the width", {
  expect_equal(
    ink(outline(zig(24), lwd_profile = 0.5)),
    ink(outline(zig(12), lwd_profile = 1)),
    tolerance = 0.02
  )
})

test_that("a tapered ribbon inks less than a constant one", {
  full <- ink(outline(bar(), lwd_profile = 1))
  half <- ink(outline(bar(), lwd_profile = c(1, 0.5)))
  tip <- ink(outline(bar(), lwd_profile = c(1, 0)))
  expect_gt(tip, 0)
  expect_lt(tip, half)
  expect_lt(half, full)
})

test_that("the profile is oriented along the line", {
  thin_end <- outline(bar(), lwd_profile = c(1, 0.1))
  thin_start <- outline(bar(), lwd_profile = c(0.1, 1))
  expect_gt(darkcol(thin_end, 0.1), darkcol(thin_end, 0.9))
  expect_lt(darkcol(thin_start, 0.1), darkcol(thin_start, 0.9))
})

test_that("per-vertex and arc-length coincide on evenly spaced vertices", {
  g <- vl_lines_grob(
    c(0.1, 0.36667, 0.63333, 0.9),
    c(0.5, 0.5, 0.5, 0.5),
    gp = vl_gpar(col = "black", lwd = 20)
  )
  p <- c(1, 0.4, 1, 0.4)
  expect_equal(
    ink(outline(g, lwd_profile = p, along = "vertex")),
    ink(outline(g, lwd_profile = p, along = "arclength")),
    tolerance = 0.02
  )
})

test_that("per-vertex and arc-length differ when vertices are not evenly spaced", {
  g <- vl_lines_grob(
    c(0.05, 0.12, 0.2, 0.95),
    c(0.5, 0.5, 0.5, 0.5),
    gp = vl_gpar(col = "black", lwd = 20)
  )
  p <- c(1, 0.2, 1, 0.2)
  v <- outline(g, lwd_profile = p, along = "vertex")
  a <- outline(g, lwd_profile = p, along = "arclength")
  # Total ink can coincide; *where* the width sits is what differs. The three
  # crowded vertices put the profile's dips in the first fifth of the line under
  # `"vertex"`, while `"arclength"` spreads them over the whole length -- so at
  # a third of the way along, one is near its minimum and the other is not.
  expect_gt(darkcol(v, 0.35), 2 * darkcol(a, 0.35))
})

test_that("an arc-length profile needs no relation to the vertex count", {
  for (k in c(2L, 3L, 7L)) {
    o <- outline(zig(), lwd_profile = seq(1, 0.2, length.out = k))
    expect_gt(ink(o), 0)
  }
  # A fine profile is not thrown away on a coarse polyline: the outline gains
  # stations it did not have. It has to be a profile a straight interpolation
  # cannot reproduce -- a 50-point linear ramp *is* its own two-point form.
  wavy <- 0.6 + 0.4 * sin(seq(0, 6 * pi, length.out = 50))
  coarse <- outline(zig(), lwd_profile = wavy[c(1L, 50L)])
  fine <- outline(zig(), lwd_profile = wavy)
  expect_gt(npoints(fine), npoints(coarse))
  expect_false(isTRUE(all.equal(ink(fine), ink(coarse), tolerance = 0.01)))
})

test_that("a zero end tapers to a point rather than erroring", {
  o <- expect_no_error(outline(bar(), lwd_profile = c(1, 0)))
  expect_gt(darkcol(o, 0.1), 0)
  expect_identical(darkcol(o, 0.97), 0L)
})

test_that("an interior zero splits the stroke in two", {
  o <- outline(bar(), lwd_profile = c(1, 0, 1))
  expect_gte(length(o@nper), 2L)
  expect_gt(darkcol(o, 0.1), 0)
  expect_gt(darkcol(o, 0.9), 0)
})

test_that("a closed ring's profile wraps", {
  ring <- function(rot = 0L) {
    x <- c(0.25, 0.75, 0.75, 0.25)
    y <- c(0.25, 0.25, 0.75, 0.75)
    if (rot) {
      i <- c(seq.int(rot + 1L, 4L), seq_len(rot))
      x <- x[i]
      y <- y[i]
    }
    vl_polygon_grob(x, y, gp = vl_gpar(col = "black", lwd = 10))
  }
  a <- outline(ring(0L), lwd_profile = c(1, 0.3))
  b <- outline(ring(1L), lwd_profile = c(1, 0.3))
  # A cyclic profile is a function of arc-length position, so rotating the input
  # order moves the pattern round the ring without changing how much it inks.
  expect_equal(ink(a), ink(b), tolerance = 0.03)
  expect_false(isTRUE(all.equal(
    vctrs::field(a@x, "value"),
    vctrs::field(b@x, "value")
  )))
})

test_that("a multi-sub-path path_grob tapers each sub-path", {
  p <- vl_path_grob(
    c(0.1, 0.9, 0.1, 0.9),
    c(0.3, 0.3, 0.7, 0.7),
    path_id = c(1, 1, 2, 2),
    gp = vl_gpar(col = "black", lwd = 14)
  )
  flat <- ink(outline(p, lwd_profile = 1))
  tapered <- ink(outline(p, lwd_profile = c(1, 0)))
  expect_gt(tapered, 0)
  expect_lt(tapered, flat)
  # `along = "vertex"` wants one value per point across all sub-paths.
  expect_no_error(outline(p, lwd_profile = rep(c(1, 0.5), 2), along = "vertex"))
  expect_error(
    outline(p, lwd_profile = c(1, 0.5), along = "vertex"),
    "one value per vertex"
  )
})

test_that("a tapered outline is still an absolute-mm winding path", {
  o <- outline(zig(), lwd_profile = c(1, 0.2))
  expect_true(S7::S7_inherits(o, grob_path))
  expect_true(all(vctrs::field(o@x, "unit") == .unit_codes[["mm"]]))
  expect_identical(o@rule, "winding")
})

test_that("the gp override supplies the lwd the profile multiplies", {
  a <- outline(zig(2), gp = vl_gpar(lwd = 24), lwd_profile = 0.5)
  b <- outline(zig(12), lwd_profile = 1)
  expect_equal(ink(a), ink(b), tolerance = 0.02)
})

test_that("stroke_to_path rejects an unusable profile", {
  expect_error(outline(zig(), lwd_profile = "a"), "numeric")
  expect_error(outline(zig(), lwd_profile = numeric(0)), "numeric")
  expect_error(outline(zig(), lwd_profile = c(1, NA)), "missing")
  expect_error(outline(zig(), lwd_profile = c(1, Inf)), "missing|finite")
  expect_error(outline(zig(), lwd_profile = c(1, -0.5)), ">= 0")
  expect_error(outline(zig(), lwd_profile = c(0, 0)), "greater than zero")
  expect_error(
    outline(zig(), lwd_profile = c(1, 0.5, 0.2), along = "vertex"),
    "one value per vertex"
  )
  expect_error(outline(zig(), lwd_profile = 1, along = "bogus"))
})

test_that("a dashed lty cuts a profiled outline into the dashes the line draws", {
  g <- function(lty) {
    vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      gp = vl_gpar(col = "black", lwd = 8, lty = lty)
    )
  }
  dashed <- outline(g("44"), lwd_profile = c(1, 0.5))
  solid <- outline(g("solid"), lwd_profile = c(1, 0.5))
  expect_gt(length(dashed@nper), 3L)
  expect_lt(ink(dashed), 0.75 * ink(solid))
  # the outline inks what the line itself draws
  drawn <- vl_lines_grob(
    c(0.1, 0.9),
    c(0.5, 0.5),
    gp = vl_gpar(col = "black", lwd = 8, lty = "44"),
    lwd_profile = c(1, 0.5)
  )
  vl_clear_render_cache()
  r <- vl_scene_raster(
    vl_scene(3, 2, dpi = 100, bg = "white") |> vl_draw(drawn)
  )
  expect_equal(ink(dashed), mean(r[1, , ] < 250), tolerance = 0.05)
  # the gp override's lty counts too, and a blank one strokes nothing
  expect_equal(
    ink(outline(
      g("solid"),
      gp = vl_gpar(lwd = 8, lty = "44"),
      lwd_profile = c(1, 0.5)
    )),
    ink(dashed),
    tolerance = 0.02
  )
  expect_error(outline(g("blank"), lwd_profile = 1), "expanded to nothing")
})

test_that("a dashed lty cuts a closed ring's profiled outline round the ring", {
  ring <- vl_polygon_grob(
    c(0.25, 0.75, 0.75, 0.25),
    c(0.25, 0.25, 0.75, 0.75),
    gp = vl_gpar(col = "black", lwd = 6, lty = "44")
  )
  o <- outline(ring, lwd_profile = 1)
  expect_gt(length(o@nper), 8L)
  expect_lt(
    ink(o),
    0.75 *
      ink(outline(
        S7::set_props(ring, gp = vl_gpar(col = "black", lwd = 6)),
        lwd_profile = 1
      ))
  )
})

test_that("a dashed lty cuts a constant-width outline into the dashes the line draws", {
  g <- function(lty) {
    vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      gp = vl_gpar(col = "black", lwd = 8, lty = lty)
    )
  }
  dashed <- outline(g("44"))
  expect_gt(length(dashed@nper), 3L)
  expect_lt(ink(dashed), 0.75 * ink(outline(g("solid"))))
  # the outline inks what the line itself draws
  vl_clear_render_cache()
  r <- vl_scene_raster(
    vl_scene(3, 2, dpi = 100, bg = "white") |> vl_draw(g("44"))
  )
  expect_equal(ink(dashed), mean(r[1, , ] < 250), tolerance = 0.05)
  # and what the profiled outline of the same width inks
  expect_equal(
    ink(dashed),
    ink(outline(g("44"), lwd_profile = 1)),
    tolerance = 0.02
  )
  # the gp override's lty counts too, and a blank one strokes nothing
  expect_equal(
    ink(outline(g("solid"), gp = vl_gpar(lwd = 8, lty = "44"))),
    ink(dashed),
    tolerance = 0.02
  )
  expect_error(outline(g("blank")), "expanded to nothing")
  # a solid lty takes the solid expansion
  expect_identical(outline(g("solid")), outline(g(1)))
})

test_that("a dash across a ring's first vertex turns there as at any other corner", {
  # 144 x 96 px at 96 dpi, 480 px round: ten periods of 24 px on, 24 off,
  # shifted by half a dash so every corner, the first vertex too, falls in
  # the middle of one
  ring <- vl_polygon_grob(
    c(0.25, 0.75, 0.75, 0.25),
    c(0.25, 0.25, 0.75, 0.75),
    gp = vl_gpar(
      col = "black",
      lwd = 6,
      lty = "44",
      dash_phase = 2,
      lineend = "butt",
      linejoin = "mitre"
    )
  )
  # inside a winding path: the winding number of its contours about (px, py)
  inside <- function(o, px, py) {
    x <- vctrs::field(o@x, "value")
    y <- vctrs::field(o@y, "value")
    wn <- 0
    for (idx in split(seq_along(x), rep(seq_along(o@nper), o@nper))) {
      xs <- x[idx]
      ys <- y[idx]
      j <- c(seq_along(xs)[-1], 1L)
      up <- ys <= py & ys[j] > py
      down <- ys > py & ys[j] <= py
      side <- (xs[j] - xs) * (py - ys) - (px - xs) * (ys[j] - ys)
      wn <- wn + sum(up & side > 0) - sum(down & side < 0)
    }
    wn != 0
  }
  hw <- 3 / 96 * 25.4
  seam <- c(0.25 * 3 * 25.4, 0.25 * 2 * 25.4)
  corner <- c(0.75 * 3 * 25.4, 0.25 * 2 * 25.4)
  for (profile in list(NULL, 1)) {
    o <- outline(ring, lwd_profile = profile)
    # ten dashes, the one across the first vertex among them
    expect_length(o@nper, 10L)
    # the mitred outer corner is drawn at the first vertex as at the next
    expect_true(inside(o, seam[1] - 0.8 * hw, seam[2] - 0.8 * hw))
    expect_true(inside(o, corner[1] + 0.8 * hw, corner[2] - 0.8 * hw))
  }
})

test_that("a dashed outline skips an empty subpath", {
  g <- vl_path_grob(
    c(0.1, 0.4, 0.4, 0.6, 0.9, 0.9),
    c(0.1, 0.1, 0.4, 0.6, 0.6, 0.9),
    path_id = rep(1:2, each = 3),
    gp = vl_gpar(col = "black", lwd = 5, lty = "44")
  )
  g@nper <- c(3L, 0L, 3L)
  whole <- S7::set_props(g, nper = c(3L, 3L))
  for (profile in list(NULL, 1)) {
    o <- outline(g, lwd_profile = profile)
    expect_gt(length(o@nper), 2L)
    expect_identical(o, outline(whole, lwd_profile = profile))
  }
})

test_that("a profiled outline too fine to dash is solid, with a warning", {
  g <- vl_lines_grob(
    c(0.05, 0.95),
    c(0.5, 0.5),
    gp = vl_gpar(col = "black", lwd = 0.001, lty = "11")
  )
  expect_warning(o <- outline(g, lwd_profile = c(1, 1)), "more than 100000")
  expect_length(o@nper, 1L)
})

test_that("a degenerate subpath leaves the others of a profiled outline dashed", {
  p <- vl_path_grob(
    c(0.5, 0.5, 0.1, 0.9),
    c(0.2, 0.2, 0.6, 0.6),
    path_id = c(1, 1, 2, 2),
    gp = vl_gpar(col = "black", lwd = 6, lty = "44")
  )
  o <- outline(p, lwd_profile = 1)
  # the line, 4.8 periods long, keeps its five dashes
  expect_identical(length(o@nper), 5L)
})

test_that("a tapered outline renders on all three backends", {
  o <- filled(outline(zig(), lwd_profile = c(0.15, 1, 0.15)))
  expect_renders_everywhere(white_scene(3, 2) |> vl_draw(o))
})

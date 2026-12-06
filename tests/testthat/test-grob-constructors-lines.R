# Feature A: absolute-length `start_cap`/`end_cap` on segments and lines. The cap
# shortens the drawn geometry inward by a physical (mm/in/pt) amount, resolved in
# device space at render, so an arrowhead can land on a node boundary rather than
# under it. See _docs handover in the sibling vellumplot repo.
px <- function(scene, x, y) .scene_to_backend(scene)$pixel(x, y)

# Rightmost inked column on the centre row of a 2x1in @ dpi page (h/2 device y).
last_ink_x <- function(s, y, w) {
  hit <- which(vapply(1:(w - 1), function(x) px(s, x, y)[1] < 128L, logical(1)))
  if (length(hit)) max(hit) else NA_integer_
}
first_ink_x <- function(s, y, w) {
  hit <- which(vapply(1:(w - 1), function(x) px(s, x, y)[1] < 128L, logical(1)))
  if (length(hit)) min(hit) else NA_integer_
}

test_that("end_cap shortens a segment inward from its geometric end", {
  # 2x1in @ 100dpi = 200x100; native x 0.1..0.9 -> device 20..180, y=0.5 -> 50.
  base <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  capped <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      end_cap = vl_unit(20, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  # Uncapped runs to ~180; a 20mm (=~79px) cap pulls the drawn end back to ~101.
  expect_gt(last_ink_x(base, 50, 200), 175L)
  expect_lt(last_ink_x(capped, 50, 200), 110L)
  expect_gt(last_ink_x(capped, 50, 200), 92L)
  # The start is untouched.
  expect_lt(first_ink_x(capped, 50, 200), 28L)
})

test_that("start_cap shortens a segment inward from its start", {
  capped <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      start_cap = vl_unit(20, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  # start 20 -> ~99; end untouched at ~180.
  expect_gt(first_ink_x(capped, 50, 200), 90L)
  expect_lt(first_ink_x(capped, 50, 200), 108L)
  expect_gt(last_ink_x(capped, 50, 200), 175L)
})

test_that("the cap gap is an absolute physical length (resolution independent)", {
  # Same 20mm cap at 100 and 200 dpi. The gap from the geometric end to the drawn
  # end must be the same physical size, i.e. twice the pixels at twice the dpi.
  cap_at <- function(dpi) {
    w <- as.integer(2 * dpi)
    s <- vl_scene(2, 1, dpi = dpi, bg = "white") |>
      draw(segments_grob(
        0.1,
        0.5,
        0.9,
        0.5,
        end_cap = vl_unit(20, "mm"),
        gp = vl_gpar(col = "black", lwd = 4)
      ))
    geom_end <- 0.9 * w # native 0.9 -> device px
    geom_end - last_ink_x(s, as.integer(dpi / 2), w) # gap in px
  }
  g1 <- cap_at(100)
  g2 <- cap_at(200)
  # 20mm = 78.7px @100dpi, 157.5px @200dpi. Ratio ~2 (allow AA slack).
  expect_equal(g2 / g1, 2, tolerance = 0.05)
  expect_equal(g1 / 100 * 25.4, 20, tolerance = 1.5) # ~20mm physical
})

test_that("an arrowhead lands on the capped end, not the geometric end", {
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      arrow = vl_arrow(type = "closed", length = vl_unit(6, "mm")),
      end_cap = vl_unit(20, "mm"),
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  # Closed head: a filled triangle whose tip sits at the capped end (~x=101) and
  # widens backward along the edge. A point ~13px back and above the line is
  # inside it; the geometric end (~x=180) has no ink at all.
  expect_lt(px(s, 88, 46)[1], 128L) # ink inside the head at the capped end
  expect_equal(px(s, 178, 50)[1:3], c(255L, 255L, 255L)) # nothing at the geom end
  expect_equal(px(s, 178, 44)[1:3], c(255L, 255L, 255L))
})

test_that("per-element caps shorten each segment independently", {
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      x0 = c(0.1, 0.1),
      y0 = c(0.3, 0.7),
      x1 = c(0.9, 0.9),
      y1 = c(0.3, 0.7),
      end_cap = vl_unit(c(0, 40), "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  # y=0.3 -> device 70 (no cap, runs to ~180); y=0.7 -> device 30 (40mm cap ~157px
  # -> drawn end ~23, i.e. almost nothing beyond the start).
  expect_gt(last_ink_x(s, 70, 200), 175L)
  expect_lt(last_ink_x(s, 30, 200), 60L)
})

test_that("degenerate caps do not error and draw nothing beyond bounds", {
  # A cap longer than the segment consumes it entirely (no ink), no error.
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      end_cap = vl_unit(500, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  expect_true(is.na(last_ink_x(s, 50, 200)))
  # A zero-length segment with a cap: skipped, no divide-by-zero.
  s2 <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.5,
      0.5,
      0.5,
      0.5,
      end_cap = vl_unit(5, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  expect_true(is.na(last_ink_x(s2, 50, 200)))
})

test_that("NULL caps render byte-for-byte like no caps at all", {
  a <- scene_raster(
    vl_scene(2, 1, dpi = 100, bg = "white") |>
      draw(segments_grob(
        0.1,
        0.5,
        0.9,
        0.5,
        arrow = vl_arrow(type = "closed"),
        gp = vl_gpar(col = "black", lwd = 3)
      ))
  )
  b <- scene_raster(
    vl_scene(2, 1, dpi = 100, bg = "white") |>
      draw(segments_grob(
        0.1,
        0.5,
        0.9,
        0.5,
        arrow = vl_arrow(type = "closed"),
        start_cap = NULL,
        end_cap = NULL,
        gp = vl_gpar(col = "black", lwd = 3)
      ))
  )
  expect_identical(a, b)
})

test_that("lines_grob caps trim the whole-path ends", {
  capped <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(lines_grob(
      c(0.1, 0.5, 0.9),
      c(0.5, 0.5, 0.5),
      end_cap = vl_unit(20, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  expect_lt(last_ink_x(capped, 50, 200), 110L)
  expect_lt(first_ink_x(capped, 50, 200), 28L) # start untouched
})

test_that("caps validate: absolute units only, non-negative, numeric = mm", {
  # native/npc caps are rejected (not resolvable to a device length up front).
  expect_error(
    segments_grob(0, 0, 1, 1, end_cap = vl_unit(0.1, "native")),
    "absolute"
  )
  expect_error(
    segments_grob(0, 0, 1, 1, start_cap = vl_unit(0.1, "npc")),
    "absolute"
  )
  # negative is an error.
  expect_error(
    segments_grob(0, 0, 1, 1, end_cap = vl_unit(-2, "mm")),
    "non-negative"
  )
  # a bare numeric cap is taken as mm (no error, builds a grob).
  g <- segments_grob(0, 0, 1, 1, end_cap = 5)
  expect_s3_class(g@end_cap, "vellum_unit")
  # a length-n cap on a single line (whole-path) is rejected.
  expect_error(
    lines_grob(c(0, 1), c(0, 1), end_cap = vl_unit(c(1, 2), "mm")),
    "single value"
  )
})

# Feature C: `offset =` on segments/lines — a per-element perpendicular shift in
# absolute units, applied at render in device space (so parallel edges keep a fixed
# physical spacing that tracks mm nodes at any figure size). See handover-2.
px <- function(scene, x, y) .scene_to_backend(scene)$pixel(x, y)

# Inked rows in a vertical scan of one device column (which y's the segment covers).
inked_rows <- function(s, x, h) {
  which(vapply(1:(h - 1), function(y) px(s, x, y)[1] < 128L, logical(1)))
}

test_that("offset shifts a segment perpendicular; sign picks the side", {
  # 2x1in @ 100dpi = 200x100; horizontal segment native y=0.5 -> device y=50.
  # +10mm (~39px): left normal of a +x segment is (0,1) in y-down -> shifts down.
  pos <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      offset = vl_unit(10, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  neg <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      offset = vl_unit(-10, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  expect_equal(px(pos, 100, 50)[1:3], c(255L, 255L, 255L)) # vacated the original line
  expect_lt(px(pos, 100, 89)[1], 128L) # +offset ~39px below
  expect_lt(px(neg, 100, 11)[1], 128L) # -offset ~39px above
})

test_that("the offset is an absolute physical distance (resolution independent)", {
  # centre of the shifted band, measured from the geometric line, doubles at 2x dpi.
  band_mid <- function(dpi) {
    h <- as.integer(dpi)
    s <- vl_scene(2, 1, dpi = dpi, bg = "white") |>
      draw(segments_grob(
        0.1,
        0.5,
        0.9,
        0.5,
        offset = vl_unit(10, "mm"),
        gp = vl_gpar(col = "black", lwd = 3)
      ))
    rows <- inked_rows(s, as.integer(dpi), h) # column at device x = dpi (native ~0.5)
    mean(rows) - h / 2 # px from the geometric line (device y = h/2)
  }
  d1 <- band_mid(100)
  d2 <- band_mid(200)
  expect_equal(d2 / d1, 2, tolerance = 0.05)
  expect_equal(d1 / 100 * 25.4, 10, tolerance = 1) # ~10mm physical
})

test_that("per-element offset shifts each segment by its own amount", {
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      x0 = c(0.1, 0.1),
      y0 = c(0.5, 0.5),
      x1 = c(0.9, 0.9),
      y1 = c(0.5, 0.5),
      offset = vl_unit(c(-10, 10), "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  rows <- inked_rows(s, 100, 100)
  expect_true(any(rows < 20)) # one shifted up (~y=11)
  expect_true(any(rows > 80)) # one shifted down (~y=89)
  expect_false(any(rows > 40 & rows < 60)) # nothing left on the original line
})

test_that("offset composes with caps and arrow (offset, then cap, then head)", {
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      offset = vl_unit(10, "mm"),
      end_cap = vl_unit(20, "mm"),
      arrow = vl_arrow(type = "closed", length = vl_unit(6, "mm")),
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  # The whole segment sits on the shifted line (~y=89), capped ~x=101; nothing on
  # the original line, and nothing past the capped end on the shifted line.
  expect_lt(px(s, 60, 89)[1], 128L) # drawn on the shifted line
  expect_equal(px(s, 100, 50)[1:3], c(255L, 255L, 255L)) # not on the original line
  expect_equal(px(s, 150, 89)[1:3], c(255L, 255L, 255L)) # capped short of the end
})

test_that("NULL/absent offset renders byte-for-byte like before", {
  a <- scene_raster(
    vl_scene(2, 1, dpi = 100, bg = "white") |>
      draw(segments_grob(
        0.1,
        0.5,
        0.9,
        0.5,
        gp = vl_gpar(col = "black", lwd = 3)
      ))
  )
  b <- scene_raster(
    vl_scene(2, 1, dpi = 100, bg = "white") |>
      draw(segments_grob(
        0.1,
        0.5,
        0.9,
        0.5,
        offset = NULL,
        gp = vl_gpar(col = "black", lwd = 3)
      ))
  )
  expect_identical(a, b)
})

test_that("lines_grob offset rigidly translates the whole polyline", {
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(lines_grob(
      c(0.1, 0.5, 0.9),
      c(0.5, 0.5, 0.5),
      offset = vl_unit(10, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  expect_equal(px(s, 100, 50)[1:3], c(255L, 255L, 255L)) # moved off the original line
  expect_lt(px(s, 100, 89)[1], 128L) # onto the shifted line
})

test_that("offset validates: absolute units only, negatives allowed, numeric = mm", {
  expect_error(
    segments_grob(0, 0, 1, 1, offset = vl_unit(0.1, "native")),
    "absolute"
  )
  expect_error(
    segments_grob(0, 0, 1, 1, offset = vl_unit(0.1, "npc")),
    "absolute"
  )
  expect_s3_class(
    segments_grob(0, 0, 1, 1, offset = vl_unit(-3, "mm"))@offset,
    "vellum_unit"
  ) # signed OK
  expect_s3_class(segments_grob(0, 0, 1, 1, offset = 3)@offset, "vellum_unit") # bare numeric -> mm
  expect_error(
    lines_grob(c(0, 1), c(0, 1), offset = vl_unit(c(1, 2), "mm")),
    "single value"
  )
})

# Render-time per-vertex stroke width: `lines_grob(lwd_profile =)`.
#
# The geometry generator is `src/rust/src/ribbon.rs` (shipped with
# `stroke_to_path(lwd_profile =)`, and unit-tested there); these tests exercise
# the R surface and the render-time wiring -- the half a grammar needs, where the
# profile resolves inside its viewport at render rather than being baked against
# a page size the caller had to know.

# Non-white pixel count: the house idiom for "how much ink did this put down".
nonwhite <- function(scene) {
  r <- scene_raster(scene)
  sum(apply(r, c(2, 3), function(px) any(px < 250)))
}

zig <- function(...) {
  lines_grob(
    c(0.1, 0.4, 0.7, 0.9),
    c(0.3, 0.8, 0.3, 0.7),
    gp = vl_gpar(col = "black", lwd = 8),
    ...
  )
}
sc <- function(g) draw(vl_scene(4, 3, dpi = 96, bg = "white"), g)

test_that("lwd_profile validates its input", {
  expect_error(zig(lwd_profile = c(1, 2)), "one value per vertex")
  expect_error(zig(lwd_profile = "a"), "numeric")
  expect_error(zig(lwd_profile = numeric(0)), "non-empty")
  expect_error(zig(lwd_profile = c(1, 2, NA, 1)))
  expect_error(zig(lwd_profile = c(1, 2, -1, 1)))
  # sketch and a profile are two different pictures; refuse rather than guess
  expect_error(
    zig(lwd_profile = c(1, 1, 1, 1), sketch = sketch(seed = 1)),
    "cannot be combined"
  )
})

test_that("a single value is recycled to every vertex", {
  g <- zig(lwd_profile = 1)
  expect_length(g@lwd_profile, 4L)
  expect_true(all(g@lwd_profile == 1))
})

test_that("no profile is byte-identical to a plain polyline", {
  # The gate this feature had to pass: an unprofiled scene must not move.
  expect_identical(
    scene_raster(sc(zig())),
    scene_raster(sc(zig(lwd_profile = NULL)))
  )
})

test_that("an all-equal profile matches a plain stroke of that width", {
  # Not byte-identical -- a filled ribbon is not the rasterizer's stroker -- but
  # it must put down close to the same amount of ink in the same place.
  a <- nonwhite(sc(zig()))
  b <- nonwhite(sc(zig(lwd_profile = rep(1, 4))))
  expect_lt(abs(a - b) / a, 0.06)
})

test_that("a wider profile puts down more ink, a taper less", {
  base <- nonwhite(sc(zig(lwd_profile = rep(1, 4))))
  wide <- nonwhite(sc(zig(lwd_profile = rep(2, 4))))
  taper <- nonwhite(sc(zig(lwd_profile = c(1, 0.66, 0.33, 0))))
  expect_gt(wide, base * 1.5)
  expect_lt(taper, base)
})

test_that("the profile scales the resolved lwd, including an inherited one", {
  # `lwd` may come from the enclosing gpar stack, so the multiplier has to be
  # applied to the RESOLVED width at render -- not folded in at construction.
  inherited <- vl_scene(4, 3, dpi = 96, bg = "white") |>
    push(vl_viewport(gp = vl_gpar(lwd = 8))) |>
    draw(lines_grob(
      c(0.1, 0.4, 0.7, 0.9),
      c(0.3, 0.8, 0.3, 0.7),
      gp = vl_gpar(col = "black"),
      lwd_profile = rep(2, 4)
    ))
  explicit <- sc(zig(lwd_profile = rep(2, 4)))
  expect_equal(nonwhite(inherited), nonwhite(explicit), tolerance = 0.02)
})

test_that("the taper keeps its physical width at any figure size", {
  # The point of resolving at render: `lwd` is a PHYSICAL width (1 == 1/96 in),
  # so doubling the page doubles the ribbon's length but leaves its width alone.
  # Ink is length x width, so the ratio is ~2, not ~4 -- and a ~4 here would mean
  # the width had been baked into the coordinates instead of resolved.
  g <- zig(lwd_profile = c(1, 2, 1, 0))
  small <- nonwhite(draw(vl_scene(4, 3, dpi = 96, bg = "white"), g))
  big <- nonwhite(draw(vl_scene(8, 6, dpi = 96, bg = "white"), g))
  expect_equal(big / small, 2, tolerance = 0.05)
})

test_that("the taper scales with dpi, as a physical width must", {
  # The complement of the test above: same page, twice the dpi => twice the
  # linear size in px in BOTH directions, so ~4x the ink.
  g <- zig(lwd_profile = c(1, 2, 1, 0))
  lo <- nonwhite(draw(vl_scene(4, 3, dpi = 96, bg = "white"), g))
  hi <- nonwhite(draw(vl_scene(4, 3, dpi = 192, bg = "white"), g))
  expect_equal(hi / lo, 4, tolerance = 0.1)
})

test_that("a profile renders on all three backends", {
  g <- zig(lwd_profile = c(0, 1, 2, 0.5))
  for (ext in c("png", "svg", "pdf")) {
    f <- withr::local_tempfile(fileext = paste0(".", ext))
    render(sc(g), f)
    expect_gt(file.size(f), 0)
  }
})

test_that("SVG emits a filled path, not a stroked one", {
  # No backend can stroke one path at several widths, so the ribbon is a fill.
  # Asserted because it is the thing a reader would most reasonably doubt.
  svg <- scene_svg(sc(zig(lwd_profile = c(0, 1, 2, 0.5))))
  expect_no_match(svg, "stroke-width", fixed = TRUE)
  expect_match(svg, "fill=", fixed = TRUE)
})

test_that("an all-zero profile is rejected, as it is for stroke_to_path()", {
  # The shared validator's rule: a zero is legal (tapering to a point is the
  # usual reason to want this) but a stroke with no width anywhere is not a
  # picture. Asserted here so the two entry points cannot drift apart.
  expect_error(zig(lwd_profile = rep(0, 4)))
  expect_no_error(zig(lwd_profile = c(1, 0.5, 0, 0)))
})

test_that("a profiled line is keyed and pickable like any other", {
  s <- sc(lines_grob(
    c(0.1, 0.9),
    c(0.1, 0.9),
    gp = vl_gpar(col = "black", lwd = 8),
    lwd_profile = c(1, 3),
    key = "ribbon"
  ))
  expect_equal(element_geometry(s)$key, rep("ribbon", 2))
  expect_equal(vl_nearest(s, 0.5, 0.5)$key, "ribbon")
})

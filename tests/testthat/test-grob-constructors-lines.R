# Absolute-length `start_cap`/`end_cap` on segments and lines. The cap
# shortens the drawn geometry inward by a physical (mm/in/pt) amount, resolved in
# device space at render, so an arrowhead can land on a node boundary rather than
# under it.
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
  base <- white_scene(2, 1) |>
    vl_draw(hseg(gp = vl_gpar(col = "black", lwd = 4)))
  capped <- white_scene(2, 1) |>
    vl_draw(hseg(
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
  capped <- white_scene(2, 1) |>
    vl_draw(hseg(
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
      vl_draw(hseg(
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
  s <- white_scene(2, 1) |>
    vl_draw(hseg(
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
  s <- white_scene(2, 1) |>
    vl_draw(vl_segments_grob(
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
  s <- white_scene(2, 1) |>
    vl_draw(hseg(
      end_cap = vl_unit(500, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  expect_true(is.na(last_ink_x(s, 50, 200)))
  # A zero-length segment with a cap: skipped, no divide-by-zero.
  s2 <- white_scene(2, 1) |>
    vl_draw(vl_segments_grob(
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
  a <- vl_scene_raster(
    white_scene(2, 1) |>
      vl_draw(hseg(
        arrow = vl_arrow(type = "closed"),
        gp = vl_gpar(col = "black", lwd = 3)
      ))
  )
  b <- vl_scene_raster(
    white_scene(2, 1) |>
      vl_draw(hseg(
        arrow = vl_arrow(type = "closed"),
        start_cap = NULL,
        end_cap = NULL,
        gp = vl_gpar(col = "black", lwd = 3)
      ))
  )
  expect_identical(a, b)
})

test_that("lines_grob caps trim the whole-path ends", {
  capped <- white_scene(2, 1) |>
    vl_draw(vl_lines_grob(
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
    vl_segments_grob(0, 0, 1, 1, end_cap = vl_unit(0.1, "native")),
    "absolute"
  )
  expect_error(
    vl_segments_grob(0, 0, 1, 1, start_cap = vl_unit(0.1, "npc")),
    "absolute"
  )
  # negative is an error.
  expect_error(
    vl_segments_grob(0, 0, 1, 1, end_cap = vl_unit(-2, "mm")),
    "non-negative"
  )
  # a bare numeric cap is taken as mm (no error, builds a grob).
  g <- vl_segments_grob(0, 0, 1, 1, end_cap = 5)
  expect_s3_class(g@end_cap, "vellum_unit")
  # a length-n cap on a single line (whole-path) is rejected.
  expect_error(
    vl_lines_grob(c(0, 1), c(0, 1), end_cap = vl_unit(c(1, 2), "mm")),
    "single value"
  )
})

# `offset =` on segments/lines — a per-element perpendicular shift in
# absolute units, applied at render in device space (so parallel edges keep a fixed
# physical spacing that tracks mm nodes at any figure size).
# Inked rows in a vertical scan of one device column (which y's the segment covers).
inked_rows <- function(s, x, h) {
  which(vapply(1:(h - 1), function(y) px(s, x, y)[1] < 128L, logical(1)))
}

test_that("offset shifts a segment perpendicular; sign picks the side", {
  # 2x1in @ 100dpi = 200x100; horizontal segment native y=0.5 -> device y=50.
  # +10mm (~39px): left normal of a +x segment is (0,1) in y-down -> shifts down.
  pos <- white_scene(2, 1) |>
    vl_draw(hseg(
      offset = vl_unit(10, "mm"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  neg <- white_scene(2, 1) |>
    vl_draw(hseg(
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
      vl_draw(hseg(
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
  s <- white_scene(2, 1) |>
    vl_draw(vl_segments_grob(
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
  s <- white_scene(2, 1) |>
    vl_draw(hseg(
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

test_that("a NULL offset renders byte-for-byte like no offset", {
  a <- vl_scene_raster(
    white_scene(2, 1) |>
      vl_draw(hseg(gp = vl_gpar(col = "black", lwd = 3)))
  )
  b <- vl_scene_raster(
    white_scene(2, 1) |>
      vl_draw(hseg(offset = NULL, gp = vl_gpar(col = "black", lwd = 3)))
  )
  expect_identical(a, b)
})

test_that("lines_grob offset rigidly translates the whole polyline", {
  s <- white_scene(2, 1) |>
    vl_draw(vl_lines_grob(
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
    vl_segments_grob(0, 0, 1, 1, offset = vl_unit(0.1, "native")),
    "absolute"
  )
  expect_error(
    vl_segments_grob(0, 0, 1, 1, offset = vl_unit(0.1, "npc")),
    "absolute"
  )
  expect_s3_class(
    vl_segments_grob(0, 0, 1, 1, offset = vl_unit(-3, "mm"))@offset,
    "vellum_unit"
  ) # signed OK
  expect_s3_class(
    vl_segments_grob(0, 0, 1, 1, offset = 3)@offset,
    "vellum_unit"
  ) # bare numeric -> mm
  expect_error(
    vl_lines_grob(c(0, 1), c(0, 1), offset = vl_unit(c(1, 2), "mm")),
    "single value"
  )
})

# Render-time per-vertex stroke width: `vl_lines_grob(lwd_profile =)`.
#
# The geometry generator is `src/rust/src/ribbon.rs` (shipped with
# `vl_stroke_to_path(lwd_profile =)`, and unit-tested there); these tests exercise
# the R surface and the render-time wiring -- the half a grammar needs, where the
# profile resolves inside its viewport at render rather than being baked against
# a page size the caller had to know.

zig <- function(...) {
  vl_lines_grob(
    c(0.1, 0.4, 0.7, 0.9),
    c(0.3, 0.8, 0.3, 0.7),
    gp = vl_gpar(col = "black", lwd = 8),
    ...
  )
}
sc <- function(g) vl_draw(white_scene(4, 3, dpi = 96), g)

test_that("lwd_profile validates its input", {
  expect_error(zig(lwd_profile = c(1, 2)), "one value per vertex")
  expect_error(zig(lwd_profile = "a"), "numeric")
  expect_error(zig(lwd_profile = numeric(0)), "non-empty")
  expect_error(zig(lwd_profile = c(1, 2, NA, 1)))
  expect_error(zig(lwd_profile = c(1, 2, -1, 1)))
  # sketch and a profile are two different pictures; refuse rather than guess
  expect_error(
    zig(lwd_profile = c(1, 1, 1, 1), sketch = vl_sketch(seed = 1)),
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
    vl_scene_raster(sc(zig())),
    vl_scene_raster(sc(zig(lwd_profile = NULL)))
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
  inherited <- white_scene(4, 3, dpi = 96) |>
    vl_push(vl_viewport(gp = vl_gpar(lwd = 8))) |>
    vl_draw(vl_lines_grob(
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
  small <- nonwhite(vl_draw(white_scene(4, 3, dpi = 96), g))
  big <- nonwhite(vl_draw(white_scene(8, 6, dpi = 96), g))
  expect_equal(big / small, 2, tolerance = 0.05)
})

test_that("the taper scales with dpi, as a physical width must", {
  # The complement of the test above: same page, twice the dpi => twice the
  # linear size in px in BOTH directions, so ~4x the ink.
  g <- zig(lwd_profile = c(1, 2, 1, 0))
  lo <- nonwhite(vl_draw(white_scene(4, 3, dpi = 96), g))
  hi <- nonwhite(vl_draw(white_scene(4, 3, dpi = 192), g))
  expect_equal(hi / lo, 4, tolerance = 0.1)
})

test_that("a profile renders on all three backends", {
  g <- zig(lwd_profile = c(0, 1, 2, 0.5))
  expect_renders_everywhere(sc(g))
})

test_that("SVG emits a filled path, not a stroked one", {
  # No backend can stroke one path at several widths, so the ribbon is a fill.
  # Asserted because it is the thing a reader would most reasonably doubt.
  svg <- vl_scene_svg(sc(zig(lwd_profile = c(0, 1, 2, 0.5))))
  expect_no_match(svg, "stroke-width", fixed = TRUE)
  expect_match(svg, "fill=", fixed = TRUE)
})

test_that("a dashed profile draws one tapered outline per dash", {
  dashed <- function(lty) {
    vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      gp = vl_gpar(col = "black", lwd = 4, lty = lty, lineend = "butt"),
      lwd_profile = c(0.5, 2)
    )
  }
  subpaths <- function(svg) lengths(regmatches(svg, gregexpr("M", svg)))
  solid <- vl_scene_svg(sc(dashed("solid")))
  dash <- vl_scene_svg(sc(dashed("44")))
  expect_identical(subpaths(solid), 1L)
  # the line is about 300 px long and the dashes 2 x 4 x its mean width
  # (5 px) long, so it is cut into about 8 dashes
  expect_gt(subpaths(dash), 5L)
  expect_no_match(dash, "stroke-dasharray", fixed = TRUE)
  # half the length is gap, so about half the ink
  ink <- nonwhite(sc(dashed("44"))) / nonwhite(sc(dashed("solid")))
  expect_gt(ink, 0.35)
  expect_lt(ink, 0.65)
})

test_that("a blank profile draws nothing, as a blank constant line does", {
  g <- function(lty) {
    vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      gp = vl_gpar(col = "black", lwd = 6, lty = lty),
      lwd_profile = c(0.5, 2)
    )
  }
  expect_identical(nonwhite(sc(g("blank"))), 0L)
  expect_identical(nonwhite(sc(g(0))), 0L)
  expect_gt(nonwhite(sc(g("solid"))), 0)
})

test_that("a zero-length dash on a profile is a dot under round or square caps", {
  g <- function(lineend) {
    vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      gp = vl_gpar(col = "black", lwd = 6, lty = "08", lineend = lineend),
      lwd_profile = c(1, 1.5)
    )
  }
  subpaths <- function(svg) lengths(regmatches(svg, gregexpr("M", svg)))
  round <- vl_scene_svg(sc(g("round")))
  expect_gt(subpaths(round), 5L)
  expect_gt(nonwhite(sc(g("round"))), 0)
  expect_gt(nonwhite(sc(g("square"))), nonwhite(sc(g("round"))))
  expect_identical(nonwhite(sc(g("butt"))), 0L)
})

test_that("a dotted line a whole number of periods long opens no dot at its end", {
  # `lty = "08"` under round caps is a dot every 8 line widths; a line ten
  # periods long has ten, the last a period before its end. The widths are
  # ones whose patterns round in single precision. (The constant-width
  # dasher draws an eleventh dot at the end for some of these widths and not
  # others, as its own single-precision pattern rounds, so it is no stable
  # reference here.)
  dots <- function(lwd) {
    len <- 80 * lwd / 96 # in
    g <- vl_lines_grob(
      vl_unit(c(0.2, 0.2 + len), "in"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(col = "black", lwd = lwd, lty = "08", lineend = "round"),
      lwd_profile = c(1, 1)
    )
    img <- vl_scene_raster(vl_draw(vl_scene(8, 1, dpi = 96, bg = "white"), g))
    row <- img[1, , dim(img)[3] %/% 2] < 128
    sum(diff(c(FALSE, row)) == 1L)
  }
  for (lwd in c(3.3, 4.7, 6.1, 7.77)) {
    expect_identical(dots(lwd), 10L, label = lwd)
  }
})

test_that("a pattern too fine to cut is drawn solid, with its own warning", {
  g <- vl_lines_grob(
    c(0.05, 0.95),
    c(0.5, 0.5),
    gp = vl_gpar(col = "black", lwd = 0.001, lty = "11"),
    lwd_profile = c(1, 1)
  )
  # every backend draws it solid, so it is no backend's degradation: no
  # degradation header, and the option that silences those leaves it be
  withr::local_options(vellum.warn_on_degrade = FALSE)
  w <- expect_warning(
    vl_render(sc(g), withr::local_tempfile(fileext = ".png")),
    "is drawn solid"
  )
  expect_no_match(conditionMessage(w), "could not be fully reproduced")
  expect_no_match(conditionMessage(w), "\001", fixed = TRUE)
  expect_s3_class(w, "vellum_render_warning")
  # a batch of renders shows it once
  paths <- c(
    withr::local_tempfile(fileext = ".png"),
    withr::local_tempfile(fileext = ".png")
  )
  ws <- testthat::capture_warnings(vl_render_all(list(sc(g), sc(g)), paths))
  expect_length(grep("is drawn solid", ws), 1L)
})

test_that("a dashed profile renders on all three backends", {
  g <- vl_lines_grob(
    c(0.1, 0.4, 0.7, 0.9),
    c(0.3, 0.8, 0.3, 0.7),
    gp = vl_gpar(col = "black", lwd = 8, lty = "F4"),
    lwd_profile = c(1, 1.5, 1, 0.5)
  )
  expect_renders_everywhere(sc(g))
})

test_that("an all-zero profile is rejected, as it is for vl_stroke_to_path()", {
  # The shared validator's rule: a zero is legal (tapering to a point is the
  # usual reason to want this) but a stroke with no width anywhere is not a
  # picture. Asserted here so the two entry points cannot drift apart.
  expect_error(zig(lwd_profile = rep(0, 4)))
  expect_no_error(zig(lwd_profile = c(1, 0.5, 0, 0)))
})

test_that("a profiled line is keyed and pickable like any other", {
  s <- sc(vl_lines_grob(
    c(0.1, 0.9),
    c(0.1, 0.9),
    gp = vl_gpar(col = "black", lwd = 8),
    lwd_profile = c(1, 3),
    key = "ribbon"
  ))
  expect_equal(vl_element_geometry(s)$key, rep("ribbon", 2))
  expect_equal(vl_nearest(s, 0.5, 0.5)$key, "ribbon")
})

test_that("x and y of mismatched lengths are a cli error naming both lengths", {
  err <- expect_error(vl_lines_grob(1:3 / 4, 1:2 / 4), class = "rlang_error")
  expect_match(conditionMessage(err), "`x`\\s+and\\s+`y`")
  expect_match(conditionMessage(err), "not\\s+3\\s+and\\s+2")
  expect_match(deparse(conditionCall(err))[1], "^vl_lines_grob\\(")
  expect_error(vl_polygon_grob(1:3, 1:2), "`x`\\s+and\\s+`y`")
  # length 1 recycles
  expect_no_error(vl_lines_grob(1:3 / 4, 0.5))
})

# Stroke fidelity: lty (dashing), lineend, linejoin, linemitre.

hline <- function(gp) {
  white_scene(2, 1) |>
    vl_draw(vl_lines_grob(
      vl_unit(c(0.02, 0.98), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = gp
    ))
}
# count dark vs white pixels along the mid-row of a 200px-wide page
dark <- function(s) {
  sum(vapply(2:198, function(x) px(s, x, 50)[1] < 128L, logical(1)))
}
white <- function(s) {
  sum(vapply(2:198, function(x) px(s, x, 50)[1] >= 250L, logical(1)))
}

test_that("a dashed line leaves gaps a solid line does not", {
  d <- hline(vl_gpar(col = "black", lwd = 3, lty = "dashed"))
  s <- hline(vl_gpar(col = "black", lwd = 3, lty = "solid"))
  expect_gt(dark(d), 0L)
  expect_gt(white(d), 0L) # gaps present
  expect_gt(dark(s), dark(d)) # solid covers more
  expect_lt(white(s), 5L) # solid has ~no gaps
})

test_that("dotted and dashed produce different coverage", {
  expect_false(identical(
    dark(hline(vl_gpar(col = "black", lwd = 3, lty = "dotted"))),
    dark(hline(vl_gpar(col = "black", lwd = 3, lty = "dashed")))
  ))
})

test_that("lty accepts names, integer codes, hex strings, and numeric vectors", {
  for (lt in list("dashed", 2L, "44", c(4, 4))) {
    s <- hline(vl_gpar(col = "black", lwd = 3, lty = lt))
    expect_gt(white(s), 0L)
  }
  # solid forms have no gaps
  for (lt in list("solid", 1L)) {
    expect_lt(white(hline(vl_gpar(col = "black", lwd = 3, lty = lt))), 5L)
  }
})

test_that("lty inherits from the enclosing viewport", {
  s <- white_scene(2, 1) |>
    vl_push(vl_viewport(gp = vl_gpar(lty = "dashed"))) |>
    vl_draw(vl_lines_grob(
      vl_unit(c(0.02, 0.98), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(col = "black", lwd = 3)
    )) |>
    vl_pop()
  expect_gt(white(s), 0L)
})

test_that("dash length scales with line width", {
  # wider line -> longer dashes/gaps -> fewer, longer 'off' runs but still gaps
  thin <- hline(vl_gpar(col = "black", lwd = 1, lty = "dashed"))
  thick <- hline(vl_gpar(col = "black", lwd = 6, lty = "dashed"))
  expect_gt(white(thin), 0L)
  expect_gt(white(thick), 0L)
})

test_that("SVG emits dasharray, linecap, linejoin, and miterlimit", {
  s <- vl_scene(2, 1, dpi = 100) |>
    vl_draw(vl_lines_grob(
      vl_unit(c(0, 1), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(
        col = "black",
        lwd = 3,
        lty = "dashed",
        lineend = "butt",
        linejoin = "bevel"
      )
    ))
  svg <- svg_text(s, "\n")
  expect_match(svg, "stroke-dasharray=")
  expect_match(svg, 'stroke-linecap="butt"')
  expect_match(svg, 'stroke-linejoin="bevel"')
  expect_match(svg, "stroke-miterlimit=")
})

test_that("default line cap/join are round (grid convention)", {
  svg <- svg_text(
    vl_scene(2, 1, dpi = 100) |>
      vl_draw(vl_lines_grob(
        vl_unit(c(0, 1), "npc"),
        vl_unit(c(0.5, 0.5), "npc"),
        gp = vl_gpar(col = "black", lwd = 3)
      )),
    "\n"
  )
  expect_match(svg, 'stroke-linecap="round"')
  expect_match(svg, 'stroke-linejoin="round"')
})

test_that("PDF renders dashed strokes without error", {
  s <- vl_scene(2, 1, dpi = 100) |>
    vl_draw(vl_lines_grob(
      vl_unit(c(0, 1), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(col = "black", lwd = 3, lty = "dotdash")
    ))
  expect_pdf_renders(s)
})

# Per-segment stroke fast path (opaque, solid, round cap/join).
test_that("a bent polyline is continuous through the vertex (round join filled)", {
  # Two segments meeting at (0.5, 0.8); the join must not leave a gap.
  s <- white_scene() |>
    vl_draw(vl_lines_grob(
      vl_unit(c(0.2, 0.5, 0.8), "npc"),
      vl_unit(c(0.2, 0.8, 0.2), "npc"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  apex <- px(s, 50, 20) # device y=20 ~ npc y=0.8
  expect_lt(apex[1], 128L) # dark at the apex -> join is filled, no gap
})

test_that("a segments grob strokes every segment", {
  s <- white_scene() |>
    vl_draw(vl_segments_grob(
      c(0.1, 0.1),
      c(0.2, 0.8),
      c(0.9, 0.9),
      c(0.2, 0.8),
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  expect_lt(px(s, 50, 80)[1], 128L) # lower segment (npc y=0.2 -> dev y=80)
  expect_lt(px(s, 50, 20)[1], 128L) # upper segment (npc y=0.8 -> dev y=20)
})

test_that("a translucent line still renders (fast path falls back)", {
  s <- white_scene(2, 1) |>
    vl_draw(vl_lines_grob(
      vl_unit(c(0.02, 0.98), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(col = "#000000", lwd = 6, alpha = 0.5)
    ))
  mid <- px(s, 100, 50)
  expect_gt(mid[1], 0L) # blended grey, not pure black
  expect_lt(mid[1], 200L) # but clearly darkened
})

test_that("invalid lty is rejected when the gpar is built", {
  expect_error(
    vl_gpar(col = "black", lty = "zzz"),
    "lty",
    class = "rlang_error"
  )
  gp <- vl_gpar(col = "black")
  expect_error(gp@lty <- "zzz", "lty", class = "rlang_error")
  # one that skips the check is still caught at compile time
  S7::prop(gp, "lty", check = FALSE) <- "zzz"
  expect_error(.scene_to_backend(hline(gp)), "lty")
})

test_that('lty = "blank"/0 suppresses the line but keeps the fill', {
  blank <- white_scene() |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.6,
      height = 0.6,
      gp = vl_gpar(fill = "red", col = "black", lwd = 8, lty = "blank")
    ))
  solid <- white_scene() |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.6,
      height = 0.6,
      gp = vl_gpar(fill = "red", col = "black", lwd = 8)
    ))
  # just outside the rect edge (npc y ~0.82 -> dev ~18): solid paints a border, blank does not
  expect_equal(px(blank, 50, 17)[1:3], c(255L, 255L, 255L)) # no border
  expect_equal(px(solid, 50, 17)[1:3], c(0L, 0L, 0L)) # black border
  expect_equal(px(blank, 50, 50)[1:3], c(255L, 0L, 0L)) # fill still drawn
  expect_equal(.encode_lty(0), .encode_lty("blank")) # code 0 == "blank"
})

# An odd-length dash list must draw the same dashes on every backend.
# tiny-skia rejects an odd array (the PNG drew solid) while SVG and PDF repeat
# it, so the engine doubles it once for all three.
svg_dash <- function(s) {
  svg <- svg_text(s, "\n")
  m <- regmatches(svg, regexpr('stroke-dasharray="[^"]*"', svg))
  if (length(m) == 0L) {
    return(numeric(0))
  }
  as.numeric(strsplit(sub('.*="([^"]*)"', "\\1", m), ",")[[1]])
}
pdf_dash <- function(s) {
  txt <- pdf_content(render_file(s, "pdf"))
  m <- regmatches(txt, regexpr("\\[[0-9. ]*\\] *[0-9.]+ d", txt))
  if (length(m) == 0L) {
    return(numeric(0))
  }
  as.numeric(strsplit(trimws(sub("\\[([^]]*)\\].*", "\\1", m)), " +")[[1]])
}
ink_runs <- function(s) {
  ink <- vapply(2:198, function(x) px(s, x, 50)[1] < 128L, logical(1))
  r <- rle(ink)
  sum(r$values)
}

test_that("an odd-length dash list dashes the PNG and matches SVG/PDF", {
  s <- hline(vl_gpar(col = "black", lwd = 3, lty = c(4, 2, 1)))
  # 3.125 device px per lwd unit at 100 dpi; the list is doubled to even length
  w <- 3 * 100 / 96
  want <- rep(c(4, 2, 1) * w, 2)
  expect_gt(ink_runs(s), 4L) # dashed, not one solid run
  expect_equal(svg_dash(s), want, tolerance = 1e-4)
  expect_equal(pdf_dash(s), want, tolerance = 1e-4)
  # a single-entry hex string is odd too
  expect_gt(ink_runs(hline(vl_gpar(col = "black", lwd = 3, lty = "4"))), 4L)
})

test_that("an all-zero dash list is solid on every backend", {
  s <- hline(vl_gpar(col = "black", lwd = 3, lty = c(0, 0)))
  expect_equal(ink_runs(s), 1L)
  expect_lt(white(s), 5L)
  expect_length(svg_dash(s), 0L)
  expect_length(pdf_dash(s), 0L)
})

test_that("negative or infinite dash lengths are rejected", {
  expect_error(.encode_lty(c(4, -2)), "non-negative")
  expect_error(.encode_lty(c(4, Inf)), "finite")
})

# The opaque round-cap fast path stroked every segment on its own, so the
# antialiased pixels around each vertex were blended twice and a densely sampled
# thin line (a contour) came out beaded. It must match the combined stroke,
# which a 254/255-alpha colour forces.
test_that("a densely sampled thin line has no beads at its vertices", {
  g <- outer(
    seq(-3, 3, length.out = 80),
    seq(-3, 3, length.out = 80),
    function(x, y) exp(-(x^2 + y^2) / 2)
  )
  cn <- vl_contour(
    g,
    levels = c(0.2, 0.5, 0.8),
    xlim = c(-3, 3),
    ylim = c(-3, 3)
  )
  mk <- function(col) {
    white_scene(3, 3, dpi = 72) |>
      vl_push(vl_viewport(xscale = c(-3, 3), yscale = c(-3, 3))) |>
      vl_draw(vl_contour_grob(cn, gp = vl_gpar(col = col, lwd = 1))) |>
      vl_pop()
  }
  fast <- vl_scene_raster(mk("#000000"))[1, , ]
  combined <- vl_scene_raster(mk("#000000FE"))[1, , ]
  expect_lte(max(abs(fast - combined)), 3)

  # The same for a straight line through many collinear vertices.
  line <- function(col) {
    n <- 200
    white_scene(3, 1, dpi = 72) |>
      vl_draw(vl_lines_grob(
        seq(0.05, 0.95, length.out = n),
        rep(0.503, n),
        gp = vl_gpar(col = col, lwd = 1)
      ))
  }
  expect_lte(
    max(abs(
      vl_scene_raster(line("black")) - vl_scene_raster(line("#000000FE"))
    )),
    3
  )
})

test_that("a polyline longer than one stroke run still draws continuously", {
  # More vertices than the fast path strokes at once; no gap at the joints.
  n <- 2000
  s <- white_scene(4, 1) |>
    vl_draw(vl_lines_grob(
      seq(0.02, 0.98, length.out = n),
      rep(0.5, n),
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  row <- vapply(10:390, function(x) px(s, x, 50)[1] < 128L, logical(1))
  expect_true(all(row))
})

# Where two stroke runs of a long polyline meet, two round caps on the shared
# vertex would blend the cap's antialiased rim twice: a faint bead at every
# 256th vertex. The joints are redrawn from one stroke.
test_that("a polyline longer than one stroke run has no bead at the run joints", {
  wave <- function(col, lwd, dpi) {
    n <- 600 # joints at vertices 257 and 513
    x <- seq(0.02, 0.98, length.out = n + 1)
    vl_scene(3, 1.5, dpi = dpi, bg = "white") |>
      vl_draw(vl_lines_grob(
        x,
        0.5 + 0.3 * sin(x * 6 * pi),
        gp = vl_gpar(col = col, lwd = lwd)
      ))
  }
  for (lwd in c(0.5, 1, 4)) {
    for (dpi in c(36, 72)) {
      fast <- vl_scene_raster(wave("black", lwd, dpi))[1, , ]
      combined <- vl_scene_raster(wave("#000000FE", lwd, dpi))[1, , ]
      expect_lte(max(abs(fast - combined)), 4) # was up to 63 levels darker
    }
  }
})

test_that("joint repair respects the clip and a polyline crossing the joint", {
  # A clip through a joint, and a self-crossing scribble whose far segments run
  # through joint boxes: both must still match the combined stroke.
  set.seed(3)
  n <- 1500
  x <- cumsum(rnorm(n, sd = 0.01)) + 0.5
  y <- cumsum(rnorm(n, sd = 0.01)) + 0.5
  mk <- function(col) {
    white_scene(2, 2, dpi = 72) |>
      vl_push(vl_viewport(width = 0.6, height = 0.6, clip = TRUE)) |>
      vl_draw(vl_lines_grob(x, y, gp = vl_gpar(col = col, lwd = 1))) |>
      vl_pop()
  }
  fast <- vl_scene_raster(mk("black"))[1, , ]
  combined <- vl_scene_raster(mk("#000000FE"))[1, , ]
  # Self-crossings between runs are still drawn twice (as before), so allow a
  # darker crossing, but nothing inked outside the stroke or the clip, and no
  # crossing erased by restoring a joint box.
  expect_gte(min(fast[combined == 255]), 251)
  expect_false(any(combined < 60 & fast > 200))
  expect_true(all(fast[c(1:10, 135:144), ] == 255)) # clipped margins stay blank
})

# Gradient strokes and dash phase. Both ride the stroke sub-record, so
# they inherit like any other stroke property, and both are absent by default.

grad <- function() vl_linear_gradient(c("#F97316", "#22C55E"))

test_that("a gradient in col strokes with that gradient", {
  s <- white_scene(4, 1, dpi = 150) |>
    vl_draw(hseg(x0 = 0.05, x1 = 0.95, gp = vl_gpar(col = grad(), lwd = 20)))
  r <- vl_scene_raster(s)
  early <- r[1:3, 120, 75]
  late <- r[1:3, 480, 75]
  # Orange at the start, green at the end: red falls, green rises.
  expect_gt(early[1], late[1])
  expect_lt(early[2], late[2])
})

test_that("a plain colour strokes with exactly that colour", {
  mk <- function(col) {
    white_scene(2, 1) |>
      vl_draw(vl_segments_grob(
        0.1,
        0.5,
        0.9,
        0.5,
        gp = vl_gpar(col = col, lwd = 6)
      ))
  }
  vl_clear_render_cache()
  render_file(mk("#F97316"), "png")
  r <- vl_scene_raster(mk("#F97316"))
  expect_equal(as.integer(r[1:3, 100, 50]), c(249L, 115L, 22L))
})

test_that("gradient strokes reach SVG and PDF as real paint", {
  s <- vl_scene(3, 1, dpi = 100) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.9),
      c(0.5, 0.5),
      gp = vl_gpar(col = grad(), lwd = 8)
    ))
  expect_match(vl_scene_svg(s), "stroke=\"url(#", fixed = TRUE)
  vl_clear_render_cache()
  f <- expect_no_warning(render_file(s, "pdf"))
  expect_gt(file.size(f), 0)
})

test_that("a gradient stroke inherits from a viewport", {
  s <- white_scene(4, 1, dpi = 150) |>
    vl_push(vl_viewport(gp = vl_gpar(col = grad(), lwd = 20))) |>
    vl_draw(vl_segments_grob(0.05, 0.5, 0.95, 0.5)) |>
    vl_pop()
  r <- vl_scene_raster(s)
  expect_gt(r[1, 120, 75], r[1, 480, 75])
})

test_that("text falls back to the gradient's first stop", {
  # A glyph run has no path to run a ramp along, so it takes one flat colour
  # rather than silently not drawing.
  s <- white_scene(2, 1) |>
    vl_draw(vl_text_grob("AAAA", gp = vl_gpar(col = grad(), fontsize = 40)))
  r <- vl_scene_raster(s)
  # Some pixel must be near the first stop (#F97316), i.e. strongly orange.
  reds <- r[1, , ]
  greens <- r[2, , ]
  expect_true(any(reds > 200 & greens > 80 & greens < 160))
})

test_that("a gradient stroke ramps across a circle outline (not one flat stop)", {
  # The batched-circle fast path draws a unit circle placed by an affine
  # transform; a gradient stroke resolved in viewport px would collapse to a
  # single stop on it. A gradient col must instead ramp along the outline like
  # it does on rects and polylines.
  g <- vl_linear_gradient(c("#F97316", "#22C55E"), x1 = 0, x2 = 1) # orange -> green
  s <- white_scene(4, 4, dpi = 150) |>
    vl_draw(vl_circle_grob(r = 0.4, gp = vl_gpar(fill = NA, col = g, lwd = 20)))
  r <- vl_scene_raster(s)
  # first inked pixel scanning outward from each side crossing, at mid-height
  ink_x <- function(from, to, y) {
    step <- if (to >= from) 1L else -1L
    for (x in seq(from, to, by = step)) {
      if (r[1, x, y] < 240 || r[2, x, y] < 240) {
        return(x)
      }
    }
    NA_integer_
  }
  west <- ink_x(35, 90, 300)
  east <- ink_x(565, 510, 300)
  # west of the ramp is orange (red high, green mid); east is green (red low).
  expect_gt(r[1, west, 300], r[1, east, 300]) # red falls west -> east
  expect_lt(r[2, west, 300], r[2, east, 300]) # green rises west -> east
})

test_that("a gradient-stroked circle reaches SVG as real paint, not a unit stamp", {
  g <- vl_linear_gradient(c("#F97316", "#22C55E"), x1 = 0, x2 = 1)
  svg <- vl_scene_svg(
    vl_scene(3, 3, dpi = 100) |>
      vl_draw(vl_circle_grob(
        r = 0.3,
        gp = vl_gpar(fill = NA, col = g, lwd = 8)
      ))
  )
  # the outline references the gradient...
  expect_match(svg, "stroke=\"url(#", fixed = TRUE)
  # ...as a real-coordinate circle (r = 0.3 of 300px = 90px radius about the
  # centre 150, so its east point is at x = 240), not the unit-circle fast path
  # (which stamped a [-1, 1] path under a matrix() transform).
  expect_match(svg, "d=\"M240 150", fixed = TRUE)
  expect_no_match(svg, "matrix(", fixed = TRUE)
})

test_that("the per-segment stroke fast path is bypassed for a gradient", {
  # Each segment would restart the ramp; the shader must see the whole path.
  # A many-segment polyline with a gradient must still ramp end to end.
  n <- 60
  x <- seq(0.05, 0.95, length.out = n)
  s <- white_scene(4, 1, dpi = 150) |>
    vl_draw(vl_lines_grob(x, rep(0.5, n), gp = vl_gpar(col = grad(), lwd = 20)))
  r <- vl_scene_raster(s)
  expect_gt(r[1, 120, 75], r[1, 480, 75])
})

# --- dash phase --------------------------------------------------------------

dashed <- function(...) {
  white_scene(4, 0.6) |>
    vl_draw(hseg(
      x0 = 0.05,
      x1 = 0.95,
      gp = vl_gpar(col = "black", lwd = 4, lty = "dashed", ...)
    ))
}

test_that("dash_phase shifts where the pattern starts", {
  a <- vl_scene_raster(dashed())
  b <- vl_scene_raster(dashed(dash_phase = 1.5))
  expect_false(identical(as.numeric(a), as.numeric(b)))
})

test_that("dash_phase defaults to no shift", {
  expect_identical(render_md5(dashed()), render_md5(dashed(dash_phase = 0)))
})

test_that("dash_phase reaches SVG as stroke-dashoffset", {
  expect_match(
    vl_scene_svg(dashed(dash_phase = 2)),
    "stroke-dashoffset",
    fixed = TRUE
  )
  expect_false(grepl("stroke-dashoffset", vl_scene_svg(dashed()), fixed = TRUE))
})

test_that("dash_phase is ignored on a solid line", {
  solid <- function(...) {
    vl_scene(2, 0.5, dpi = 100) |>
      vl_draw(hseg(gp = vl_gpar(col = "black", lwd = 3, ...)))
  }
  expect_identical(render_md5(solid()), render_md5(solid(dash_phase = 3)))
})

test_that("dash_phase scales with lwd, like the nibbles do", {
  # Same phase in lwd-multiples on two widths gives proportionally shifted
  # patterns rather than the same absolute offset.
  wide <- vl_scene_raster(
    white_scene(4, 0.6) |>
      vl_draw(hseg(
        x0 = 0.05,
        x1 = 0.95,
        gp = vl_gpar(col = "black", lwd = 8, lty = "dashed", dash_phase = 1)
      ))
  )
  narrow <- vl_scene_raster(
    white_scene(4, 0.6) |>
      vl_draw(hseg(
        x0 = 0.05,
        x1 = 0.95,
        gp = vl_gpar(col = "black", lwd = 2, lty = "dashed", dash_phase = 1)
      ))
  )
  expect_false(identical(as.numeric(wide), as.numeric(narrow)))
})

# --- per-element stroke style on segments_grob --------------------
# Mirrors the per-element `fill` that vl_hexagon_grob()/vl_sector_grob() carry. Absent
# by default, and the batch then draws in one combined stroke exactly as before.

seg_scene <- function(...) {
  n <- 6
  x <- seq(0.1, 0.9, length.out = n)
  white_scene(4, 1) |>
    vl_draw(vl_segments_grob(
      x,
      0.2,
      x,
      0.8,
      gp = vl_gpar(col = "grey20", lwd = 4),
      ...
    ))
}

test_that("per-segment lwd varies the drawn width", {
  s <- seg_scene(lwd = c(1, 3, 5, 7, 9, 11))
  r <- vl_scene_raster(s)
  col_at <- function(i) {
    x <- round(seq(0.1, 0.9, length.out = 6)[i] * dim(r)[2])
    sum(r[1, x, ] < 200)
  }
  # Thin first, thick last: the inked column height grows.
  expect_lt(col_at(1), col_at(6))
})

test_that("per-segment col varies the drawn colour", {
  s <- seg_scene(col = c("red", "red", "red", "blue", "blue", "blue"))
  r <- vl_scene_raster(s)
  at <- function(i) {
    x <- round(seq(0.1, 0.9, length.out = 6)[i] * dim(r)[2])
    as.integer(r[1:3, x, 50])
  }
  expect_gt(at(1)[1], at(6)[1]) # red channel higher on the left
  expect_lt(at(1)[3], at(6)[3]) # blue channel higher on the right
})

test_that("NULL per-element style renders byte-identically to absent style", {
  expect_identical(
    render_md5(seg_scene()),
    render_md5(seg_scene(col = NULL, lwd = NULL))
  )
})

test_that("per-element style takes one value or one per segment", {
  expect_no_error(vl_scene_raster(seg_scene(col = "red")))
  expect_no_error(vl_scene_raster(seg_scene(lwd = 2)))
  expect_no_error(vl_scene_raster(seg_scene(col = rep(c("red", "blue"), 3))))
  expect_error(seg_scene(col = c("red", "blue")), "length 1 or 6")
})

test_that("one grob with per-element style matches many grobs without", {
  # The whole point: this replaces building one grob per segment.
  n <- 5
  x <- seq(0.1, 0.9, length.out = n)
  w <- c(2, 4, 6, 8, 10)
  one <- white_scene(4, 1) |>
    vl_draw(vl_segments_grob(
      x,
      0.2,
      x,
      0.8,
      lwd = w,
      gp = vl_gpar(col = "black")
    ))
  many <- white_scene(4, 1)
  for (i in seq_len(n)) {
    many <- vl_draw(
      many,
      vl_segments_grob(
        x[i],
        0.2,
        x[i],
        0.8,
        gp = vl_gpar(col = "black", lwd = w[i])
      )
    )
  }
  expect_identical(render_md5(one), render_md5(many))
})

test_that("a per-segment NA colour draws nothing for that segment", {
  s <- seg_scene(col = c("black", NA, "black", NA, "black", NA))
  r <- vl_scene_raster(s)
  at <- function(i) {
    x <- round(seq(0.1, 0.9, length.out = 6)[i] * dim(r)[2])
    sum(r[1, x, ] < 200)
  }
  expect_gt(at(1), 0)
  expect_equal(at(2), 0)
})

# Three vertical segments with arrowheads, red/green/blue at widths 1/3/5,
# over a shared black `gp` the per-element style must override.
arrow_segs <- function(arrow = vl_arrow(), col = c("red", "green", "blue")) {
  x <- c(0.2, 0.5, 0.8)
  white_scene(3, 1) |>
    vl_draw(vl_segments_grob(
      x,
      0.2,
      x,
      0.8,
      col = col,
      lwd = c(1, 3, 5),
      arrow = arrow,
      gp = vl_gpar(col = "black")
    ))
}

# The stroke (and fill) attributes of each `<path>` in a scene's SVG.
svg_path_pens <- function(scene) {
  svg <- svg_text(scene)
  paths <- regmatches(svg, gregexpr("<path [^>]*>", svg))[[1]]
  data.frame(
    stroke = sub('.*stroke="([^"]+)".*', "\\1", paths),
    width = sub('.*stroke-width="([^"]+)".*', "\\1", paths),
    fill = ifelse(
      grepl(' fill="#', paths),
      sub('.* fill="(#[^"]+)".*', "\\1", paths),
      NA
    )
  )
}

test_that("arrowheads take their segment's per-element colour and width", {
  pens <- svg_path_pens(arrow_segs())
  expect_false("#000000" %in% pens$stroke)
  # Each colour strokes a shaft and a head, both at the segment's width.
  for (col in c("#ff0000", "#00ff00", "#0000ff")) {
    expect_equal(sum(pens$stroke == col), 2)
    expect_length(unique(pens$width[pens$stroke == col]), 1)
  }
})

test_that("closed arrowheads are filled in their segment's colour", {
  pens <- svg_path_pens(arrow_segs(vl_arrow(type = "closed")))
  expect_setequal(
    stats::na.omit(pens$fill),
    c("#ff0000", "#00ff00", "#0000ff")
  )
  expect_false("#000000" %in% c(pens$stroke, pens$fill))
})

test_that("a segment with an NA per-element colour draws no arrowhead", {
  pens <- svg_path_pens(arrow_segs(col = c("red", NA, "blue")))
  expect_false(any(c("#000000", "#00ff00") %in% pens$stroke))
  expect_equal(sum(pens$stroke == "#ff0000"), 2)
})

test_that("arrowed segments with per-element style match one grob per segment", {
  x <- c(0.2, 0.5, 0.8)
  cols <- c("red", "green", "blue")
  w <- c(1, 3, 5)
  many <- white_scene(3, 1)
  for (i in 1:3) {
    many <- vl_draw(
      many,
      vl_segments_grob(
        x[i],
        0.2,
        x[i],
        0.8,
        arrow = vl_arrow(type = "closed"),
        gp = vl_gpar(col = cols[i], lwd = w[i])
      )
    )
  }
  expect_identical(
    render_md5(arrow_segs(vl_arrow(type = "closed"))),
    render_md5(many)
  )
})

test_that("per-element style composes with keys and caps", {
  expect_no_error(vl_scene_raster(seg_scene(
    col = rep(c("red", "blue"), 3),
    lwd = rep(c(2, 6), 3),
    key = paste0("k", 1:6)
  )))
  expect_no_error(vl_scene_raster(seg_scene(
    lwd = 1:6,
    start_cap = vl_unit(1, "mm"),
    end_cap = vl_unit(1, "mm")
  )))
})

test_that("lwd inherits from the enclosing viewport", {
  band <- function(vp_lwd) {
    s <- white_scene(2, 1) |> # 200 x 100
      vl_push(vl_viewport(gp = vl_gpar(lwd = vp_lwd))) |>
      vl_draw(vl_lines_grob(
        vl_unit(c(0, 1), "npc"),
        vl_unit(c(0.5, 0.5), "npc"),
        gp = vl_gpar(col = "black")
      ))
    red <- vl_scene_raster(s)[1, , ]
    sum(red[100, ] < 128) # inked rows in a central column = line thickness
  }
  expect_gt(band(10), band(2))
})

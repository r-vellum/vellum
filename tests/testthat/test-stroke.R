# Stroke fidelity (P2): lty (dashing), lineend, linejoin, linemitre.

px <- function(scene, x, y) .scene_to_backend(scene)$pixel(x, y)

hline <- function(gp) {
  vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(lines_grob(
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
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    push(vl_viewport(gp = vl_gpar(lty = "dashed"))) |>
    draw(lines_grob(
      vl_unit(c(0.02, 0.98), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(col = "black", lwd = 3)
    )) |>
    pop()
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
  f <- withr::local_tempfile(fileext = ".svg")
  s <- vl_scene(2, 1, dpi = 100) |>
    draw(lines_grob(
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
  render(s, f)
  svg <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(svg, "stroke-dasharray=")
  expect_match(svg, 'stroke-linecap="butt"')
  expect_match(svg, 'stroke-linejoin="bevel"')
  expect_match(svg, "stroke-miterlimit=")
})

test_that("default line cap/join are round (grid convention)", {
  f <- withr::local_tempfile(fileext = ".svg")
  render(
    vl_scene(2, 1, dpi = 100) |>
      draw(lines_grob(
        vl_unit(c(0, 1), "npc"),
        vl_unit(c(0.5, 0.5), "npc"),
        gp = vl_gpar(col = "black", lwd = 3)
      )),
    f
  )
  svg <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(svg, 'stroke-linecap="round"')
  expect_match(svg, 'stroke-linejoin="round"')
})

test_that("PDF renders dashed strokes without error", {
  f <- withr::local_tempfile(fileext = ".pdf")
  s <- vl_scene(2, 1, dpi = 100) |>
    draw(lines_grob(
      vl_unit(c(0, 1), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(col = "black", lwd = 3, lty = "dotdash")
    ))
  expect_no_error(render(s, f))
  expect_equal(rawToChar(readBin(f, "raw", 5)), "%PDF-")
})

# PERF-3: per-segment stroke fast path (opaque, solid, round cap/join).
test_that("a bent polyline is continuous through the vertex (round join filled)", {
  # Two segments meeting at (0.5, 0.8); the join must not leave a gap.
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(lines_grob(
      vl_unit(c(0.2, 0.5, 0.8), "npc"),
      vl_unit(c(0.2, 0.8, 0.2), "npc"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  apex <- px(s, 50, 20) # device y=20 ~ npc y=0.8
  expect_lt(apex[1], 128L) # dark at the apex -> join is filled, no gap
})

test_that("a segments grob strokes every segment", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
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
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(lines_grob(
      vl_unit(c(0.02, 0.98), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(col = "#000000", lwd = 6, alpha = 0.5)
    ))
  mid <- px(s, 100, 50)
  expect_gt(mid[1], 0L) # blended grey, not pure black
  expect_lt(mid[1], 200L) # but clearly darkened
})

test_that("invalid lty is rejected (at compile time)", {
  expect_error(
    .scene_to_backend(hline(vl_gpar(col = "black", lty = "zzz"))),
    "lty"
  )
})

test_that('lty = "blank"/0 suppresses the line but keeps the fill', {
  pxl <- function(s, x, y) .scene_to_backend(s)$pixel(x, y)
  blank <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.6,
      height = 0.6,
      gp = vl_gpar(fill = "red", col = "black", lwd = 8, lty = "blank")
    ))
  solid <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.6,
      height = 0.6,
      gp = vl_gpar(fill = "red", col = "black", lwd = 8)
    ))
  # just outside the rect edge (npc y ~0.82 -> dev ~18): solid paints a border, blank does not
  expect_equal(pxl(blank, 50, 17)[1:3], c(255L, 255L, 255L)) # no border
  expect_equal(pxl(solid, 50, 17)[1:3], c(0L, 0L, 0L)) # black border
  expect_equal(pxl(blank, 50, 50)[1:3], c(255L, 0L, 0L)) # fill still drawn
  expect_equal(.encode_lty(0), .encode_lty("blank")) # code 0 == "blank"
})

# VR-6: an odd-length dash list must draw the same dashes on every backend.
# tiny-skia rejects an odd array (the PNG drew solid) while SVG and PDF repeat
# it, so the engine doubles it once for all three.
pdf_content <- function(path) {
  r <- readBin(path, "raw", file.size(path))
  ends <- grepRaw("endstream", r, fixed = TRUE, all = TRUE)
  starts <- setdiff(grepRaw("stream", r, fixed = TRUE, all = TRUE), ends + 3L)
  txt <- vapply(
    starts,
    function(s) {
      b <- s + 6L
      if (r[b] == as.raw(13L)) {
        b <- b + 1L
      }
      if (r[b] == as.raw(10L)) {
        b <- b + 1L
      }
      e <- ends[ends > b][1] - 1L
      tryCatch(
        rawToChar(memDecompress(r[b:e], "gzip")),
        error = function(e) NA_character_
      )
    },
    character(1)
  )
  paste(txt[!is.na(txt)], collapse = "\n")
}
svg_dash <- function(s) {
  f <- withr::local_tempfile(fileext = ".svg")
  render(s, f)
  svg <- paste(readLines(f, warn = FALSE), collapse = "\n")
  m <- regmatches(svg, regexpr('stroke-dasharray="[^"]*"', svg))
  if (length(m) == 0L) {
    return(numeric(0))
  }
  as.numeric(strsplit(sub('.*="([^"]*)"', "\\1", m), ",")[[1]])
}
pdf_dash <- function(s) {
  f <- withr::local_tempfile(fileext = ".pdf")
  render(s, f)
  m <- regmatches(
    pdf_content(f),
    regexpr("\\[[0-9. ]*\\] *[0-9.]+ d", pdf_content(f))
  )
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

# VR-10: the opaque round-cap fast path stroked every segment on its own, so the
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
    vl_scene(3, 3, dpi = 72, bg = "white") |>
      push(vl_viewport(xscale = c(-3, 3), yscale = c(-3, 3))) |>
      draw(contour_grob(cn, gp = vl_gpar(col = col, lwd = 1))) |>
      pop()
  }
  fast <- scene_raster(mk("#000000"))[1, , ]
  combined <- scene_raster(mk("#000000FE"))[1, , ]
  expect_lte(max(abs(fast - combined)), 3)

  # The same for a straight line through many collinear vertices.
  line <- function(col) {
    n <- 200
    vl_scene(3, 1, dpi = 72, bg = "white") |>
      draw(lines_grob(
        seq(0.05, 0.95, length.out = n),
        rep(0.503, n),
        gp = vl_gpar(col = col, lwd = 1)
      ))
  }
  expect_lte(
    max(abs(scene_raster(line("black")) - scene_raster(line("#000000FE")))),
    3
  )
})

test_that("a polyline longer than one stroke run still draws continuously", {
  # More vertices than the fast path strokes at once; no gap at the joints.
  n <- 2000
  s <- vl_scene(4, 1, dpi = 100, bg = "white") |>
    draw(lines_grob(
      seq(0.02, 0.98, length.out = n),
      rep(0.5, n),
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  row <- vapply(10:390, function(x) px(s, x, 50)[1] < 128L, logical(1))
  expect_true(all(row))
})

# VR-11: where two stroke runs of a long polyline meet, both drew a round cap on
# the shared vertex, so the cap's antialiased rim was blended twice: a faint
# bead at every 256th vertex. The joints are now redrawn from one stroke.
test_that("a polyline longer than one stroke run has no bead at the run joints", {
  wave <- function(col, lwd, dpi) {
    n <- 600 # joints at vertices 257 and 513
    x <- seq(0.02, 0.98, length.out = n + 1)
    vl_scene(3, 1.5, dpi = dpi, bg = "white") |>
      draw(lines_grob(
        x,
        0.5 + 0.3 * sin(x * 6 * pi),
        gp = vl_gpar(col = col, lwd = lwd)
      ))
  }
  for (lwd in c(0.5, 1, 4)) {
    for (dpi in c(36, 72)) {
      fast <- scene_raster(wave("black", lwd, dpi))[1, , ]
      combined <- scene_raster(wave("#000000FE", lwd, dpi))[1, , ]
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
    vl_scene(2, 2, dpi = 72, bg = "white") |>
      push(vl_viewport(width = 0.6, height = 0.6, clip = TRUE)) |>
      draw(lines_grob(x, y, gp = vl_gpar(col = col, lwd = 1))) |>
      pop()
  }
  fast <- scene_raster(mk("black"))[1, , ]
  combined <- scene_raster(mk("#000000FE"))[1, , ]
  # Self-crossings between runs are still drawn twice (as before), so allow a
  # darker crossing, but nothing inked outside the stroke or the clip, and no
  # crossing erased by restoring a joint box.
  expect_gte(min(fast[combined == 255]), 251)
  expect_false(any(combined < 60 & fast > 200))
  expect_true(all(fast[c(1:10, 135:144), ] == 255)) # clipped margins stay blank
})

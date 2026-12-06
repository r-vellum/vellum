# Geometry placed far from the origin and brought back onto the page (VR-45).
# Coordinates used to be narrowed to f32 before the viewport's offset was
# applied, so a mark 1e7 px into a viewport placed 1e7 px off the page snapped
# to whole pixels, and at 1e9 px to 64 px.

fill <- vl_gpar(fill = "red", col = NA)
base <- vl_scene(2, 2, dpi = 72)
rect_at <- function(s, x, y) {
  s |>
    draw(rect_grob(
      x = vl_unit(x, "pt"),
      y = vl_unit(y, "pt"),
      width = vl_unit(20.25, "pt"),
      height = vl_unit(10.5, "pt"),
      gp = fill,
      name = "r"
    ))
}
first_d <- function(s) {
  svg <- scene_svg(s)
  regmatches(svg, regexpr('<path d="[^"]*"', svg))
}
ref <- rect_at(base, 50.3, 60.7)

test_that("a mark far inside a far viewport lands where a near one does (VR-45)", {
  for (off in c(1e5, 1e7, 1e9)) {
    far <- base |>
      push(vl_viewport(
        x = vl_unit(-off, "pt"),
        y = vl_unit(-off, "pt"),
        width = vl_unit(2 * off, "pt"),
        height = vl_unit(2 * off, "pt")
      )) |>
      rect_at(2 * off + 50.3, 2 * off + 60.7)
    expect_identical(first_d(far), first_d(ref), info = format(off))
    expect_identical(scene_raster(far), scene_raster(ref), info = format(off))
    # hit testing walks the same rebased frame
    expect_identical(
      hit_test(far, 50.3 / 144, 60.7 / 144),
      "r",
      info = format(off)
    )
  }
})

test_that("nested viewports cancelling a large offset are composed exactly (VR-45)", {
  for (off in c(123456789.3, 9876543210.7)) {
    nested <- base |>
      push(vl_viewport(
        x = vl_unit(off + 0.3, "pt"),
        y = vl_unit(off + 0.3, "pt")
      )) |>
      push(vl_viewport(
        x = vl_unit(-off + 144, "pt"),
        y = vl_unit(-off + 144, "pt")
      )) |>
      rect_at(50, 60.4)
    expect_identical(first_d(nested), first_d(ref), info = format(off))
  }
})

test_that("a far viewport's clip keeps its edge on the page (VR-45)", {
  # A viewport from -1e9 px to 72 px, clipped: its right edge halves the page.
  off <- 1e9
  s <- base |>
    push(vl_viewport(
      x = vl_unit((72 - off) / 2, "pt"),
      width = vl_unit(off + 72, "pt"),
      clip = TRUE
    )) |>
    draw(rect_grob(
      x = vl_unit(off / 2, "pt"),
      width = vl_unit(off + 1000, "pt"),
      gp = fill
    ))
  a <- scene_raster(s)
  red <- a[1, , 72] > 128 & a[2, , 72] < 128
  expect_identical(sum(red), 72L)
  expect_true(all(red[1:72]))
})

test_that("a huge circle or rect with an edge on the page keeps that edge (VR-45)", {
  row_ink <- function(s) {
    # red on white: the green channel drops with coverage
    a <- scene_raster(s)
    sum(255 - a[2, , 72]) / 255
  }
  for (off in c(1e7, 1e9)) {
    circle <- base |>
      draw(circle_grob(
        x = vl_unit(off + 50.3, "pt"),
        r = vl_unit(off, "pt"),
        gp = fill
      ))
    expect_lt(abs(row_ink(circle) - (144 - 50.3)), 0.1)
    # the batched build (several circles in one grob)
    circles <- base |>
      draw(circle_grob(
        x = vl_unit(c(off + 50.3, 10), "pt"),
        y = c(0.5, 0.1),
        r = vl_unit(c(off, 1), "pt"),
        gp = fill
      ))
    expect_lt(abs(row_ink(circles) - (144 - 50.3)), 0.1)
    # a rect from far off the page to 70.55 px (the unit-rect fast path)
    rect <- base |>
      draw(rect_grob(
        x = vl_unit(70.55 - (off + 20.25) / 2, "pt"),
        width = vl_unit(off + 20.25, "pt"),
        height = 0.5,
        gp = fill
      ))
    expect_lt(abs(row_ink(rect) - 70.55), 0.1)
  }
})

test_that("a far clipped viewport keeps a rect clip on every backend (VR-45)", {
  # The same 72 x 72 pt clipped box, placed near or 1e6 pt off the page: the
  # far one is rebased, but still clips as a rect, so PowerPoint and the
  # display list write exactly what they write for the near one.
  u <- function(v) vl_unit(v, "pt")
  far_vp <- vl_viewport(
    x = u((72 - 1e6) / 2),
    y = u((72 - 1e6) / 2),
    width = u(1e6 + 72),
    height = u(1e6 + 72),
    clip = TRUE
  )
  near_vp <- vl_viewport(
    x = u(36),
    y = u(36),
    width = u(72),
    height = u(72),
    clip = TRUE
  )
  mk <- function(vp, o) {
    base |>
      push(vp) |>
      draw(circle_grob(
        u(o + 36),
        u(o + 36),
        u(20),
        gp = vl_gpar(fill = "blue", col = "red", lwd = 2)
      )) |>
      draw(text_grob("Hi", u(o + 30), u(o + 30), gp = vl_gpar(col = "red"))) |>
      draw(points_grob(u(o + c(20, 50)), u(o + c(20, 50)), key = c("a", "b")))
  }
  slide <- function(s) {
    f <- withr::local_tempfile(fileext = ".pptx")
    expect_no_warning(render(s, f))
    paste(
      readLines(unz(f, "ppt/slides/slide1.xml"), warn = FALSE),
      collapse = ""
    )
  }
  far <- mk(far_vp, 1e6)
  near <- mk(near_vp, 0)
  expect_identical(slide(far), slide(near))
  expect_identical(scene_display_list(far), scene_display_list(near))
  expect_identical(scene_raster(far), scene_raster(near))
})

test_that("far markers and sectors keep their edge on the page (VR-47)", {
  # Red on white, row 72 of a 144 px page: ink from an edge at 50.3 px.
  row_ink <- function(s) {
    a <- scene_raster(s)
    sum(255 - a[2, , 72]) / 255
  }
  u <- function(v) vl_unit(v, "pt")
  stroked <- vl_gpar(fill = "red", col = "red", lwd = 0.01)
  marker <- function(off, shape, gp = fill) {
    base |>
      draw(points_grob(
        u(off + 50.3),
        0.5,
        size = u(off),
        shape = shape,
        gp = gp
      ))
  }
  # the same glyph built near the origin, as before
  near <- function(shape, gp = fill) row_ink(marker(1e4, shape, gp))
  for (off in c(1e5, 1e7, 1e9)) {
    info <- format(off)
    # the unit-shape fast path, and the per-element build
    expect_lt(
      abs(row_ink(marker(off, "square")) - near("square")),
      0.05,
      label = paste("square", info)
    )
    expect_lt(
      abs(row_ink(marker(off, "diamond")) - near("diamond")),
      0.05,
      label = paste("diamond", info)
    )
    expect_lt(
      abs(row_ink(marker(off, "square", stroked)) - near("square", stroked)),
      0.05,
      label = paste("stroked square", info)
    )
    # a half disc of radius `off` whose west point is at 50.3 px: drawn
    # with ~4 degree chords, it missed the page by up to 6e5 px
    sector <- base |>
      draw(sector_grob(
        u(off + 50.3),
        0.5,
        r1 = u(off),
        theta0 = pi / 2,
        theta1 = 3 * pi / 2,
        gp = fill
      ))
    expect_lt(
      abs(row_ink(sector) - (144 - 50.3)),
      0.1,
      label = paste("sector", info)
    )
  }
  # A disc crossing the page centre 22.5 degrees round from its west point,
  # where cubic quarter arcs missed the circle by 2.7e-4 of the radius: the
  # sector and the circle agree with each other and with the true crossing.
  a <- pi / 8
  for (off in c(1e5, 1e9)) {
    at <- list(u(off * cos(a) + 72), u(off * sin(a) + 72))
    circle <- draw(base, circle_grob(at[[1]], at[[2]], r = u(off), gp = fill))
    disc <- draw(base, sector_grob(at[[1]], at[[2]], r1 = u(off), gp = fill))
    # row 72 spans y in [71, 72] px from the top: the edge crosses it at
    # x = 72 - 0.5 * tan(a) on average, ink to its right
    want <- 72 + 0.5 * tan(a)
    expect_lt(abs(row_ink(circle) - want), 0.3, label = paste("circle", off))
    expect_lt(abs(row_ink(disc) - want), 0.3, label = paste("disc", off))
  }
})

test_that("a far edge between two far vertices crosses the page exactly (VR-47)", {
  row_ink <- function(s) {
    a <- scene_raster(s)
    sum(255 - a[2, , 72]) / 255
  }
  u <- function(v) vl_unit(v, "pt")
  # a diamond whose upper-left edge crosses the page centre, both of its
  # vertices r / 2 away; a sector whose first radial edge does, its centre
  # r away. Each vertex alone rounds by up to 64 px at 1e9.
  dia <- function(r) {
    base |>
      draw(points_grob(
        u(72 + r / 2),
        u(72 - r / 2),
        size = u(r),
        shape = "diamond",
        gp = fill
      ))
  }
  a <- 0.3
  sec <- function(r) {
    base |>
      draw(sector_grob(
        u(72 - r * cos(a)),
        u(72 - r * sin(a)),
        r1 = u(2 * r),
        theta0 = a,
        theta1 = a + 0.5,
        gp = fill
      ))
  }
  for (r in c(1e5, 1e7, 1e9)) {
    expect_lt(
      abs(row_ink(dia(r)) - row_ink(dia(1e3))),
      0.05,
      label = paste("diamond", r)
    )
    expect_lt(
      abs(row_ink(sec(r)) - row_ink(sec(1e3))),
      0.05,
      label = paste("sector", r)
    )
  }
})

test_that("a far circle is split finely only over the page (VR-47)", {
  # r = 1e5 px crossing the page: a few hundred bytes of SVG, not a path
  # of thousands of 1/32 px chords
  a <- pi / 8
  s <- base |>
    draw(circle_grob(
      vl_unit(72 - 1e5 * cos(a), "pt"),
      vl_unit(72 - 1e5 * sin(a), "pt"),
      r = vl_unit(1e5, "pt"),
      gp = fill
    ))
  expect_lt(nchar(scene_svg(s)), 10000)
})

test_that("a far raster image draws the part over the page on every backend (VR-46)", {
  u <- function(v) vl_unit(v, "pt")
  two <- matrix(c("red", "blue"), 1, 2)
  img <- function(w, interpolate = FALSE) {
    base |>
      draw(raster_grob(
        two,
        width = u(w),
        height = 0.5,
        interpolate = interpolate
      ))
  }
  # red left of the page centre, blue right of it (row 72)
  seam_ok <- function(a, info) {
    al <- if (dim(a)[3] == 4) a[72, , 4] else 1
    red <- a[72, , 1] * al > 0.5 & a[72, , 3] * al < 0.5
    blue <- a[72, , 3] * al > 0.5 & a[72, , 1] * al < 0.5
    expect_true(all(red[3:70]), label = info)
    expect_true(all(blue[75:142]), label = info)
  }
  for (w in c(1e7, 1e10)) {
    s <- img(w)
    a <- scene_raster(s)
    seam_ok(aperm(a, c(3, 2, 1)) / 255, paste("png", w))
    # the SVG image stays near the page
    svg <- scene_svg(s)
    xy <- as.numeric(
      regmatches(
        svg,
        gregexpr(
          '(?<=<image href="data:image/png;base64,)[^"]*" x="[-0-9.e]+',
          svg,
          perl = TRUE
        )
      )[[1]] |>
        sub(pattern = '.*x="', replacement = "")
    )
    expect_true(all(abs(xy) < 1e4), label = paste("svg x", w))
    if (
      nzchar(Sys.which("rsvg-convert")) &&
        requireNamespace("png", quietly = TRUE)
    ) {
      f <- withr::local_tempfile(fileext = ".svg")
      o <- withr::local_tempfile(fileext = ".png")
      render(s, f)
      system2("rsvg-convert", c("-o", o, f))
      seam_ok(png::readPNG(o), paste("svg", w))
    }
    if (requireNamespace("pdftools", quietly = TRUE)) {
      f <- withr::local_tempfile(fileext = ".pdf")
      render(s, f)
      b <- pdftools::pdf_render_page(f, dpi = 72, numeric = TRUE)
      seam_ok(b, paste("pdf", w))
    }
    # PowerPoint places a picture of the visible part, in EMU range
    f <- withr::local_tempfile(fileext = ".pptx")
    render(s, f)
    d <- withr::local_tempdir()
    utils::unzip(f, exdir = d)
    x <- paste(
      readLines(file.path(d, "ppt/slides/slide1.xml"), warn = FALSE),
      collapse = ""
    )
    off <- as.numeric(regmatches(
      x,
      gregexpr('(?<=<a:off x=")-?[0-9]+', x, perl = TRUE)
    )[[1]])
    expect_true(all(abs(off) < 1e8), label = paste("pptx", w))
  }
})

test_that("large in-range circles, sectors and round rects follow their arcs (VR-48)", {
  row_ink <- function(s) {
    a <- scene_raster(s)
    sum(255 - a[2, , 72]) / 255
  }
  u <- function(v) vl_unit(v, "pt")
  # Row 72 spans y in [71, 72] px from the top, so y = 72.5 pt up from the
  # bottom; ink runs from the left edge of the page to the arc.
  crossing <- function(cx, cy, r, sign = 1) {
    cx + sign * sqrt(r^2 - (72.5 - cy)^2)
  }
  # A circle through the page centre 22.5 degrees from its east point: the
  # scaled unit circle missed it by 3.1e-3 r (3 px at r = 1e3, the whole
  # row at 3e4) and snapped to exact past PRECISE_PX. Now no jump.
  p <- pi / 8
  for (r in c(1e3, 1e4, 3e4, 6e4, 7e4, 1e5)) {
    cx <- 72 - r * cos(p)
    cy <- 72 - r * sin(p)
    one <- draw(base, circle_grob(u(cx), u(cy), r = u(r), gp = fill))
    expect_lt(
      abs(row_ink(one) - crossing(cx, cy, r)),
      0.1,
      label = paste("circle", r)
    )
    # the point marker fast path (a solid fill, no stroke)
    pt <- draw(
      base,
      points_grob(u(cx), u(cy), size = u(r), shape = "circle", gp = fill)
    )
    expect_lt(
      abs(row_ink(pt) - crossing(cx, cy, r)),
      0.1,
      label = paste("marker", r)
    )
  }
  # A quarter disc crossing the page in the middle of its first ~4 degree
  # chord, which missed the arc by 6 px at r = 1e4.
  phi <- (pi / 2 / 23) / 2
  for (r in c(1e3, 1e4, 3e4, 6e4, 7e4)) {
    cx <- 72 - r * cos(phi)
    cy <- 72 - r * sin(phi)
    s <- draw(
      base,
      sector_grob(
        u(cx),
        u(cy),
        r1 = u(r),
        theta0 = 0,
        theta1 = pi / 2,
        gp = fill
      )
    )
    expect_lt(
      abs(row_ink(s) - crossing(cx, cy, r)),
      0.1,
      label = paste("sector", r)
    )
  }
  # A round rect whose top-left corner crosses the page 22.5 degrees from
  # its west end, where cubic corners stray 2.7e-4 r.
  for (r in c(1e4, 6e4)) {
    cx <- 72 + r * cos(p)
    cy <- 72 - r * sin(p)
    s <- draw(
      base,
      roundrect_grob(
        u(cx),
        u(cy),
        width = u(2 * r),
        height = u(2 * r),
        r = u(r),
        gp = fill
      )
    )
    want <- 144 - crossing(cx, cy, r, -1)
    expect_lt(abs(row_ink(s) - want), 0.1, label = paste("roundrect", r))
  }
  # SVG still writes a large circle as a <circle>, and a large sector is
  # split finely only over the page
  r <- 1e4
  one <- draw(
    base,
    circle_grob(u(72 - r * cos(p)), u(72 - r * sin(p)), r = u(r), gp = fill)
  )
  expect_match(scene_svg(one), "<circle ")
  s <- draw(base, sector_grob(u(72 - r), u(72), r1 = u(r), gp = fill))
  expect_lt(nchar(scene_svg(s)), 20000)
})

test_that("ordinary circles, sectors and round rects keep their bytes (VR-48)", {
  # Below the thresholds (a scaled unit circle to ~78 px, ~4 degree sector
  # chords to ~410 px, cubic corners to ~920 px) nothing changes: the path
  # is the one main built.
  s <- vl_scene(6, 6, dpi = 72) |>
    draw(sector_grob(
      0.5,
      0.5,
      r1 = vl_unit(200, "pt"),
      theta0 = 0,
      theta1 = 2,
      gp = fill
    ))
  d <- regmatches(scene_svg(s), regexpr('<path d="[^"]*"', scene_svg(s)))
  expect_identical(lengths(regmatches(d, gregexpr("L", d))), 59L)
  s <- vl_scene(6, 6, dpi = 72) |>
    draw(roundrect_grob(0.5, 0.5, 0.9, 0.9, r = vl_unit(100, "pt"), gp = fill))
  expect_match(scene_svg(s), "C")
})

test_that("far polygons, lines, paths and segments cross the page exactly (VR-50)", {
  row_ink <- function(s) {
    a <- scene_raster(s)
    sum(255 - a[2, , 72]) / 255
  }
  u <- function(v) vl_unit(v, "pt")
  pen <- vl_gpar(col = "red", lwd = 10)
  # The edge x + y = 144.3 through the page centre, between vertices r away
  # either way: each vertex alone rounds by up to 64 px in f32 at 1e9.
  tri <- function(r) list(x = 72.15 + c(-r, r, -r), y = 72.15 + c(r, -r, -r))
  shapes <- list(
    polygon = function(r) {
      v <- tri(r)
      draw(base, polygon_grob(u(v$x), u(v$y), gp = fill))
    },
    path = function(r) {
      v <- tri(r)
      draw(base, path_grob(u(v$x), u(v$y), gp = fill))
    },
    lines = function(r) {
      v <- tri(r)
      draw(base, lines_grob(u(v$x[1:2]), u(v$y[1:2]), gp = pen))
    },
    segments = function(r) {
      v <- tri(r)
      draw(
        base,
        segments_grob(u(v$x[1]), u(v$y[1]), u(v$x[2]), u(v$y[2]), gp = pen)
      )
    }
  )
  for (kind in names(shapes)) {
    ref <- row_ink(shapes[[kind]](1e3))
    for (r in c(1e5, 1e7, 1e9)) {
      expect_lt(
        abs(row_ink(shapes[[kind]](r)) - ref),
        0.05,
        label = paste(kind, r)
      )
    }
  }
  # the polygon's ink ends at the edge
  expect_lt(abs(row_ink(shapes$polygon(1e9)) - (144.3 - 72.5)), 0.1)
})

test_that("a far image never reaches the display list (VR-49)", {
  # Images carry no key, so the display list (the widget's exact marks)
  # never lists one; the widget draws them in its base SVG, which fits a far
  # image to the page (VR-46).
  u <- function(v) vl_unit(v, "pt")
  pt <- points_grob(
    0.3,
    0.3,
    size = u(5),
    shape = "circle",
    gp = fill,
    key = "a"
  )
  img <- raster_grob(
    matrix(c("red", "blue"), 1, 2),
    width = u(1e10),
    height = 0.5
  )
  with_img <- base |> draw(img) |> draw(pt)
  without <- base |> draw(pt)
  for (v in 1:2) {
    expect_identical(
      scene_display_list(with_img, version = v),
      scene_display_list(without, version = v)
    )
  }
  svg <- scene_svg(with_img, layer = "unkeyed")
  x <- as.numeric(sub(
    '.*x="',
    "",
    regmatches(
      svg,
      gregexpr(
        '(?<=<image href="data:image/png;base64,)[^"]*" x="[-0-9.e]+',
        svg,
        perl = TRUE
      )
    )[[1]]
  ))
  expect_length(x, 1)
  expect_lt(abs(x), 1e4)
})

test_that("a far line or segment is hit where it is drawn (VR-50)", {
  # Both ends 5e8 px away, chosen so their f32 rounding moves the crossing
  # of row 72 by ~25 px: the recorded geometry must follow the drawing.
  u <- function(v) vl_unit(v, "pt")
  pen <- vl_gpar(col = "red", lwd = 1)
  ds <- c(-5e8 - 1.7, 5e8 + 3 * 1.7)
  px <- 72.3 + ds
  py <- 72 + 2 * ds
  for (kind in c("lines", "segments")) {
    s <- switch(
      kind,
      lines = draw(base, lines_grob(u(px), u(144 - py), gp = pen, key = "k")),
      segments = draw(
        base,
        segments_grob(
          u(px[1]),
          u(144 - py[1]),
          u(px[2]),
          u(144 - py[2]),
          gp = pen,
          key = "k"
        )
      )
    )
    a <- scene_raster(s)
    ink <- which(a[1, , 72] > 100 & a[2, , 72] < 200)
    xs <- seq(0, 144, by = 0.25)
    hits <- xs[vapply(
      xs,
      function(x) length(hit_test(s, x, 71.5, units = "px")) > 0,
      TRUE
    )]
    expect_gt(length(hits), 0)
    expect_lt(abs(mean(hits) - mean(ink - 0.5)), 1.5, label = kind)
  }
})

# Clips that cannot be represented (VR-42) and geometry far beyond the page
# (VR-43). Each scene draws red content; the child process reports how many
# clearly red pixels every backend puts on the page. The renders run in a child
# process (`run_vellum_child()`): VR-43 was a tiny-skia panic, and a regression
# in a panic path must fail the test rather than the test run.

# The child's helpers: red pixel counts per backend, `NA` where no rasteriser
# is installed.
red_counter <- c(
  "red <- function(a) sum(a[, , 1] > 0.8 & a[, , 2] < 0.3 & a[, , 3] < 0.3)",
  "count <- function(s) {",
  "  r <- scene_raster(s) / 255",
  "  png <- red(aperm(r[1:3, , , drop = FALSE], c(3L, 2L, 1L)))",
  "  svg <- NA",
  "  if (requireNamespace('rsvg', quietly = TRUE)) {",
  "    f <- tempfile(fileext = '.svg'); writeLines(scene_svg(s), f)",
  "    svg <- red(rsvg::rsvg(f))",
  "  }",
  "  pdf <- NA",
  "  if (requireNamespace('pdftools', quietly = TRUE)) {",
  "    f <- tempfile(fileext = '.pdf'); render(s, f)",
  "    pdf <- red(pdftools::pdf_render_page(f, dpi = 72, numeric = TRUE))",
  "  }",
  "  f <- tempfile(fileext = '.pptx'); render(s, f)",
  "  xml <- paste(readLines(unz(f, 'ppt/slides/slide1.xml'), warn = FALSE), collapse = '')",
  "  pptx <- grepl('FF0000', xml, fixed = TRUE)",
  "  cat(sprintf('%s %s %s %s\\n', png, svg, pdf, pptx))",
  "}",
  "fill <- vl_gpar(fill = 'red', col = NA)"
)

# Parse the child's "png svg pdf pptx" lines into a list of named vectors.
red_counts <- function(res) {
  lines <- grep(
    "^[0-9NA]+ [0-9NA]+ [0-9NA]+ (TRUE|FALSE)$",
    trimws(res$output),
    value = TRUE
  )
  lapply(strsplit(lines, " "), function(v) {
    list(
      px = suppressWarnings(as.integer(v[1:3])) |>
        stats::setNames(c("png", "svg", "pdf")),
      pptx = as.logical(v[4])
    )
  })
}

test_that("a clip that cannot be represented clips everything away, on every backend (VR-42)", {
  res <- run_vellum_child(c(
    red_counter,
    "base <- vl_scene(2, 2, dpi = 72)",
    # a clip path with a missing vertex
    "count(base |> push(vl_viewport(clip = polygon_grob(c(0.2, 0.8, NA), c(0.2, 0.2, 0.8)))) |>",
    "  draw(rect_grob(gp = fill)))",
    # a clip path whose device box overflows once rotated
    "sq <- function(a) list(x = vl_unit(c(-a, a, a, -a), 'pt'), y = vl_unit(c(-a, -a, a, a), 'pt'))",
    "big <- sq(1.5e38)",
    "count(base |> push(vl_viewport(angle = 45, clip = polygon_grob(big$x, big$y))) |>",
    "  draw(rect_grob(width = 0.5, height = 0.5, gp = fill)))",
    # a clip rect whose device box overflows once rotated (PDF drew it unclipped)
    "count(base |> push(vl_viewport(width = vl_unit(3e38, 'pt'), height = vl_unit(3e38, 'pt'),",
    "  angle = 45, clip = TRUE)) |> draw(circle_grob(r = vl_unit(0.5, 'in'), gp = fill)))",
    # control: a huge but representable clip path keeps its content
    "huge <- sq(1e20)",
    "count(base |> push(vl_viewport(clip = polygon_grob(huge$x, huge$y))) |>",
    "  draw(rect_grob(width = 0.5, height = 0.5, gp = fill)))"
  ))
  expect_identical(res$status, 0L)
  counts <- red_counts(res)
  expect_length(counts, 4L)
  for (k in 1:3) {
    expect_identical(counts[[k]]$px[["png"]], 0L, info = paste("case", k))
    expect_false(counts[[k]]$pptx, info = paste("case", k))
  }
  # the control draws its 72 x 72 px square
  expect_lt(abs(counts[[4]]$px[["png"]] - 72L * 72L), 300L)
  expect_true(counts[[4]]$pptx)
  # The vector backends, where the child has a rasteriser (skipped otherwise,
  # rather than passing on a missing count). librsvg, whose
  # fixed-point coordinates cannot hold 1e20, renders nothing under the
  # control's clip, so it is not checked there.
  skip_if(
    anyNA(vapply(counts, function(k) k$px[["svg"]], 0L)),
    "no SVG rasteriser (rsvg)"
  )
  for (k in 1:3) {
    expect_identical(counts[[k]]$px[["svg"]], 0L, info = paste("case", k))
  }
  skip_if(
    anyNA(vapply(counts, function(k) k$px[["pdf"]], 0L)),
    "no PDF rasteriser (pdftools)"
  )
  for (k in 1:3) {
    expect_identical(counts[[k]]$px[["pdf"]], 0L, info = paste("case", k))
  }
  expect_lt(abs(counts[[4]]$px[["pdf"]] - 72L * 72L), 300L)
})

test_that("the PDF backend draws nothing under an empty or non-finite clip (VR-42)", {
  # The same page as one with nothing drawn under the clip, byte for byte.
  res <- run_vellum_child(c(
    "bytes <- function(s) { f <- tempfile(fileext = '.pdf'); render(s, f); readBin(f, 'raw', file.size(f)) }",
    "vp <- vl_viewport(width = vl_unit(3e38, 'pt'), height = vl_unit(3e38, 'pt'), angle = 45, clip = TRUE)",
    "empty <- vl_scene(2, 2, dpi = 72) |> push(vp)",
    "drawn <- empty |> draw(circle_grob(r = vl_unit(0.5, 'in'), gp = vl_gpar(fill = 'red')))",
    "cat(identical(bytes(drawn), bytes(empty)), '\\n')"
  ))
  expect_identical(res$status, 0L)
  expect_identical(trimws(tail(res$output, 1)), "TRUE")
})

test_that("PNG draws shapes reaching far past the page without a panic (VR-43)", {
  res <- run_vellum_child(c(
    red_counter,
    "base <- vl_scene(2, 2, dpi = 72)",
    # 1e10 px: tiny-skia panicked from ~2e9 px; these now fill the page
    "count(base |> draw(circle_grob(r = vl_unit(1e10, 'pt'), gp = fill)))",
    "count(base |> draw(points_grob(0.5, 0.5, size = vl_unit(1e10, 'pt'), gp = fill)))",
    "count(base |> draw(rect_grob(width = vl_unit(1e10, 'pt'), height = vl_unit(1e10, 'pt'), gp = fill)))",
    # a far stroke across the page (and the same stroke ending just off it),
    # and a far shape with an edge on the page
    "count(base |> draw(segments_grob(vl_unit(-1e12, 'pt'), 0.5, vl_unit(1e12, 'pt'), 0.5,",
    "  gp = vl_gpar(col = 'red', lwd = 8))))",
    "count(base |> draw(segments_grob(vl_unit(-10, 'pt'), 0.5, vl_unit(154, 'pt'), 0.5,",
    "  gp = vl_gpar(col = 'red', lwd = 8))))",
    "count(base |> draw(polygon_grob(vl_unit(c(-1e12, 72, 72, -1e12), 'pt'),",
    "  vl_unit(c(-1e12, -1e12, 1e12, 1e12), 'pt'), gp = fill)))",
    # beyond the PDF coordinate cap (1e15 px): skipped, as PDF skips it
    "count(base |> draw(circle_grob(r = vl_unit(1e37, 'pt'), gp = fill)))",
    "count(base |> draw(points_grob(0.5, 0.5, size = vl_unit(1e37, 'pt'), gp = fill)))",
    # a clip region that far out still clips (to the page) rather than panics
    "count(base |> push(vl_viewport(width = vl_unit(1e12, 'pt'), clip = TRUE)) |>",
    "  draw(circle_grob(r = vl_unit(0.5, 'in'), gp = fill)))"
  ))
  expect_identical(res$status, 0L)
  counts <- red_counts(res)
  expect_length(counts, 9L)
  page <- 144L * 144L
  png <- vapply(counts, function(k) k$px[["png"]], integer(1))
  expect_identical(png[1:3], rep(page, 3L))
  # the far stroke draws what the near one does
  expect_gt(png[5], 0L)
  expect_identical(png[4], png[5])
  # the polygon's right edge is on the page, half way across
  expect_identical(png[6], 72L * 144L)
  expect_identical(png[7:8], c(0L, 0L))
  expect_gt(png[9], 0L)
  # (SVG and PDF are compared with PNG in the VR-44 test below.)
})

# The far shapes of VR-43 and VR-44, as the child draws them.
far_shapes <- c(
  "base <- vl_scene(2, 2, dpi = 72)",
  "count(base |> draw(circle_grob(r = vl_unit(1e10, 'pt'), gp = fill)))",
  "count(base |> draw(circle_grob(x = vl_unit(1e9 + 100, 'pt'), r = vl_unit(1e9, 'pt'), gp = fill)))",
  "count(base |> draw(segments_grob(vl_unit(-1e12, 'pt'), 0.5, vl_unit(1e12, 'pt'), 0.3,",
  "  gp = vl_gpar(col = 'red', lwd = 8))))",
  "count(base |> draw(segments_grob(vl_unit(-1e9, 'pt'), 0.5, vl_unit(1e9, 'pt'), 0.5,",
  "  gp = vl_gpar(col = 'red', lwd = 8, lty = 'dashed'))))",
  "count(base |> draw(polygon_grob(vl_unit(c(-1e12, 72, 100, -1e12), 'pt'),",
  "  vl_unit(c(-1e12, -1e12, 1e12, 1e12), 'pt'), gp = fill)))",
  "count(base |> draw(rect_grob(width = vl_unit(1e9, 'pt'), height = 0.5,",
  "  gp = vl_gpar(fill = linear_gradient(c('red', 'darkred')), col = NA))))",
  "count(base |> push(vl_viewport(clip = polygon_grob(vl_unit(c(-1e12, 1e12, 72), 'pt'),",
  "  vl_unit(c(-1e12, -1e12, 1e12), 'pt')))) |> draw(rect_grob(width = 0.5, height = 0.5, gp = fill)))",
  "count(base |> draw(path_grob(vl_unit(c(-1e10, 1e10, 1e10, -1e10, 30, 110, 110, 30), 'pt'),",
  "  vl_unit(c(-1e10, -1e10, 1e10, 1e10, 30, 30, 110, 110), 'pt'), id = rep(1:2, each = 4),",
  "  rule = 'evenodd', gp = fill)))"
)

test_that("SVG and PDF draw the visible part of far geometry, as PNG does (VR-44)", {
  res <- run_vellum_child(c(red_counter, far_shapes))
  expect_identical(res$status, 0L)
  counts <- red_counts(res)
  expect_length(counts, 8L)
  png <- vapply(counts, function(k) k$px[["png"]], integer(1))
  expect_true(all(png > 0L))
  expect_true(all(vapply(counts, function(k) k$pptx, logical(1))))
  # Rasterisers differ on anti-aliased edges: allow a pixel row or so.
  near <- function(a, b) abs(a - b) <= max(160L, 0.02 * b)
  svg <- vapply(counts, function(k) k$px[["svg"]], integer(1))
  skip_if(anyNA(svg), "no SVG rasteriser (rsvg)")
  for (k in seq_along(png)) {
    expect_true(near(svg[k], png[k]), info = paste("case", k, svg[k], png[k]))
  }
  pdf <- vapply(counts, function(k) k$px[["pdf"]], integer(1))
  skip_if(anyNA(pdf), "no PDF rasteriser (pdftools)")
  for (k in seq_along(png)) {
    expect_true(near(pdf[k], png[k]), info = paste("case", k, pdf[k], png[k]))
  }
})

test_that("SVG writes far geometry and far clips cut to the page (VR-44)", {
  # Without a rasteriser: every coordinate the SVG holds is near the page.
  base <- vl_scene(2, 2, dpi = 72)
  fill <- vl_gpar(fill = "red", col = NA)
  scenes <- list(
    base |> draw(circle_grob(r = vl_unit(1e10, "pt"), gp = fill)),
    base |>
      draw(segments_grob(
        vl_unit(-1e12, "pt"),
        0.5,
        vl_unit(1e12, "pt"),
        0.3,
        gp = vl_gpar(col = "red", lwd = 8, lty = "dashed")
      )),
    base |>
      push(vl_viewport(
        clip = polygon_grob(
          vl_unit(c(-1e12, 1e12, 72), "pt"),
          vl_unit(c(-1e12, -1e12, 1e12), "pt")
        )
      )) |>
      draw(rect_grob(width = 0.5, height = 0.5, gp = fill))
  )
  for (s in scenes) {
    svg <- scene_svg(s)
    d <- regmatches(svg, gregexpr(' d="[^"]*"', svg))[[1]]
    nums <- as.numeric(unlist(regmatches(
      d,
      gregexpr("-?[0-9.]+(e[-+]?[0-9]+)?", d)
    )))
    expect_gt(length(nums), 0L)
    expect_lt(max(abs(nums)), 1e3)
  }
  # an ordinary scene is written as before: no cut
  svg <- scene_svg(base |> draw(circle_grob(r = 0.25, gp = fill)))
  expect_match(svg, "<circle ", fixed = TRUE)
})

test_that("PowerPoint cuts a far line to the page instead of bending it (VR-44)", {
  # A line from x = -1e12 at the bottom to x = 1e10 at the top crosses the
  # page about 1.4 px below the top. Clamping each end to 1e8 px moved it to
  # mid-height.
  s <- vl_scene(2, 2, dpi = 72) |>
    draw(segments_grob(
      vl_unit(-1e12, "pt"),
      0,
      vl_unit(1e10, "pt"),
      1,
      gp = vl_gpar(col = "red", lwd = 1)
    ))
  f <- withr::local_tempfile(fileext = ".pptx")
  render(s, f)
  xml <- paste(
    readLines(unz(f, "ppt/slides/slide1.xml"), warn = FALSE),
    collapse = ""
  )
  sp <- regmatches(xml, gregexpr("<p:sp>.*?</p:sp>", xml, perl = TRUE))[[1]]
  sp <- sp[grepl("FF0000", sp, fixed = TRUE)]
  expect_length(sp, 1L)
  off <- as.numeric(regmatches(
    sp,
    regexec('<a:off x="(-?[0-9]+)" y="(-?[0-9]+)"', sp)
  )[[1]][2:3])
  pts <- regmatches(sp, gregexpr('<a:pt x="-?[0-9]+" y="-?[0-9]+"', sp))[[1]]
  xy <- matrix(
    as.numeric(unlist(regmatches(pts, gregexpr("-?[0-9]+", pts)))),
    ncol = 2,
    byrow = TRUE
  )
  emu <- 12700 # per px at 72 dpi
  x <- (off[1] + xy[, 1]) / emu
  y <- (off[2] + xy[, 2]) / emu
  # the piece crossing x = 72 (the cut runs off the page along its edges)
  k <- which(head(x, -1) <= 72 & tail(x, -1) >= 72 & head(x, -1) != tail(x, -1))
  expect_length(k, 1L)
  y_mid <- y[k] + (72 - x[k]) / (x[k + 1] - x[k]) * (y[k + 1] - y[k])
  expect_lt(abs(y_mid - 144 * (1e10 - 72) / (1e12 + 1e10)), 0.5)
})

test_that("a dashed stroke cut to the page keeps its dash phase (VR-43)", {
  # A dashed line past the 1e6 px range is cut to the page before tiny-skia
  # sees it; the pattern on the page must still be the one the whole line
  # would give (the length cut off before it counts toward the phase).
  res <- run_vellum_child(c(
    "row <- function(L) {",
    "  s <- vl_scene(2, 2, dpi = 72) |> draw(segments_grob(vl_unit(-L, 'pt'), 0.5,",
    "    vl_unit(L, 'pt'), 0.5, gp = vl_gpar(col = 'red', lwd = 4, lty = 'dashed', lineend = 'butt')))",
    "  a <- scene_raster(s)",
    "  paste(as.integer(a[1, , 72] > 128 & a[2, , 72] < 128), collapse = '')",
    "}",
    # in range (drawn as given) vs cut, at the same phase on the page
    "cat(row(4.5e5), row(1.5e6), row(3e6), '\\n')",
    # a shift by a quarter of the pattern shows
    "cat(row(3e6) != row(3e6 + 6), '\\n')"
  ))
  expect_identical(res$status, 0L)
  out <- trimws(tail(res$output, 2))
  rows <- strsplit(out[1], " ")[[1]]
  expect_length(unique(rows), 1L)
  expect_identical(out[2], "TRUE")
})

test_that("hit testing sees through a clip reaching far past the page (VR-43)", {
  for (a in c(1e10, 1e20)) {
    s <- vl_scene(2, 2, dpi = 72) |>
      push(vl_viewport(
        clip = polygon_grob(
          vl_unit(c(-a, 72, 72, -a), "pt"),
          vl_unit(c(-a, -a, a, a), "pt")
        )
      )) |>
      draw(rect_grob(gp = vl_gpar(fill = "red"), name = "r"))
    expect_identical(hit_test(s, 0.25, 0.5), "r", info = a)
    expect_null(hit_test(s, 0.75, 0.5))
  }
})

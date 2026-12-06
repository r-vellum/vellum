# hexagon_grob: batched regular hexagons for hex-binning. Per-hex fill, flat- vs
# pointy-top orientation, size = circumradius in mm.

test_that("a single flat-top hexagon fills its centre", {
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(hexagon_grob(
      0.5,
      0.5,
      size = vl_unit(12, "mm"),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  r <- scene_raster(s)
  expect_equal(r[1:3, 100, 100], c(255L, 0L, 0L)) # centre filled red
  expect_equal(r[1:3, 4, 4], c(255L, 255L, 255L)) # far corner is background
})

test_that("per-hex fill colours one mesh in a single batched grob", {
  # The headline: two hexes, two colours, ONE call -> one primitive.
  s <- vl_scene(4, 2, dpi = 100, bg = "white") |>
    draw(hexagon_grob(
      x = c(0.25, 0.75),
      y = c(0.5, 0.5),
      size = vl_unit(8, "mm"),
      fill = c("red", "blue"),
      gp = vl_gpar(col = NA)
    ))
  expect_equal(scene_len(s), 1L) # batched: one grob, not two
  r <- scene_raster(s) # 400 x 200 px
  expect_equal(r[1:3, 100, 100], c(255L, 0L, 0L)) # left hex red
  expect_equal(r[1:3, 300, 100], c(0L, 0L, 255L)) # right hex blue
})

# Filled silhouette extent (black hex on white bg) at the centre row / column.
.filled_w <- function(r, cy) sum(r[1, , cy] < 128)
.filled_h <- function(r, cx) sum(r[1, cx, ] < 128)

test_that("orientation flips the silhouette aspect (flat wider, pointy taller)", {
  mk <- function(orient) {
    vl_scene(2, 2, dpi = 100, bg = "white") |>
      draw(hexagon_grob(
        0.5,
        0.5,
        size = vl_unit(12, "mm"),
        orientation = orient,
        gp = vl_gpar(fill = "black", col = NA)
      )) |>
      scene_raster()
  }
  flat <- mk("flat")
  pointy <- mk("pointy")
  expect_gt(.filled_w(flat, 100), .filled_h(flat, 100)) # flat-top: wider than tall
  expect_gt(.filled_h(pointy, 100), .filled_w(pointy, 100)) # pointy-top: taller than wide
})

test_that("many hexes render in one batched call", {
  g <- expand.grid(x = seq(0.1, 0.9, by = 0.2), y = seq(0.1, 0.9, by = 0.2))
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(hexagon_grob(
      g$x,
      g$y,
      size = vl_unit(3, "mm"),
      gp = vl_gpar(fill = "darkgreen", col = NA)
    ))
  expect_equal(scene_len(s), 1L) # 25 hexes, one grob
  r <- scene_raster(s)
  expect_gt(r[2, 100, 100], 0L) # a centre hex (0.5,0.5) is filled (green channel)
  expect_gt(r[2, 20, 20], 0L) # a corner hex (0.1,0.9 -> top-left) is filled
})

test_that("uniform stroke draws a border around the fill", {
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(hexagon_grob(
      0.5,
      0.5,
      size = vl_unit(15, "mm"),
      gp = vl_gpar(fill = "grey", col = "black", lwd = 3)
    ))
  r <- scene_raster(s)
  # The flat-top left vertex sits on the centre row; just inside it the stroke
  # (black) should darken the grey fill. Scan the centre row for a near-black px.
  row <- r[1, , 100] # red channel across the centre row
  expect_true(any(row < 40 & row > 0)) # a dark (stroked) pixel exists
})

test_that("NULL fill falls back to gp$fill", {
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(hexagon_grob(
      0.5,
      0.5,
      size = vl_unit(12, "mm"),
      gp = vl_gpar(fill = "orange", col = NA)
    ))
  px <- scene_raster(s)[1:3, 100, 100]
  expect_equal(px, as.integer(grDevices::col2rgb("orange")[, 1])) # orange centre
})

test_that("width/height override size with per-axis extent (non-regular hex)", {
  # Equal *native* width & height on a 2:1-wide panel whose scales are square
  # (1x1): x and y resolve to different device lengths, so the flat-top
  # silhouette comes out twice as wide as it is tall — a stretch the regular
  # size-only path (single x-scale radius) cannot produce.
  s <- vl_scene(4, 2, dpi = 100, bg = "white") |>
    push(vl_viewport(xscale = c(0, 1), yscale = c(0, 1))) |>
    draw(hexagon_grob(
      vl_unit(0.5, "native"),
      vl_unit(0.5, "native"),
      width = vl_unit(0.4, "native"),
      height = vl_unit(0.4, "native"),
      orientation = "flat",
      gp = vl_gpar(fill = "black", col = NA)
    ))
  r <- scene_raster(s) # 400 x 200 px panel, scales 1x1
  # 0.4 native in x -> 0.4 * 400 = 160 px full width; 0.4 native in y -> 0.4 * 200
  # = 80 px full height. Flat-top: full width == device width, full height ==
  # device height.
  expect_equal(.filled_w(r, 100), 160, tolerance = 2 / 160) # ~160 px (AA edge)
  expect_equal(.filled_h(r, 200), 80, tolerance = 2 / 80) # ~80 px (half of width)
})

test_that("width and height must be supplied together", {
  expect_error(
    hexagon_grob(0.5, 0.5, width = vl_unit(1, "native")),
    "supplied together"
  )
  expect_error(
    hexagon_grob(0.5, 0.5, height = vl_unit(1, "native")),
    "supplied together"
  )
})

test_that("per-hex fill renders to SVG and PDF without error", {
  s <- vl_scene(3, 2, dpi = 100, bg = "white") |>
    draw(hexagon_grob(
      x = c(0.3, 0.7),
      y = 0.5,
      size = vl_unit(6, "mm"),
      fill = c("#aa0000", "#0000aa"),
      gp = vl_gpar(col = "black", lwd = 1)
    ))
  svg <- withr::local_tempfile(fileext = ".svg")
  pdf <- withr::local_tempfile(fileext = ".pdf")
  expect_no_error(render(s, svg))
  expect_no_error(render(s, pdf))
  expect_equal(rawToChar(readBin(pdf, "raw", 5)), "%PDF-")
  txt <- paste(readLines(svg, warn = FALSE), collapse = "\n")
  expect_match(txt, 'fill="#aa0000"') # per-hex fill reaches the SVG
  expect_match(txt, 'fill="#0000aa"')
})

# sector_grob: batched annular sectors (pie / donut / rose wedges). Per-sector
# fill, angles in radians (0 at 3 o'clock, CCW), r0 = 0 -> pie, r0 == r1 -> arc.

test_that("a pie slice (r0 = 0) fills inside its wedge but not outside", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0,
      r1 = 0.45,
      theta0 = -pi / 6,
      theta1 = pi / 6,
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  expect_equal(scene_len(s), 1L)
  expect_equal(px(s, 75, 50)[1:3], c(0L, 0L, 255L)) # right of centre: inside
  expect_equal(px(s, 25, 50)[1:3], c(255L, 255L, 255L)) # left of centre: outside
})

test_that("an asymmetric wedge fills the native-up half, not its y-down mirror", {
  # theta 30deg..60deg -> a wedge pointing up-right in native (y-up) coords. Its
  # bisector is 45deg, so a point up-right of centre is inside and the vertically
  # mirrored point (down-right) must be empty. Guards against the y-down flip (#14):
  # a mirrored sector would fill below centre instead of above.
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0,
      r1 = 0.45,
      theta0 = pi / 6,
      theta1 = pi / 3,
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  # centre is device (50, 50); native-up is a smaller row. ~20px along 45deg.
  expect_equal(px(s, 64, 36)[1:3], c(0L, 0L, 255L)) # up-right: inside
  expect_equal(px(s, 64, 64)[1:3], c(255L, 255L, 255L)) # down-right (mirror): outside
})

test_that("an annulus (r0 > 0) leaves a hollow centre", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0.25,
      r1 = 0.45,
      theta0 = 0,
      theta1 = 2 * pi,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L)) # centre is hollow
  expect_equal(px(s, 85, 50)[1:3], c(255L, 0L, 0L)) # ring filled red
})

test_that("per-sector fill colours a whole pie in one batched grob", {
  # two opposite wedges, two colours, one call -> one primitive
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0,
      r1 = 0.45,
      theta0 = c(-pi / 6, pi - pi / 6),
      theta1 = c(pi / 6, pi + pi / 6),
      fill = c("blue", "green"),
      gp = vl_gpar(col = NA)
    ))
  expect_equal(scene_len(s), 1L)
  expect_equal(px(s, 75, 50)[1:3], c(0L, 0L, 255L)) # right wedge blue
  expect_equal(px(s, 25, 50)[1:3], as.integer(grDevices::col2rgb("green")[, 1])) # left wedge green
})

test_that("a uniform stroke draws a border on the wedge", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0,
      r1 = 0.45,
      theta0 = -pi / 6,
      theta1 = pi / 6,
      gp = vl_gpar(fill = "white", col = "black", lwd = 3)
    ))
  r <- scene_raster(s)
  expect_lt(min(r[1, , ]), 100L) # some dark stroke pixel exists
})

test_that("an arc outline (r0 == r1) renders without error", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0.4,
      r1 = 0.4,
      theta0 = 0,
      theta1 = pi,
      gp = vl_gpar(fill = NA, col = "black", lwd = 2)
    ))
  expect_equal(scene_len(s), 1L)
  r <- scene_raster(s)
  expect_lt(min(r[1, , ]), 100L) # the stroked arc paints ink
})

test_that("sectors render to SVG and PDF without error", {
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0.2,
      r1 = 0.45,
      theta0 = c(0, pi),
      theta1 = c(pi, 2 * pi),
      fill = c("#aa0000", "#0000aa"),
      gp = vl_gpar(col = "black", lwd = 1)
    ))
  svg <- withr::local_tempfile(fileext = ".svg")
  pdf <- withr::local_tempfile(fileext = ".pdf")
  expect_no_error(render(s, svg))
  expect_no_error(render(s, pdf))
  expect_equal(rawToChar(readBin(pdf, "raw", 5)), "%PDF-")
  txt <- paste(readLines(svg, warn = FALSE), collapse = "\n")
  expect_match(txt, 'fill="#aa0000"') # per-sector fill reaches the SVG
})

# roundrect_grob: rounded corners, isotropic radius.

test_that("a rounded rect clips its corners but fills its centre", {
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(roundrect_grob(
      width = 1,
      height = 1,
      r = 0.4,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  r <- scene_raster(s)
  expect_equal(r[1:3, 4, 4], c(255L, 255L, 255L)) # corner cut away -> background
  expect_equal(r[1:3, 100, 100], c(255L, 0L, 0L)) # centre filled
  expect_equal(r[1:3, 100, 4], c(255L, 0L, 0L)) # mid-top edge is straight -> filled
})

test_that("r = 0 is a plain rectangle (corner filled)", {
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(roundrect_grob(
      width = 1,
      height = 1,
      r = 0,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  r <- scene_raster(s)
  expect_equal(r[1:3, 3, 3], c(255L, 0L, 0L))
})

test_that("npc radius is isotropic on a non-square rect (corners stay circular)", {
  # A wide, short rounded rect: the corner inset along x and y must be equal
  # (radius resolved against the shorter side), so the rect is symmetric.
  s <- vl_scene(4, 2, dpi = 100, bg = "white") |>
    draw(roundrect_grob(
      width = 1,
      height = 1,
      r = 0.3,
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  r <- scene_raster(s)
  d <- dim(r) # c(4, 400, 200)
  # symmetric about both axes
  expect_equal(r[3, 5, 100], r[3, d[2] - 4, 100]) # left vs right edge mid-height
  expect_equal(r[3, 200, 5], r[3, 200, d[3] - 4]) # top vs bottom mid-width
})

test_that("the picking outline follows the drawn corners (VR-55)", {
  u <- function(v) vl_unit(v, "pt")
  # On a 144 x 144 px page, a corner of radius r whose arc passes the page
  # centre at angle `a` (y-down) on the top-left corner. Points 1.5 px inside
  # and outside that arc must hit and miss: the outline used to cut each
  # corner with 5 points, 0.012 r inside the arc.
  probe <- function(r, deg) {
    a <- (180 + deg) * pi / 180
    cxc <- 72 - r * cos(a)
    cyc <- 72 - r * sin(a)
    x0 <- cxc - r
    y0 <- cyc - r
    s <- vl_scene(2, 2, dpi = 72) |>
      draw(roundrect_grob(
        u(x0 + 1.5 * r),
        u(144 - (y0 + 1.5 * r)),
        u(3 * r),
        u(3 * r),
        r = u(r),
        key = "k",
        gp = vl_gpar(fill = "red", col = NA)
      ))
    at <- function(d) {
      length(hit_test(s, 72 - d * cos(a), 72 - d * sin(a), units = "px")) > 0
    }
    c(inside = at(1.5), outside = at(-1.5))
  }
  for (r in c(20, 200, 1000, 5000)) {
    for (deg in c(9, 30, 45, 81)) {
      expect_identical(
        probe(r, deg),
        c(inside = TRUE, outside = FALSE),
        info = paste(r, deg)
      )
    }
  }
})

# P3: segments + general path (winding / even-odd, holes).

px <- function(scene, x, y) .scene_to_backend(scene)$pixel(x, y)

ring <- function(cx, cy, r, n = 64) {
  a <- seq(0, 2 * pi, length.out = n)
  list(x = cx + r * cos(a), y = cy + r * sin(a))
}

test_that("segments_grob draws each segment", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(segments_grob(
      x0 = c(0.1, 0.5),
      y0 = c(0.5, 0.1),
      x1 = c(0.9, 0.5),
      y1 = c(0.5, 0.9),
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  expect_equal(px(s, 50, 50)[1:3], c(0L, 0L, 0L)) # both segments cross the centre
  expect_equal(px(s, 20, 80)[1:3], c(255L, 255L, 255L)) # empty corner
})

test_that("an even-odd path leaves a hole that winding fills", {
  o <- ring(0.5, 0.5, 0.4)
  i <- ring(0.5, 0.5, 0.18)
  donut <- function(rule) {
    vl_scene(1, 1, dpi = 100, bg = "white") |>
      draw(path_grob(
        c(o$x, i$x),
        c(o$y, i$y),
        id = rep(1:2, each = 64),
        rule = rule,
        gp = vl_gpar(fill = "steelblue", col = NA)
      ))
  }
  eo <- donut("evenodd")
  expect_equal(px(eo, 50, 12)[1:3], c(70L, 130L, 180L)) # on the ring: filled
  expect_equal(px(eo, 50, 50)[1:3], c(255L, 255L, 255L)) # centre: hole
  wn <- donut("winding")
  expect_equal(px(wn, 50, 50)[1:3], c(70L, 130L, 180L)) # centre: filled
})

test_that("a single-subpath path fills (no id)", {
  tri <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(path_grob(
      c(0.5, 0.1, 0.9),
      c(0.9, 0.1, 0.1),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  expect_equal(px(tri, 50, 40)[1:3], c(255L, 0L, 0L))
})

test_that("path strokes its outline with the vl_gpar col + lty", {
  o <- ring(0.5, 0.5, 0.4)
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(path_grob(o$x, o$y, gp = vl_gpar(fill = NA, col = "black", lwd = 3)))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L)) # unfilled interior
  expect_true(px(s, 50, 11)[1] < 128L) # stroked boundary near top of ring
})

test_that("SVG path emits fill-rule for even-odd; PDF renders", {
  o <- ring(0.5, 0.5, 0.4)
  i <- ring(0.5, 0.5, 0.18)
  s <- vl_scene(1, 1, dpi = 100) |>
    draw(path_grob(
      c(o$x, i$x),
      c(o$y, i$y),
      id = rep(1:2, each = 64),
      rule = "evenodd",
      gp = vl_gpar(fill = "steelblue", col = NA)
    ))
  fsvg <- withr::local_tempfile(fileext = ".svg")
  render(s, fsvg)
  expect_match(
    paste(readLines(fsvg, warn = FALSE), collapse = ""),
    'fill-rule="evenodd"'
  )
  fpdf <- withr::local_tempfile(fileext = ".pdf")
  expect_no_error(render(s, fpdf))
  expect_equal(rawToChar(readBin(fpdf, "raw", 5)), "%PDF-")
})

test_that("path_grob rejects an id of the wrong length", {
  expect_error(
    path_grob(c(0, 1, 1), c(0, 0, 1), id = c(1, 1)),
    "one value per point"
  )
})

test_that("path_grob groups non-consecutive ids into one sub-path (grid-style)", {
  px <- function(s, x, y) .scene_to_backend(s)$pixel(x, y)
  ring <- function(r, n = 32) {
    a <- seq(0, 2 * pi, length.out = n)
    list(x = 0.5 + r * cos(a), y = 0.5 + r * sin(a))
  }
  o <- ring(0.4)
  i <- ring(0.18)
  # interleave the outer ring around the inner ring; ids are non-consecutive
  xv <- c(o$x[1:16], i$x, o$x[17:32])
  yv <- c(o$y[1:16], i$y, o$y[17:32])
  idv <- c(rep(1, 16), rep(2, 32), rep(1, 16))
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(path_grob(
      xv,
      yv,
      id = idv,
      rule = "evenodd",
      gp = vl_gpar(fill = "steelblue", col = NA)
    ))
  expect_equal(px(s, 50, 12)[1:3], c(70L, 130L, 180L)) # ring filled
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L)) # hole (would fill if mis-grouped)
})

# A non-finite (NA) coordinate breaks a line / drops a primitive, matching grid.

test_that("NA in a line breaks it into separate segments", {
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(lines_grob(
      c(0.1, 0.45, NA, 0.55, 0.9),
      0.5,
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  red <- scene_raster(s)[1, , ]
  expect_lt(min(red[40, ]), 100L) # ink in the left half
  expect_lt(min(red[160, ]), 100L) # ink in the right half
  expect_gt(min(red[100, ]), 200L) # gap across the NA break (no connecting ink)
})

test_that("NA splits a polygon into independent sub-polygons", {
  # Two separate filled triangles in one polygon_grob, separated by NA.
  s <- vl_scene(2, 1, dpi = 100, bg = "white") |>
    draw(polygon_grob(
      c(0.05, 0.2, 0.35, NA, 0.65, 0.8, 0.95),
      c(0.1, 0.9, 0.1, NA, 0.1, 0.9, 0.1),
      gp = vl_gpar(fill = "black", col = NA)
    ))
  red <- scene_raster(s)[1, , ]
  expect_lt(red[40, 50], 100L) # left triangle filled
  expect_lt(red[160, 50], 100L) # right triangle filled
  expect_gt(red[100, 50], 200L) # gap between them is background
})

test_that("NA-positioned markers and segments are dropped, not drawn at 0", {
  # A marker at NA must not appear at the origin / corner.
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(points_grob(
      c(0.5, NA),
      c(0.5, NA),
      size = vl_unit(5, "mm"),
      gp = vl_gpar(fill = "black", col = NA)
    ))
  r <- scene_raster(s)
  expect_lt(r[1, 100, 100], 100L) # the valid point is drawn
  expect_equal(r[1:3, 3, 197], c(255L, 255L, 255L)) # bottom-left stays background
})

# hexagon_grob: batched regular hexagons for hex-binning. Per-hex fill, flat- vs
# pointy-top orientation, size = circumradius in mm.

test_that("a single flat-top hexagon fills its centre", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_hexagon_grob(
      0.5,
      0.5,
      size = vl_unit(12, "mm"),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  r <- vl_scene_raster(s)
  expect_equal(r[1:3, 100, 100], c(255L, 0L, 0L)) # centre filled red
  expect_equal(r[1:3, 4, 4], c(255L, 255L, 255L)) # far corner is background
})

test_that("per-hex fill colours one mesh in a single batched grob", {
  # The headline: two hexes, two colours, ONE call -> one primitive.
  s <- white_scene(4, 2) |>
    vl_draw(vl_hexagon_grob(
      x = c(0.25, 0.75),
      y = c(0.5, 0.5),
      size = vl_unit(8, "mm"),
      fill = c("red", "blue"),
      gp = vl_gpar(col = NA)
    ))
  expect_equal(scene_len(s), 1L) # batched: one grob, not two
  r <- vl_scene_raster(s) # 400 x 200 px
  expect_equal(r[1:3, 100, 100], c(255L, 0L, 0L)) # left hex red
  expect_equal(r[1:3, 300, 100], c(0L, 0L, 255L)) # right hex blue
})

# Filled silhouette extent (black hex on white bg) at the centre row / column.
.filled_w <- function(r, cy) sum(r[1, , cy] < 128)
.filled_h <- function(r, cx) sum(r[1, cx, ] < 128)

test_that("orientation flips the silhouette aspect (flat wider, pointy taller)", {
  mk <- function(orient) {
    white_scene(2, 2) |>
      vl_draw(vl_hexagon_grob(
        0.5,
        0.5,
        size = vl_unit(12, "mm"),
        orientation = orient,
        gp = vl_gpar(fill = "black", col = NA)
      )) |>
      vl_scene_raster()
  }
  flat <- mk("flat")
  pointy <- mk("pointy")
  expect_gt(.filled_w(flat, 100), .filled_h(flat, 100)) # flat-top: wider than tall
  expect_gt(.filled_h(pointy, 100), .filled_w(pointy, 100)) # pointy-top: taller than wide
})

test_that("many hexes render in one batched call", {
  g <- expand.grid(x = seq(0.1, 0.9, by = 0.2), y = seq(0.1, 0.9, by = 0.2))
  s <- white_scene(2, 2) |>
    vl_draw(vl_hexagon_grob(
      g$x,
      g$y,
      size = vl_unit(3, "mm"),
      gp = vl_gpar(fill = "darkgreen", col = NA)
    ))
  expect_equal(scene_len(s), 1L) # 25 hexes, one grob
  r <- vl_scene_raster(s)
  expect_gt(r[2, 100, 100], 0L) # a centre hex (0.5,0.5) is filled (green channel)
  expect_gt(r[2, 20, 20], 0L) # a corner hex (0.1,0.9 -> top-left) is filled
})

test_that("uniform stroke draws a border around the fill", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_hexagon_grob(
      0.5,
      0.5,
      size = vl_unit(15, "mm"),
      gp = vl_gpar(fill = "grey", col = "black", lwd = 3)
    ))
  r <- vl_scene_raster(s)
  # The flat-top left vertex sits on the centre row; just inside it the stroke
  # (black) should darken the grey fill. Scan the centre row for a near-black px.
  row <- r[1, , 100] # red channel across the centre row
  expect_true(any(row < 40 & row > 0)) # a dark (stroked) pixel exists
})

test_that("NULL fill falls back to gp$fill", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_hexagon_grob(
      0.5,
      0.5,
      size = vl_unit(12, "mm"),
      gp = vl_gpar(fill = "orange", col = NA)
    ))
  px <- vl_scene_raster(s)[1:3, 100, 100]
  expect_equal(px, as.integer(grDevices::col2rgb("orange")[, 1])) # orange centre
})

test_that("width/height override size with per-axis extent (non-regular hex)", {
  # Equal *native* width & height on a 2:1-wide panel whose scales are square
  # (1x1): x and y resolve to different device lengths, so the flat-top
  # silhouette comes out twice as wide as it is tall — a stretch the regular
  # size-only path (single x-scale radius) cannot produce.
  s <- white_scene(4, 2) |>
    vl_push(vl_viewport(xscale = c(0, 1), yscale = c(0, 1))) |>
    vl_draw(vl_hexagon_grob(
      vl_unit(0.5, "native"),
      vl_unit(0.5, "native"),
      width = vl_unit(0.4, "native"),
      height = vl_unit(0.4, "native"),
      orientation = "flat",
      gp = vl_gpar(fill = "black", col = NA)
    ))
  r <- vl_scene_raster(s) # 400 x 200 px panel, scales 1x1
  # 0.4 native in x -> 0.4 * 400 = 160 px full width; 0.4 native in y -> 0.4 * 200
  # = 80 px full height. Flat-top: full width == device width, full height ==
  # device height.
  expect_equal(.filled_w(r, 100), 160, tolerance = 2 / 160) # ~160 px (AA edge)
  expect_equal(.filled_h(r, 200), 80, tolerance = 2 / 80) # ~80 px (half of width)
})

test_that("width and height must be supplied together", {
  expect_error(
    vl_hexagon_grob(0.5, 0.5, width = vl_unit(1, "native")),
    "supplied together"
  )
  expect_error(
    vl_hexagon_grob(0.5, 0.5, height = vl_unit(1, "native")),
    "supplied together"
  )
})

test_that("per-hex fill renders to SVG and PDF without error", {
  s <- white_scene(3, 2) |>
    vl_draw(vl_hexagon_grob(
      x = c(0.3, 0.7),
      y = 0.5,
      size = vl_unit(6, "mm"),
      fill = c("#aa0000", "#0000aa"),
      gp = vl_gpar(col = "black", lwd = 1)
    ))
  expect_pdf_renders(s)
  txt <- svg_text(s, "\n")
  expect_match(txt, 'fill="#aa0000"') # per-hex fill reaches the SVG
  expect_match(txt, 'fill="#0000aa"')
})

# sector_grob: batched annular sectors (pie / donut / rose wedges). Per-sector
# fill, angles in radians (0 at 3 o'clock, CCW), r0 = 0 -> pie, r0 == r1 -> arc.

test_that("a pie slice (r0 = 0) fills inside its wedge but not outside", {
  s <- white_scene() |>
    vl_draw(vl_sector_grob(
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
  s <- white_scene() |>
    vl_draw(vl_sector_grob(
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
  s <- white_scene() |>
    vl_draw(vl_sector_grob(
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
  s <- white_scene() |>
    vl_draw(vl_sector_grob(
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
  s <- white_scene() |>
    vl_draw(vl_sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0,
      r1 = 0.45,
      theta0 = -pi / 6,
      theta1 = pi / 6,
      gp = vl_gpar(fill = "white", col = "black", lwd = 3)
    ))
  r <- vl_scene_raster(s)
  expect_lt(min(r[1, , ]), 100L) # some dark stroke pixel exists
})

test_that("an arc outline (r0 == r1) renders without error", {
  s <- white_scene() |>
    vl_draw(vl_sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0.4,
      r1 = 0.4,
      theta0 = 0,
      theta1 = pi,
      gp = vl_gpar(fill = NA, col = "black", lwd = 2)
    ))
  expect_equal(scene_len(s), 1L)
  r <- vl_scene_raster(s)
  expect_lt(min(r[1, , ]), 100L) # the stroked arc paints ink
})

test_that("sectors render to SVG and PDF without error", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_sector_grob(
      x = 0.5,
      y = 0.5,
      r0 = 0.2,
      r1 = 0.45,
      theta0 = c(0, pi),
      theta1 = c(pi, 2 * pi),
      fill = c("#aa0000", "#0000aa"),
      gp = vl_gpar(col = "black", lwd = 1)
    ))
  expect_pdf_renders(s)
  txt <- svg_text(s, "\n")
  expect_match(txt, 'fill="#aa0000"') # per-sector fill reaches the SVG
})

# roundrect_grob: rounded corners, isotropic radius.

test_that("a rounded rect clips its corners but fills its centre", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_roundrect_grob(
      width = 1,
      height = 1,
      r = 0.4,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  r <- vl_scene_raster(s)
  expect_equal(r[1:3, 4, 4], c(255L, 255L, 255L)) # corner cut away -> background
  expect_equal(r[1:3, 100, 100], c(255L, 0L, 0L)) # centre filled
  expect_equal(r[1:3, 100, 4], c(255L, 0L, 0L)) # mid-top edge is straight -> filled
})

test_that("r = 0 is a plain rectangle (corner filled)", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_roundrect_grob(
      width = 1,
      height = 1,
      r = 0,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  r <- vl_scene_raster(s)
  expect_equal(r[1:3, 3, 3], c(255L, 0L, 0L))
})

test_that("npc radius is isotropic on a non-square rect (corners stay circular)", {
  # A wide, short rounded rect: the corner inset along x and y must be equal
  # (radius resolved against the shorter side), so the rect is symmetric.
  s <- white_scene(4, 2) |>
    vl_draw(vl_roundrect_grob(
      width = 1,
      height = 1,
      r = 0.3,
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  r <- vl_scene_raster(s)
  d <- dim(r) # c(4, 400, 200)
  # symmetric about both axes
  expect_equal(r[3, 5, 100], r[3, d[2] - 4, 100]) # left vs right edge mid-height
  expect_equal(r[3, 200, 5], r[3, 200, d[3] - 4]) # top vs bottom mid-width
})

test_that("the picking outline follows the drawn corners", {
  u <- function(v) vl_unit(v, "pt")
  # On a 144 x 144 px page, a corner of radius r whose arc passes the page
  # centre at angle `a` (y-down) on the top-left corner. Points 1.5 px inside
  # and outside that arc must hit and miss: an outline cutting each corner
  # with 5 points would sit 0.012 r inside the arc.
  probe <- function(r, deg) {
    a <- (180 + deg) * pi / 180
    cxc <- 72 - r * cos(a)
    cyc <- 72 - r * sin(a)
    x0 <- cxc - r
    y0 <- cyc - r
    s <- vl_scene(2, 2, dpi = 72) |>
      vl_draw(vl_roundrect_grob(
        u(x0 + 1.5 * r),
        u(144 - (y0 + 1.5 * r)),
        u(3 * r),
        u(3 * r),
        r = u(r),
        key = "k",
        gp = vl_gpar(fill = "red", col = NA)
      ))
    at <- function(d) {
      length(vl_hit_test(s, 72 - d * cos(a), 72 - d * sin(a), units = "px")) > 0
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

# Segments + general path (winding / even-odd, holes).

ring <- function(cx, cy, r, n = 64) {
  a <- seq(0, 2 * pi, length.out = n)
  list(x = cx + r * cos(a), y = cy + r * sin(a))
}

test_that("segments_grob draws each segment", {
  s <- white_scene() |>
    vl_draw(vl_segments_grob(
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
    white_scene() |>
      vl_draw(vl_path_grob(
        c(o$x, i$x),
        c(o$y, i$y),
        path_id = rep(1:2, each = 64),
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
  tri <- white_scene() |>
    vl_draw(vl_path_grob(
      c(0.5, 0.1, 0.9),
      c(0.9, 0.1, 0.1),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  expect_equal(px(tri, 50, 40)[1:3], c(255L, 0L, 0L))
})

test_that("path strokes its outline with the vl_gpar col + lty", {
  o <- ring(0.5, 0.5, 0.4)
  s <- white_scene() |>
    vl_draw(vl_path_grob(
      o$x,
      o$y,
      gp = vl_gpar(fill = NA, col = "black", lwd = 3)
    ))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L)) # unfilled interior
  expect_true(px(s, 50, 11)[1] < 128L) # stroked boundary near top of ring
})

test_that("SVG path emits fill-rule for even-odd; PDF renders", {
  o <- ring(0.5, 0.5, 0.4)
  i <- ring(0.5, 0.5, 0.18)
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_path_grob(
      c(o$x, i$x),
      c(o$y, i$y),
      path_id = rep(1:2, each = 64),
      rule = "evenodd",
      gp = vl_gpar(fill = "steelblue", col = NA)
    ))
  expect_match(svg_text(s), 'fill-rule="evenodd"')
  expect_pdf_renders(s)
})

test_that("path_grob takes a semantic id and groups rings by path_id", {
  sq <- c(0.1, 0.9, 0.9, 0.1)
  hole <- c(0.4, 0.6, 0.6, 0.4)
  g <- vl_path_grob(
    c(sq, hole),
    c(sq[c(1, 1, 3, 3)], hole[c(1, 1, 3, 3)]),
    path_id = rep(1:2, each = 4),
    rule = "evenodd",
    id = "donut",
    gp = vl_gpar(fill = "black", col = NA)
  )
  expect_equal(g@nper, c(4L, 4L))
  expect_equal(g@id, "donut")
  s <- vl_draw(white_scene(), g)
  expect_match(vl_scene_svg(s), 'data-vellum-id="donut"')
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L)) # the hole
  expect_equal(px(s, 20, 50)[1:3], c(0L, 0L, 0L))
  expect_error(vl_path_grob(sq, sq, id = c("a", "b")), "single value")
})

test_that("an id with one value per point still groups rings, with a warning", {
  withr::local_options(lifecycle_verbosity = "warning")
  x <- c(0.1, 0.9, 0.9, 0.1, 0.4, 0.6, 0.6, 0.4)
  y <- c(0.1, 0.1, 0.9, 0.9, 0.4, 0.4, 0.6, 0.6)
  expect_warning(
    old <- vl_path_grob(x, y, id = rep(1:2, each = 4)),
    "path_id",
    class = "lifecycle_warning_deprecated"
  )
  new <- vl_path_grob(x, y, path_id = rep(1:2, each = 4))
  expect_identical(old, new)
  expect_null(old@id)
  # a package that still passes `id` does not warn its users
  pkg <- new.env(parent = asNamespace("stats"))
  expect_no_warning(eval(
    quote(vl_path_grob(x, y, id = rep(1:2, each = 4))),
    list(x = x, y = y),
    pkg
  ))
})

test_that("svg_grob gives its path the id, key and meta", {
  star <- "M12 2 L15 9 L22 9.3 L16.5 13.8 L18.5 21 L12 17 L5.5 21 L7.5 13.8 L2 9.3 L9 9 Z"
  g <- vl_svg_grob(star, id = "star", key = "k", meta = list(list(n = 1)))
  expect_equal(g@id, "star")
  expect_equal(g@keys, "k")
  expect_equal(g@meta, list(list(n = 1)))
})

test_that("path_grob rejects a path_id of the wrong length", {
  expect_error(
    vl_path_grob(c(0, 1, 1), c(0, 0, 1), path_id = c(1, 1)),
    "one value per point"
  )
})

test_that("path_grob groups non-consecutive path ids into one sub-path (grid-style)", {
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
  s <- white_scene() |>
    vl_draw(vl_path_grob(
      xv,
      yv,
      path_id = idv,
      rule = "evenodd",
      gp = vl_gpar(fill = "steelblue", col = NA)
    ))
  expect_equal(px(s, 50, 12)[1:3], c(70L, 130L, 180L)) # ring filled
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L)) # hole (would fill if mis-grouped)
})

# A non-finite (NA) coordinate breaks a line / drops a primitive, matching grid.

test_that("NA in a line breaks it into separate segments", {
  s <- white_scene(2, 1) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.45, NA, 0.55, 0.9),
      0.5,
      gp = vl_gpar(col = "black", lwd = 3)
    ))
  red <- vl_scene_raster(s)[1, , ]
  expect_lt(min(red[40, ]), 100L) # ink in the left half
  expect_lt(min(red[160, ]), 100L) # ink in the right half
  expect_gt(min(red[100, ]), 200L) # gap across the NA break (no connecting ink)
})

test_that("NA splits a polygon into independent sub-polygons", {
  # Two separate filled triangles in one polygon_grob, separated by NA.
  s <- white_scene(2, 1) |>
    vl_draw(vl_polygon_grob(
      c(0.05, 0.2, 0.35, NA, 0.65, 0.8, 0.95),
      c(0.1, 0.9, 0.1, NA, 0.1, 0.9, 0.1),
      gp = vl_gpar(fill = "black", col = NA)
    ))
  red <- vl_scene_raster(s)[1, , ]
  expect_lt(red[40, 50], 100L) # left triangle filled
  expect_lt(red[160, 50], 100L) # right triangle filled
  expect_gt(red[100, 50], 200L) # gap between them is background
})

test_that("NA-positioned markers and segments are dropped, not drawn at 0", {
  # A marker at NA must not appear at the origin / corner.
  s <- white_scene(2, 2) |>
    vl_draw(vl_points_grob(
      c(0.5, NA),
      c(0.5, NA),
      size = vl_unit(5, "mm"),
      gp = vl_gpar(fill = "black", col = NA)
    ))
  r <- vl_scene_raster(s)
  expect_lt(r[1, 100, 100], 100L) # the valid point is drawn
  expect_equal(r[1:3, 3, 197], c(255L, 255L, 255L)) # bottom-left stays background
})

test_that("vl_hexagon_grob() also takes a per-hexagon gp$fill vector", {
  s <- vl_scene(1, 1, dpi = 40) |>
    vl_draw(vl_hexagon_grob(
      c(0.3, 0.7),
      0.5,
      gp = vl_gpar(fill = c("red", "blue"))
    ))
  expect_no_error(vl_scene_raster(s))
})

test_that("vl_sector_grob() supports a per-sector gp$fill vector", {
  s <- white_scene(1, 1, dpi = 40) |>
    vl_draw(vl_sector_grob(
      theta0 = c(0, pi),
      theta1 = c(pi, 2 * pi),
      r1 = 0.5,
      gp = vl_gpar(fill = c("red", "blue"), col = NA)
    ))
  px <- vl_scene_raster(s)
  expect_equal(px[1:3, 20, 10], c(255L, 0L, 0L)) # top half (theta 0..pi) red
  expect_equal(px[1:3, 20, 30], c(0L, 0L, 255L)) # bottom half blue
})

test_that("a rounded rect turns about its centre, each box by its own angle", {
  box <- function(...) {
    white_scene(2, 2) |>
      vl_draw(vl_roundrect_grob(
        r = 0.05,
        gp = vl_gpar(fill = "red", col = NA),
        name = "box",
        ...
      ))
  }
  # a wide box turned a quarter is the tall box
  turned <- vl_scene_raster(box(width = 0.6, height = 0.2, rot = 90))
  tall <- vl_scene_raster(box(width = 0.2, height = 0.6))
  expect_lt(mean(turned != tall), 0.002)
  # counter-clockwise: a turn of 45 degrees runs up to the right
  diag <- box(width = 0.8, height = 0.1, rot = 45)
  r <- vl_scene_raster(diag)
  expect_equal(r[1:3, 150, 50], c(255L, 0L, 0L)) # top right
  expect_equal(r[1:3, 50, 50], c(255L, 255L, 255L)) # top left
  expect_identical(vl_hit_test(diag, 0.75, 0.75), "box")
  expect_null(vl_hit_test(diag, 0.25, 0.75))
  # one angle per box in a batch
  two <- white_scene(2, 2) |>
    vl_draw(vl_roundrect_grob(
      x = c(0.25, 0.75),
      width = 0.4,
      height = 0.05,
      r = 0,
      rot = c(0, 90),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  r <- vl_scene_raster(two)
  expect_equal(r[1:3, 50, 100], c(255L, 0L, 0L)) # left box lies flat
  expect_equal(r[1:3, 50, 60], c(255L, 255L, 255L))
  expect_equal(r[1:3, 150, 70], c(255L, 0L, 0L)) # right box stands up
  # the vector backends draw it turned too
  expect_pdf_renders(diag)
  expect_false(identical(
    svg_text(diag, "\n"),
    svg_text(box(width = 0.8, height = 0.1), "\n")
  ))
  expect_error(vl_roundrect_grob(rot = NA), "finite")
})

test_that("a rounded rect turned 45 degrees reports its outline, not its box", {
  s <- vl_scene(2, 2, dpi = 72) |>
    vl_draw(vl_roundrect_grob(
      width = 0.8,
      height = 0.1,
      r = 0,
      rot = 45,
      key = "k",
      gp = vl_gpar(fill = "red", col = NA)
    ))
  g <- vl_element_geometry(s)
  expect_gt(nrow(g), 2L)
  # every corner of the thin bar lies 7.2 px (half its height) from the
  # diagonal through the centre, where the upright box's corners would not
  d <- abs((g$x - 72) - (72 - g$y)) / sqrt(2)
  expect_equal(max(d), 7.2, tolerance = 0.01)
  # an upright one still reports its two corners
  up <- vl_scene(2, 2, dpi = 72) |>
    vl_draw(vl_roundrect_grob(width = 0.8, height = 0.1, key = "k"))
  expect_identical(nrow(vl_element_geometry(up)), 2L)
})

test_that("a turned rounded rect's outline is the turned box", {
  s <- vl_scene(2, 2, dpi = 72) |>
    vl_draw(vl_roundrect_grob(
      width = 0.5,
      height = 0.1,
      r = 0,
      rot = 90,
      key = "k",
      gp = vl_gpar(fill = "red", col = NA)
    ))
  g <- vl_element_geometry(s)
  # 0.1 x 0.5 of a 144 px page, standing up
  expect_equal(diff(range(g$x)), 14.4, tolerance = 0.01)
  expect_equal(diff(range(g$y)), 72, tolerance = 0.01)
})

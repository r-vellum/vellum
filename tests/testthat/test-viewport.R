test_that("deeply nested clips render correctly (clip-mask cache eviction)", {
  # More nested clips than the backend's clip-mask LRU capacity, so the cache
  # evicts and recomputes masks mid-walk; output must stay correct regardless.
  s <- vl_scene(3, 3, dpi = 100, bg = "white")
  for (i in seq_len(12)) {
    s <- push(s, vl_viewport(width = 0.92, height = 0.92, clip = TRUE))
  }
  s <- draw(s, circle_grob(r = 2, gp = vl_gpar(fill = "tomato", col = NA)))
  centre <- px(s, 150, 150)[1:3]
  corner <- px(s, 3, 3)[1:3] # outside every clip -> background
  expect_gt(centre[1], 200) # tomato: high red...
  expect_lt(centre[3], 120) # ...low blue
  expect_equal(corner, c(255L, 255L, 255L))
})

test_that("a nested viewport places drawing in the right region", {
  # child centred in the top-left quadrant (npc y=0.75 is near the top)
  s <- vl_scene(width = 1, height = 1, dpi = 100, bg = "white") |>
    push(vl_viewport(x = 0.25, y = 0.75, width = 0.5, height = 0.5)) |>
    draw(rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L)) # inside child
  expect_equal(px(s, 75, 75)[1:3], c(255L, 255L, 255L)) # opposite quadrant
})

test_that("viewport rotation turns a square into a diamond", {
  s <- vl_scene(width = 1, height = 1, dpi = 100, bg = "white") |>
    push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.5,
      height = 0.5,
      angle = 45
    )) |>
    draw(rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L)) # centre painted
  # a corner of the *unrotated* bounding box is outside the diamond
  expect_equal(px(s, 70, 70)[1:3], c(255L, 255L, 255L))
})

test_that("clip=TRUE confines drawing to the viewport rectangle", {
  s <- vl_scene(width = 1, height = 1, dpi = 100, bg = "white") |>
    push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.4,
      height = 0.4,
      clip = TRUE
    )) |>
    draw(circle_grob(r = 0.9, gp = vl_gpar(fill = "blue", col = NA))) # bigger than the viewport
  expect_equal(px(s, 50, 50)[1:3], c(0L, 0L, 255L)) # inside viewport
  # the circle reaches here, but it is above the viewport (top edge ~ y=30)
  expect_equal(px(s, 50, 20)[1:3], c(255L, 255L, 255L))
})

test_that("nested clips intersect", {
  s <- vl_scene(width = 1, height = 1, dpi = 100, bg = "white") |>
    push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.6,
      height = 0.6,
      clip = TRUE
    )) |>
    push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.5,
      height = 1.5,
      clip = TRUE
    )) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) # fills inner vp, clipped to intersection
  # vertically inside both, horizontally inside both -> painted
  expect_equal(px(s, 50, 50)[1:3], c(0L, 0L, 255L))
  # near top: inside the tall inner vp but OUTSIDE the outer vp (clipped away)
  expect_equal(px(s, 50, 10)[1:3], c(255L, 255L, 255L))
})

test_that("vl_gpar fill inherits from the enclosing viewport and can be overridden", {
  s <- vl_scene(width = 1, height = 1, dpi = 100, bg = "white") |>
    push(vl_viewport(gp = vl_gpar(fill = "red"))) |>
    draw(rect_grob(x = 0.25, width = 0.4, gp = vl_gpar(col = NA))) |> # inherit -> red
    draw(rect_grob(
      x = 0.75,
      width = 0.4,
      gp = vl_gpar(fill = "blue", col = NA)
    )) # override -> blue
  expect_equal(px(s, 25, 50)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 50)[1:3], c(0L, 0L, 255L))
})

test_that("alpha multiplies down the viewport tree", {
  s <- vl_scene(width = 1, height = 1, dpi = 100, bg = "white") |>
    push(vl_viewport(gp = vl_gpar(alpha = 0.5))) |>
    draw(rect_grob(gp = vl_gpar(fill = "black", col = NA, alpha = 0.5))) # 0.5 * 0.5 = 0.25
  p <- px(s, 50, 50)
  expect_equal(p[4], 255L) # opaque over white
  # 0.25 black over white -> ~191 grey
  expect_true(all(abs(p[1:3] - 191L) <= 2L))
})

test_that("native positions account for a non-zero / negative scale origin", {
  s <- vl_scene(width = 1, height = 1, dpi = 100, bg = "white") |>
    push(vl_viewport(xscale = c(-10, 10), yscale = c(-10, 10))) |>
    # native (0, 0) is the centre of a symmetric scale -> device centre
    draw(rect_grob(
      x = vl_unit(0, "native"),
      y = vl_unit(0, "native"),
      width = vl_unit(4, "native"),
      height = vl_unit(4, "native"),
      gp = vl_gpar(fill = "red", col = NA)
    )) |>
    # native y = 8 -> npc (8+10)/20 = 0.9 -> near the top of the device
    draw(rect_grob(
      x = vl_unit(0, "native"),
      y = vl_unit(8, "native"),
      width = vl_unit(4, "native"),
      height = vl_unit(2, "native"),
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 50, 10)[1:3], c(0L, 0L, 255L))
})

test_that("a single pushed viewport with native scales draws correctly", {
  s <- vl_scene(width = 1, height = 1, dpi = 100, bg = "white") |>
    push(vl_viewport(xscale = c(0, 10), yscale = c(0, 10))) |>
    draw(rect_grob(
      x = vl_unit(5, "native"),
      y = vl_unit(5, "native"),
      width = vl_unit(4, "native"),
      height = vl_unit(4, "native"),
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  expect_equal(px(s, 50, 50)[1:3], c(0L, 0L, 255L))
})

test_that("vl_viewport() rejects non-positive row/col", {
  expect_error(vl_viewport(row = 0), "positive whole number")
  expect_error(vl_viewport(col = -1), "positive whole number")
  expect_error(vl_viewport(row = NA_integer_), "positive whole number")
  expect_error(vl_viewport(row = 1.5), "positive whole number")
  expect_error(vl_viewport(rowspan = NA), "`rowspan`")
  expect_silent(vl_viewport(row = 1, col = 2))
  expect_silent(vl_viewport()) # NULL row/col is fine
})

test_that("vl_viewport() rejects a non-finite or malformed native scale", {
  expect_error(vl_viewport(yscale = c(NA, 1)), "`yscale` must be finite")
  expect_error(vl_viewport(xscale = c(0, Inf)), "`xscale` must be finite")
  expect_error(vl_viewport(xscale = 1), "length 2")
  expect_error(vl_viewport(xscale = "a"), "length 2")
  expect_error(vl_scene(yscale = c(2, NA)), "`yscale` must be finite")
  expect_silent(vl_viewport(xscale = c(10, 0))) # reversed is fine
  # Zero width is legitimate (an empty discrete axis); it falls back at render.
  expect_silent(vl_viewport(xscale = c(0.5, 0.5)))
})

test_that("a degenerate or non-finite native scale falls back instead of vanishing", {
  # zero-span x scale + non-finite y scale would yield NaN native coords (which
  # tiny-skia silently drops); the resolver falls back to (0, 1) so npc still draws.
  # The constructor refuses a non-finite scale, so force that in afterwards.
  vp <- vl_viewport(xscale = c(0, 0))
  vp@yscale <- c(NA_real_, 1)
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    push(vp) |>
    draw(rect_grob(gp = vl_gpar(fill = "red", col = NA))) |>
    pop()
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L))
})

# P5: text vectorisation + arbitrary path clipping.

px <- function(scene, x, y) .scene_to_backend(scene)$pixel(x, y)

test_that("a multi-label text grob draws each label at its position", {
  s <- vl_scene(3, 1, dpi = 100, bg = "white") |>
    draw(text_grob(
      c("AAA", "BBB", "CCC"),
      x = c(0.2, 0.5, 0.8),
      y = 0.5,
      gp = vl_gpar(fontsize = 20, col = "black")
    ))
  near <- function(cx) {
    any(vapply(
      seq(cx - 12, cx + 12),
      function(xx) px(s, xx, 50)[1] < 128L,
      logical(1)
    ))
  }
  expect_true(near(60)) # "AAA" around x=0.2*300
  expect_true(near(150)) # "BBB"
  expect_true(near(240)) # "CCC"
})

test_that("text recycles a scalar position across labels", {
  s <- vl_scene(2, 2, dpi = 100, bg = "white") |>
    draw(text_grob(
      c("X", "Y"),
      x = 0.5,
      y = c(0.3, 0.7),
      gp = vl_gpar(fontsize = 20)
    ))
  expect_no_error(.scene_to_backend(s)$pixel(1, 1))
})

test_that("a polygon clip restricts drawing to the polygon", {
  tri <- polygon_grob(x = c(0.5, 0.1, 0.9), y = c(0.9, 0.1, 0.1))
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    push(vl_viewport(clip = tri)) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  expect_equal(px(s, 50, 40)[1:3], c(0L, 0L, 255L)) # inside triangle
  expect_equal(px(s, 10, 90)[1:3], c(255L, 255L, 255L)) # outside (top-left corner)
})

test_that("an even-odd path clip leaves a hole", {
  ring <- function(r, n = 48) {
    a <- seq(0, 2 * pi, length.out = n)
    list(x = 0.5 + r * cos(a), y = 0.5 + r * sin(a))
  }
  o <- ring(0.45)
  i <- ring(0.2)
  clip <- path_grob(
    c(o$x, i$x),
    c(o$y, i$y),
    id = rep(1:2, each = 48),
    rule = "evenodd"
  )
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    push(vl_viewport(clip = clip)) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  expect_equal(px(s, 50, 12)[1:3], c(0L, 0L, 255L)) # on the ring band
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L)) # centre hole clipped out
})

test_that("rectangular clip still works (regression)", {
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    push(vl_viewport(width = 0.4, height = 0.4, clip = TRUE)) |>
    draw(rect_grob(gp = vl_gpar(fill = "red", col = NA))) |>
    pop()
  expect_equal(px(s, 50, 50)[1:3], c(255L, 0L, 0L)) # centre, inside viewport
  expect_equal(px(s, 5, 5)[1:3], c(255L, 255L, 255L)) # outside the clipped viewport
})

test_that("SVG emits a clipPath for a polygon clip; PDF renders", {
  tri <- polygon_grob(x = c(0.5, 0.1, 0.9), y = c(0.9, 0.1, 0.1))
  s <- vl_scene(1, 1, dpi = 100) |>
    push(vl_viewport(clip = tri)) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  fsvg <- withr::local_tempfile(fileext = ".svg")
  render(s, fsvg)
  expect_match(paste(readLines(fsvg, warn = FALSE), collapse = ""), "<clipPath")
  fpdf <- withr::local_tempfile(fileext = ".pdf")
  expect_no_error(render(s, fpdf))
  expect_equal(rawToChar(readBin(fpdf, "raw", 5)), "%PDF-")
})

test_that("an unsupported clip grob errors clearly", {
  s <- vl_scene(1, 1) |>
    push(vl_viewport(clip = circle_grob(r = 0.4))) |>
    draw(rect_grob())
  expect_error(.scene_to_backend(s), "polygon_grob")
})

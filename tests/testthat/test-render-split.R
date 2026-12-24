# The split render. `layer = "keyed"` draws only keyed marks on a
# transparent page; `layer = "unkeyed"` draws the rest. Overlaid, they must
# reproduce the full render.

# A plot-like scene: background, gridlines, keyed points inside a clipped,
# masked, half-transparent panel, keyed segments, and unkeyed furniture
# (axis line, title text) that does not overlap the marks.
.split_scene <- function() {
  set.seed(42)
  n <- 300
  white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(
      x = 0.55,
      y = 0.5,
      width = 0.8,
      height = 0.7,
      gp = vl_gpar(fill = "grey95", col = NA)
    )) |>
    vl_draw(vl_segments_grob(
      x0 = seq(0.2, 0.9, by = 0.1),
      y0 = 0.15,
      x1 = seq(0.2, 0.9, by = 0.1),
      y1 = 0.85,
      gp = vl_gpar(col = "white", lwd = 2)
    )) |>
    vl_push(vl_viewport(
      x = 0.55,
      y = 0.5,
      width = 0.8,
      height = 0.7,
      clip = TRUE,
      alpha = 0.8,
      mask = vl_as_mask(vl_circle_grob(r = 0.6, gp = vl_gpar(fill = "black")))
    )) |>
    vl_draw(vl_points_grob(
      x = runif(n, -0.1, 1.1),
      y = runif(n),
      size = 1.2,
      gp = vl_gpar(fill = "steelblue", col = "navy", alpha = 0.7),
      key = paste0("p", seq_len(n))
    )) |>
    vl_draw(vl_segments_grob(
      x0 = c(0.1, 0.2),
      y0 = c(0.1, 0.9),
      x1 = c(0.9, 0.8),
      y1 = c(0.9, 0.1),
      gp = vl_gpar(col = "firebrick", lwd = 3),
      key = c("s1", "s2")
    )) |>
    vl_pop() |>
    vl_draw(vl_lines_grob(
      c(0.15, 0.15),
      c(0.15, 0.85),
      gp = vl_gpar(lwd = 1.5)
    )) |>
    vl_draw(vl_text_grob("title", x = 0.5, y = 0.95))
}

.png_arr <- function(bytes) {
  a <- png::readPNG(bytes) # [y, x, channel], 0..1
  if (dim(a)[3] == 3) {
    a <- array(c(a, rep(1, prod(dim(a)[1:2]))), c(dim(a)[1:2], 4))
  }
  a
}

# Porter-Duff source-over of straight-alpha `top` onto `bot` (both [y, x, 4]).
.over <- function(top, bot) {
  ta <- top[,, 4]
  ba <- bot[,, 4]
  oa <- ta + ba * (1 - ta)
  out <- bot
  for (k in 1:3) {
    num <- top[,, k] * ta + bot[,, k] * ba * (1 - ta)
    out[,, k] <- ifelse(oa > 0, num / oa, 0)
  }
  out[,, 4] <- oa
  out
}

test_that("keyed over unkeyed reproduces the full PNG render", {
  skip_if_not_installed("png")
  s <- .split_scene()
  full <- .png_arr(vl_scene_png(s))
  keyed <- .png_arr(vl_scene_png(s, layer = "keyed"))
  unkeyed <- .png_arr(vl_scene_png(s, layer = "unkeyed"))
  expect_identical(dim(keyed), dim(full))
  expect_identical(dim(unkeyed), dim(full))
  # The two layers really are different parts of the picture.
  expect_gt(sum(keyed[,, 4] > 0), 1000)
  expect_lt(sum(keyed[,, 4] > 0), 0.9 * prod(dim(full)[1:2]))
  expect_true(all(unkeyed[,, 4] == 1)) # opaque page background
  comp <- .over(keyed, unkeyed)
  d <- abs(comp - full)
  # Antialiasing/rounding only: an 8-bit step or two, never a missing mark.
  expect_lt(max(d), 3 / 255)
  expect_lt(mean(d), 0.2 / 255)
})

test_that("the keyed layer keeps its clip, mask and group opacity", {
  skip_if_not_installed("png")
  s <- .split_scene()
  keyed <- .png_arr(vl_scene_png(s, layer = "keyed"))
  full <- .png_arr(vl_scene_png(s))
  h <- dim(keyed)[1]
  w <- dim(keyed)[2]
  # Points at x < 0 / x > 1 in the panel are clipped away: nothing left of
  # the panel (x < 0.15 of the page) or right of it (x > 0.95).
  expect_true(all(keyed[, seq_len(floor(0.14 * w)), 4] == 0))
  expect_true(all(keyed[, seq(ceiling(0.96 * w), w), 4] == 0))
  # The mask's circle cuts the panel corners off.
  corner <- keyed[
    seq(ceiling(0.16 * h), ceiling(0.2 * h)),
    seq(ceiling(0.16 * w), ceiling(0.2 * w)),
    4
  ]
  expect_true(all(corner == 0))
  # Group alpha 0.8 x point alpha 0.7: no keyed pixel is fully opaque.
  expect_lt(max(keyed[,, 4]), 0.95)
})

test_that("a layer render never poisons the memoised full render", {
  skip_if_not_installed("png")
  s <- .split_scene()
  before <- vl_scene_png(s)
  vl_scene_png(s, layer = "keyed")
  vl_scene_png(s, layer = "unkeyed")
  expect_identical(vl_scene_png(s), before)
})

test_that("an unkeyed scene has an empty keyed layer and a full unkeyed one", {
  skip_if_not_installed("png")
  s <- white_scene(2, 2, dpi = 72) |>
    vl_draw(vl_circle_grob(gp = vl_gpar(fill = "tomato")))
  expect_true(all(.png_arr(vl_scene_png(s, layer = "keyed"))[,, 4] == 0))
  expect_identical(vl_scene_png(s, layer = "unkeyed"), vl_scene_png(s))
})

test_that("vl_scene_svg() splits the same way", {
  s <- .split_scene()
  full <- vl_scene_svg(s)
  unkeyed <- vl_scene_svg(s, layer = "unkeyed")
  keyed <- vl_scene_svg(s, layer = "keyed")
  n_key <- function(x) {
    lengths(regmatches(x, gregexpr("data-key=", x, fixed = TRUE)))
  }
  expect_equal(n_key(unkeyed), 0)
  expect_equal(n_key(keyed), n_key(full))
  expect_gt(n_key(keyed), 300)
  # Same page: identical root element (size + viewBox).
  root <- function(x) regmatches(x, regexpr("<svg[^>]*>", x))
  expect_identical(root(keyed), root(full))
  expect_identical(root(unkeyed), root(full))
  # Furniture stays with the unkeyed layer; the keyed one has no background.
  expect_match(unkeyed, ">title<", fixed = TRUE)
  expect_false(grepl(">title<", keyed, fixed = TRUE))
  expect_false(grepl('fill="#FFFFFF"', keyed, fixed = TRUE))
  # The keyed marks keep their clip and mask.
  expect_match(keyed, "clip-path=", fixed = TRUE)
  expect_match(keyed, "mask=", fixed = TRUE)
})

test_that("unkeyed SVG furniture composited under the keyed PNG matches the full render", {
  skip_if_not_installed("png")
  skip_if_not_installed("rsvg")
  s <- .split_scene()
  dims <- dim(.png_arr(vl_scene_png(s)))
  ras <- function(svg) {
    .png_arr(rsvg::rsvg_png(charToRaw(svg), width = dims[2], height = dims[1]))
  }
  full <- ras(vl_scene_svg(s, text = "outline"))
  comp <- .over(
    .png_arr(vl_scene_png(s, layer = "keyed")),
    ras(vl_scene_svg(s, text = "outline", layer = "unkeyed"))
  )
  expect_identical(dim(comp), dim(full))
  # Two different rasterisers (librsvg, tiny-skia) disagree on antialiasing
  # only; a misplaced layer would differ by whole marks.
  expect_lt(mean(abs(comp - full)), 2 / 255)
})

test_that("layer is validated", {
  s <- vl_scene(1, 1)
  expect_error(vl_scene_png(s, layer = "marks"), "should be one of")
  expect_error(vl_scene_svg(s, layer = "nope"), "should be one of")
})

test_that("panels narrows the mark layer to keyed marks in those panels", {
  skip_if_not_installed("png")
  # Two named panels, each with a keyed batch: "data" and "legend".
  s <- white_scene(4, 2, dpi = 72) |>
    vl_push(vl_viewport(x = 0.25, width = 0.5, name = "data")) |>
    vl_draw(vl_points_grob(
      0.5,
      0.5,
      size = 5,
      key = "d1",
      gp = vl_gpar(fill = "red")
    )) |>
    vl_pop() |>
    vl_push(vl_viewport(x = 0.75, width = 0.5, name = "legend")) |>
    vl_draw(vl_points_grob(
      0.5,
      0.5,
      size = 5,
      key = "l1",
      gp = vl_gpar(fill = "blue")
    )) |>
    vl_pop()
  expect_setequal(vl_scene_model(s)$elements$panel, c("data", "legend"))
  k <- vl_scene_svg(s, layer = "keyed", panels = "data")
  u <- vl_scene_svg(s, layer = "unkeyed", panels = "data")
  expect_match(k, 'data-key="d1"', fixed = TRUE)
  expect_false(grepl('data-key="l1"', k, fixed = TRUE))
  expect_match(u, 'data-key="l1"', fixed = TRUE)
  expect_false(grepl('data-key="d1"', u, fixed = TRUE))
  # Still complements in pixels.
  full <- .png_arr(vl_scene_png(s))
  comp <- .over(
    .png_arr(vl_scene_png(s, layer = "keyed", panels = "data")),
    .png_arr(vl_scene_png(s, layer = "unkeyed", panels = "data"))
  )
  expect_lt(max(abs(comp - full)), 3 / 255)
  # No listed panel matches: an empty mark layer.
  expect_true(all(
    .png_arr(vl_scene_png(s, layer = "keyed", panels = "nope"))[,, 4] == 0
  ))
  expect_error(vl_scene_png(s, layer = "keyed", panels = 1), "panels")
})

# Paint-order split of the unkeyed layer.
.order_scene <- function() {
  white_scene(4, 2, dpi = 72) |>
    vl_push(vl_viewport(x = 0.25, width = 0.5, name = "p1", clip = TRUE)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey90", col = NA))) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.5, 0.7),
      0.5,
      size = 8,
      key = c("a", "b", "c"),
      gp = vl_gpar(fill = "red", col = NA)
    )) |>
    # An annotation over the points, between two keyed batches.
    vl_draw(vl_text_grob("between", x = 0.5, y = 0.8)) |>
    vl_draw(vl_points_grob(
      0.5,
      0.2,
      size = 8,
      key = "d",
      gp = vl_gpar(fill = "red")
    )) |>
    vl_draw(vl_lines_grob(
      c(0, 1),
      c(0.5, 0.5),
      gp = vl_gpar(col = "blue", lwd = 4)
    )) |>
    vl_pop() |>
    # A second facet painted after p1's marks: its background stays below.
    vl_push(vl_viewport(x = 0.75, width = 0.5, name = "p2")) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey80", col = NA))) |>
    vl_draw(vl_text_grob("facet2bg", x = 0.5, y = 0.9)) |>
    vl_draw(vl_points_grob(
      0.5,
      0.5,
      size = 8,
      key = "e",
      gp = vl_gpar(fill = "red")
    )) |>
    vl_draw(vl_text_grob("facet2top", x = 0.5, y = 0.1)) |>
    vl_pop() |>
    vl_draw(vl_text_grob("caption", x = 0.5, y = 0.02))
}

test_that("layer choices are visible for feature detection", {
  ch <- eval(formals(vl_scene_png)$layer)
  expect_true(all(c("unkeyed_below", "unkeyed_above") %in% ch))
  expect_identical(eval(formals(vl_scene_svg)$layer), ch)
})

test_that("unkeyed_below/above split the furniture by paint order per panel", {
  s <- .order_scene()
  below <- vl_scene_svg(s, layer = "unkeyed_below")
  above <- vl_scene_svg(s, layer = "unkeyed_above")
  has <- function(x, t) grepl(paste0(">", t, "<"), x, fixed = TRUE)
  expect_true(has(below, "facet2bg"))
  expect_false(has(above, "facet2bg"))
  for (t in c("between", "facet2top", "caption")) {
    expect_true(has(above, t), label = t)
    expect_false(has(below, t), label = t)
  }
  expect_false(grepl("data-key=", below, fixed = TRUE))
  expect_false(grepl("data-key=", above, fixed = TRUE))
  # The above layer has no page background; the below layer keeps it.
  expect_false(grepl('fill="#FFFFFF"', above, fixed = TRUE))
  # The overlay keeps the panel clip around the annotation.
  expect_match(above, "clip-path=", fixed = TRUE)
})

test_that("below + keyed + above reproduces the full render", {
  skip_if_not_installed("png")
  s <- .order_scene()
  full <- .png_arr(vl_scene_png(s))
  comp <- .over(
    .png_arr(vl_scene_png(s, layer = "unkeyed_above")),
    .over(
      .png_arr(vl_scene_png(s, layer = "keyed")),
      .png_arr(vl_scene_png(s, layer = "unkeyed_below"))
    )
  )
  expect_lt(max(abs(comp - full)), 3 / 255)
  # The old two-layer stack loses the line drawn over the points.
  two <- .over(
    .png_arr(vl_scene_png(s, layer = "keyed")),
    .png_arr(vl_scene_png(s, layer = "unkeyed"))
  )
  expect_gt(max(abs(two - full)), 0.5)
  # below + above is exactly unkeyed.
  expect_lt(
    max(abs(
      .over(
        .png_arr(vl_scene_png(s, layer = "unkeyed_above")),
        .png_arr(vl_scene_png(s, layer = "unkeyed_below"))
      ) -
        .png_arr(vl_scene_png(s, layer = "unkeyed"))
    )),
    3 / 255
  )
})

test_that("panels changes which marks set the paint-order threshold", {
  s <- .order_scene()
  # With p1 not in the mark layer, p1's keyed points are furniture, so p1's
  # annotation still comes after them but no mark precedes it in p1.
  above <- vl_scene_svg(s, layer = "unkeyed_above", panels = "p2")
  below <- vl_scene_svg(s, layer = "unkeyed_below", panels = "p2")
  expect_false(grepl(">between<", above, fixed = TRUE))
  expect_match(below, 'data-key="a"', fixed = TRUE)
  expect_match(above, ">facet2top<", fixed = TRUE)
})

test_that("an unkeyed scene is all below", {
  skip_if_not_installed("png")
  s <- white_scene(2, 2, dpi = 72) |>
    vl_draw(vl_circle_grob(gp = vl_gpar(fill = "tomato")))
  expect_identical(vl_scene_png(s, layer = "unkeyed_below"), vl_scene_png(s))
  expect_true(all(
    .png_arr(vl_scene_png(s, layer = "unkeyed_above"))[,, 4] == 0
  ))
})

# The flagged-marks layer. Three overlapping discs: `a` and `c` are
# drawn exactly from the display list, `b` (under a mask) is flagged and sits
# between them in paint order; a keyed label is flagged too, after `c`.
.flag_scene <- function(keys = c("a", "b", "c", "t")) {
  k <- function(x) if (x %in% keys) x else NULL
  white_scene(4, 3, dpi = 72) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey95", col = NA))) |>
    vl_draw(vl_circle_grob(
      x = 0.3,
      y = 0.5,
      r = 0.2,
      gp = vl_gpar(fill = "steelblue", col = NA),
      key = k("a")
    )) |>
    vl_push(vl_viewport(
      mask = vl_as_mask(vl_rect_grob(width = 0.9, gp = vl_gpar(fill = "black")))
    )) |>
    vl_draw(vl_circle_grob(
      x = 0.45,
      y = 0.5,
      r = 0.2,
      gp = vl_gpar(fill = "gold", col = NA),
      key = k("b")
    )) |>
    vl_pop() |>
    vl_draw(vl_circle_grob(
      x = 0.6,
      y = 0.5,
      r = 0.2,
      gp = vl_gpar(fill = "tomato", col = NA),
      key = k("c")
    )) |>
    vl_draw(vl_text_grob("lab", x = 0.85, y = 0.85, key = k("t")))
}

test_that("the display list numbers the flagged runs in paint order", {
  dl <- vl_scene_display_list(.flag_scene(), version = 2L)
  run <- .dl_col(dl$record$run)
  flags <- .dl_col(dl$record$flags)
  keys <- as.character(dl$keys)[.dl_col(dl$record$key) + 1L]
  expect_identical(dl$runs, 2L)
  expect_equal(run[keys == "a"], 0)
  expect_equal(run[keys == "b"], 1)
  expect_equal(run[keys == "c"], 0)
  expect_true(all(run[keys == "t"] == 2))
  expect_true(all(flags[run > 0] != 0))
  # version 1 lists carry no runs
  expect_null(vl_scene_display_list(.flag_scene())$record$run)
  # no flagged mark, no run
  plain <- vl_scene_display_list(.flag_scene(c("a", "c")), version = 2L)
  expect_identical(plain$runs, 0L)
})

test_that("keyed_flagged draws only the flagged marks, run by run", {
  skip_if_not_installed("png")
  s <- .flag_scene()
  r1 <- .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 1))
  r2 <- .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 2))
  all <- .png_arr(vl_scene_png(s, layer = "keyed_flagged"))
  # run 1 is the masked disc alone, exactly as a keyed layer of just `b` draws it
  only_b <- .png_arr(vl_scene_png(.flag_scene("b"), layer = "keyed"))
  expect_lt(max(abs(r1 - only_b)), 1 / 255)
  only_t <- .png_arr(vl_scene_png(.flag_scene("t"), layer = "keyed"))
  expect_lt(max(abs(r2 - only_t)), 1 / 255)
  # every run together; the page is transparent
  expect_lt(max(abs(.over(r2, r1) - all)), 1 / 255)
  expect_equal(all[1, 1, 4], 0)
  # nothing past the last run
  expect_true(all(
    .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 3))[,, 4] == 0
  ))
  # no flagged marks: an empty layer
  expect_true(all(
    .png_arr(vl_scene_png(.flag_scene(c("a", "c")), layer = "keyed_flagged"))[,,
      4
    ] ==
      0
  ))
})

test_that("compositing the runs between the exact marks keeps the paint order", {
  skip_if_not_installed("png")
  s <- .flag_scene()
  keyed <- .png_arr(vl_scene_png(s, layer = "keyed"))
  a <- .png_arr(vl_scene_png(.flag_scene("a"), layer = "keyed"))
  c <- .png_arr(vl_scene_png(.flag_scene("c"), layer = "keyed"))
  r1 <- .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 1))
  r2 <- .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 2))
  # a, run 1, c, run 2 (what a client drawing a and c itself does)
  comp <- .over(r2, .over(c, .over(r1, a)))
  expect_lt(max(abs(comp - keyed)), 3 / 255)
  # one flagged image over all the exact marks gets the overlap wrong
  wrong <- .over(.over(r2, r1), .over(c, a))
  expect_gt(max(abs(wrong - keyed)), 0.3)
})

# An exact disc, a multiplied disc, a screened disc (two blend roots), an
# exact disc over them.
.blend_scene <- function(keys = c("a", "b", "d", "c"), blend = TRUE) {
  k <- function(x) if (x %in% keys) x else NULL
  bl <- function(m) if (blend) m else NULL
  white_scene(4, 3, dpi = 72) |>
    vl_draw(vl_circle_grob(
      0.3,
      0.5,
      r = 0.2,
      gp = vl_gpar(fill = "steelblue", col = NA),
      key = k("a")
    )) |>
    vl_push(vl_viewport(blend = bl("multiply"))) |>
    vl_draw(vl_circle_grob(
      0.42,
      0.5,
      r = 0.2,
      gp = vl_gpar(fill = "gold", col = NA),
      key = k("b")
    )) |>
    vl_pop() |>
    vl_push(vl_viewport(blend = bl("screen"))) |>
    vl_draw(vl_circle_grob(
      0.54,
      0.5,
      r = 0.2,
      gp = vl_gpar(fill = "#cc3366", col = NA),
      key = k("d")
    )) |>
    vl_pop() |>
    vl_draw(vl_circle_grob(
      0.66,
      0.5,
      r = 0.2,
      gp = vl_gpar(fill = "tomato", col = NA),
      key = k("c")
    ))
}

# W3C separable blending of straight-alpha `top` onto `bot` ([y, x, 4]).
.blend_over <- function(top, bot, mode) {
  as <- top[,, 4]
  ab <- bot[,, 4]
  ao <- as + ab * (1 - as)
  out <- bot
  for (k in 1:3) {
    cs <- top[,, k]
    cb <- bot[,, k]
    b <- switch(mode, multiply = cb * cs, screen = cb + cs - cb * cs)
    num <- as * (1 - ab) * cs + as * ab * b + (1 - as) * ab * cb
    out[,, k] <- ifelse(ao > 0, num / ao, 0)
  }
  out[,, 4] <- ao
  out
}

test_that("runs split at blend roots and report their blend mode", {
  dl <- vl_scene_display_list(.blend_scene(), version = 2L)
  run <- .dl_col(dl$record$run)
  keys <- as.character(dl$keys)[.dl_col(dl$record$key) + 1L]
  expect_identical(dl$runs, 2L)
  expect_equal(run[keys == "b"], 1)
  expect_equal(run[keys == "d"], 2)
  expect_identical(dl$run_blend, c("multiply", "screen"))
  # runs without a blend root composite normally
  expect_identical(
    vl_scene_display_list(.flag_scene(), version = 2L)$run_blend,
    c("normal", "normal")
  )
  # a blend inside an opacity group blends within that group's raster: the
  # run (the whole group) composites normally
  inner <- vl_scene(2, 2, dpi = 72) |>
    vl_push(vl_viewport(alpha = 0.5)) |>
    vl_draw(vl_circle_grob(0.4, 0.5, r = 0.2, key = "w")) |>
    vl_push(vl_viewport(blend = "screen")) |>
    vl_draw(vl_circle_grob(0.5, 0.5, r = 0.2, key = "x")) |>
    vl_pop() |>
    vl_pop()
  inner_dl <- vl_scene_display_list(inner, version = 2L)
  expect_identical(inner_dl$runs, 1L)
  expect_identical(inner_dl$run_blend, "normal")
  # version 1 lists carry no run_blend
  expect_null(vl_scene_display_list(.blend_scene())$run_blend)
})

test_that("a blend run's raster is its marks unblended; blending it reproduces the keyed layer", {
  skip_if_not_installed("png")
  s <- .blend_scene()
  r1 <- .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 1))
  r2 <- .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 2))
  # blended against the transparent page, each root is just its marks
  expect_lt(
    max(abs(
      r1 -
        .png_arr(vl_scene_png(
          .blend_scene("b", blend = FALSE),
          layer = "keyed"
        ))
    )),
    1 / 255
  )
  expect_lt(
    max(abs(
      r2 -
        .png_arr(vl_scene_png(
          .blend_scene("d", blend = FALSE),
          layer = "keyed"
        ))
    )),
    1 / 255
  )
  # a client drawing a, blending run 1 (multiply) and run 2 (screen), then c
  a <- .png_arr(vl_scene_png(.blend_scene("a"), layer = "keyed"))
  c <- .png_arr(vl_scene_png(.blend_scene("c"), layer = "keyed"))
  keyed <- .png_arr(vl_scene_png(s, layer = "keyed"))
  comp <- .over(c, .blend_over(r2, .blend_over(r1, a, "multiply"), "screen"))
  expect_lt(max(abs(comp - keyed)), 3 / 255)
  # composited normally instead, the overlaps come out wrong
  wrong <- .over(c, .over(r2, .over(r1, a)))
  expect_gt(max(abs(wrong - keyed)), 0.1)
})

# Wrap every blend viewport's group in a plain group (no mask, opacity, blend
# or effect), which `compile()` never emits itself. Compiled backends
# are cached by content id, so the cache is off while it is in place.
local_plain_groups <- function(env = parent.frame()) {
  withr::local_options(vellum.cache = FALSE, .local_envir = env)
  orig <- compile
  testthat::local_mocked_bindings(
    compile = function(node, scene) {
      blend <- isTRUE(tryCatch(!is.null(node@vp@blend), error = function(e) {
        FALSE
      }))
      if (!blend) {
        return(orig(node, scene))
      }
      scene$group_start(-1L, 1, 0L, 0, numeric(0))
      orig(node, scene)
      scene$group_end()
    },
    .env = env
  )
}

test_that("a plain group isolates nothing: a blend inside it blends with the page", {
  skip_if_not_installed("png")
  direct <- .png_arr(vl_scene_png(.blend_scene()))
  direct_svg <- vl_scene_svg(.blend_scene())
  direct_runs <- vl_scene_display_list(.blend_scene(), version = 2L)$run_blend
  local_plain_groups()
  s <- .blend_scene()
  # the groups are there: the SVG wraps each blend group in one more <g>
  expect_gt(
    lengths(regmatches(
      vl_scene_svg(s),
      gregexpr("<g", vl_scene_svg(s), fixed = TRUE)
    )),
    lengths(regmatches(direct_svg, gregexpr("<g", direct_svg, fixed = TRUE)))
  )
  # the raster backend does not isolate them, as SVG and PDF do not
  expect_lt(max(abs(.png_arr(vl_scene_png(s)) - direct)), 1 / 255)
  # so the roots composite as on the page, and the display list says so
  expect_identical(
    vl_scene_display_list(s, version = 2L)$run_blend,
    direct_runs
  )
  expect_identical(direct_runs, c("multiply", "screen"))
  # a client compositing the runs with their modes reproduces the keyed layer
  r1 <- .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 1))
  r2 <- .png_arr(vl_scene_png(s, layer = "keyed_flagged", run = 2))
  a <- .png_arr(vl_scene_png(.blend_scene("a"), layer = "keyed"))
  c <- .png_arr(vl_scene_png(.blend_scene("c"), layer = "keyed"))
  comp <- .over(c, .blend_over(r2, .blend_over(r1, a, "multiply"), "screen"))
  expect_lt(
    max(abs(comp - .png_arr(vl_scene_png(s, layer = "keyed")))),
    3 / 255
  )
})

test_that("a nested blend inside plain groups renders as without them", {
  skip_if_not_installed("png")
  nested <- function() {
    white_scene(3, 2, dpi = 72) |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey50", col = NA))) |>
      vl_push(vl_viewport(blend = "screen")) |>
      vl_draw(vl_circle_grob(
        0.5,
        0.5,
        r = 0.25,
        gp = vl_gpar(fill = "darkred", col = NA),
        key = "s"
      )) |>
      vl_push(vl_viewport(blend = "multiply")) |>
      vl_draw(vl_circle_grob(
        0.6,
        0.5,
        r = 0.2,
        gp = vl_gpar(fill = "yellow", col = NA),
        key = "m"
      )) |>
      vl_pop() |>
      vl_pop()
  }
  direct <- .png_arr(vl_scene_png(nested()))
  local_plain_groups()
  expect_lt(max(abs(.png_arr(vl_scene_png(nested())) - direct)), 1 / 255)
  expect_identical(
    vl_scene_display_list(nested(), version = 2L)$run_blend,
    "screen"
  )
})

test_that("keyed_flagged follows panels and works in the SVG backend", {
  s <- vl_scene(4, 3, dpi = 72) |>
    vl_push(vl_viewport(width = 0.5, x = 0.25, name = "p1")) |>
    vl_draw(vl_text_grob("one", key = "t1")) |>
    vl_pop() |>
    vl_push(vl_viewport(width = 0.5, x = 0.75, name = "p2")) |>
    vl_draw(vl_text_grob("two", key = "t2")) |>
    vl_draw(vl_circle_grob(r = 0.1, key = "c2")) |>
    vl_pop()
  svg <- vl_scene_svg(s, layer = "keyed_flagged", panels = "p2")
  expect_match(svg, 'data-key="t2"', fixed = TRUE)
  expect_false(grepl('data-key="t1"', svg, fixed = TRUE))
  expect_false(grepl('data-key="c2"', svg, fixed = TRUE))
  dl <- vl_scene_display_list(s, panels = "p2", version = 2L)
  expect_identical(dl$runs, 1L)
})

test_that("run is validated", {
  s <- .flag_scene()
  expect_error(
    vl_scene_png(s, layer = "keyed_flagged", run = 0),
    "positive whole"
  )
  expect_error(
    vl_scene_svg(s, layer = "keyed_flagged", run = 1.5),
    "positive whole"
  )
  expect_error(
    vl_scene_png(s, layer = "keyed_flagged", run = c(1, 2)),
    "positive whole"
  )
  # ignored by the other layers
  expect_identical(
    vl_scene_png(s, layer = "keyed", run = 2),
    vl_scene_png(s, layer = "keyed")
  )
})

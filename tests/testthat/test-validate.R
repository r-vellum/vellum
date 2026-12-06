# The shared validators in R/validate.R.

test_that(".check_default_units accepts unit names and refuses the rest", {
  expect_identical(.check_default_units("native"), "native")
  expect_identical(.check_default_units("cm"), "cm")
  expect_error(.check_default_units("null"), "default_units")
  expect_error(.check_default_units("strwidth"), "default_units")
  expect_error(.check_default_units(c("npc", "mm")), "default_units")
})

test_that(".as_unit_arg reads bare numbers in default_units", {
  expect_equal(.as_unit_arg(1:2, "x"), vl_unit(1:2, "npc"))
  expect_equal(.as_unit_arg(1:2, "x", "native"), vl_unit(1:2, "native"))
  u <- vl_unit(3, "mm")
  expect_identical(.as_unit_arg(u, "x", "native"), u)
  expect_null(.as_unit_arg(NULL, "x", allow_null = TRUE))
  expect_error(.as_unit_arg(NULL, "x"), "NULL")
  expect_error(.as_unit_arg("a", "x"), "numeric")
  # An all-NA logical is a missing coordinate, not a type error.
  expect_true(is_unit(.as_unit_arg(NA, "x")))
})

test_that("validators name the user-facing caller in the error", {
  f <- function(n) .check_scalar(n, "n")
  expect_error(f("a"), class = "rlang_error")
  cnd <- tryCatch(f("a"), error = identity)
  expect_identical(as.character(cnd$call[[1]]), "f")
})

test_that(".check_scalar checks type, length and NA", {
  expect_identical(.check_scalar(1, "n"), 1)
  expect_identical(.check_scalar(2L, "n", "integer"), 2L)
  expect_error(.check_scalar(1.5, "n", "integer"), "whole number")
  expect_error(.check_scalar(c(1, 2), "n"), "single number")
  expect_error(.check_scalar(NA_real_, "n"), "single number")
  expect_identical(.check_scalar(NA_real_, "n", allow_na = TRUE), NA_real_)
  expect_null(.check_scalar(NULL, "n", allow_null = TRUE))
  expect_error(.check_scalar("a", "flag", "logical"), "TRUE")
  expect_identical(.check_scalar("a", "s", "character"), "a")
})

test_that(".check_range enforces open and closed bounds", {
  expect_identical(.check_range(c(0, 1), "a", 0, 1), c(0, 1))
  expect_error(
    .check_range(1, "a", 0, 1, inclusive = c(TRUE, FALSE)),
    "[0, 1)",
    fixed = TRUE
  )
  expect_error(.check_range(-0.1, "a", 0, 1), "\\[0, 1\\]")
  expect_error(.check_range(Inf, "a"), "finite")
  expect_error(.check_range("1", "a"), "numeric")
  expect_identical(
    .check_range(c(NA, 0.5), "a", 0, 1, allow_na = TRUE),
    c(NA, 0.5)
  )
})

test_that(".check_colour accepts R colours and names the bad ones", {
  expect_identical(
    .check_colour(c("red", "#00FF00", NA), "col"),
    c("red", "#00FF00", NA)
  )
  expect_error(.check_colour("notacolour", "col"), "notacolour")
  expect_error(.check_colour(NA, "col", allow_na = FALSE), "NA")
  expect_error(.check_colour(list("red"), "col"), "colour")
  expect_null(.check_colour(NULL, "col", allow_null = TRUE))
})

test_that(".check_choice picks from a set without partial matching", {
  ch <- c("flat", "pointy")
  expect_identical(.check_choice(ch, ch, "o"), "flat")
  expect_identical(.check_choice("pointy", ch, "o"), "pointy")
  expect_error(.check_choice("po", ch, "o"), "flat")
  expect_error(.check_choice(c("flat", "pointy", "x"), ch, "o"), "one of")
})

test_that(".recycle_elems recycles units and plain vectors, skipping NULL", {
  out <- .recycle_elems(list(x = vl_unit(1, "npc"), a = 1:3, z = NULL), 3L)
  expect_equal(out$x, vl_unit(rep(1, 3), "npc"))
  expect_identical(out$a, 1:3)
  expect_null(out$z)
  expect_error(.recycle_elems(list(a = 1:2), 3L))
})

test_that("primitive input is validated with helpful errors", {
  # Length mismatches are caught at grob construction.
  expect_error(lines_grob(x = 1:3, y = 1:2), "same length")
  expect_error(polygon_grob(x = 1:3, y = 1:2), "same length")
  # vl_gpar scalars are enforced at compile time (when encoded for the backend).
  expect_error(
    .scene_to_backend(
      vl_scene(1, 1, dpi = 50) |>
        draw(rect_grob(gp = vl_gpar(col = c("red", "blue"))))
    ),
    "single value"
  )
  expect_error(
    .scene_to_backend(
      vl_scene(1, 1, dpi = 50) |> draw(rect_grob(gp = vl_gpar(lwd = c(1, 2))))
    ),
    "single number"
  )
})

test_that("scene dimensions must be finite and positive", {
  # Rejected at construction, naming the argument and `vl_scene()`.
  expect_error(vl_scene(width = NaN), "`width` must be finite")
  expect_error(vl_scene(width = -1), "`width` must be non-negative")
  expect_error(vl_scene(width = 0), "`width` must be positive")
  expect_error(vl_scene(height = Inf), "`height` must be finite")
  expect_error(vl_scene(dpi = 0), "`dpi` must be > 0")
  # The backend still refuses a bad size set after construction.
  s <- S7::set_props(vl_scene(), dpi = 0)
  expect_error(.scene_to_backend(s), "finite and positive")
})

test_that("col = NA paints nothing; col = NULL inherits from the viewport", {
  # NA -> explicit no paint: nothing is drawn
  s <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(rect_grob(gp = vl_gpar(fill = NA, col = NA)))
  expect_equal(px(s, 50, 50)[1:3], c(255L, 255L, 255L))

  # NULL (omitted) -> inherit the viewport's stroke colour
  s2 <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    push(vl_viewport(gp = vl_gpar(col = "red"))) |>
    draw(lines_grob(
      vl_unit(c(0.05, 0.95), "npc"),
      vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(lwd = 6)
    ))
  p <- px(s2, 50, 50)
  expect_true(p[1] > 200 && p[2] < 80 && p[3] < 80) # reddish
})

test_that("lwd inherits from the enclosing viewport", {
  band <- function(vp_lwd) {
    s <- vl_scene(2, 1, dpi = 100, bg = "white") |> # 200 x 100
      push(vl_viewport(gp = vl_gpar(lwd = vp_lwd))) |>
      draw(lines_grob(
        vl_unit(c(0, 1), "npc"),
        vl_unit(c(0.5, 0.5), "npc"),
        gp = vl_gpar(col = "black")
      ))
    red <- scene_raster(s)[1, , ]
    sum(red[100, ] < 128) # inked rows in a central column = line thickness
  }
  expect_gt(band(10), band(2))
})

# FW1: correctness & validation pass.
test_that("alpha outside [0, 1] is rejected at vl_gpar construction", {
  expect_error(vl_gpar(alpha = 1.5), "alpha")
  expect_error(vl_gpar(alpha = -0.1), "alpha")
  expect_error(vl_gpar(alpha = c(0.5, 1.5)), "alpha") # any out-of-range element
  expect_no_error(vl_gpar(alpha = 0))
  expect_no_error(vl_gpar(alpha = 1))
  expect_no_error(vl_gpar(alpha = c(0.2, 0.8)))
  expect_no_error(vl_gpar(alpha = NULL)) # inherit
})

test_that("linemitre below 1 is rejected", {
  expect_error(vl_gpar(linemitre = 0.5), "linemitre")
  expect_no_error(vl_gpar(linemitre = 10))
})

test_that("negative extents are rejected", {
  expect_error(rect_grob(width = -1), "non-negative")
  expect_error(rect_grob(height = -0.5), "non-negative")
  expect_error(circle_grob(r = -0.2), "non-negative")
  expect_error(points_grob(0.5, 0.5, size = vl_unit(-2, "mm")), "non-negative")
})

test_that("gradient stops must be in [0, 1] and non-decreasing", {
  expect_error(
    linear_gradient(c("a", "b"), stops = c(0, 1.4)),
    "0, 1|\\[0, 1\\]"
  )
  expect_error(
    linear_gradient(c("a", "b", "c"), stops = c(0, 1, 0.5)),
    "non-decreasing"
  )
  expect_no_error(linear_gradient(c("a", "b", "c"), stops = c(0, 0.3, 1)))
})

test_that("a layout cell out of range (or with no layout) errors at render", {
  cell <- function(vp_layout, row, col) {
    s <- vl_scene(1, 1, dpi = 50)
    if (!is.null(vp_layout)) {
      s <- push(s, vl_viewport(layout = vp_layout))
    }
    s <- s |> push(vl_viewport(row = row, col = col)) |> draw(rect_grob())
    .scene_to_backend(s)$pixel(1, 1)
  }
  lay <- grid_layout(vl_unit(c(1, 1), "null"), vl_unit(c(1, 1), "null"))
  expect_error(cell(lay, 5, 1), "out of range")
  expect_error(cell(NULL, 1, 1), "layout") # row/col without a layout
  expect_no_error(cell(lay, 2, 2))
})

test_that("text colour inherits the enclosing viewport (not forced black)", {
  red <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    push(vl_viewport(gp = vl_gpar(col = "red"))) |>
    draw(text_grob("A", x = 0.5, y = 0.5, gp = vl_gpar(fontsize = 60)))
  a <- scene_raster(red)
  reddish <- a[1, , ] > a[2, , ] + 40 & a[1, , ] > 150
  expect_true(any(reddish)) # red ink present
  # default (no viewport col) still renders black
  blk <- vl_scene(1, 1, dpi = 100, bg = "white") |>
    draw(text_grob("A", x = 0.5, y = 0.5, gp = vl_gpar(fontsize = 60)))
  expect_lt(min(scene_raster(blk)[1, , ]), 80L)
})

test_that("page-level scales/gp on vl_scene reach the root viewport", {
  s <- vl_scene(
    1,
    1,
    dpi = 100,
    bg = "white",
    xscale = c(0, 10),
    yscale = c(0, 10)
  ) |>
    draw(rect_grob(
      x = vl_unit(5, "native"),
      y = vl_unit(5, "native"),
      width = vl_unit(4, "native"),
      height = vl_unit(4, "native"),
      gp = vl_gpar(fill = "blue", col = NA)
    ))
  expect_equal(px(s, 50, 50)[1:3], c(0L, 0L, 255L))
})

test_that("an unrecognized text justification errors instead of silently becoming NA", {
  s <- vl_scene(1, 1, dpi = 50) |> draw(text_grob("x", just = "frobnicate"))
  expect_error(.scene_to_backend(s), "just")
  # named and numeric justifications still work
  expect_no_error(.scene_to_backend(
    vl_scene(1, 1, dpi = 50) |> draw(text_grob("x", just = "left"))
  ))
  expect_no_error(.scene_to_backend(
    vl_scene(1, 1, dpi = 50) |> draw(text_grob("x", just = c("0.2", "0.8")))
  ))
})

# Input validation at the public entry points (VL-4/5/8/9/11/12/13). Every
# error must name the offending argument *and* the user-facing function.

# Expect a cli error from `expr` whose message mentions `arg` in backticks and
# whose call is `fn()`.
expect_entry_error <- function(expr, fn, arg, regexp = NULL) {
  cnd <- tryCatch(
    {
      force(expr)
      NULL
    },
    error = identity
  )
  expect_s3_class(cnd, "rlang_error")
  if (is.null(cnd)) {
    return(invisible())
  }
  msg <- conditionMessage(cnd)
  expect_match(msg, paste0("`", arg, "`"), fixed = TRUE)
  if (!is.null(regexp)) {
    expect_match(msg, regexp)
  }
  expect_identical(as.character(cnd$call[[1]]), fn)
  invisible(cnd)
}

svg_of <- function(s) {
  f <- tempfile(fileext = ".svg")
  on.exit(unlink(f))
  render(s, f)
  readLines(f, warn = FALSE)
}

# --- VL-4 ---------------------------------------------------------------------

test_that("unary minus negates a compound unit's offset", {
  u <- -(vl_unit(1, "native") + vl_unit(2, "mm"))
  expect_identical(format(u), "-1native-2mm")
  expect_equal(vctrs::field(u, "offset"), -2)
  expect_equal(-u, vl_unit(1, "native") + vl_unit(2, "mm"))
  expect_identical(format(-vl_unit(3, "mm")), "-3mm")
})

# --- VL-5 ---------------------------------------------------------------------

test_that("key and meta longer than the element count are errors", {
  expect_entry_error(
    points_grob(1:2 / 3, 0.5, key = c("a", "b", "c")),
    "points_grob",
    "key",
    "length 1 or 2"
  )
  expect_entry_error(
    rect_grob(1:2 / 3, 0.5, meta = list(1, 2, 3)),
    "rect_grob",
    "meta",
    "length 1 or 2"
  )
  expect_length(points_grob(1:2 / 3, 0.5, key = "a")@keys, 2L)
})

# --- VL-8 ---------------------------------------------------------------------

test_that("hit_test() and vl_nearest() validate the probe", {
  s <- vl_scene(2, 2) |> draw(rect_grob(key = "a", name = "r"))
  expect_entry_error(hit_test(s, NA, 0.5), "hit_test", "x")
  expect_entry_error(hit_test(s, 0.5, c(1, 2)), "hit_test", "y")
  expect_entry_error(hit_test(s, "a", 0.5), "hit_test", "x")
  expect_entry_error(hit_test(s, 0.5, 0.5, units = "in"), "hit_test", "units")
  expect_identical(hit_test(s, 0.5, 0.5), "r")

  expect_entry_error(vl_nearest(s, NA, 0.5), "vl_nearest", "x")
  expect_entry_error(vl_nearest(s, 0.5, 0.5, n = NA), "vl_nearest", "n")
  expect_entry_error(vl_nearest(s, 0.5, 0.5, n = 1.5), "vl_nearest", "n")
  expect_entry_error(vl_nearest(s, 0.5, 0.5, n = -1), "vl_nearest", "n")
  expect_entry_error(
    vl_nearest(s, 0.5, 0.5, max_dist = -1),
    "vl_nearest",
    "max_dist"
  )
  expect_entry_error(
    vl_nearest(s, 0.5, 0.5, max_dist = NA),
    "vl_nearest",
    "max_dist"
  )
  expect_identical(vl_nearest(s, 0.5, 0.5, max_dist = Inf)$key, "a")
})

test_that("vl_arrow() validates its arguments", {
  expect_entry_error(vl_arrow(angle = NA), "vl_arrow", "angle")
  expect_entry_error(vl_arrow(angle = c(20, 30)), "vl_arrow", "angle")
  expect_entry_error(vl_arrow(angle = 0), "vl_arrow", "angle")
  expect_entry_error(vl_arrow(ends = "middle"), "vl_arrow", "ends")
  expect_entry_error(vl_arrow(type = "filled"), "vl_arrow", "type")
  expect_s3_class(vl_arrow(length = 0.1), "vellum_arrow")
})

test_that("vl_viewport() validates its arguments", {
  expect_entry_error(vl_viewport(angle = NA), "vl_viewport", "angle")
  expect_entry_error(vl_viewport(angle = c(1, 2)), "vl_viewport", "angle")
  expect_entry_error(vl_viewport(rowspan = NA), "vl_viewport", "rowspan")
  expect_entry_error(vl_viewport(colspan = 0), "vl_viewport", "colspan")
  expect_entry_error(vl_viewport(row = 0), "vl_viewport", "row")
  expect_entry_error(vl_viewport(blur = "a"), "vl_viewport", "blur")
  expect_entry_error(vl_viewport(blur = -1), "vl_viewport", "blur")
  expect_entry_error(vl_viewport(pannable = NA), "vl_viewport", "pannable")
  expect_entry_error(vl_viewport(clip = "yes"), "vl_viewport", "clip")
  expect_entry_error(vl_viewport(blend = "mul"), "vl_viewport", "blend")
  expect_entry_error(vl_viewport(alpha = "a"), "vl_viewport", "alpha")
})

test_that("vl_scene() validates its arguments", {
  expect_entry_error(vl_scene(NA, 2), "vl_scene", "width")
  expect_entry_error(vl_scene(c(2, 3), 2), "vl_scene", "width")
  expect_entry_error(vl_scene(2, vl_unit(1, "npc")), "vl_scene", "height")
  expect_entry_error(vl_scene(dpi = NA), "vl_scene", "dpi")
  expect_entry_error(vl_scene(dpi = "a"), "vl_scene", "dpi")
  expect_entry_error(vl_scene(bg = c("red", "blue")), "vl_scene", "bg")
  expect_entry_error(vl_scene(bg = "nope"), "vl_scene", "bg")
  expect_entry_error(vl_scene(title = 1), "vl_scene", "title")
  expect_entry_error(vl_scene(desc = c("a", "b")), "vl_scene", "desc")
  expect_entry_error(vl_scene(clip = NA), "vl_scene", "clip")
  expect_entry_error(vl_scene(xscale = c(1, NA)), "vl_scene", "xscale")
  expect_entry_error(describe(vl_scene(), title = 1), "describe", "title")
  # Legitimate inputs still work.
  expect_no_error(vl_scene(bg = NA))
  expect_no_error(vl_scene(width = vl_unit(50, "mm"), title = "t"))
})

test_that("vl_gpar() accepts grid's numeric fontface and checks names", {
  expect_identical(vl_gpar(fontface = 2)@fontface, "bold")
  expect_identical(vl_gpar(fontface = 1:4)@fontface, .fontfaces[1:4])
  s <- vl_scene(2, 2) |> draw(text_grob("a", gp = vl_gpar(fontface = 2)))
  expect_true(any(grepl("bold", svg_of(s))))
  expect_entry_error(vl_gpar(fontface = "heavy"), "vl_gpar", "fontface")
  expect_entry_error(vl_gpar(fontface = 5), "vl_gpar", "fontface")
  expect_entry_error(vl_gpar(fontface = NA), "vl_gpar", "fontface")
  expect_identical(vl_gpar(fontface = "bold.italic")@fontface, "bold.italic")
})

# --- VL-9 ---------------------------------------------------------------------

test_that("draw() refuses anything that is not a grob or a list of grobs", {
  s <- vl_scene(2, 2)
  expect_entry_error(draw(s, 1), "draw", "grob")
  expect_entry_error(draw(s, "rect"), "draw", "grob")
  expect_entry_error(draw(s, list(rect_grob(), 1)), "draw", "grob", "Element 2")
  expect_no_error(draw(s, list(rect_grob(), circle_grob())))
  expect_no_error(draw(s, gtree(children = list(rect_grob()))))
})

# --- VL-11 --------------------------------------------------------------------

test_that("sector_grob() supports a per-sector gp$fill vector", {
  s <- vl_scene(1, 1, dpi = 40, bg = "white") |>
    draw(sector_grob(
      theta0 = c(0, pi),
      theta1 = c(pi, 2 * pi),
      r1 = 0.5,
      gp = vl_gpar(fill = c("red", "blue"), col = NA)
    ))
  px <- scene_raster(s)
  expect_equal(px[1:3, 20, 10], c(255L, 0L, 0L)) # top half (theta 0..pi) red
  expect_equal(px[1:3, 20, 30], c(0L, 0L, 255L)) # bottom half blue
  expect_entry_error(
    sector_grob(theta1 = 1:2, gp = vl_gpar(fill = c("red", "blue", "green"))),
    "sector_grob",
    "gp$fill"
  )
  expect_entry_error(
    sector_grob(theta1 = 1:2, fill = c("red", "blue", "green")),
    "sector_grob",
    "fill"
  )
})

test_that("hexagon_grob() also takes a per-hexagon gp$fill vector", {
  s <- vl_scene(1, 1, dpi = 40) |>
    draw(hexagon_grob(
      c(0.3, 0.7),
      0.5,
      gp = vl_gpar(fill = c("red", "blue"))
    ))
  expect_no_error(scene_raster(s))
})

test_that("vl_arrow() rejects relative and negative lengths at construction", {
  expect_entry_error(
    vl_arrow(length = vl_unit(0.1, "npc")),
    "vl_arrow",
    "length",
    "absolute"
  )
  expect_entry_error(
    vl_arrow(length = vl_unit(-1, "mm")),
    "vl_arrow",
    "length",
    "non-negative"
  )
  expect_entry_error(
    vl_arrow(length = vl_unit(1:2, "mm")),
    "vl_arrow",
    "length",
    "single"
  )
})

test_that("text_grob() width/height must be one absolute length", {
  expect_entry_error(
    text_grob("x", width = vl_unit(c(10, 50), "mm")),
    "text_grob",
    "width",
    "single"
  )
  expect_entry_error(
    text_grob("x", height = vl_unit(c(10, 50), "mm")),
    "text_grob",
    "height",
    "single"
  )
  expect_entry_error(
    text_grob("x", width = vl_unit(0.5, "npc")),
    "text_grob",
    "width",
    "absolute"
  )
  expect_equal(text_grob("x", width = vl_unit(1, "in"))@width, 25.4)
})

test_that(".to_inches() validates instead of reading the first element", {
  expect_equal(.to_inches(vl_unit(72, "pt")), 1)
  expect_error(.to_inches(vl_unit(1:2, "in")), "single")
  expect_error(.to_inches(vl_unit(1, "npc")), "absolute")
})

# --- VL-12 --------------------------------------------------------------------

test_that("vl_gpar() range-checks lwd, fontsize and colours", {
  expect_entry_error(vl_gpar(lwd = -1), "vl_gpar", "lwd")
  expect_entry_error(vl_gpar(fontsize = 0), "vl_gpar", "fontsize")
  expect_entry_error(vl_gpar(fontsize = -3), "vl_gpar", "fontsize")
  expect_entry_error(vl_gpar(fontsize = NA), "vl_gpar", "fontsize")
  expect_entry_error(vl_gpar(col = character(0)), "vl_gpar", "col", "empty")
  expect_entry_error(vl_gpar(fill = character(0)), "vl_gpar", "fill", "empty")
  expect_entry_error(vl_gpar(fill = "notacolour"), "vl_gpar", "fill")
  # Legitimate edge values pass.
  expect_no_error(vl_gpar(lwd = 0))
  expect_no_error(vl_gpar(lwd = NA))
  expect_no_error(vl_gpar(col = NA, fill = c("red", NA)))
  expect_no_error(vl_gpar(fill = linear_gradient(c("red", "blue"))))
})

test_that("sector_grob() refuses r0 > r1 and negative radii", {
  expect_entry_error(sector_grob(r0 = 0.5, r1 = 0.2), "sector_grob", "r0")
  expect_entry_error(
    sector_grob(r0 = c(0, 0.4), r1 = c(0.5, 0.3)),
    "sector_grob",
    "r0",
    "Element 2"
  )
  expect_entry_error(sector_grob(r1 = -1), "sector_grob", "r1")
  # Mixed units are not comparable before render, so they pass.
  expect_no_error(sector_grob(r0 = vl_unit(5, "mm"), r1 = 0.1))
  expect_no_error(sector_grob(r0 = 0.3, r1 = 0.3)) # an open arc
})

test_that("loop_grob() refuses a negative width", {
  expect_entry_error(loop_grob(width = -1), "loop_grob", "width")
  expect_entry_error(loop_grob(width = NA), "loop_grob", "width")
  expect_no_error(loop_grob(width = 0))
})

# --- VL-13 --------------------------------------------------------------------

test_that("strwidth units recycle a vector label element-wise", {
  u <- vl_unit(c(1, 1), "strwidth", data = list(label = c("i", "MMMM")))
  w <- vctrs::field(u, "value")
  expect_length(w, 2L)
  expect_gt(w[2], w[1])
  expect_equal(w[1], vl_strwidth("i", unit = "mm"))
  # A scalar label still applies to every value.
  u1 <- vl_unit(1:2, "strwidth", data = list(label = "ab"))
  expect_equal(vctrs::field(u1, "value")[2], 2 * vctrs::field(u1, "value")[1])
  # Mixed with a core unit, the label lines up with the original positions.
  u2 <- vl_unit(c(5, 1), c("mm", "strheight"), data = list(label = c("x", "y")))
  expect_equal(vctrs::field(u2, "value")[1], 5)
  expect_error(
    vl_unit(1:3, "strwidth", data = list(label = c("a", "b"))),
    "length 1 or 3"
  )
})

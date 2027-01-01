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
  expect_true(vl_is_unit(.as_unit_arg(NA, "x")))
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

test_that(".check_choice names the type of a value that is not a single string", {
  ch <- c("flat", "pointy")
  expect_error(.check_choice(NULL, ch, "o"), "not NULL", class = "rlang_error")
  expect_error(
    .check_choice(list("a"), ch, "o"),
    "not a list",
    class = "rlang_error"
  )
  expect_error(
    .check_choice(mean, ch, "o"),
    "not a function",
    class = "rlang_error"
  )
  expect_error(.check_choice(1, ch, "o"), "not a number", class = "rlang_error")
  expect_error(.check_choice("x", ch, "o"), "not \"x\"", class = "rlang_error")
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
  expect_error(vl_lines_grob(x = 1:3, y = 1:2), "same length")
  expect_error(vl_polygon_grob(x = 1:3, y = 1:2), "same length")
  # vl_gpar scalars are enforced at compile time (when encoded for the backend).
  expect_error(
    .scene_to_backend(
      vl_scene(1, 1, dpi = 50) |>
        vl_draw(vl_lines_grob(1:2, 1:2, gp = vl_gpar(col = c("red", "blue"))))
    ),
    "single value"
  )
  # a batched mark takes its style per element, but not more of it
  expect_error(
    vl_rect_grob(gp = vl_gpar(col = c("red", "blue"))),
    "one per element"
  )
  expect_error(vl_rect_grob(gp = vl_gpar(lwd = c(1, 2))), "one per element")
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


test_that("vl_gpar() range-checks alpha and linemitre", {
  expect_error(vl_gpar(alpha = 1.5), "alpha")
  expect_error(vl_gpar(alpha = -0.1), "alpha")
  expect_error(vl_gpar(alpha = c(0.5, 1.5)), "alpha") # any out-of-range element
  expect_error(vl_gpar(linemitre = 0.5), "linemitre")
  for (a in list(0, 1, c(0.2, 0.8), NULL)) {
    expect_no_error(vl_gpar(alpha = a)) # NULL inherits
  }
  expect_no_error(vl_gpar(linemitre = 10))
})

test_that("negative extents are rejected", {
  expect_error(vl_rect_grob(width = -1), "non-negative")
  expect_error(vl_rect_grob(height = -0.5), "non-negative")
  expect_error(vl_circle_grob(r = -0.2), "non-negative")
  expect_error(
    vl_points_grob(0.5, 0.5, size = vl_unit(-2, "mm")),
    "non-negative"
  )
})

test_that("gradient stops must be in [0, 1] and non-decreasing", {
  expect_error(
    vl_linear_gradient(c("a", "b"), stops = c(0, 1.4)),
    "0, 1|\\[0, 1\\]"
  )
  expect_error(
    vl_linear_gradient(c("a", "b", "c"), stops = c(0, 1, 0.5)),
    "non-decreasing"
  )
  expect_no_error(vl_linear_gradient(c("a", "b", "c"), stops = c(0, 0.3, 1)))
})

test_that("an unrecognized text justification errors instead of silently becoming NA", {
  just_scene <- function(just) {
    vl_scene(1, 1, dpi = 50) |> vl_draw(vl_text_grob("x", just = just))
  }
  expect_error(.scene_to_backend(just_scene("frobnicate")), "just")
  # named and numeric justifications still work
  expect_no_error(.scene_to_backend(just_scene("left")))
  expect_no_error(.scene_to_backend(just_scene(c("0.2", "0.8"))))
})

test_that("key and meta longer than the element count are errors", {
  expect_entry_errors(
    "vl_points_grob",
    key ~ vl_points_grob(1:2 / 3, 0.5, key = c("a", "b", "c")),
    .match = "length 1 or 2"
  )
  expect_entry_errors(
    "vl_rect_grob",
    meta ~ vl_rect_grob(1:2 / 3, 0.5, meta = list(1, 2, 3)),
    .match = "length 1 or 2"
  )
  expect_length(vl_points_grob(1:2 / 3, 0.5, key = "a")@keys, 2L)
})

test_that("vl_hit_test() and vl_nearest() validate the probe", {
  s <- vl_scene(2, 2) |> vl_draw(vl_rect_grob(key = "a", name = "r"))
  expect_entry_errors(
    "vl_hit_test",
    x ~ vl_hit_test(s, NA, 0.5),
    y ~ vl_hit_test(s, 0.5, c(1, 2)),
    x ~ vl_hit_test(s, "a", 0.5),
    units ~ vl_hit_test(s, 0.5, 0.5, units = "in")
  )
  expect_identical(vl_hit_test(s, 0.5, 0.5), "r")
  expect_entry_errors(
    "vl_nearest",
    x ~ vl_nearest(s, NA, 0.5),
    n ~ vl_nearest(s, 0.5, 0.5, n = NA),
    n ~ vl_nearest(s, 0.5, 0.5, n = 1.5),
    n ~ vl_nearest(s, 0.5, 0.5, n = -1),
    max_dist ~ vl_nearest(s, 0.5, 0.5, max_dist = -1),
    max_dist ~ vl_nearest(s, 0.5, 0.5, max_dist = NA)
  )
  expect_identical(vl_nearest(s, 0.5, 0.5, max_dist = Inf)$key, "a")
})

test_that("vl_arrow() validates its arguments", {
  expect_entry_errors(
    "vl_arrow",
    angle ~ vl_arrow(angle = NA),
    angle ~ vl_arrow(angle = c(20, 30)),
    angle ~ vl_arrow(angle = 0),
    ends ~ vl_arrow(ends = "middle"),
    type ~ vl_arrow(type = "filled"),
    # Lengths must be one absolute, non-negative length.
    length ~ vl_arrow(length = vl_unit(0.1, "npc")),
    length ~ vl_arrow(length = vl_unit(-1, "mm")),
    length ~ vl_arrow(length = vl_unit(1:2, "mm")),
    .match = c(NA, NA, NA, NA, NA, "absolute", "non-negative", "single")
  )
  expect_s3_class(vl_arrow(length = 0.1), "vellum_arrow")
})

test_that("vl_viewport() validates its arguments", {
  expect_entry_errors(
    "vl_viewport",
    angle ~ vl_viewport(angle = NA),
    angle ~ vl_viewport(angle = c(1, 2)),
    rowspan ~ vl_viewport(rowspan = NA),
    colspan ~ vl_viewport(colspan = 0),
    row ~ vl_viewport(row = 0),
    blur ~ vl_viewport(blur = "a"),
    blur ~ vl_viewport(blur = -1),
    pannable ~ vl_viewport(pannable = NA),
    clip ~ vl_viewport(clip = "yes"),
    blend ~ vl_viewport(blend = "mul"),
    alpha ~ vl_viewport(alpha = "a")
  )
})

test_that("vl_scene() validates its arguments", {
  expect_entry_errors(
    "vl_scene",
    width ~ vl_scene(NA, 2),
    width ~ vl_scene(c(2, 3), 2),
    height ~ vl_scene(2, vl_unit(1, "npc")),
    dpi ~ vl_scene(dpi = NA),
    dpi ~ vl_scene(dpi = "a"),
    bg ~ vl_scene(bg = c("red", "blue")),
    bg ~ vl_scene(bg = "nope"),
    title ~ vl_scene(title = 1),
    desc ~ vl_scene(desc = c("a", "b")),
    clip ~ vl_scene(clip = NA),
    xscale ~ vl_scene(xscale = c(1, NA))
  )
  expect_entry_error(vl_describe(vl_scene(), title = 1), "vl_describe", "title")
  # Legitimate inputs still work.
  expect_no_error(vl_scene(bg = NA))
  expect_no_error(vl_scene(width = vl_unit(50, "mm"), title = "t"))
})

test_that("vl_gpar() accepts grid's numeric fontface and checks names", {
  expect_identical(vl_gpar(fontface = 2)@fontface, "bold")
  expect_identical(vl_gpar(fontface = 1:4)@fontface, .fontfaces[1:4])
  s <- vl_scene(2, 2) |> vl_draw(vl_text_grob("a", gp = vl_gpar(fontface = 2)))
  expect_true(any(grepl("bold", svg_lines(s))))
  expect_entry_errors(
    "vl_gpar",
    fontface ~ vl_gpar(fontface = "heavy"),
    fontface ~ vl_gpar(fontface = 5),
    fontface ~ vl_gpar(fontface = NA)
  )
  expect_identical(vl_gpar(fontface = "bold.italic")@fontface, "bold.italic")
})

test_that("vl_gpar() range-checks lwd, fontsize and colours", {
  expect_entry_errors(
    "vl_gpar",
    lwd ~ vl_gpar(lwd = -1),
    fontsize ~ vl_gpar(fontsize = 0),
    fontsize ~ vl_gpar(fontsize = -3),
    fontsize ~ vl_gpar(fontsize = NA),
    col ~ vl_gpar(col = character(0)),
    fill ~ vl_gpar(fill = character(0)),
    fill ~ vl_gpar(fill = "notacolour"),
    .match = c(NA, NA, NA, NA, "empty", "empty", NA)
  )
  # Legitimate edge values pass.
  expect_no_error(vl_gpar(lwd = 0))
  expect_no_error(vl_gpar(lwd = NA))
  expect_no_error(vl_gpar(col = NA, fill = c("red", NA)))
  expect_no_error(vl_gpar(fill = vl_linear_gradient(c("red", "blue"))))
})

test_that("vl_draw() refuses anything that is not a grob or a list of grobs", {
  s <- vl_scene(2, 2)
  expect_entry_errors(
    "vl_draw",
    grob ~ vl_draw(s, 1),
    grob ~ vl_draw(s, "rect"),
    grob ~ vl_draw(s, list(vl_rect_grob(), 1)),
    .match = c(NA, NA, "Element 2")
  )
  expect_no_error(vl_draw(s, list(vl_rect_grob(), vl_circle_grob())))
  expect_no_error(vl_draw(s, gtree(children = list(vl_rect_grob()))))
})

test_that("vl_sector_grob() checks fill lengths and radii", {
  expect_entry_errors(
    "vl_sector_grob",
    `gp$fill` ~ vl_sector_grob(
      theta1 = 1:2,
      gp = vl_gpar(fill = c("red", "blue", "green"))
    ),
    fill ~ vl_sector_grob(theta1 = 1:2, fill = c("red", "blue", "green")),
    r0 ~ vl_sector_grob(r0 = 0.5, r1 = 0.2),
    r0 ~ vl_sector_grob(r0 = c(0, 0.4), r1 = c(0.5, 0.3)),
    r0 ~ vl_sector_grob(r0 = c(0.6, 0.7), r1 = c(0.5, 0.3)),
    r0 ~ vl_sector_grob(r0 = 0.6, r1 = c(0.5, 0.3)),
    r1 ~ vl_sector_grob(r1 = -1),
    .match = c(NA, NA, NA, "Element 2 has", "Element 1 has", "1 more", NA)
  )
  # Mixed units are not comparable before render, so they pass.
  expect_no_error(vl_sector_grob(r0 = vl_unit(5, "mm"), r1 = 0.1))
  expect_no_error(vl_sector_grob(r0 = 0.3, r1 = 0.3)) # an open arc
})

test_that("vl_text_grob() width/height must be one absolute length", {
  expect_entry_errors(
    "vl_text_grob",
    width ~ vl_text_grob("x", width = vl_unit(c(10, 50), "mm")),
    height ~ vl_text_grob("x", height = vl_unit(c(10, 50), "mm")),
    width ~ vl_text_grob("x", width = vl_unit(0.5, "npc")),
    .match = c("single", "single", "absolute")
  )
  expect_equal(vl_text_grob("x", width = vl_unit(1, "in"))@width, 25.4)
})

test_that("vl_loop_grob() refuses a negative width", {
  expect_entry_errors(
    "vl_loop_grob",
    width ~ vl_loop_grob(width = -1),
    width ~ vl_loop_grob(width = NA)
  )
  expect_no_error(vl_loop_grob(width = 0))
})

test_that(".to_inches() validates instead of reading the first element", {
  expect_equal(.to_inches(vl_unit(72, "pt")), 1)
  expect_error(.to_inches(vl_unit(1:2, "in")), "single")
  expect_error(.to_inches(vl_unit(1, "npc")), "absolute")
})

test_that("vl_unit() constructs, recycles, and validates", {
  u <- vl_unit(c(1, 2, 3), "native")
  expect_s3_class(u, "vellum_unit")
  expect_equal(vctrs::vec_size(u), 3L)
  expect_equal(vctrs::field(u, "value"), c(1, 2, 3))
  expect_true(all(vctrs::field(u, "unit") == 1L)) # native = 1

  # units recycle against values
  m <- vl_unit(c(0.5, 1), c("npc", "in"))
  expect_equal(vctrs::field(m, "unit"), c(0L, 3L))

  expect_error(vl_unit(1, "furlong"), "Unknown unit")
  # "null" is allowed in the type (for layouts) but rejected as a coordinate
  expect_s3_class(vl_unit(1, "null"), "vellum_unit")
  expect_error(.coord(vl_unit(1, "null")), "only valid in layouts")
})

test_that("vl_unit() with one unit name builds what a recycled name builds", {
  for (u in c("npc", "native", "mm", "in", "pt", "null")) {
    expect_identical(
      vl_unit(c(a = 1, b = 2.5, c = NA), u),
      vl_unit(c(a = 1, b = 2.5, c = NA), rep(u, 3))
    )
  }
  expect_identical(vl_unit(1:2, factor("mm")), vl_unit(1:2, "mm"))
  # a derived or unknown single name takes the general path
  expect_identical(vl_unit(1, "cm"), vl_unit(10, "mm"))
  expect_error(vl_unit(1:3, NA_character_), "Unknown unit")
  expect_error(vl_unit(1:3, "furlong"), "Unknown unit")
})

test_that("vl_unit() drops names given with the values", {
  named <- vl_unit(c(a = 1, b = 2), "mm")
  expect_identical(named, vl_unit(c(1, 2), "mm"))
  mixed <- vl_unit(c(a = 1, b = 2), c("mm", "char"))
  expect_identical(mixed, vl_unit(c(1, 2), c("mm", "char")))
  measured <- vl_unit(c(a = 1), "strwidth", list(label = "x"))
  expect_null(names(vctrs::field(measured, "value")))
  # Named and unnamed units combine.
  expect_length(vctrs::vec_c(named, vl_unit(3, "mm")), 3L)
})

test_that("format / print show value+unit", {
  expect_equal(format(vl_unit(c(1, 2), c("npc", "mm"))), c("1npc", "2mm"))
})

test_that("c(), [ and slicing work", {
  u <- c(vl_unit(1, "npc"), vl_unit(2, "mm"))
  expect_equal(vctrs::vec_size(u), 2L)
  expect_equal(format(u), c("1npc", "2mm"))
  expect_equal(format(u[2]), "2mm")
})

test_that("c() of units keeps each field, offsets included, as vctrs combines them", {
  a <- vl_unit(1:2, "npc")
  b <- vl_unit(3, "null")
  comp <- vl_unit(0.5, "native") + vl_unit(2, "mm")
  got <- c(a, NULL, b, comp, vl_unit(double(), "mm"))
  expect_identical(got, vctrs::vec_c(a, b, comp, vl_unit(double(), "mm")))
  expect_identical(vctrs::field(got, "offset"), c(0, 0, 0, 2))
  expect_identical(c(vl_unit(double()), vl_unit(double())), new_unit())
  # inputs that are not all units still go through vctrs
  expect_error(c(a, 1), class = "vctrs_error_ptype2")
  expect_error(c(x = a))
})

test_that("arithmetic: scalar scale, same-unit add/sub, unary minus", {
  expect_equal(format(vl_unit(2, "npc") * 3), "6npc")
  expect_equal(format(3 * vl_unit(2, "mm")), "6mm")
  expect_equal(format(vl_unit(10, "pt") / 2), "5pt")
  expect_equal(format(vl_unit(2, "npc") + vl_unit(1, "npc")), "3npc")
  expect_equal(format(-vl_unit(4, "mm")), "-4mm")
})

test_that("a position base + an absolute unit makes a compound (native/npc + mm)", {
  u <- vl_unit(1, "native") + vl_unit(2, "mm")
  expect_equal(vctrs::field(u, "value"), 1)
  expect_equal(vctrs::field(u, "unit"), 1L) # native base
  expect_equal(vctrs::field(u, "offset"), 2) # +2mm
  expect_equal(format(u), "1native+2mm")

  # npc base, subtraction, and inch folded to mm
  expect_equal(
    vctrs::field(vl_unit(0.5, "npc") - vl_unit(3, "mm"), "offset"),
    -3
  )
  expect_equal(
    vctrs::field(vl_unit(0, "native") + vl_unit(1, "in"), "offset"),
    25.4
  )

  # offsets accumulate; adding another native adds the base, keeps the offset
  expect_equal(
    format(vl_unit(1, "native") + vl_unit(2, "mm") + vl_unit(3, "mm")),
    "1native+5mm"
  )
  expect_equal(
    format(vl_unit(1, "native") + vl_unit(2, "mm") + vl_unit(4, "native")),
    "5native+2mm"
  )

  # scaling scales the base and the offset together
  expect_equal(
    format(2 * (vl_unit(1, "native") + vl_unit(3, "mm"))),
    "2native+6mm"
  )

  # unary minus negates both the base and the offset
  neg <- -(vl_unit(1, "native") + vl_unit(2, "mm"))
  expect_identical(format(neg), "-1native-2mm")
  expect_equal(vctrs::field(neg, "offset"), -2)
  expect_equal(-neg, vl_unit(1, "native") + vl_unit(2, "mm"))

  # two *different* position bases still can't be reduced
  expect_error(vl_unit(1, "npc") + vl_unit(1, "native"), "position base")
})

test_that("absolute-unit arithmetic resolves to mm at construction", {
  # mm/in/pt (and cm, which is already mm) combine across codes -> mm
  expect_equal(format(vl_unit(10, "mm") + vl_unit(1, "in")), "35.4mm")
  expect_equal(format(vl_unit(2, "cm") - vl_unit(5, "mm")), "15mm")
  expect_equal(vctrs::field(vl_unit(0, "pt") + vl_unit(72, "pt"), "value"), 72) # same-code stays pt
  expect_equal(vctrs::field(vl_unit(0, "pt") + vl_unit(72, "pt"), "unit"), 4L)
  # vectorised + recycled
  expect_equal(
    format(vl_unit(c(1, 2), "in") + vl_unit(1, "mm")),
    c("26.4mm", "51.8mm")
  )
})

test_that("derived units resolve to absolute millimetres at construction", {
  expect_equal(vctrs::field(vl_unit(2, "cm"), "unit"), 2L) # mm code
  expect_equal(vctrs::field(vl_unit(2, "cm"), "value"), 20)
  # 1 char at 36pt = 36/72 in = 0.5in = 12.7mm
  expect_equal(
    vctrs::field(vl_unit(1, "char", data = list(fontsize = 36)), "value"),
    12.7,
    tolerance = 1e-9
  )
  # strwidth resolves via the shaper (positive, and scales with the value)
  w1 <- vctrs::field(
    vl_unit(1, "strwidth", data = list(label = "Hi", fontsize = 20)),
    "value"
  )
  w2 <- vctrs::field(
    vl_unit(2, "strwidth", data = list(label = "Hi", fontsize = 20)),
    "value"
  )
  expect_gt(w1, 0)
  expect_equal(w2, 2 * w1, tolerance = 1e-9)
  expect_error(vl_unit(1, "strwidth"), "label")
})

# --- vl_convert() --------------------------------------------------

test_that("vl_convert() handles absolute units with no scene", {
  expect_equal(vl_convert(vl_unit(1, "in"), "mm"), 25.4)
  expect_equal(vl_convert(vl_unit(25.4, "mm"), "in"), 1)
  expect_equal(vl_convert(vl_unit(1, "in"), "pt"), 72)
  expect_equal(vl_convert(vl_unit(c(1, 2), "cm"), "mm"), c(10, 20))
  expect_equal(vl_convert(numeric(0), "mm"), numeric(0))
})

test_that("vl_convert() resolves npc against the page, per axis", {
  s <- vl_scene(4, 3, dpi = 100)
  expect_equal(vl_convert(vl_unit(0.5, "npc"), "mm", s), 4 * 25.4 / 2)
  expect_equal(
    vl_convert(vl_unit(0.5, "npc"), "mm", s, axis = "y"),
    3 * 25.4 / 2
  )
  expect_equal(vl_convert(vl_unit(1, "in"), "px", s), 100)
  expect_equal(vl_convert(vl_unit(0.3, "npc"), "npc", s), 0.3)
})

test_that("vl_convert() resolves against a named viewport", {
  s <- vl_scene(4, 3, dpi = 100) |>
    vl_push(vl_viewport(width = 0.5, xscale = c(10, 20), name = "panel"))
  # Half of a 4in page is 2in = 50.8mm; half of that again is 25.4mm.
  expect_equal(vl_convert(vl_unit(0.5, "npc"), "mm", s, name = "panel"), 25.4)
})

test_that("vl_convert() distinguishes a native length from a native position", {
  s <- vl_scene(4, 3, dpi = 100) |>
    vl_push(vl_viewport(width = 0.5, xscale = c(10, 20), name = "panel"))
  # Panel is 50.8mm across a scale spanning 10 units.
  expect_equal(
    vl_convert(vl_unit(12, "native"), "mm", s, name = "panel"),
    12 / 10 * 50.8
  )
  expect_equal(
    vl_convert(
      vl_unit(12, "native"),
      "mm",
      s,
      name = "panel",
      what = "position"
    ),
    (12 - 10) / 10 * 50.8
  )
  # Round-trips both ways.
  expect_equal(
    vl_convert(
      vl_unit(50.8, "mm"),
      "native",
      s,
      name = "panel",
      what = "position"
    ),
    20
  )
})

test_that("vl_convert() carries the absolute offset of a compound unit", {
  s <- vl_scene(4, 3, dpi = 100)
  expect_equal(
    vl_convert(vl_unit(1, "npc") + vl_unit(2, "mm"), "mm", s),
    4 * 25.4 + 2
  )
})

test_that("vl_convert() errors informatively without the context it needs", {
  s <- vl_scene(4, 3)
  expect_error(vl_convert(vl_unit(1, "npc"), "mm"), "scene")
  expect_error(vl_convert(vl_unit(1, "null"), "mm", s), "null")
  expect_error(
    vl_convert(vl_unit(1, "npc"), "mm", s, name = "nope"),
    "No viewport named"
  )
})

test_that(".unit_codes match the documented Rust ABI (Unit::from_code)", {
  # These integer codes are shared with src/rust/src/units.rs. If this breaks,
  # the two sides have drifted.
  expect_equal(
    .unit_codes[c("npc", "native", "mm", "in", "pt")],
    c(npc = 0L, native = 1L, mm = 2L, `in` = 3L, pt = 4L)
  )
})

test_that("per-axis units: x in native, y in npc, render to the right pixel", {
  # centre: native x = 5 -> device x 50; npc y = 0.9 -> near the top, device y 10
  s <- white_scene() |> # 100 x 100
    vl_push(vl_viewport(xscale = c(0, 10), yscale = c(0, 10))) |>
    vl_draw(vl_rect_grob(
      x = vl_unit(5, "native"),
      y = vl_unit(0.9, "npc"),
      width = vl_unit(0.16, "npc"),
      height = vl_unit(0.16, "npc"),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  expect_equal(px(s, 50, 10)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 50, 90)[1:3], c(255L, 255L, 255L)) # bottom is empty
})

test_that("each unit code resolves to the expected length in the backend", {
  # Centre x of a small red band drawn at position `xu`, on a 200px-wide device
  # at 100 dpi. Absolute positions are measured from the left edge.
  band_centre <- function(xu) {
    s <- white_scene(2, 1) |> # 200 x 100
      vl_draw(vl_rect_grob(
        x = xu,
        y = vl_unit(0.5, "npc"),
        width = vl_unit(6, "pt"),
        height = vl_unit(1, "npc"),
        gp = vl_gpar(fill = "red", col = NA)
      ))
    # red fill: detect ink via the GREEN channel (0 in red, 255 in white bg)
    green <- vl_scene_raster(s)[2, , ]
    cols <- which(apply(green, 1, min) < 100)
    mean(range(cols))
  }
  expect_equal(band_centre(vl_unit(1, "in")), 100, tolerance = 2) # 1in = 100px
  expect_equal(band_centre(vl_unit(72, "pt")), 100, tolerance = 2) # 72pt = 1in
  expect_equal(band_centre(vl_unit(25.4, "mm")), 100, tolerance = 2) # 25.4mm = 1in
  expect_equal(band_centre(vl_unit(0.25, "npc")), 50, tolerance = 2) # 0.25*200
})

test_that("a compound base + mm unit offsets by an exact device length", {
  # Centre x of a 6pt-wide red band positioned at `xu`, on a 200px@100dpi device.
  band_centre <- function(xu, xscale = NULL) {
    s <- white_scene(2, 1)
    if (!is.null(xscale)) {
      s <- vl_push(s, vl_viewport(xscale = xscale, yscale = c(0, 1)))
    }
    s <- vl_draw(
      s,
      vl_rect_grob(
        x = xu,
        y = vl_unit(0.5, "npc"),
        width = vl_unit(6, "pt"),
        height = vl_unit(1, "npc"),
        gp = vl_gpar(fill = "red", col = NA)
      )
    )
    green <- vl_scene_raster(s)[2, , ]
    cols <- which(apply(green, 1, min) < 100)
    mean(range(cols))
  }
  # npc 0.25 = 50px, plus an exact 25.4mm = 100px, lands at 150px
  expect_equal(
    band_centre(vl_unit(0.25, "npc") + vl_unit(25.4, "mm")),
    150,
    tolerance = 2
  )
  # subtracting mm moves left: 0.5npc (100px) - 12.7mm (50px) = 50px
  expect_equal(
    band_centre(vl_unit(0.5, "npc") - vl_unit(12.7, "mm")),
    50,
    tolerance = 2
  )
  # the mm offset is scale-independent: native 5 + 12.7mm is 50px past the anchor
  # whether the anchor sits at 100px (xscale 0..10) or 10px (xscale 0..100)
  expect_equal(
    band_centre(vl_unit(5, "native") + vl_unit(12.7, "mm"), c(0, 10)),
    150,
    tolerance = 2
  )
  expect_equal(
    band_centre(vl_unit(5, "native") + vl_unit(12.7, "mm"), c(0, 100)),
    60,
    tolerance = 2
  )
})

test_that("a compound y offset moves up (R's y-up convention)", {
  # a point at npc y 0.5 (=50px) + 10mm should sit *above* centre (smaller device y)
  yc <- function(yu) {
    s <- white_scene() |>
      vl_draw(vl_points_grob(
        vl_unit(0.5, "npc"),
        yu,
        size = vl_unit(2, "mm"),
        gp = vl_gpar(fill = "red")
      ))
    m <- vl_scene_model(
      s |>
        vl_draw(vl_points_grob(
          vl_unit(0.5, "npc"),
          yu,
          size = vl_unit(2, "mm"),
          gp = vl_gpar(fill = "red"),
          key = "p"
        ))
    )
    m$elements$y[!is.na(m$elements$key)][1]
  }
  base <- yc(vl_unit(0.5, "npc"))
  up <- yc(vl_unit(0.5, "npc") + vl_unit(10, "mm"))
  expect_lt(up, base) # up = smaller device-y
  expect_equal(base - up, 10 / 25.4 * 100, tolerance = 1) # ~39.4px
})

test_that("per-vertex units within a polyline (mixed axes) work", {
  # a horizontal line at npc y = 0.5 across native x = 2..8
  s <- white_scene() |>
    vl_push(vl_viewport(xscale = c(0, 10), yscale = c(0, 10))) |>
    vl_draw(vl_lines_grob(
      x = vl_unit(c(2, 8), "native"),
      y = vl_unit(c(0.5, 0.5), "npc"),
      gp = vl_gpar(col = "black", lwd = 4)
    ))
  expect_lt(px(s, 50, 50)[1], 100) # ink mid-line
  expect_equal(px(s, 50, 10)[1:3], c(255L, 255L, 255L)) # not near top
})

test_that("strwidth units recycle a vector label element-wise", {
  u <- vl_unit(c(1, 1), "strwidth", data = list(label = c("i", "MMMM")))
  w <- vctrs::field(u, "value")
  expect_length(w, 2L)
  expect_gt(w[2], w[1])
  expect_equal(w[1], vl_strwidth("i", units = "mm"))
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

test_that("font fields in data recycle per element like label", {
  v <- function(u) vctrs::field(u, "value")
  sw <- vl_unit(
    c(1, 1),
    "strwidth",
    data = list(label = c("abc", "abc"), fontsize = c(8, 24))
  )
  expect_equal(
    v(sw),
    vl_strwidth(c("abc", "abc"), fontsize = c(8, 24), units = "mm")
  )
  expect_gt(v(sw)[2], 2 * v(sw)[1])
  ch <- vl_unit(c(1, 1), "char", data = list(fontsize = c(8, 24)))
  expect_equal(v(ch), c(8, 24) / 72 * 25.4)
  # core and derived units mixed: the fields line up with the full vector
  mix <- vl_unit(
    c(1, 1, 1),
    c("mm", "char", "char"),
    data = list(fontsize = c(99, 10, 10), cex = c(1, 1, 2))
  )
  expect_equal(v(mix), c(1, 10 / 72 * 25.4, 20 / 72 * 25.4))
  bold <- vl_unit(
    c(1, 1),
    "strwidth",
    data = list(label = "abc", fontface = c("plain", "bold"))
  )
  expect_equal(v(bold)[1], vl_strwidth("abc", units = "mm"))
  expect_equal(
    v(bold)[2],
    vl_strwidth("abc", fontface = "bold", units = "mm")
  )
  lh <- vl_unit(
    c(1, 1),
    "strheight",
    data = list(label = "a\nb", lineheight = c(1, 2))
  )
  expect_gt(v(lh)[2], v(lh)[1])
})

test_that("a font field of the wrong length in data is an error", {
  expect_error(
    vl_unit(c(1, 1, 1), "char", data = list(fontsize = c(8, 24))),
    "`data\\$fontsize` must have length 1 or 3"
  )
  expect_error(
    vl_unit(1, "char", data = list(fontsize = c(8, 24))),
    "`data\\$fontsize` must have length 1, as `values` does, not 2"
  )
})
test_that("absolute units compare by length across mm, in and pt", {
  u <- vl_unit(c(20, 1, 30), c("mm", "in", "pt"))
  expect_identical(format(max(u)), "1in")
  expect_identical(format(min(u)), "30pt")
  expect_identical(format(range(u)), c("30pt", "1in"))
  expect_identical(format(sort(u)), c("30pt", "20mm", "1in"))
  expect_true(vl_unit(1, "in") > vl_unit(20, "mm"))
  expect_true(vl_unit(20, "mm") < vl_unit(1, "in"))
  expect_true(vl_unit(1, "in") == vl_unit(25.4, "mm"))
  expect_true(vl_unit(72, "pt") == vl_unit(1, "in"))
  expect_false(vl_unit(1, "in") != vl_unit(25.4, "mm"))
})

test_that("units of one relative kind compare by value", {
  u <- vl_unit(c(0.5, 0.2, 0.8), "npc")
  expect_identical(format(max(u)), "0.8npc")
  expect_true(vl_unit(0.5, "native") > vl_unit(0.2, "native"))
})

test_that("ordering a relative unit against another kind is an error", {
  expect_error(
    vl_unit(0.5, "npc") > vl_unit(3, "mm"),
    "Can't order.*mix"
  )
  expect_error(max(vl_unit(c(0.5, 3), c("npc", "mm"))), "Can't order")
  expect_error(
    sort(vl_unit(c(0.5, 3), c("npc", "native"))),
    "Can't order"
  )
  expect_error(
    max(vl_unit(c(1, 2), "npc") + vl_unit(2, "mm")),
    "absolute\\s+offset"
  )
})

test_that("a relative unit is not equal to an absolute one", {
  expect_false(vl_unit(0.5, "npc") == vl_unit(0.5, "mm"))
  u <- vl_unit(c(1, 25.4, 1), c("in", "mm", "npc"))
  expect_identical(format(unique(u)), c("1in", "1npc"))
})

test_that("vl_unit(data =) reads a numeric fontface as grid's face code", {
  sw <- function(face) {
    vctrs::field(
      vl_unit(1, "strwidth", list(label = "Wide label", fontface = face)),
      "value"
    )
  }
  faces <- c("plain", "bold", "italic", "bold.italic")
  for (i in 1:4) {
    expect_equal(sw(i), sw(faces[i]), info = faces[i])
  }
  # bold is wider than plain, so the face reached the measurement
  expect_gt(sw(2), sw(1))
  # one face per value, by number
  expect_equal(
    vctrs::field(
      vl_unit(
        c(1, 1),
        "strwidth",
        list(label = "Wide label", fontface = c(1, 2))
      ),
      "value"
    ),
    c(sw(1), sw(2))
  )
  expect_error(sw(5), "whole number in 1 to 4")
})

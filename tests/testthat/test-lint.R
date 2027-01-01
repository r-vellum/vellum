# Static analysis over the resolved scene. Every rule reads the geometry the
# renderer would draw with, so the tests plant a specific defect and check that
# the matching rule (and only it) fires.

rules_of <- function(x) sort(unique(x$rule))

test_that("a clean scene lints clean", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_circle_grob(
      r = 0.3,
      gp = vl_gpar(fill = "steelblue", col = NA)
    )) |>
    vl_draw(vl_text_grob("hello", y = 0.85, gp = vl_gpar(fontsize = 14)))
  expect_equal(nrow(vl_lint(s)), 0L)
})

test_that("offscreen catches a mark past the page edge", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      x = 2.5,
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "red")
    ))
  expect_true("offscreen" %in% rules_of(vl_lint(s)))
})

test_that("clipped_away catches a mark outside its viewport's clip", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_push(vl_viewport(x = 0.25, width = 0.3, height = 0.3, clip = TRUE)) |>
    # x = 2 npc of a viewport spanning 20..80 px puts it at ~140 px: still on a
    # 200 px page, but well outside the clip. (x = 4 would be off-page too, and
    # would be reported by `offscreen` instead.)
    vl_draw(vl_rect_grob(
      x = 2,
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "red")
    )) |>
    vl_pop()
  found <- rules_of(vl_lint(s))
  expect_true("clipped_away" %in% found)
  # It is on the page, so it is not also reported as offscreen.
  expect_false("offscreen" %in% found)
})

test_that("truncated catches a label partly cut off by its clip", {
  # A narrow clipped viewport in the middle of a wide page, so the label
  # overflows its clip with room to spare before the page edge. Text width is a
  # font metric and varies by platform, which is exactly why the page is this
  # much wider than it needs to be: the message names whichever boundary did the
  # cutting, and this fixture has to isolate the clip.
  s <- vl_scene(8, 2, dpi = 100) |>
    vl_push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.15,
      height = 0.3,
      clip = TRUE
    )) |>
    vl_draw(vl_text_grob(
      "a long label that overflows its viewport",
      gp = vl_gpar(fontsize = 12)
    )) |>
    vl_pop()
  b <- .scene_to_backend(s)
  n <- as.data.frame(b$lint_table())
  # State the precondition, so a font change that breaks the fixture says so.
  expect_gt(n$x0, 0)
  expect_lt(n$x1, b$dim()[1])
  found <- vl_lint(s)
  expect_true("truncated" %in% rules_of(found))
  cut <- found[found$rule == "truncated", , drop = FALSE]
  # A cut label is unreadable, so it is a warning rather than a note.
  expect_equal(cut$severity, "warning")
  expect_match(cut$message, "viewport's clip")
  # It is still partly visible, so the entirely-gone rules must stay quiet.
  expect_false(any(c("offscreen", "clipped_away") %in% rules_of(found)))
})

test_that("truncated catches a mark hanging off the page, as a note", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      x = 0.95,
      width = 0.4,
      height = 0.3,
      gp = vl_gpar(fill = "red")
    ))
  found <- vl_lint(s)
  cut <- found[found$rule == "truncated", , drop = FALSE]
  expect_equal(nrow(cut), 1L)
  # A cropped mark is often deliberate, so it is only a note.
  expect_equal(cut$severity, "note")
  expect_match(cut$message, "page edge")
})

test_that("truncated ignores boundary contact", {
  # A rect filling its own clipped viewport sits exactly on the boundary.
  flush <- vl_scene(4, 3, dpi = 96) |>
    vl_push(vl_viewport(width = 0.8, height = 0.8, clip = TRUE)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey95", col = "grey40"))) |>
    vl_pop()
  expect_false("truncated" %in% rules_of(vl_lint(flush)))
})

test_that("truncated ignores a sub-pixel overhang but not a real one", {
  # The motivating false positive: an axis label placed a hair from the page edge
  # loses a fraction of a descender row. How much it loses is a font metric, so
  # the label is *placed* to overhang by a known number of pixels rather than
  # trusting this machine's descender to land where macOS put it.
  label <- function(y) {
    vl_scene(5, 3, dpi = 96) |>
      vl_draw(vl_text_grob(
        "x axis",
        x = 0.55,
        y = y,
        gp = vl_gpar(fontsize = 10)
      ))
  }
  b <- .scene_to_backend(label(0.5))
  h <- b$dim()[2]
  y1 <- as.data.frame(b$lint_table())$y1
  # npc y for a box bottom `over` pixels below the page edge.
  place <- function(over) 0.5 - (h + over - y1) / h
  hair <- label(place(0.5))
  expect_equal(as.data.frame(.scene_to_backend(hair)$lint_table())$y1 - h, 0.5)
  expect_false("truncated" %in% rules_of(vl_lint(hair)))
  # Past a whole pixel it is a real cut, and reported.
  real <- label(place(4))
  expect_true("truncated" %in% rules_of(vl_lint(real)))
})

test_that("truncated treats a batched mark by its whole union box", {
  set.seed(1)
  # A scatter spanning its panel always grazes the clip; that says nothing about
  # any individual point, so it must not fire.
  grazing <- vl_scene(4, 3, dpi = 96) |>
    vl_push(vl_viewport(width = 0.8, height = 0.8, clip = TRUE)) |>
    vl_draw(vl_points_grob(
      runif(200),
      runif(200),
      gp = vl_gpar(fill = "steelblue", col = NA)
    )) |>
    vl_pop()
  expect_false("truncated" %in% rules_of(vl_lint(grazing)))
  # A batch drawn at the wrong scale loses most of its union box, and does.
  wrong <- vl_scene(3, 3, dpi = 96) |>
    vl_push(vl_viewport(width = 0.5, height = 0.5, clip = TRUE)) |>
    vl_draw(vl_points_grob(
      runif(200) * 4 - 1.5,
      runif(200),
      gp = vl_gpar(fill = "red", col = NA)
    )) |>
    vl_pop()
  expect_true("truncated" %in% rules_of(vl_lint(wrong)))
})

test_that("subpixel catches an area mark thinner than a pixel", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = vl_unit(0.4, "pt"),
      height = 0.5,
      gp = vl_gpar(fill = "red")
    ))
  found <- vl_lint(s)
  expect_true("subpixel" %in% rules_of(found))
  expect_match(
    found$message[found$rule == "subpixel"],
    "thinner than one pixel"
  )
  # A horizontal segment has a zero-height box by construction -- its thickness
  # is `lwd`, not geometry -- so stroke-only kinds are left alone.
  line <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_segments_grob(0.1, 0.5, 0.9, 0.5, gp = vl_gpar(col = "black")))
  expect_false("subpixel" %in% rules_of(vl_lint(line)))
})

test_that("blank_label catches text with nothing in it", {
  s <- vl_scene(2, 2, dpi = 100) |> vl_draw(vl_text_grob("   "))
  expect_true("blank_label" %in% rules_of(vl_lint(s)))
  ok <- vl_scene(2, 2, dpi = 100) |> vl_draw(vl_text_grob("hello"))
  expect_false("blank_label" %in% rules_of(vl_lint(ok)))
})

test_that("duplicate_name catches an unaddressable node", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "red"),
      name = "box"
    )) |>
    vl_draw(vl_rect_grob(
      width = 0.3,
      height = 0.3,
      gp = vl_gpar(fill = "blue"),
      name = "box"
    ))
  found <- vl_lint(s)
  dup <- found[found$rule == "duplicate_name", , drop = FALSE]
  # Both nodes are reported: the finding is about the pair.
  expect_equal(nrow(dup), 2L)
  expect_equal(dup$severity, rep("warning", 2))
  expect_match(dup$message[1], "2 nodes share this name")
  # Unnamed nodes are not duplicates of each other.
  anon <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "red")
    )) |>
    vl_draw(vl_rect_grob(
      width = 0.3,
      height = 0.3,
      gp = vl_gpar(fill = "blue")
    ))
  expect_false("duplicate_name" %in% rules_of(vl_lint(anon)))
})

test_that("invisible catches elements nothing will paint", {
  none <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = NA, col = NA)
    ))
  expect_true("invisible" %in% rules_of(vl_lint(none)))
  zero <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = "red", alpha = 0)
    ))
  expect_true("invisible" %in% rules_of(vl_lint(zero)))
})

test_that("invisible catches a fill that is present but fully transparent", {
  # `has_fill` sees a fill; only the fill's own alpha says it paints nothing.
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(fill = "#FF000000", col = NA)
    ))
  expect_true("invisible" %in% rules_of(vl_lint(s)))
})

test_that("invisible_fill catches a mark filled in the background colour", {
  s <- white_scene(2, 2) |>
    vl_draw(vl_rect_grob(
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(fill = "white", col = NA)
    ))
  expect_true("invisible_fill" %in% rules_of(vl_lint(s)))
  # An outline saves it: white-on-white with a border is a normal thing to draw.
  outlined <- white_scene(2, 2) |>
    vl_draw(vl_rect_grob(
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(fill = "white", col = "black")
    ))
  expect_false("invisible_fill" %in% rules_of(vl_lint(outlined)))
  # On a dark page the same fill is perfectly visible.
  dark <- vl_scene(2, 2, dpi = 100, bg = "grey10") |>
    vl_draw(vl_rect_grob(
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(fill = "white", col = NA)
    ))
  expect_false("invisible_fill" %in% rules_of(vl_lint(dark)))
})

test_that("invisible_fill leaves a background rect alone", {
  # A mark spanning its whole viewport is a substrate, not a mark: painting the
  # page in the page's own colour is how a theme guarantees an opaque export.
  # Every plot a grammar layer emits draws one, so this exemption is what keeps
  # the rule from firing on every plot in the world.
  page <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = "white", col = NA),
      name = "page_bg"
    ))
  expect_false("invisible_fill" %in% rules_of(vl_lint(page)))
  # The same goes for a panel backdrop filling its own viewport.
  panel <- white_scene(4, 3, dpi = 96) |>
    vl_push(vl_viewport(width = 0.8, height = 0.8)) |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = "white", col = NA),
      name = "panel_bg"
    )) |>
    vl_pop()
  expect_false("invisible_fill" %in% rules_of(vl_lint(panel)))
  # A mark that merely sits inside the viewport is still reported.
  mark <- white_scene(4, 3, dpi = 96) |>
    vl_push(vl_viewport(width = 0.8, height = 0.8)) |>
    vl_draw(vl_rect_grob(
      width = 0.3,
      height = 0.3,
      gp = vl_gpar(fill = "white", col = NA)
    )) |>
    vl_pop()
  expect_true("invisible_fill" %in% rules_of(vl_lint(mark)))
})

test_that("bleed ignores text overhanging its layout strip", {
  # A label is routinely placed in a strip sized from an approximate metric and
  # overhangs it by a few pixels. Measured across a grammar layer's output, every
  # escape was a title clearing its strip by 4-8 px and none was a mark, so
  # reporting text here means reporting every plot.
  strip <- vl_scene(6, 2, dpi = 96) |>
    vl_push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.08,
      height = 0.2,
      clip = FALSE
    )) |>
    vl_draw(vl_text_grob(
      "a title wider than its strip",
      gp = vl_gpar(fontsize = 12)
    )) |>
    vl_pop()
  b <- .scene_to_backend(strip)
  n <- as.data.frame(b$lint_table())
  # The fixture must actually escape, or it proves nothing.
  expect_lt(n$x0, n$vp_x0)
  expect_gt(n$x1, n$vp_x1)
  expect_false("bleed" %in% rules_of(vl_lint(strip)))
  # A non-text mark escaping the same viewport is still reported.
  mark <- vl_scene(6, 2, dpi = 96) |>
    vl_push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.08,
      height = 0.2,
      clip = FALSE
    )) |>
    vl_draw(vl_rect_grob(
      width = 6,
      height = 0.5,
      gp = vl_gpar(fill = "red", col = NA)
    )) |>
    vl_pop()
  expect_true("bleed" %in% rules_of(vl_lint(mark)))
})

test_that("hairline catches a stroke thinner than half a pixel", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(hseg(gp = vl_gpar(col = "black", lwd = 0.3)))
  found <- vl_lint(s)
  expect_true("hairline" %in% rules_of(found))
  expect_match(found$message[found$rule == "hairline"], "0.31 px")
  ok <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_segments_grob(0.1, 0.5, 0.9, 0.5, gp = vl_gpar(col = "black")))
  expect_false("hairline" %in% rules_of(vl_lint(ok)))
})

test_that("hairline reads per-element stroke widths", {
  segs <- function(lwd) {
    vl_scene(2, 2, dpi = 100) |>
      vl_draw(vl_segments_grob(
        0.1,
        c(0.3, 0.7),
        0.9,
        c(0.3, 0.7),
        lwd = lwd,
        gp = vl_gpar(col = "black")
      ))
  }
  found <- vl_lint(segs(c(0.1, 0.1)))
  expect_true("hairline" %in% rules_of(found))
  expect_match(found$message[found$rule == "hairline"], "0.10 px")
  # one thin element is enough
  expect_true("hairline" %in% rules_of(vl_lint(segs(c(2, 0.1)))))
  expect_false("hairline" %in% rules_of(vl_lint(segs(c(2, 1)))))
})

test_that("bleed catches a mark escaping a viewport that does not clip", {
  s <- vl_scene(4, 3, dpi = 96) |>
    vl_push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.4,
      height = 0.4,
      clip = FALSE
    )) |>
    vl_draw(vl_rect_grob(
      width = 1.8,
      height = 0.5,
      gp = vl_gpar(fill = "green", col = NA)
    )) |>
    vl_pop()
  found <- vl_lint(s)
  expect_true("bleed" %in% rules_of(found))
  expect_equal(found$severity[found$rule == "bleed"], "note")
  # Clip the same viewport and it is `truncated`'s business, not `bleed`'s.
  clipped <- vl_scene(4, 3, dpi = 96) |>
    vl_push(vl_viewport(
      x = 0.5,
      y = 0.5,
      width = 0.4,
      height = 0.4,
      clip = TRUE
    )) |>
    vl_draw(vl_rect_grob(
      width = 1.8,
      height = 0.5,
      gp = vl_gpar(fill = "green", col = NA)
    )) |>
    vl_pop()
  found2 <- rules_of(vl_lint(clipped))
  expect_false("bleed" %in% found2)
  expect_true("truncated" %in% found2)
  # A mark in the root viewport cannot escape it -- that is the page.
  root <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      width = 0.9,
      height = 0.5,
      gp = vl_gpar(fill = "green", col = NA)
    ))
  expect_false("bleed" %in% rules_of(vl_lint(root)))
})

test_that("the node table reports colours that survive the round trip", {
  # `0xRRGGBBAA` does not fit in a signed 32-bit integer once red reaches 128,
  # and packing it there silently ate the red channel of every light colour.
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = "#EEEEEE", col = "#FF8800")
    ))
  n <- as.data.frame(.scene_to_backend(s)$lint_table())
  expect_equal(.lint_unpack_col(n$fill[1]), c(238, 238, 238, 255))
  expect_equal(.lint_unpack_col(n$col[1]), c(255, 136, 0, 255))
  expect_equal(n$fill_kind[1], "solid")
})

test_that("the node table marks a non-solid fill as such", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = vl_linear_gradient(c("red", "blue")), col = NA)
    ))
  n <- as.data.frame(.scene_to_backend(s)$lint_table())
  # A gradient has no single colour, so `fill` must not pretend otherwise.
  expect_equal(n$fill_kind[1], "linear")
  expect_equal(n$fill[1], 0)
  expect_equal(n$has_fill[1], 1L)
})

test_that("double_draw catches an identical mark drawn twice", {
  s <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(fill = "red")
    )) |>
    vl_draw(vl_rect_grob(width = 0.4, height = 0.4, gp = vl_gpar(fill = "red")))
  found <- vl_lint(s)
  # Both nodes are reported: neither is the culprit on its own.
  expect_equal(sum(found$rule == "double_draw"), 2L)
})

test_that("double_draw leaves the fill-then-border idiom alone", {
  # Drawing the same box twice is legitimate when the two differ: a filled rect
  # and then the same rect with `fill = NA` to put its border on top.
  s <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(fill = "red", col = NA)
    )) |>
    vl_draw(vl_rect_grob(
      width = 0.4,
      height = 0.4,
      gp = vl_gpar(fill = NA, col = "black")
    ))
  expect_false("double_draw" %in% rules_of(vl_lint(s)))
})

test_that("occluded catches a mark hidden behind a later one", {
  s <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.3,
      height = 0.3,
      gp = vl_gpar(fill = "red"),
      name = "under"
    )) |>
    vl_draw(vl_rect_grob(
      width = 0.9,
      height = 0.9,
      gp = vl_gpar(fill = "blue"),
      name = "over"
    ))
  found <- vl_lint(s)
  hit <- found[found$rule == "occluded", , drop = FALSE]
  expect_equal(hit$node, "under")
  expect_match(hit$message, "covered by over")
})

test_that("occluded respects paint order and transparency", {
  # The same two rects the other way round: the small one is on top and visible.
  ordered <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.9,
      height = 0.9,
      gp = vl_gpar(fill = "blue")
    )) |>
    vl_draw(vl_rect_grob(width = 0.3, height = 0.3, gp = vl_gpar(fill = "red")))
  expect_false("occluded" %in% rules_of(vl_lint(ordered)))
  # A see-through cover hides nothing.
  ghost <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.3,
      height = 0.3,
      gp = vl_gpar(fill = "red")
    )) |>
    vl_draw(vl_rect_grob(
      width = 0.9,
      height = 0.9,
      gp = vl_gpar(fill = "blue", alpha = 0.4)
    ))
  expect_false("occluded" %in% rules_of(vl_lint(ghost)))
})

test_that("occluded does not treat a circle's box as a cover", {
  # A circle fills about 79% of its bounding box, so containment in that box is
  # not containment in the circle -- reporting it would be wrong, not just noisy.
  s <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.05,
      height = 0.5,
      gp = vl_gpar(fill = "red")
    )) |>
    vl_draw(vl_circle_grob(r = 0.4, gp = vl_gpar(fill = "blue")))
  expect_false("occluded" %in% rules_of(vl_lint(s)))
})

test_that("label_on_mark catches a label swallowing the point it names", {
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_circle_grob(
      x = 0.4,
      y = 0.5,
      r = vl_unit(4, "pt"),
      gp = vl_gpar(fill = "steelblue", col = NA),
      name = "pt"
    )) |>
    vl_draw(vl_text_grob(
      "Berlin",
      x = 0.4,
      y = 0.5,
      gp = vl_gpar(fontsize = 10)
    ))
  found <- vl_lint(s)
  expect_true("label_on_mark" %in% rules_of(found))
  expect_match(found$message[found$rule == "label_on_mark"], "vl_repel")
  # Offset clear of the marker, it is fine.
  ok <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_circle_grob(
      x = 0.4,
      y = 0.5,
      r = vl_unit(4, "pt"),
      gp = vl_gpar(fill = "steelblue", col = NA)
    )) |>
    vl_draw(vl_text_grob(
      "Berlin",
      x = 0.4,
      y = 0.58,
      gp = vl_gpar(fontsize = 10)
    ))
  expect_false("label_on_mark" %in% rules_of(vl_lint(ok)))
})

test_that("the cross-node rules stay quiet on an ordinary plot", {
  # The noise test. A panel background, bars, value labels above them and a
  # title: text over marks everywhere, and nothing wrong with any of it.
  v <- c(3, 7, 5, 9)
  xs <- seq(0.15, 0.85, length.out = 4)
  # Laid out with headroom on purpose. Text extents are font metrics, so a
  # fixture whose labels sit a few pixels from the page edge asserts "no
  # findings" on one platform and fails on the next; here the nearest label is
  # more than a text height clear of every edge.
  s <- white_scene(5, 3.4, dpi = 96) |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.9,
      height = 0.9,
      gp = vl_gpar(fill = "grey96", col = NA),
      name = "panel"
    )) |>
    vl_draw(vl_rect_grob(
      x = xs,
      y = v / 28,
      width = 0.12,
      height = v / 14,
      gp = vl_gpar(fill = "steelblue", col = NA),
      name = "bars"
    )) |>
    vl_draw(vl_text_grob(
      as.character(v),
      x = xs,
      y = v / 14 + 0.05,
      gp = vl_gpar(fontsize = 10)
    )) |>
    vl_draw(vl_text_grob(
      "Counts",
      x = 0.5,
      y = 0.88,
      gp = vl_gpar(fontsize = 14)
    ))
  expect_equal(nrow(vl_lint(s)), 0L)
})

test_that("tiny_text catches illegible labels and respects the threshold", {
  s <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_text_grob("small", gp = vl_gpar(fontsize = 2)))
  expect_true("tiny_text" %in% rules_of(vl_lint(s)))
  # Lower both floors below the rendered size and it stops firing.
  expect_false(
    "tiny_text" %in% rules_of(vl_lint(s, min_text_px = 1, min_text_pt = 1))
  )
  # Lowering only one is not enough: the rule fires on either floor.
  expect_true("tiny_text" %in% rules_of(vl_lint(s, min_text_px = 1)))
})

test_that("tiny_text catches illegible text at print resolution", {
  # 4 pt is unreadable on paper, but at 300 dpi it is 16.7 device px -- well
  # clear of the pixel floor, so only the point floor can see it.
  s <- vl_scene(3, 2, dpi = 300) |>
    vl_draw(vl_text_grob("4pt caption", gp = vl_gpar(fontsize = 4)))
  found <- vl_lint(s)
  expect_true("tiny_text" %in% rules_of(found))
  expect_match(found$message[found$rule == "tiny_text"], "pt legibility floor")
  # The same label at a size that reads on paper is left alone.
  ok <- vl_scene(3, 2, dpi = 300) |>
    vl_draw(vl_text_grob("9pt caption", gp = vl_gpar(fontsize = 9)))
  expect_false("tiny_text" %in% rules_of(vl_lint(ok)))
})

test_that("label_overlap catches colliding labels only when they collide", {
  clash <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_text_grob(
      "aaaaaaaa",
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 20)
    )) |>
    vl_draw(vl_text_grob(
      "bbbbbbbb",
      x = 0.52,
      y = 0.5,
      gp = vl_gpar(fontsize = 20)
    ))
  expect_true("label_overlap" %in% rules_of(vl_lint(clash)))
  apart <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_text_grob(
      "aaa",
      x = 0.15,
      y = 0.2,
      gp = vl_gpar(fontsize = 10)
    )) |>
    vl_draw(vl_text_grob("bbb", x = 0.85, y = 0.8, gp = vl_gpar(fontsize = 10)))
  expect_false("label_overlap" %in% rules_of(vl_lint(apart)))
})

test_that("label_overlap compares inked glyphs, not line boxes", {
  # Two lines of lowercase text set a little closer than the font's line
  # box: the boxes overlap by a few pixels, the letters are far apart.
  stacked <- function(gap) {
    vl_scene(3, 2, dpi = 100) |>
      vl_draw(vl_text_grob("acme", y = 0.5, gp = vl_gpar(fontsize = 20))) |>
      vl_draw(vl_text_grob("acme", y = 0.5 - gap, gp = vl_gpar(fontsize = 20)))
  }
  near <- stacked(0.11)
  lt <- as.data.frame(vellum:::.scene_to_backend(near)$lint_table())
  lt <- lt[lt$kind == "text", ]
  expect_lt(max(lt$y0), min(lt$y1)) # the line boxes overlap
  expect_gt(max(lt$ink_y0), min(lt$ink_y1)) # the ink does not
  expect_false("label_overlap" %in% rules_of(vl_lint(near)))
  # set on top of each other, the glyphs collide and it is found
  expect_true("label_overlap" %in% rules_of(vl_lint(stacked(0.05))))
  # plain lowercase ink sits inside the line box
  expect_true(all(lt$ink_y0 >= lt$y0 & lt$ink_y1 <= lt$y1))
})

test_that("trailing white space does not widen a label's lint box", {
  box <- function(label) {
    s <- vl_scene(2, 1, dpi = 100) |>
      vl_draw(vl_text_grob(
        label,
        x = 0.1,
        just = "left",
        gp = vl_gpar(fontsize = 16)
      ))
    lt <- as.data.frame(vellum:::.scene_to_backend(s)$lint_table())
    unlist(lt[lt$kind == "text", c("x0", "x1")])
  }
  expect_equal(box("abc   "), box("abc"))
  expect_equal(box("abc\u00a0"), box("abc"))
  # leading white space is where the label's text starts, so it counts
  expect_gt(box("   abc")[["x1"]], box("abc")[["x1"]])
})

test_that("trailing white space does not widen a right-to-left label's lint box", {
  # Right-to-left text ends at its left, where its trailing white space sits.
  box <- function(label) {
    s <- vl_scene(2, 1, dpi = 100) |>
      vl_draw(vl_text_grob(
        label,
        x = 0.1,
        just = "left",
        gp = vl_gpar(fontsize = 16)
      ))
    lt <- as.data.frame(vellum:::.scene_to_backend(s)$lint_table())
    unlist(lt[lt$kind == "text", c("x0", "x1")])
  }
  shalom <- "\u05e9\u05dc\u05d5\u05dd"
  sh <- textshaping::shape_text(shalom)$shape
  skip_if(
    any(sh$index == 0L),
    "no font for Hebrew text"
  )
  expect_equal(box(paste0(shalom, "   ")), box(shalom))
  # A no-break space is set inside the line, moving the text right by its
  # width; the box still holds the text alone.
  expect_equal(diff(box(paste0(shalom, "\u00a0"))), diff(box(shalom)))
})

# The device-px left and right of a label's lint box, set left-aligned.
rtl_lint_box <- function(label) {
  s <- vl_scene(3, 1, dpi = 100) |>
    vl_draw(vl_text_grob(
      label,
      x = 0.1,
      just = "left",
      gp = vl_gpar(fontsize = 16)
    ))
  lt <- as.data.frame(vellum:::.scene_to_backend(s)$lint_table())
  unlist(lt[lt$kind == "text", c("x0", "x1")])
}

skip_without_script <- function(text, script) {
  sh <- textshaping::shape_text(text)$shape
  skip_if(any(sh$index == 0L), paste("no font for", script, "text"))
}

test_that("a right-to-left mark a label starts with does not widen its lint box", {
  shalom <- "\u05e9\u05dc\u05d5\u05dd"
  skip_without_script(shalom, "Hebrew")
  # The mark sets the direction but has no ink; the shaper sets it as an
  # empty glyph at the right end.
  expect_equal(rtl_lint_box(paste0("\u200f", shalom)), rtl_lint_box(shalom))
  expect_equal(
    rtl_lint_box(paste0("\u200f\u200f", shalom)),
    rtl_lint_box(shalom)
  )
})

test_that("an Arabic comma does not set a label right to left, an Arabic question mark does", {
  marhaba <- "\u0645\u0631\u062d\u0628\u0627"
  skip_without_script(marhaba, "Arabic")
  # The comma is a neutral separator: the label reads left to right, and its
  # trailing white space is left out at the right.
  expect_equal(rtl_lint_box("\u060c abc   "), rtl_lint_box("\u060c abc"))
  # The question mark is an Arabic letter to the bidi algorithm: the label
  # reads right to left, so its trailing white space sits at the left.
  expect_equal(
    rtl_lint_box(paste0("\u061f", marhaba, "   ")),
    rtl_lint_box(paste0("\u061f", marhaba))
  )
})

test_that("each line of a label is boxed in its own direction", {
  shalom <- "\u05e9\u05dc\u05d5\u05dd"
  skip_without_script(shalom, "Hebrew")
  expect_equal(
    rtl_lint_box(paste0("abc\n", shalom, "   ")),
    rtl_lint_box(paste0("abc\n", shalom))
  )
  expect_equal(
    rtl_lint_box(paste0(shalom, "\nabc   ")),
    rtl_lint_box(paste0(shalom, "\nabc"))
  )
})

test_that("a label set in a wide box is linted by the extent of its text", {
  # A title set across the page records the whole width; the words take a
  # third of it. A label under the empty part does not touch the title.
  title <- vl_text_grob(
    "Short title",
    x = 0,
    y = 0.9,
    just = c("left", "top"),
    width = vl_unit(4, "in"),
    gp = vl_gpar(fontsize = 16)
  )
  under <- vl_text_grob(
    "35",
    x = 0.8,
    y = 0.9,
    just = c("left", "top"),
    gp = vl_gpar(fontsize = 10)
  )
  s <- vl_scene(4, 2, dpi = 100) |> vl_draw(title) |> vl_draw(under)
  expect_false("label_overlap" %in% rules_of(vl_lint(s)))
  lt <- as.data.frame(vellum:::.scene_to_backend(s)$lint_table())
  box <- lt[lt$label == "Short title", ]
  w <- vl_strwidth("Short title", fontsize = 16, unit = "in") * 100
  expect_equal(box$x1 - box$x0, w, tolerance = 0.1)
  expect_lt(box$x0, 2)
  # the box keeps the line's height, as an unboxed label's does
  plain <- vl_scene(4, 2, dpi = 100) |>
    vl_draw(vl_text_grob("Short title", gp = vl_gpar(fontsize = 16)))
  pl <- as.data.frame(vellum:::.scene_to_backend(plain)$lint_table())
  expect_equal(box$y1 - box$y0, pl$y1 - pl$y0, tolerance = 1e-6)
  # a turned label's box bounds its turned text
  turned <- vl_scene(4, 2, dpi = 100) |>
    vl_draw(vl_text_grob("Short title", rot = 90, gp = vl_gpar(fontsize = 16)))
  tl <- as.data.frame(vellum:::.scene_to_backend(turned)$lint_table())
  expect_equal(tl$y1 - tl$y0, w, tolerance = 0.1)
})

test_that("font_fallback catches a character no font on this machine can draw", {
  # System-dependent by nature -- that a glyph is missing *here* is the whole
  # point of the rule -- so ask the shaper first and skip where it resolves.
  s <- vl_scene(3, 1, dpi = 96) |>
    vl_draw(vl_text_grob("\U0002A6B2 label"))
  n <- as.data.frame(.scene_to_backend(s)$lint_table())
  skip_if(n$notdef[1] == 0L, "a font on this machine covers U+2A6B2")
  found <- vl_lint(s)
  expect_true("font_fallback" %in% rules_of(found))
  hit <- found[found$rule == "font_fallback", , drop = FALSE]
  expect_equal(hit$severity, "warning")
  expect_match(hit$message, "tofu")
  # Ordinary text is left alone.
  ok <- vl_scene(3, 1, dpi = 96) |> vl_draw(vl_text_grob("plain latin text"))
  expect_false("font_fallback" %in% rules_of(vl_lint(ok)))
})

test_that("the node table counts notdef glyphs per text node", {
  s <- vl_scene(3, 1, dpi = 96) |>
    vl_draw(vl_text_grob("ok")) |>
    vl_draw(vl_text_grob("\U0002A6B2 x", y = 0.2)) |>
    vl_draw(vl_rect_grob(width = 0.1, height = 0.1))
  n <- as.data.frame(.scene_to_backend(s)$lint_table())
  expect_equal(n$notdef[1], 0L)
  # Non-text nodes have no glyphs to be missing.
  expect_equal(n$notdef[3], 0L)
  skip_if(n$notdef[2] == 0L, "a font on this machine covers U+2A6B2")
  expect_equal(n$notdef[2], 1L)
})

bars_of <- function(cols, w = 0.06) {
  s <- white_scene(6, 3, dpi = 96)
  xs <- seq(0.08, 0.92, length.out = length(cols))
  for (i in seq_along(cols)) {
    s <- vl_draw(
      s,
      vl_rect_grob(
        x = xs[i],
        y = 0.3,
        width = w,
        height = 0.5,
        gp = vl_gpar(fill = cols[i], col = NA)
      )
    )
  }
  s
}

test_that("cvd_collision catches a palette that collapses", {
  # ggplot2's default three-colour palette: red and green sit 0.325 apart in
  # normal vision and 0.048 apart under deuteranopia.
  found <- vl_lint(bars_of(c("#F8766D", "#00BA38", "#619CFF")))
  hit <- found[found$rule == "cvd_collision", , drop = FALSE]
  expect_equal(nrow(hit), 1L)
  expect_equal(hit$severity, "warning")
  expect_match(hit$message, "#F8766D and #00BA38")
  expect_match(hit$message, "deuteranopia")
})

test_that("lint rules see the colours of a batch coloured per element", {
  s <- white_scene(4, 2, dpi = 96) |>
    vl_draw(vl_rect_grob(
      x = c(0.25, 0.75),
      y = 0.5,
      width = 0.4,
      height = 0.8,
      fill = c("red", "blue"),
      gp = vl_gpar(col = NA),
      name = "bars"
    ))
  found <- vl_lint(s)
  expect_false("invisible" %in% rules_of(found))
  # the ggplot2 palette's red and green, both in one batch
  bars <- white_scene(6, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(
      x = c(0.2, 0.5, 0.8),
      y = 0.3,
      width = 0.06,
      height = 0.5,
      fill = c("#F8766D", "#00BA38", "#619CFF"),
      gp = vl_gpar(col = NA)
    ))
  hit <- vl_lint(bars)
  hit <- hit[hit$rule == "cvd_collision", , drop = FALSE]
  expect_equal(nrow(hit), 1L)
  expect_match(hit$message, "#F8766D and #00BA38")
})

test_that("invisible reads per-element opacities", {
  dots <- function(alpha) {
    white_scene(2, 1, dpi = 96) |>
      vl_draw(vl_circle_grob(
        c(0.25, 0.75),
        0.5,
        0.2,
        alpha = alpha,
        gp = vl_gpar(fill = "red", col = NA)
      ))
  }
  expect_true("invisible" %in% rules_of(vl_lint(dots(c(0, 0)))))
  # one visible element keeps the batch visible
  expect_false("invisible" %in% rules_of(vl_lint(dots(c(0, 1)))))
})

test_that("a batch with per-element opacities covers what is under it only where opaque", {
  covered <- function(alpha) {
    s <- white_scene(2, 2, dpi = 96) |>
      vl_draw(vl_rect_grob(
        width = 0.2,
        height = 0.2,
        gp = vl_gpar(fill = "blue")
      )) |>
      vl_draw(vl_rect_grob(
        x = c(0.5, 0.5),
        width = 0.6,
        height = 0.6,
        alpha = alpha,
        gp = vl_gpar(fill = "red", col = NA)
      ))
    "occluded" %in% rules_of(vl_lint(s))
  }
  expect_true(covered(c(1, 1)))
  expect_false(covered(c(0.5, 0.5)))
})

test_that("a batch is filled in the background colour only if every element is", {
  dots <- function(fill) {
    white_scene(2, 1, dpi = 96) |>
      vl_draw(vl_circle_grob(
        c(0.25, 0.75),
        0.5,
        0.2,
        fill = fill,
        gp = vl_gpar(col = NA)
      ))
  }
  expect_false("invisible_fill" %in% rules_of(vl_lint(dots(c("white", "red")))))
  expect_false("invisible_fill" %in% rules_of(vl_lint(dots(c("red", "white")))))
  expect_true(
    "invisible_fill" %in% rules_of(vl_lint(dots(c("white", "white"))))
  )
})

test_that("double_draw tells batches apart by their per-element colours", {
  bars <- function(fill) {
    vl_rect_grob(
      c(0.25, 0.75),
      0.5,
      0.3,
      0.6,
      fill = fill,
      gp = vl_gpar(col = NA)
    )
  }
  s <- white_scene(2, 1, dpi = 96) |>
    vl_draw(bars(c("red", "blue"))) |>
    vl_draw(bars(c("red", "green")))
  expect_false("double_draw" %in% rules_of(vl_lint(s)))
  s <- vl_draw(s, bars(c("red", "green")))
  expect_true("double_draw" %in% rules_of(vl_lint(s)))
})

test_that("a batch covers only where its elements are opaque", {
  under <- vl_circle_grob(
    0.5,
    0.5,
    0.1,
    gp = vl_gpar(fill = "black", col = NA),
    name = "dot"
  )
  cover <- function(fill) {
    vl_rect_grob(
      c(0.5, 0.1),
      0.5,
      c(1, 0.1),
      c(1, 0.1),
      fill = fill,
      gp = vl_gpar(col = NA)
    )
  }
  occluded <- function(fill) {
    s <- white_scene(2, 2, dpi = 96) |> vl_draw(under) |> vl_draw(cover(fill))
    "occluded" %in% rules_of(vl_lint(s))
  }
  expect_false(occluded(c(NA, "red")))
  expect_false(occluded(c("#FF000080", "red")))
  expect_true(occluded(c("blue", "red")))
  # a batch whose union box covers the dot, but no single element does
  s <- white_scene(2, 2, dpi = 96) |>
    vl_draw(under) |>
    vl_draw(vl_rect_grob(
      c(0.1, 0.9),
      c(0.1, 0.9),
      0.1,
      0.1,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  expect_false("occluded" %in% rules_of(vl_lint(s)))
})

test_that("a ggplot2 bar chart coloured by group is not reported invisible", {
  skip_if_not_installed("ggplot2")
  d <- data.frame(g = c("a", "b", "b", "c"))
  p <- ggplot2::ggplot(d, ggplot2::aes(g, fill = g)) + ggplot2::geom_bar()
  expect_false("invisible" %in% rules_of(vl_lint(as_vellum(p, 4, 3))))
})

test_that("cvd_collision leaves CVD-safe palettes alone", {
  # The case that matters most: a rule that flags Okabe-Ito or viridis is
  # a rule nobody will leave switched on. Okabe-Ito's closest pair holds at
  # 0.075 under deuteranopia, viridis's at 0.212.
  okabe <- c("#E69F00", "#56B4E9", "#009E73", "#CC79A7", "#0072B2", "#D55E00")
  expect_false("cvd_collision" %in% rules_of(vl_lint(bars_of(okabe, w = 0.04))))
  viridis <- c("#440154", "#31688E", "#35B779", "#FDE725")
  expect_false("cvd_collision" %in% rules_of(vl_lint(bars_of(viridis))))
})

test_that("cvd_collision can be pointed at other deficiencies, or switched off", {
  s <- bars_of(c("#D62728", "#2CA02C"))
  expect_false("cvd_collision" %in% rules_of(vl_lint(s, cvd = "none")))
  # Red and green survive protanopia in this metric (0.207 apart) and collapse
  # under deuteranopia (0.041), so asking for both reports once.
  both <- vl_lint(s, cvd = c("deuteranopia", "protanopia"))
  expect_equal(sum(both$rule == "cvd_collision"), 1L)
  expect_error(vl_lint(s, cvd = "nope"), "Unknown")
})

test_that("cvd_collision caps a self-colliding ramp and says how many it dropped", {
  # A 40-step red-to-green diverging scale collides with itself 57 times, and 57
  # findings about one palette communicate nothing.
  ramp <- grDevices::colorRampPalette(c("#B2182B", "#F7F7F7", "#1A9850"))(40)
  found <- vl_lint(bars_of(ramp, w = 0.02))
  hit <- found[found$rule == "cvd_collision", , drop = FALSE]
  expect_equal(nrow(hit), 6L)
  expect_match(hit$message[nrow(hit)], "further colour pairs? also collapse")
})

test_that("cvd_collision ignores translucent and non-solid fills", {
  # A translucent fill's perceived colour is its composite with the backdrop,
  # which is not the value in the node table, so the rule must not guess.
  faded <- white_scene(6, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(
      x = 0.3,
      width = 0.2,
      height = 0.5,
      gp = vl_gpar(fill = "#F8766D80", col = NA)
    )) |>
    vl_draw(vl_rect_grob(
      x = 0.7,
      width = 0.2,
      height = 0.5,
      gp = vl_gpar(fill = "#00BA3880", col = NA)
    ))
  expect_false("cvd_collision" %in% rules_of(vl_lint(faded)))
  # A gradient has no single colour either.
  grad <- white_scene(6, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(
      x = 0.3,
      width = 0.2,
      height = 0.5,
      gp = vl_gpar(fill = vl_linear_gradient(c("#F8766D", "#00BA38")), col = NA)
    )) |>
    vl_draw(vl_rect_grob(
      x = 0.7,
      width = 0.2,
      height = 0.5,
      gp = vl_gpar(fill = "#00BA38", col = NA)
    ))
  expect_false("cvd_collision" %in% rules_of(vl_lint(grad)))
})

test_that("cvd simulation in the linter matches what vl_render() draws", {
  # The linter must not carry a second, drifting copy of the CVD matrices.
  hex <- "#F8766D"
  packed <- {
    m <- grDevices::col2rgb(hex)
    m[1] * 2^24 + m[2] * 2^16 + m[3] * 2^8 + 255
  }
  lab <- rs_cvd_oklab(packed, "deuteranopia")
  # Render a solid page of that colour with the same simulation and convert the
  # resulting pixel through the same path.
  s <- vl_scene(1, 1, dpi = 32, bg = hex)
  px <- .scene_to_backend(s)$rgba()
  s2 <- vl_scene(1, 1, dpi = 32, bg = hex)
  px2 <- vl_scene_raster(s2, cvd = "deuteranopia")[1:4]
  drawn <- px2[1] * 2^24 + px2[2] * 2^16 + px2[3] * 2^8 + 255
  expect_equal(rs_cvd_oklab(drawn, ""), lab, tolerance = 1e-6)
  expect_false(identical(px[1:4], px2))
})

test_that("the overlap sweep agrees with the all-pairs check it replaced", {
  # `label_overlap` uses a sweep instead of comparing every pair in
  # interpreted R. This equivalence test keeps the sweep honest.
  naive <- function(txt) {
    hit <- rep(FALSE, nrow(txt))
    for (i in seq_len(nrow(txt) - 1L)) {
      for (j in seq(i + 1L, nrow(txt))) {
        if (
          txt$x0[i] < txt$x1[j] &&
            txt$x1[i] > txt$x0[j] &&
            txt$y0[i] < txt$y1[j] &&
            txt$y1[i] > txt$y0[j]
        ) {
          hit[i] <- TRUE
          hit[j] <- TRUE
        }
      }
    }
    hit
  }
  set.seed(42)
  n <- 120
  x <- runif(n)
  y <- runif(n)
  s <- vl_scene(6, 4, dpi = 96)
  for (i in seq_len(n)) {
    s <- vl_draw(
      s,
      vl_text_grob(
        sprintf("lbl%d", i),
        x = x[i],
        y = y[i],
        gp = vl_gpar(fontsize = 9)
      )
    )
  }
  txt <- as.data.frame(.scene_to_backend(s)$lint_table())
  pairs <- .lint_box_pairs(txt)
  swept <- rep(FALSE, nrow(txt))
  swept[unique(as.vector(pairs))] <- TRUE
  expect_identical(swept, naive(txt))
  # And the scene really does have collisions, so this is not a vacuous pass.
  expect_gt(sum(swept), 0L)
})

test_that("the overlap sweep handles edges, padding and degenerate input", {
  boxes <- function(...) as.numeric(c(...))
  # Sharing an edge exactly is not an overlap.
  expect_length(rs_box_overlaps(boxes(0, 0, 10, 10, 10, 0, 20, 10), 0), 0L)
  # Padding closes a gap.
  expect_equal(
    rs_box_overlaps(boxes(0, 0, 10, 10, 12, 0, 20, 10), 0),
    integer()
  )
  expect_equal(
    rs_box_overlaps(boxes(0, 0, 10, 10, 12, 0, 20, 10), 2),
    c(1L, 2L)
  )
  # Overlap in x but not y is not an overlap.
  expect_length(rs_box_overlaps(boxes(0, 0, 10, 10, 5, 50, 15, 60), 0), 0L)
  # Pairs come back low index first, and one box cannot collide with itself.
  expect_equal(rs_box_overlaps(boxes(5, 5, 15, 15, 0, 0, 10, 10), 0), c(1L, 2L))
  expect_length(rs_box_overlaps(boxes(0, 0, 10, 10), 0), 0L)
  expect_length(rs_box_overlaps(numeric(), 0), 0L)
  # Three mutually overlapping boxes give all three pairs.
  all3 <- rs_box_overlaps(boxes(0, 0, 10, 10, 1, 1, 11, 11, 2, 2, 12, 12), 0)
  expect_equal(length(all3), 6L)
})

test_that("low_contrast measures text against its actual backdrop", {
  faint <- white_scene(3, 2) |>
    vl_draw(vl_text_grob("faint", gp = vl_gpar(col = "#EEEEEE", fontsize = 20)))
  expect_true("low_contrast" %in% rules_of(vl_lint(faint)))
  # Same colour, dark page: now it is perfectly readable.
  ok <- vl_scene(3, 2, dpi = 100, bg = "grey10") |>
    vl_draw(vl_text_grob("faint", gp = vl_gpar(col = "#EEEEEE", fontsize = 20)))
  expect_false("low_contrast" %in% rules_of(vl_lint(ok)))
})

test_that("findings carry the grob name when there is one", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      x = 3,
      width = 0.2,
      gp = vl_gpar(fill = "red"),
      name = "stray"
    ))
  expect_true("stray" %in% vl_lint(s)$node)
})

test_that("overplotted names the layer that is too dense", {
  set.seed(1)
  # 20000 points in a panel paints an average pixel ~38 times.
  dense <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(runif(20000), runif(20000), name = "cloud"))
  found <- vl_lint(dense)
  hit <- found[found$rule == "overplotted", , drop = FALSE]
  expect_equal(hit$node, "cloud")
  expect_match(hit$message, "datashade")
  # A few thousand well-spread points sit around 4, and are left alone.
  ok <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(runif(2000), runif(2000)))
  expect_false("overplotted" %in% rules_of(vl_lint(ok)))
  # The threshold is the caller's to move.
  expect_true("overplotted" %in% rules_of(vl_lint(ok, max_overplot = 2)))
})

test_that("ctx$region reads a block of composited pixels", {
  withr::defer(rm("probe", envir = .lint_rules))
  seen <- NULL
  vl_lint_rule(
    "probe",
    function(scene, nodes, ctx) {
      seen <<- list(block = ctx$region(40, 40, 42, 41), one = ctx$pixel(41, 40))
      NULL
    },
    "probe"
  )
  s <- white_scene() |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "black", col = NA)))
  vl_lint(s, rules = "probe")
  # 3 x 2 pixels, one row each, RGBA columns.
  expect_equal(dim(seen$block), c(6L, 4L))
  expect_equal(colnames(seen$block), c("r", "g", "b", "a"))
  # All inside the black rect, and agreeing with the single-pixel sampler.
  expect_equal(nrow(unique(seen$block)), 1L)
  expect_equal(as.numeric(seen$block[1, ]), c(0, 0, 0, 255))
  expect_equal(as.numeric(seen$one), as.numeric(seen$block[2, ]))
})

test_that("ctx$elements gives the per-element view of a batch", {
  withr::defer(rm("probe", envir = .lint_rules))
  seen <- NULL
  vl_lint_rule(
    "probe",
    function(scene, nodes, ctx) {
      seen <<- list(el = ctx$elements(), nodes = nodes)
      NULL
    },
    "probe"
  )
  s <- vl_scene(3, 2, dpi = 96) |>
    vl_draw(vl_points_grob(c(0.2, 0.5, 0.8), c(0.5, 0.5, 0.5)))
  vl_lint(s, rules = "probe")
  # One node, three elements.
  expect_equal(nrow(seen$nodes), 1L)
  expect_equal(nrow(seen$el), 3L)
  expect_true(all(c("node", "x0", "y1") %in% names(seen$el)))
})

test_that("a rule declaring kinds is skipped when the scene has none", {
  withr::defer(rm("hexes", envir = .lint_rules))
  ran <- FALSE
  vl_lint_rule(
    "hexes",
    function(scene, nodes, ctx) {
      ran <<- TRUE
      NULL
    },
    "hexagons only",
    kinds = "hexagon"
  )
  vl_lint(
    vl_scene(2, 2, dpi = 96) |> vl_draw(vl_rect_grob(width = 0.2, height = 0.2))
  )
  expect_false(ran)
  vl_lint(
    vl_scene(2, 2, dpi = 96) |> vl_draw(vl_hexagon_grob(0.5, 0.5, r = 0.2))
  )
  expect_true(ran)
})

test_that("vl_lint_rules reports the rule metadata", {
  meta <- vl_lint_rules()
  expect_true(all(c("kinds", "needs_pixels", "tags") %in% names(meta)))
  # `low_contrast` is the one built-in rule that has to render the scene.
  expect_true(meta$needs_pixels[meta$rule == "low_contrast"])
  expect_false(meta$needs_pixels[meta$rule == "offscreen"])
  expect_equal(meta$kinds[meta$rule == "tiny_text"], "text")
})

test_that("severity can be overridden per rule", {
  s <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_text_grob("small", gp = vl_gpar(fontsize = 2)))
  expect_equal(
    unique(vl_lint(s)$severity[vl_lint(s)$rule == "tiny_text"]),
    "warning"
  )
  quiet <- vl_lint(s, severity = c(tiny_text = "note"))
  expect_equal(quiet$severity[quiet$rule == "tiny_text"], "note")
  expect_error(
    vl_lint(s, severity = c(tiny_text = "fatal")),
    "Severity must be"
  )
  expect_error(vl_lint(s, severity = "note"), "named character vector")
})

test_that("rules can be selected, and an unknown one errors", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_text_grob("x", x = 3, gp = vl_gpar(fontsize = 2)))
  only <- vl_lint(s, rules = "tiny_text")
  expect_equal(rules_of(only), "tiny_text")
  expect_error(vl_lint(s, rules = "no_such_rule"), "Unknown lint rule")
})

test_that("a downstream package can register its own rule", {
  withr::defer(rm("test_rule", envir = .lint_rules))
  vl_lint_rule(
    "test_rule",
    function(scene, nodes, ctx) {
      vl_lint_finding(
        "test_rule",
        "note",
        nodes[nodes$kind == "circle", , drop = FALSE],
        "a circle was found"
      )
    },
    "test"
  )
  expect_true("test_rule" %in% vl_lint_rules()$rule)
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_circle_grob(gp = vl_gpar(fill = "red")))
  expect_true("test_rule" %in% rules_of(vl_lint(s)))
})

test_that("findings carry the node's device box", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      x = 3,
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "red"),
      name = "stray"
    ))
  found <- vl_lint(s)
  box <- found[found$node == "stray", c("x0", "y0", "x1", "y1")][1, ]
  expect_true(all(is.finite(unlist(box))))
  # x = 3 npc of a 200 px page is 600 px, so the box is off to the right.
  expect_gt(box$x0, 200)
})

test_that("a rule that fails is reported, not fatal", {
  withr::defer(rm("boom", envir = .lint_rules))
  vl_lint_rule("boom", function(scene, nodes, ctx) stop("kaboom"), "explodes")
  s <- vl_scene(2, 2, dpi = 100) |> vl_draw(vl_text_grob("x", x = 5))
  found <- vl_lint(s)
  expect_true("rule_error" %in% found$rule)
  err <- found[found$rule == "rule_error", , drop = FALSE]
  expect_equal(err$node, "boom")
  expect_match(err$message, "kaboom")
  # The other rules still ran.
  expect_true("offscreen" %in% found$rule)
})

test_that("a rule returning the wrong shape is reported as a rule error", {
  withr::defer(rm("wrong", envir = .lint_rules))
  vl_lint_rule(
    "wrong",
    function(scene, nodes, ctx) data.frame(oops = 1),
    "bad shape"
  )
  found <- vl_lint(vl_scene(2, 2, dpi = 100))
  expect_true("rule_error" %in% found$rule)
  expect_match(found$message[found$rule == "rule_error"], "required column")
})

test_that("a rule can hand-build a finding without the geometry columns", {
  withr::defer(rm("bare", envir = .lint_rules))
  vl_lint_rule(
    "bare",
    function(scene, nodes, ctx) {
      data.frame(
        rule = "bare",
        severity = "note",
        node = "somewhere",
        message = "no geometry here",
        stringsAsFactors = FALSE
      )
    },
    "minimal"
  )
  found <- vl_lint(vl_scene(2, 2, dpi = 100))
  expect_equal(nrow(found), 1L)
  expect_true(is.na(found$x0))
})

test_that("exclude drops findings for a node you have accepted", {
  s <- vl_scene(3, 2, dpi = 96) |>
    vl_draw(vl_text_grob("off the edge", x = 1.6, y = 0.5, name = "stray")) |>
    vl_draw(vl_text_grob(
      "tiny",
      x = 0.5,
      y = 0.2,
      gp = vl_gpar(fontsize = 2),
      name = "small"
    ))
  expect_equal(rules_of(vl_lint(s)), c("offscreen", "tiny_text"))
  expect_equal(rules_of(vl_lint(s, exclude = "stray")), "tiny_text")
  expect_equal(nrow(vl_lint(s, exclude = c("stray", "small"))), 0L)
  # A stale exclude list looks exactly like a working one, so it says so.
  expect_warning(vl_lint(s, exclude = "strya"), "matches nothing")
})

test_that("exclude can name what a rule reported, not just a node", {
  # A registered rule is free to report something that is not a node in the
  # table -- a grammar layer reports on a scale -- and excluding one of those
  # suppresses the finding without warning that it matched nothing.
  withr::defer(rm("scale_rule", envir = .lint_rules))
  vl_lint_rule(
    "scale_rule",
    function(scene, nodes, ctx) {
      data.frame(
        rule = "scale_rule",
        severity = "note",
        node = "scale:color",
        message = "the colour scale has one level",
        stringsAsFactors = FALSE
      )
    },
    "reports on a scale, not a node"
  )
  s <- vl_scene(2, 2, dpi = 96) |>
    vl_draw(vl_rect_grob(width = 0.2, height = 0.2))
  expect_equal(nrow(vl_lint(s, rules = "scale_rule")), 1L)
  expect_silent(vl_lint(s, rules = "scale_rule", exclude = "scale:color"))
  out <- vl_lint(s, rules = "scale_rule", exclude = "scale:color")
  expect_equal(nrow(out), 0L)
  # A genuinely stale entry still warns.
  expect_warning(vl_lint(s, exclude = "scale:nope"), "matches nothing")
})

test_that("vl_lint_assert fails on findings and passes a clean scene", {
  s <- vl_scene(3, 2, dpi = 96) |>
    vl_draw(vl_text_grob("off the edge", x = 1.6, y = 0.5, name = "stray"))
  expect_error(vl_lint_assert(s), "lint finding")
  expect_error(vl_lint_assert(s), "offscreen")
  expect_warning(vl_lint_assert(s, on = "warn"), "lint finding")
  # Arguments pass through to `vl_lint()`, so a suppressed scene asserts clean.
  expect_silent(vl_lint_assert(s, exclude = "stray"))
  clean <- vl_scene(3, 2, dpi = 96) |>
    vl_draw(vl_text_grob("fine", gp = vl_gpar(fontsize = 12)))
  expect_equal(nrow(vl_lint_assert(clean)), 0L)
})

test_that("vl_lint_assert can be made to fail on notes too", {
  # A note-only scene: a mark cropped by the page edge.
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_rect_grob(
      x = 0.95,
      width = 0.4,
      height = 0.3,
      gp = vl_gpar(fill = "red")
    ))
  expect_equal(unique(vl_lint(s)$severity), "note")
  expect_silent(vl_lint_assert(s))
  expect_error(vl_lint_assert(s, severity = "note"), "lint finding")
})

test_that("vl_lint_assert survives a rule message containing braces", {
  # A finding's message is data, not a glue template.
  withr::defer(rm("bracey", envir = .lint_rules))
  vl_lint_rule(
    "bracey",
    function(scene, nodes, ctx) {
      vl_lint_finding(
        "bracey",
        "warning",
        nodes[1, , drop = FALSE],
        "a {brace} here"
      )
    },
    "braces"
  )
  s <- vl_scene(2, 2, dpi = 96) |>
    vl_draw(vl_rect_grob(width = 0.2, height = 0.2))
  expect_error(vl_lint_assert(s, rules = "bracey"), "brace")
})

test_that("vl_lint_overlay boxes every finding that has geometry", {
  s <- vl_scene(3, 2, dpi = 96) |>
    vl_draw(vl_text_grob("off the edge", x = 1.6, y = 0.5, name = "stray")) |>
    vl_draw(vl_text_grob(
      "tiny",
      x = 0.5,
      y = 0.2,
      gp = vl_gpar(fontsize = 2),
      name = "small"
    ))
  ov <- vl_lint_overlay(s)
  nms <- vl_node_names(ov)
  expect_equal(sum(grepl("^lint_box_", nms)), 2L)
  expect_equal(sum(grepl("^lint_label_", nms)), 2L)
  expect_false(any(grepl(
    "^lint_label_",
    vl_node_names(vl_lint_overlay(s, labels = FALSE))
  )))
  # It renders.
  expect_gt(length(vl_scene_png(ov)), 0L)
})

test_that("vl_lint_overlay draws at page level, not inside a pushed viewport", {
  # A scene left inside a viewport would otherwise get the overlay in that
  # viewport's coordinates, while the boxes are in page npc.
  s <- vl_scene(3, 2, dpi = 96) |>
    vl_push(vl_viewport(x = 0.3, y = 0.3, width = 0.3, height = 0.3)) |>
    vl_draw(vl_text_grob("tiny", gp = vl_gpar(fontsize = 2), name = "small"))
  n <- as.data.frame(.scene_to_backend(vl_lint_overlay(s))$lint_table())
  mark <- n[n$name == "small", , drop = FALSE]
  box <- n[n$name == "lint_box_1", , drop = FALSE]
  # Different viewports, and the box still surrounds the mark it points at.
  expect_false(box$vp == mark$vp)
  expect_lt(box$x0, mark$x0)
  expect_gt(box$x1, mark$x1)
})

test_that("vl_lint_overlay merges findings that share a box and skips geometry-free ones", {
  # One label that is both too small and too faint gets one box naming both.
  s <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_text_grob(
      "faint",
      gp = vl_gpar(fontsize = 4, col = "#F4F4F4"),
      name = "t"
    ))
  found <- vl_lint(s)
  expect_gt(length(unique(found$rule)), 1L)
  ov <- vl_lint_overlay(s)
  expect_equal(sum(grepl("^lint_box_", vl_node_names(ov))), 1L)
  # A finding with no geometry has nothing to point at.
  bare <- found[1, , drop = FALSE]
  bare[, c("x0", "y0", "x1", "y1")] <- NA_real_
  expect_equal(vl_node_names(vl_lint_overlay(s, bare)), "t")
})

test_that("the print method summarises without erroring", {
  # cli writes through conditions rather than stdout, so capture that stream
  # instead of using expect_output.
  s <- vl_scene(2, 2, dpi = 100) |> vl_draw(vl_text_grob("x", x = 5))
  found <- vl_lint(s)
  out <- paste(capture.output(print(found), type = "message"), collapse = " ")
  expect_match(out, "offscreen")
  clean <- paste(
    capture.output(print(vl_lint(vl_scene(1, 1))), type = "message"),
    collapse = " "
  )
  expect_match(clean, "No lint findings")
  expect_identical(print(found), found)
})

test_that("the node table records no stroke width for an lwd past f32 range", {
  s <- vl_scene(100, 100) |>
    vl_draw(vl_lines_grob(c(0, 1), c(0, 1), gp = vl_gpar(lwd = 1e300)))
  b <- .scene_to_backend(s)
  n <- as.data.frame(b$lint_table())
  expect_identical(n$lwd_px, 0)
  # Without a stroke width the line's box is its own extent, not a huge pad.
  expect_lte(n$x1, b$dim()[1])
  expect_lte(n$y1, b$dim()[2])
})

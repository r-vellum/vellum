# Multi-line (\n) text and vectorised / multi-line vl_md() labels. Single-line output
# is byte-identical (covered by the existing text snapshot tests); here we check
# the new stacking + vectorisation and that renders don't error.

test_that(".compose_plain: single-line delegates unchanged, multi-line stacks", {
  fam <- ""
  it <- FALSE
  wt <- "normal"
  sz <- 12
  one <- .compose_plain("hello", fam, it, wt, sz)
  ref <- .shape_cached("hello", fam, it, wt, sz)[[1]]
  expect_equal(one$w, ref$w) # single line == plain cached entry
  expect_equal(one$h, ref$h)
  expect_equal(one$n, ref$n)

  hi <- .compose_plain("hi", fam, it, wt, sz)
  two <- .compose_plain("hello\nhi", fam, it, wt, sz)
  expect_gt(two$h, one$h) # two lines are taller
  expect_equal(two$w, max(one$w, hi$w)) # width is the widest line
  expect_equal(two$n, one$n + hi$n) # glyphs are the sum of both lines
})

test_that("vl_md() is vectorised and handles embedded newlines", {
  expect_true(S7::S7_inherits(vl_md("*a*"), vellum_md_label))
  v <- vl_md(c("*a*", "**b**"))
  expect_type(v, "list")
  expect_length(v, 2L)
  expect_true(all(vapply(
    v,
    function(x) S7::S7_inherits(x, vellum_md_label),
    logical(1)
  )))

  h1 <- .label_extent_pt(vl_md("ab"), "", "plain", 12)[2]
  h2 <- .label_extent_pt(vl_md("ab\ncd"), "", "plain", 12)[2]
  expect_gt(h2, h1) # a newline adds a line -> taller
})

test_that("multi-line plain and per-datum rich labels render without error", {
  s <- vl_scene(3, 2, bg = "white") |>
    vl_draw(vl_text_grob("a\nb\nc", 0.5, 0.6)) |>
    vl_draw(vl_text_grob(vl_md(c("*x*", "**y**")), c(0.3, 0.7), 0.3))
  f <- expect_no_error(render_file(s, "png"))
})

# --- batched shaping ----------------------------------------------
# `.compose_plain_batch()` shapes every distinct line of every label in one
# `.shape_cached()` call. It must agree element-for-element with composing the
# labels one at a time, which is what it replaced.

test_that(".compose_plain_batch matches per-label composition exactly", {
  fam <- ""
  it <- FALSE
  wt <- "normal"
  sz <- 12
  labs <- c(
    "hello",
    "one\ntwo",
    "solo",
    "a\nb\nc",
    "hello",
    "hi\nthere",
    "there"
  )
  batched <- .compose_plain_batch(labs, fam, it, wt, sz)
  one_by_one <- lapply(labs, .compose_plain, fam, it, wt, sz)
  expect_equal(batched, one_by_one)
})

test_that(".compose_plain_batch handles a blank line (empty string lookup)", {
  # "a\n\nb" contains an empty line. A name-based lookup silently drops it,
  # because `x[""]` never matches a name -- so this is indexed by position.
  fam <- ""
  it <- FALSE
  wt <- "normal"
  sz <- 12
  labs <- c("a\n\nb", "c")
  expect_equal(
    .compose_plain_batch(labs, fam, it, wt, sz),
    lapply(labs, .compose_plain, fam, it, wt, sz)
  )
})

test_that(".compose_plain_batch takes the no-linebreak fast path", {
  fam <- ""
  it <- FALSE
  wt <- "normal"
  sz <- 12
  labs <- c("aa", "bb", "cc")
  expect_equal(
    .compose_plain_batch(labs, fam, it, wt, sz),
    .shape_cached(labs, fam, it, wt, sz)
  )
})

test_that("a label that is also a line of another label resolves consistently", {
  fam <- ""
  it <- FALSE
  wt <- "normal"
  sz <- 12
  b <- .compose_plain_batch(c("hi\nthere", "hi"), fam, it, wt, sz)
  expect_equal(b[[2]], .shape_cached("hi", fam, it, wt, sz)[[1]])
})

# --- lineheight -------------------------------------------------------

mm <- function(g) vl_convert(vl_grob_height(g), "mm")

test_that("vl_grob_height() of multi-line text honours lineheight", {
  h <- function(lh, lab = "a\nb") {
    mm(vl_text_grob(lab, gp = vl_gpar(fontsize = 9, lineheight = lh)))
  }
  # Two lines, stacked `lh` font sizes apart: one more line pitch per step.
  expect_equal(h(2) - h(1), 9 / 72 * 25.4)
  expect_equal(h(3, "a\nb\nc") - h(1, "a\nb\nc"), 2 * 2 * 9 / 72 * 25.4)
  # unset is vellum's (and grid's) 1.2
  expect_equal(mm(vl_text_grob("a\nb", gp = vl_gpar(fontsize = 9))), h(1.2))
  # a single line has no line pitch to scale
  expect_equal(h(2, "ab"), h(1, "ab"))
  # the widest label of a vector, multi-line or not, sets the extent
  g <- vl_text_grob(
    c("a", "a\nb\nc"),
    gp = vl_gpar(fontsize = 9, lineheight = 2)
  )
  expect_equal(mm(g), h(2, "a\nb\nc"))
})

test_that("multi-line text is measured at the height it is drawn", {
  for (lh in c(NA, 0.8, 2)) {
    gp <- if (is.na(lh)) {
      vl_gpar(fontsize = 9)
    } else {
      vl_gpar(fontsize = 9, lineheight = lh)
    }
    g <- vl_text_grob("Ag\nb\ncy", key = "t", gp = gp)
    s <- vl_scene(4, 4, dpi = 72) |> vl_draw(g)
    el <- vl_scene_model(s)$elements
    drawn_mm <- (el$y1 - el$y0) / 72 * 25.4
    expect_equal(mm(g), drawn_mm, tolerance = 1e-6)
  }
})

test_that("drawing honours lineheight for plain, wrapped and vl_md() labels", {
  hpx <- function(g) {
    el <- vl_scene_model(vl_scene(4, 4, dpi = 72) |> vl_draw(g))$elements
    el$y1 - el$y0
  }
  gp1 <- vl_gpar(fontsize = 10, lineheight = 1)
  gp2 <- vl_gpar(fontsize = 10, lineheight = 2)
  expect_equal(
    hpx(vl_text_grob("a\nb", key = "k", gp = gp2)) -
      hpx(vl_text_grob("a\nb", key = "k", gp = gp1)),
    10
  )
  wrapped <- function(gp) {
    vl_text_grob(
      "one two three four",
      width = vl_unit(8, "mm"),
      key = "k",
      gp = gp
    )
  }
  n_lines <- length(
    .compose_wrapped(
      "one two three four",
      8 / 25.4 * 72,
      "left",
      "",
      FALSE,
      "normal",
      10
    )$lines
  )
  expect_gt(n_lines, 1L)
  expect_equal(hpx(wrapped(gp2)) - hpx(wrapped(gp1)), 10 * (n_lines - 1))
  expect_equal(
    mm(wrapped(gp2)) - mm(wrapped(gp1)),
    10 * (n_lines - 1) / 72 * 25.4
  )
  expect_equal(
    hpx(vl_text_grob(vl_md("*a*\nb"), key = "k", gp = gp2)) -
      hpx(vl_text_grob(vl_md("*a*\nb"), key = "k", gp = gp1)),
    10
  )
  expect_equal(
    mm(vl_text_grob(vl_md("*a*\nb"), gp = gp2)) -
      mm(vl_text_grob(vl_md("*a*\nb"), gp = gp1)),
    10 / 72 * 25.4
  )
})

test_that("vl_gpar() validates lineheight", {
  expect_error(vl_gpar(lineheight = -1), "non-negative finite")
  expect_error(vl_gpar(lineheight = Inf), "non-negative finite")
  expect_error(vl_gpar(lineheight = NA_real_), "non-negative finite")
  expect_error(vl_gpar(lineheight = c(1, 2)), "non-negative finite")
  expect_error(vl_gpar(lineheight = "big"), "non-negative finite")
  expect_identical(vl_gpar(lineheight = 1.5)@lineheight, 1.5)
})

test_that("lineheight = 0 draws the lines on top of each other, as grid does", {
  one <- mm(vl_text_grob("a", gp = vl_gpar(fontsize = 9)))
  expect_equal(
    mm(vl_text_grob("a\nb", gp = vl_gpar(fontsize = 9, lineheight = 0))),
    one
  )
  s <- vl_scene(3, 3) |>
    vl_draw(vl_text_grob("a\nb", gp = vl_gpar(fontsize = 9, lineheight = 0)))
  expect_no_error(vl_scene_svg(s))
  # a grid grob with lineheight = 0 converts, as it did before lineheight
  # was validated
  g <- grid::textGrob(c("a\nb", "c\nd"), gp = grid::gpar(lineheight = 0))
  expect_no_error(vl_scene_svg(as_vellum(g, 3, 3, 72)))
})

# --- vl_strheight() and the line unit -------------------------

test_that("vl_strheight() measures multi-line labels as drawn", {
  sh <- function(lab, ...) {
    vl_strheight(lab, fontsize = 9, units = "mm", ...)
  }
  # the same block vl_grob_height() reports, at the default and a set lineheight
  for (lab in c("a\nb", "Ag\nb\ncy", "a\n\nb")) {
    expect_equal(sh(lab), mm(vl_text_grob(lab, gp = vl_gpar(fontsize = 9))))
    expect_equal(
      sh(lab, lineheight = 2),
      mm(vl_text_grob(lab, gp = vl_gpar(fontsize = 9, lineheight = 2)))
    )
  }
  # one more line pitch per step of lineheight per extra line
  expect_equal(
    sh("a\nb", lineheight = 2) - sh("a\nb", lineheight = 1),
    9 / 72 * 25.4
  )
  # cex scales the pitch with the font, as fontsize does
  expect_equal(
    vl_strheight("a\nb", fontsize = 9, cex = 2, units = "mm"),
    vl_strheight("a\nb", fontsize = 18, units = "mm")
  )
  # single lines keep textshaping's metrics, whatever the lineheight
  one <- textshaping::shape_text("ab", size = 9, res = 72)$metrics$height
  expect_equal(sh("ab", lineheight = 3), one / 72 * 25.4)
  # vectorised, multi-line and single labels mixed, in order
  expect_equal(
    sh(c("ab", "a\nb", "c"), lineheight = 2),
    c(sh("ab"), sh("a\nb", lineheight = 2), sh("c"))
  )
  # vl_md() labels take the lineheight too
  expect_equal(
    sh(vl_md("*a*\nb"), lineheight = 2) - sh(vl_md("*a*\nb"), lineheight = 1),
    9 / 72 * 25.4
  )
  # widths are untouched
  expect_equal(
    vl_strwidth("a\nbbb", fontsize = 9),
    textshaping::shape_text("a\nbbb", size = 9, res = 72)$metrics$width / 72
  )
  expect_error(sh("a\nb", lineheight = -1), "non-negative finite")
  expect_error(sh("a\nb", lineheight = c(1, 2)), "non-negative finite")
})

test_that("vl_strheight() and vl_strwidth() recycle a vector fontsize or cex", {
  labs <- c("a\nb", "c\nd", "e")
  one <- function(f, lab, size) f(lab, fontsize = size, units = "pt")
  for (f in list(vl_strheight, vl_strwidth)) {
    got <- f(labs, fontsize = c(9, 18, 12), units = "pt")
    expect_equal(
      got,
      c(one(f, labs[1], 9), one(f, labs[2], 18), one(f, labs[3], 12))
    )
    # cex recycles too, and multiplies fontsize
    got <- f(labs, fontsize = 10, cex = c(1, 2), units = "pt")
    expect_equal(
      got,
      c(one(f, labs[1], 10), one(f, labs[2], 20), one(f, labs[3], 10))
    )
  }
  # a multi-line label at twice the size is about twice as tall: the line
  # pitch scales exactly, a line's own shaped height only to within the
  # font's per-size rounding (FreeType on Linux)
  h <- vl_strheight(c("a\nb", "a\nb"), fontsize = c(9, 18), units = "pt")
  expect_equal(h[2], 2 * h[1], tolerance = 1e-3)
  # the pitch part is exact: one more lineheight step adds one font size
  h2 <- vl_strheight(
    c("a\nb", "a\nb"),
    fontsize = c(9, 18),
    lineheight = 2.2,
    units = "pt"
  )
  expect_equal(h2 - h, c(9, 18))
})

test_that("the line and strheight units honour lineheight", {
  pt_mm <- 25.4 / 72
  g <- vl_text_grob("x", gp = vl_gpar(lineheight = 2))
  expect_equal(vl_convert(vl_unit(1, "line", data = g), "mm"), 12 * 2 * pt_mm)
  # unset is 1.2, as before
  g0 <- vl_text_grob("x")
  expect_equal(
    vl_convert(vl_unit(1, "line", data = g0), "mm"),
    12 * 1.2 * pt_mm
  )
  # a strheight unit measures a multi-line label at the data's lineheight
  u <- vl_unit(1, "strheight", data = list(label = "a\nb", lineheight = 2))
  expect_equal(
    vl_convert(u, "mm"),
    vl_strheight("a\nb", units = "mm", lineheight = 2)
  )
  expect_error(
    vl_unit(1, "strheight", data = list(label = "a\nb", lineheight = -1)),
    "data$lineheight",
    fixed = TRUE
  )
})

test_that("char and line units take a grob's fontsize and cex", {
  pt_mm <- 25.4 / 72
  # grid: inside a gp of fontsize 20, cex 1.5, lineheight 2, 1 char is
  # 30 pt and 1 line 60 pt
  g <- vl_text_grob("x", gp = vl_gpar(fontsize = 20, cex = 1.5, lineheight = 2))
  expect_equal(vl_convert(vl_unit(1, "char", data = g), "mm"), 30 * pt_mm)
  expect_equal(vl_convert(vl_unit(1, "line", data = g), "mm"), 60 * pt_mm)
  # an unset gp keeps 12 pt and 1.2
  g0 <- vl_text_grob("x")
  expect_equal(vl_convert(vl_unit(2, "char", data = g0), "mm"), 24 * pt_mm)
  # the list form agrees with the grob form
  expect_equal(
    vl_convert(
      vl_unit(1, "line", data = list(fontsize = 20, cex = 1.5, lineheight = 2)),
      "mm"
    ),
    vl_convert(vl_unit(1, "line", data = g), "mm")
  ) # `data = list(grob = g)` resolves as `data = g`
  for (u in c("char", "line")) {
    expect_equal(
      vl_convert(vl_unit(1, u, data = list(grob = g)), "mm"),
      vl_convert(vl_unit(1, u, data = g), "mm")
    )
  }
  # a vector gp uses its first element, as grid does
  gv <- vl_text_grob(c("a", "b"), gp = vl_gpar(fontsize = c(10, 20)))
  expect_equal(vl_convert(vl_unit(1, "char", data = gv), "mm"), 10 * pt_mm)
  expect_equal(
    vl_convert(vl_unit(1, "line", data = gv), "mm"),
    10 * 1.2 * pt_mm
  )
})

test_that("char and line units on a text grob with a size per label use its base size", {
  pt_mm <- 25.4 / 72
  # a size per label from the fontsize argument: the default 12 pt, scaled
  # by gp's cex, whatever the first label's size
  gc <- vl_text_grob(c("a", "b"), fontsize = c(10, 20), gp = vl_gpar(cex = 2))
  expect_equal(vl_convert(vl_unit(1, "char", data = gc), "mm"), 24 * pt_mm)
  # with a single gp$fontsize beside it, that size
  gs <- vl_text_grob(
    c("a", "b"),
    fontsize = c(10, 20),
    gp = vl_gpar(fontsize = 30)
  )
  expect_equal(vl_convert(vl_unit(1, "char", data = gs), "mm"), 30 * pt_mm)
  expect_equal(gs@efontsize, c(10, 20))
  # a missing first size does not make the unit missing
  gna <- vl_text_grob(c("a", "b"), fontsize = c(NA, 20))
  expect_equal(vl_convert(vl_unit(1, "char", data = gna), "mm"), 12 * pt_mm)
  # the base size does not draw: each label keeps its own size
  expect_identical(
    vl_scene_svg(vl_draw(white_scene(2, 1), gs)),
    vl_scene_svg(vl_draw(
      white_scene(2, 1),
      vl_text_grob(c("a", "b"), fontsize = c(10, 20))
    ))
  )
  # and an edit of another per-label style keeps the sizes
  s <- vl_draw(
    white_scene(),
    vl_text_grob(c("a", "b"), fontsize = c(10, 20), name = "t")
  )
  e <- vl_get_node(vl_edit_node(s, "t", col = c("red", "blue")), "t")
  expect_equal(e@efontsize, c(10, 20))
})

# --- long labels -----------------------------------------------------

test_that("a label over 10,000 bytes compiles", {
  long <- strrep("word ", 2100) # 10,500 bytes
  cjk <- strrep("漢", 3600) # 10,800 bytes in UTF-8
  for (lab in c(long, cjk)) {
    s <- vl_scene(4, 2) |>
      vl_draw(vl_text_grob(lab, gp = vl_gpar(fontsize = 1)))
    expect_no_error(vl_scene_svg(s))
    # the wrapped path shapes through the same cache
    g <- vl_text_grob(
      lab,
      width = vl_unit(80, "mm"),
      gp = vl_gpar(fontsize = 4)
    )
    expect_gt(mm(g), 0)
  }
  # a hashed key is still a cache hit, and serves the same entry
  a <- .shape_cached(long, "", FALSE, "normal", 12)
  n <- .shape_cache$.n
  b <- .shape_cached(long, "", FALSE, "normal", 12)
  expect_identical(.shape_cache$.n, n)
  expect_identical(a, b)
  # and a different long string does not collide with it
  other <- .shape_cached(paste0(long, "x"), "", FALSE, "normal", 12)
  expect_false(identical(other[[1]]$n, a[[1]]$n))
})

test_that("a label breaks at CR, CRLF and the Unicode line and paragraph separators", {
  expect_identical(
    .label_lines("a\r\n\nb\rc\u2028d\u2029e"),
    c("a", "", "b", "c", "d", "e")
  )
  ref <- "ab\ncdef"
  gp <- vl_gpar(fontsize = 9)
  for (sep in c("\r", "\r\n", "\u2028", "\u2029")) {
    lab <- paste0("ab", sep, "cdef")
    info <- sprintf("separator U+%04X", utf8ToInt(sep)[1])
    expect_equal(
      mm(vl_text_grob(lab, gp = gp)),
      mm(vl_text_grob(ref, gp = gp)),
      info = info
    )
    expect_equal(
      vl_grob_width(vl_text_grob(lab, gp = gp)),
      vl_grob_width(vl_text_grob(ref, gp = gp)),
      info = info
    )
    expect_equal(
      vl_strheight(lab, fontsize = 9),
      vl_strheight(ref, fontsize = 9),
      info = info
    )
    expect_equal(
      vl_strwidth(lab, fontsize = 9),
      vl_strwidth(ref, fontsize = 9),
      info = info
    )
    # Drawn, it is the same two lines: native SVG text sets each on its own,
    # without the separator.
    s <- vl_scene(2, 1) |> vl_draw(vl_text_grob(lab, gp = gp))
    r <- vl_scene(2, 1) |> vl_draw(vl_text_grob(ref, gp = gp))
    expect_identical(svg_text(s), svg_text(r), info = info)
    expect_identical(vl_md(lab), vl_md(ref), info = info)
  }
})

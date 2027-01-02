test_that("vl_strwidth matches textshaping (fidelity) and scales", {
  ref <- textshaping::shape_text("Hello", size = 20)$metrics$width
  expect_equal(
    vl_strwidth("Hello", fontsize = 20, units = "pt"),
    ref,
    tolerance = 1e-6
  )
  expect_equal(
    vl_strwidth("Hello", fontsize = 20, units = "in"),
    ref / 72,
    tolerance = 1e-6
  )
  expect_gt(
    vl_strwidth("Hello", fontsize = 40),
    vl_strwidth("Hello", fontsize = 20)
  )
  expect_gt(vl_strwidth("Hello", fontface = "bold"), 0)
})

test_that("empty or NA labels are a no-op", {
  # "" and NA shape to nothing; whitespace shapes to (blank) space glyphs and
  # still emits one node.
  s <- vl_scene(1, 1, dpi = 50) |>
    vl_draw(vl_text_grob("")) |>
    vl_draw(vl_text_grob(NA)) |>
    vl_draw(vl_text_grob("   "))
  expect_equal(scene_len(s), 1L)
})

test_that("a text grob adds a node and paints ink, leaving the background intact", {
  s <- vl_scene(width = 2, height = 1, dpi = 100, bg = "white") |>
    vl_draw(vl_text_grob(
      "ABC",
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 40, col = "black")
    ))
  expect_equal(scene_len(s), 1L)
  r <- vl_scene_raster(s) # dim c(4, w, h)
  expect_equal(dim(r), c(4L, 200L, 100L))
  expect_lt(min(r[1, , ]), 100L) # dark ink somewhere
  expect_equal(r[1:3, 1, 1], c(255L, 255L, 255L)) # corner still white
})

test_that("text colour reaches the raster", {
  s <- vl_scene(width = 2, height = 1, dpi = 100, bg = "white") |>
    vl_draw(vl_text_grob("ABC", gp = vl_gpar(fontsize = 40, col = "red")))
  r <- vl_scene_raster(s)
  green <- r[2, , ]
  idx <- which(green == min(green), arr.ind = TRUE)[1, ]
  p <- r[, idx[1], idx[2]]
  expect_gt(p[1], p[2]) # red dominates green
  expect_gt(p[1], p[3]) # red dominates blue
})

test_that("the shape cache is transparent: cold and warm renders are identical", {
  clear <- function() {
    rm(
      list = setdiff(ls(.shape_cache, all.names = TRUE), ".n"),
      envir = .shape_cache
    )
  }
  scene <- function() {
    white_scene(2, 1) |>
      vl_draw(vl_text_grob(
        c("Ab", "Ab", "cD"),
        x = c(0.2, 0.5, 0.8),
        y = 0.5,
        gp = vl_gpar(fontsize = 24)
      ))
  }
  clear()
  cold <- vl_scene_raster(scene()) # populates the cache (one shape per distinct label)
  warm <- vl_scene_raster(scene()) # all cache hits
  expect_identical(cold, warm)
})

test_that("the shape cache keys on size (no cross-size collision)", {
  # Same string at two sizes must produce different ink widths -> the cache key
  # includes size (otherwise the second render would reuse the first's glyphs).
  ink_w <- function(sz) {
    red <- vl_scene_raster(
      white_scene(3, 1) |>
        vl_draw(vl_text_grob(
          "WW",
          x = 0.5,
          y = 0.5,
          gp = vl_gpar(fontsize = sz, col = "black")
        ))
    )[1, , ]
    cols <- which(apply(red, 1, min) < 100)
    if (length(cols)) diff(range(cols)) else 0
  }
  expect_gt(ink_w(40), ink_w(12))
})

test_that("labels with a size each are shaped once per 1/64 pt and keep their size", {
  rm(
    list = setdiff(ls(.shape_cache, all.names = TRUE), ".n"),
    envir = .shape_cache
  )
  .shape_cache$.n <- 0L
  sizes <- seq(20, 20.1, length.out = 200)
  g <- vl_text_grob(
    rep("Wavy", 200),
    x = 0.5,
    y = 0.5,
    fontsize = sizes,
    gp = vl_gpar(col = "black")
  )
  svg <- vl_scene_svg(white_scene(2, 1) |> vl_draw(g))
  # 20 to 20.1 pt rounds to 8 sizes, not 200
  expect_lte(.shape_cache$.n, 8L)
  # every label is drawn at its own size, not at the rounded one
  drawn <- as.numeric(regmatches(
    svg,
    gregexpr('(?<=font-size=")[0-9.]+', svg, perl = TRUE)
  )[[1]])
  expect_length(drawn, 200L)
  expect_gt(length(unique(drawn)), 100L)
  # and lays out as shaping at that size does, to within HarfBuzz's own
  # rounding of each advance
  face <- .rs_face("plain")
  for (s in sizes[c(2, 77, 199)]) {
    exact <- .shape_cached("Wavy", "", face$italic, face$weight, s)[[1]]
    q <- round(s * 64) / 64
    scaled <- .scale_shaped(
      .shape_cached("Wavy", "", face$italic, face$weight, q)[[1]],
      s / q
    )
    expect_identical(scaled$index, exact$index)
    expect_lt(max(abs(diff(scaled$xoff) - diff(exact$xoff))), 1 / 64 + 1e-9)
    expect_equal(scaled$fsize, exact$fsize)
  }
})

test_that("the persistent glyph cache is transparent (cold == warm render)", {
  s <- white_scene(2, 1) |>
    vl_draw(vl_text_grob(
      "Ahoy Ahoy",
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 28, col = "black")
    ))
  rs_clear_glyph_cache()
  cold <- vl_scene_raster(s) # populates the persistent glyph cache
  warm <- vl_scene_raster(s) # reuses it
  expect_identical(cold, warm)
})

test_that("a newline produces two stacked lines of text", {
  # "X" over "X": two separated dark bands in the central column.
  s <- white_scene(1, 1.5) |>
    vl_draw(vl_text_grob(
      "X\nX",
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 40, col = "black")
    ))
  col <- vl_scene_raster(s)[1, 50, ] # central column, top->bottom
  dark <- which(col < 128L)
  expect_gt(length(dark), 0L)
  # a gap between the two glyph bands => more than one contiguous run of ink
  runs <- sum(diff(dark) > 1L) + 1L
  expect_gte(runs, 2L)
})

test_that("justification places text on the correct side of the anchor", {
  inked_x <- function(hjust) {
    s <- vl_scene(width = 3, height = 1, dpi = 100, bg = "white") |>
      vl_draw(vl_text_grob(
        "WORD",
        x = 0.5,
        y = 0.5,
        just = as.character(hjust),
        gp = vl_gpar(fontsize = 30, col = "black")
      ))
    red <- vl_scene_raster(s)[1, , ]
    which(apply(red, 1, min) < 100) # x columns containing ink
  }
  anchor_px <- 150 # x = 0.5 of a 300px-wide device
  expect_gt(mean(inked_x(0)), anchor_px) # left-justified -> ink right of anchor
  expect_lt(mean(inked_x(1)), anchor_px) # right-justified -> ink left of anchor
})

test_that("text measured outside a render has a finite width, or errors", {
  # No scene or device exists here. A valid size measures a sane width
  # on every platform ...
  w <- vl_strwidth(c("p", "a longer label"), fontsize = 8.8, units = "mm")
  expect_true(all(is.finite(w) & w > 0 & w < 100))
  h <- vl_strheight("Ag", fontsize = 8.8, units = "mm")
  expect_true(is.finite(h) && h > 0 && h < 100)
  expect_true(all(is.finite(vellum:::.grob_extent(vl_text_grob("legend")))))
  # ... and a missing or non-finite one is an error, not textshaping's
  # platform-dependent cast (-33554432 pt on x86_64 Linux, 0 on arm64)
  for (fs in list(NULL, NA_real_, NaN, Inf)) {
    expect_error(
      vl_strwidth("p", "", "plain", fs, units = "mm"),
      "finite number of points"
    )
    expect_error(vl_strheight("Ag", fontsize = fs), "finite number of points")
  }
  expect_error(vl_strwidth("p", cex = NA), "finite number of points")
  expect_error(
    vl_strwidth(vl_md("**p**"), fontsize = NA),
    "finite number of points"
  )
})

test_that("an absurd font size is an error, not a crash", {
  # textshaping segfaults on a face sized past FreeType's 16-bit ppem; vellum
  # refuses such a size before shaping. Run in a child so a crash fails
  # here rather than killing the test run.
  res <- run_vellum_child(c(
    "s <- vl_draw(vl_scene(2, 2), vl_text_grob('Hello', gp = vl_gpar(fontsize = 1e30)))",
    "msg <- tryCatch({vl_render(s, tempfile(fileext = '.png')); 'drawn'},",
    "  error = function(e) conditionMessage(e))",
    "cat(gsub('\\n', ' ', msg), '\\n')",
    "f <- tempfile(fileext = '.pdf')",
    "vl_render(vl_draw(vl_scene(2, 2), vl_text_grob('Hi', gp = vl_gpar(fontsize = 9000))), f)",
    "cat('alive\\n')"
  ))
  expect_identical(res$status, 0L)
  expect_match(paste(res$output, collapse = " "), "at most 10000 points")
  expect_identical(tail(res$output, 1), "alive")
  expect_error(
    vl_strwidth("Hello", fontsize = 2e4),
    "at most 10000 points"
  )
})

# Rich-text labels via vl_md(): a markdown subset (**bold**, *italic*, ^sup^, ~sub~,
# [text]{colour}) shaped into one multi-run label with per-glyph colour/size/baseline.

test_that("vl_md() parses the markup subset into styled runs", {
  lab <- vl_md("R^2^ = **0.91** and [hot]{#cc0000}")
  expect_s3_class(lab, "vellum::vellum_md_label")
  expect_equal(lab@text, "R2 = 0.91 and hot") # markup-stripped plain text
  runs <- lab@runs
  # superscript run is smaller and raised
  sup <- runs[[which(vapply(runs, `[[`, "", "text") == "2")]]
  expect_lt(sup$size, 1)
  expect_gt(sup$dy, 0)
  # bold run
  bold <- runs[[which(vapply(runs, `[[`, "", "text") == "0.91")]]
  expect_true(bold$bold)
  # coloured run
  hot <- runs[[which(vapply(runs, `[[`, "", "text") == "hot")]]
  expect_equal(hot$col, "#cc0000")
})

test_that("vl_md() with no markup equals the plain string", {
  lab <- vl_md("plain text")
  expect_equal(lab@text, "plain text")
  expect_length(lab@runs, 1L)
  expect_false(lab@runs[[1]]$bold)
})

test_that("a plain vl_md() label rasterizes identically to plain character text", {
  mk <- function(label) {
    vl_scene(width = 2, height = 1, dpi = 100, bg = "white") |>
      vl_draw(vl_text_grob(
        label,
        x = 0.5,
        y = 0.5,
        gp = vl_gpar(fontsize = 40, col = "black")
      ))
  }
  r_plain <- vl_scene_raster(mk("ABC"))
  r_md <- vl_scene_raster(mk(vl_md("ABC")))
  expect_identical(r_md, r_plain) # rich path with one black run == fast path
})

test_that("a coloured span renders in its colour (raster)", {
  s <- white_scene(1, 1, dpi = 200) |>
    vl_draw(vl_text_grob(
      vl_md("[X]{#ff0000}"),
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 120, col = "black")
    ))
  expect_equal(scene_len(s), 1L) # one batched node
  r <- vl_scene_raster(s)
  # a strongly-red, low-green/blue pixel exists somewhere in the glyph
  red <- r[1, , ] > 200 & r[2, , ] < 80 & r[3, , ] < 80
  expect_true(any(red))
})

test_that("the base gp$col applies to non-span runs while a span keeps its colour", {
  s <- white_scene(2, 1, dpi = 150) |>
    vl_draw(vl_text_grob(
      vl_md("k [r]{#ff0000}"),
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 80, col = "#0000ff")
    ))
  r <- vl_scene_raster(s)
  has_blue <- any(r[3, , ] > 200 & r[1, , ] < 80 & r[2, , ] < 80) # base run blue
  has_red <- any(r[1, , ] > 200 & r[2, , ] < 80 & r[3, , ] < 80) # span run red
  expect_true(has_blue)
  expect_true(has_red)
})

test_that("a superscript raises the rich-label height versus the base", {
  fs <- 30
  h_base <- .grob_extent(vl_text_grob(vl_md("a"), gp = vl_gpar(fontsize = fs)))[
    2
  ]
  h_sup <- .grob_extent(vl_text_grob(
    vl_md("a^2^"),
    gp = vl_gpar(fontsize = fs)
  ))[2]
  expect_gt(h_sup, h_base)
})

test_that("grobwidth/grobheight of a rich label are positive and finite", {
  ext <- .grob_extent(vl_text_grob(
    vl_md("R^2^ = **0.91**"),
    gp = vl_gpar(fontsize = 14)
  ))
  expect_true(all(is.finite(ext)))
  expect_true(all(ext > 0))
})

test_that("rich labels render to SVG and PDF without error", {
  s <- white_scene(3, 1) |>
    vl_draw(vl_text_grob(
      vl_md("a^2^ + **b** + [c]{#ff0000}"),
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 28, col = "black")
    ))
  expect_pdf_renders(s)
  txt <- svg_text(s, "\n")
  expect_match(txt, "#ff0000|#f00", ignore.case = TRUE) # span colour reaches SVG
})

test_that("vl_strwidth()/vl_strheight() measure an vl_md() label", {
  # A rich label is measured through the same composition path it draws with, so
  # reserved layout space matches drawn glyphs (legend and axis titles built
  # from vl_md() must not measure as 0 and clip).
  lbl <- vl_md("Power (hp m^2^)")
  w_pt <- .label_extent_pt(lbl, "", "plain", 11)[1]
  h_pt <- .label_extent_pt(lbl, "", "plain", 11)[2]
  expect_equal(vl_strwidth(lbl, "", "plain", 11, units = "pt"), w_pt)
  expect_equal(
    vl_strwidth(lbl, "", "plain", 11, units = "mm"),
    w_pt / 72 * 25.4
  )
  expect_gt(vl_strwidth(lbl, "", "plain", 11, units = "mm"), 0)
  expect_equal(vl_strheight(lbl, "", "plain", 11, units = "pt"), h_pt)
})

test_that("vl_strwidth() accepts a list of vl_md() labels, one width each", {
  labs <- vl_md(c("*a*", "**bbb**"))
  w <- vl_strwidth(labs, "", "plain", 11, units = "mm")
  expect_length(w, 2L)
  expect_true(all(w > 0))
  expect_gt(w[2], w[1]) # bold "bbb" is wider than a single italic "a"
})

test_that("a plain vl_md() label measures like the equivalent character string", {
  expect_equal(
    vl_strwidth(vl_md("plain text"), "", "plain", 12, units = "mm"),
    vl_strwidth("plain text", "", "plain", 12, units = "mm"),
    tolerance = 1e-6
  )
})

test_that("a space before a styled run keeps its width", {
  # The shaper drops trailing white space from a run's width, so the space in
  # "mass *M*" vanished and the label set as "massM".
  spaced <- .label_extent_pt(vl_md("mass *M*"), "", "plain", 12)[1]
  joined <- .label_extent_pt(vl_md("mass*M*"), "", "plain", 12)[1]
  space <- .label_extent_pt(vl_md("a b"), "", "plain", 12)[1] -
    .label_extent_pt(vl_md("ab"), "", "plain", 12)[1]
  expect_gt(space, 0)
  expect_equal(spaced - joined, space, tolerance = 1e-6)
  # the glyph after the space starts one space further on
  g1 <- .md_compose(vl_md("mass *M*"), "", "plain", 12, "black")
  g2 <- .md_compose(vl_md("mass*M*"), "", "plain", 12, "black")
  expect_equal(
    utils::tail(g1$gx, 1) - utils::tail(g2$gx, 1),
    space,
    tolerance = 1e-6
  )
  # a trailing space at the end of a label still adds nothing, as for plain text
  expect_equal(
    .label_extent_pt(vl_md("**mass** "), "", "plain", 12)[1],
    .label_extent_pt(vl_md("**mass**"), "", "plain", 12)[1]
  )
})

test_that("PDF draws a superscript run at its own glyph size", {
  # The PDF backend drew every glyph of a rich label at the label's size, at
  # the positions shaped for the smaller superscript, so "x^0.75^" overprinted.
  s <- vl_scene(width = 3, height = 1) |>
    vl_draw(vl_text_grob(vl_md("mass^0.75^"), gp = vl_gpar(fontsize = 20)))
  # Font programs decompress too; keep the text content streams only.
  txt <- pdf_content(render_file(s, "pdf"), text_only = TRUE)
  m <- regmatches(txt, gregexpr("[0-9.]+ Tf", txt))
  sizes <- sort(unique(as.numeric(sub(" Tf", "", unlist(m)))))
  expect_length(sizes, 2L)
  # the superscript is drawn smaller than the base run, as on the raster
  g <- .md_compose(vl_md("mass^0.75^"), "", "plain", 20, "black")
  expect_equal(
    sizes[1] / sizes[2],
    min(g$gsize) / max(g$gsize),
    tolerance = 1e-3
  )
})

test_that("text colour inherits the enclosing viewport (not forced black)", {
  red <- white_scene() |>
    vl_push(vl_viewport(gp = vl_gpar(col = "red"))) |>
    vl_draw(vl_text_grob("A", x = 0.5, y = 0.5, gp = vl_gpar(fontsize = 60)))
  a <- vl_scene_raster(red)
  reddish <- a[1, , ] > a[2, , ] + 40 & a[1, , ] > 150
  expect_true(any(reddish)) # red ink present
  # default (no viewport col) still renders black
  blk <- white_scene() |>
    vl_draw(vl_text_grob("A", x = 0.5, y = 0.5, gp = vl_gpar(fontsize = 60)))
  expect_lt(min(vl_scene_raster(blk)[1, , ]), 80L)
})

# --- vl_font_metrics() ------------------------------------------------------

test_that("vl_font_metrics() reports the ascent and descent systemfonts gives", {
  for (family in c("", "serif", "mono")) {
    m <- vl_font_metrics(fontfamily = family, fontsize = 20, units = "pt")
    fi <- systemfonts::font_info(family, size = 20, res = 72)
    # textshaping works in 1/64 pt, so allow that much
    expect_equal(m[["ascent"]], fi$max_ascend, tolerance = 1 / 64)
    expect_equal(m[["descent"]], -fi$max_descend, tolerance = 1 / 64)
  }
})

test_that("vl_font_metrics() reads glyph heights from the font it shapes with", {
  m <- vl_font_metrics(fontsize = 10, units = "pt")
  gi <- systemfonts::glyph_info(c("H", "x"), size = 1000, res = 72)
  ymax <- vapply(gi$bbox, `[[`, numeric(1), "ymax") / 100
  expect_equal(
    unlist(m[c("cap_height", "x_height")], use.names = FALSE),
    ymax,
    tolerance = 1e-6
  )
  expect_lt(m[["x_height"]], m[["cap_height"]])
  expect_lte(m[["cap_height"]], m[["ascent"]])
  gi <- systemfonts::glyph_info(
    c("g", "j", "p", "q", "y", "Q"),
    size = 1000,
    res = 72
  )
  ymin <- vapply(gi$bbox, `[[`, numeric(1), "ymin") / 100
  expect_equal(m[["descender"]], -min(ymin), tolerance = 1e-6)
  expect_gt(m[["descender"]], 0)
})

test_that("vl_font_metrics() matches grid's string height and descent", {
  # grid's pdf device measures with Helvetica's metrics, the default sans
  # font only on macOS
  skip_on_os(c("windows", "linux", "solaris"))
  # grid's height of a one-line string is a capital letter's height, and its
  # descent of "gjpqyQ" is that string's ink depth
  m <- vl_font_metrics(fontsize = 8, units = "mm")
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off())
  g <- grid::textGrob("gjpqyQ", gp = grid::gpar(fontsize = 8))
  expect_equal(
    m[["cap_height"]],
    grid::convertHeight(grid::grobHeight(g), "mm", TRUE),
    tolerance = 0.03
  )
  expect_equal(
    m[["descender"]],
    grid::convertHeight(grid::grobDescent(g), "mm", TRUE),
    tolerance = 0.05
  )
})

test_that("vl_font_metrics() describes the box text measures and stacks in", {
  for (family in c("", "serif")) {
    m <- vl_font_metrics(fontfamily = family, fontsize = 9, units = "mm")
    expect_equal(
      m[["ascent"]] + m[["descent"]],
      vl_strheight("Text", fontfamily = family, fontsize = 9, units = "mm")
    )
    expect_equal(
      m[["line_height"]] + m[["ascent"]] + m[["descent"]],
      vl_strheight("a\nb", fontfamily = family, fontsize = 9, units = "mm")
    )
  }
  m <- vl_font_metrics(fontsize = 10, lineheight = 2, units = "pt")
  expect_equal(m[["line_height"]], 20)
})

test_that("vl_font_metrics() converts units and scales with cex", {
  pt <- vl_font_metrics(fontsize = 12, units = "pt")
  expect_named(
    pt,
    c(
      "ascent",
      "descent",
      "line_height",
      "cap_height",
      "x_height",
      "descender"
    )
  )
  expect_equal(vl_font_metrics(fontsize = 12, units = "in"), pt / 72)
  expect_equal(vl_font_metrics(fontsize = 12, units = "mm"), pt / 72 * 25.4)
  expect_equal(
    vl_font_metrics(fontsize = 6, cex = 2, units = "pt"),
    pt
  )
})

test_that("vl_font_metrics() resolves fontface and fontweight as drawing does", {
  bold <- vl_font_metrics(fontface = "bold", fontsize = 12, units = "pt")
  w700 <- vl_font_metrics(fontweight = 700, fontsize = 12, units = "pt")
  expect_equal(bold, w700)
  expect_true(all(is.finite(unlist(bold))))
})

test_that("vl_font_metrics() takes a numeric fontface as vl_gpar() does", {
  expect_equal(
    vl_font_metrics(fontface = 2, fontsize = 12),
    vl_font_metrics(fontface = "bold", fontsize = 12)
  )
})

test_that("vl_font_metrics() refuses a size, face, family or unit it cannot use", {
  for (size in list(-5, 0, c(8, 0), "8")) {
    expect_error(vl_font_metrics(fontsize = size), "positive number")
  }
  for (size in list(NA, NULL, Inf)) {
    expect_error(vl_font_metrics(fontsize = size), "finite number of points")
  }
  expect_error(vl_font_metrics(cex = 0), "positive number")
  expect_error(vl_font_metrics(fontface = "bogus"), "Not a font face")
  expect_error(vl_font_metrics(fontface = 5), "1 to 4")
  expect_error(vl_font_metrics(fontface = c("plain", "bold")), "single")
  expect_error(vl_font_metrics(fontfamily = c("a", "b")), "single string")
  expect_error(vl_font_metrics(units = "px"))
})

test_that("vl_font_metrics() returns a data frame for one size too", {
  m <- vl_font_metrics(fontsize = 12, units = "pt")
  expect_s3_class(m, "data.frame")
  expect_equal(nrow(m), 1L)
  expect_equal(m, vl_font_metrics(fontsize = c(12, 14), units = "pt")[1, ])
})

test_that("vl_font_metrics() gives one row of metrics per size", {
  one <- vapply(
    c(8, 12, 8),
    function(fs) unlist(vl_font_metrics(fontsize = fs, units = "mm")),
    numeric(6)
  )
  many <- vl_font_metrics(fontsize = c(8, 12, 8), units = "mm")
  expect_s3_class(many, "data.frame")
  expect_named(many, rownames(one))
  expect_equal(nrow(many), 3L)
  expect_equal(as.matrix(many), t(one), ignore_attr = TRUE)
  # `cex` recycles with `fontsize`.
  expect_equal(
    vl_font_metrics(fontsize = 6, cex = c(2, 4), units = "pt"),
    vl_font_metrics(fontsize = c(12, 24), units = "pt")
  )
})

test_that("vl_strwidth() and vl_strheight() refuse a size or face they cannot draw", {
  for (fn in list(vl_strwidth, vl_strheight)) {
    expect_error(fn("p", fontsize = 0), "positive number")
    expect_error(fn("p", fontsize = c(10, -1)), "positive number")
    expect_error(fn("p", cex = -1), "positive number")
    expect_error(fn("p", fontface = "bogus"), "Not a font face")
    expect_error(fn("p", fontface = c("plain", "bold")), "single")
    expect_error(fn("p", fontfamily = c("a", "b")), "single string")
  }
})

test_that("vl_strwidth() takes a numeric fontface as vl_gpar() does", {
  expect_equal(
    vl_strwidth("Hamburg", fontface = 2),
    vl_strwidth("Hamburg", fontface = "bold")
  )
})

test_that("a weighted text grob measures as vl_strwidth() measures that weight", {
  g <- vl_text_grob("Hamburg", gp = vl_gpar(fontweight = 700))
  expect_equal(
    .grob_extent(g)[1],
    vl_strwidth("Hamburg", fontweight = 700, units = "mm")
  )
  # the weight travels with the face inside vellum, never through the
  # public functions
  expect_error(vl_strwidth("a", fontface = "plain@300"), "Not a font face")
  expect_error(vl_strwidth("a", fontface = "plain@abc"), "Not a font face")
})

test_that("text in a missing font family warns and draws in the default font", {
  # In a missing family, macOS matches bold to a system font the shaper cannot
  # open, which crashed the R session; the child process keeps a crash from
  # taking the test run with it.
  res <- run_vellum_child(c(
    "fam <- 'NoSuchFamilyVellum'",
    "w <- tryCatch(",
    "  vl_strwidth(vl_md('Plot **4** $x^2$'), fontfamily = fam, fontsize = 14),",
    "  vellum_font_missing = function(w) 'warned'",
    ")",
    "cat('warn:', w, '\\n')",
    "w <- suppressWarnings(c(",
    "  vl_strwidth(vl_md('Plot **4** $x^2$'), fontfamily = fam, fontsize = 14),",
    "  vl_strwidth(vl_md('Plot **4** $x^2$'), fontfamily = '', fontsize = 14)",
    "))",
    "cat('md:', w[1] == w[2], '\\n')",
    "s <- vl_scene(2, 1) |>",
    "  vl_draw(vl_text_grob('4', fontfamily = fam, fontface = 'bold'))",
    "p <- suppressWarnings(vl_scene_raster(s))",
    "cat('bold:', any(p[4, , ] > 0), '\\n')"
  ))
  expect_identical(res$status, 0L)
  expect_true(any(grepl("warn: warned", res$output, fixed = TRUE)))
  expect_true(any(grepl("md: TRUE", res$output, fixed = TRUE)))
  expect_true(any(grepl("bold: TRUE", res$output, fixed = TRUE)))
})

test_that("an installed family that matches the default font is kept", {
  fam <- systemfonts::match_fonts("")$path
  sf <- systemfonts::system_fonts()
  known <- sf$family[sf$path == fam][1]
  skip_if(is.na(known), "default font is not listed by systemfonts")
  expect_no_warning(out <- .font_family(known))
  expect_identical(out, known)
  expect_identical(.font_family("sans"), "sans")
  expect_identical(.font_family(""), "")
})

test_that("a family registered after it was found missing is used, and dropped again when the registry is cleared", {
  skip_if(nrow(systemfonts::registry_fonts()) > 0, "fonts already registered")
  withr::defer(systemfonts::clear_registry())
  fam <- "VellumLaterFamily"
  expect_warning(
    expect_identical(.font_family(fam), ""),
    class = "vellum_font_missing"
  )
  # registered with the default font's file, so the OS matcher's answer for it
  # does not change; only the registry knows it
  systemfonts::register_font(fam, plain = systemfonts::match_fonts("")$path)
  expect_identical(.font_family(fam), fam)
  systemfonts::clear_registry()
  expect_identical(suppressWarnings(.font_family(fam)), "")
})

test_that("a family registered again with another font file is measured in the new file", {
  skip_if(nrow(systemfonts::registry_fonts()) > 0, "fonts already registered")
  withr::defer(systemfonts::clear_registry())
  sans <- systemfonts::match_fonts("")$path
  mono <- systemfonts::match_fonts("mono")$path
  skip_if(identical(sans, mono), "the default and mono fonts are one file")
  fam <- "VellumSwappedFamily"
  label <- "Hello wide world"
  systemfonts::register_font(fam, plain = sans)
  expect_identical(
    vl_strwidth(label, fontfamily = fam),
    vl_strwidth(label, fontfamily = "")
  )
  systemfonts::clear_registry()
  systemfonts::register_font(fam, plain = mono)
  expect_identical(
    vl_strwidth(label, fontfamily = fam),
    vl_strwidth(label, fontfamily = "mono")
  )
  expect_false(
    vl_strwidth(label, fontfamily = fam) == vl_strwidth(label, fontfamily = "")
  )
})

test_that("a registered variant's features apply to measured text", {
  skip_if(nrow(systemfonts::registry_fonts()) > 0, "fonts already registered")
  withr::defer(systemfonts::clear_registry())
  base <- systemfonts::match_fonts("")
  fam <- "VellumNoKernFamily"
  systemfonts::register_variant(
    fam,
    systemfonts::font_info(path = base$path, index = base$index)$family,
    features = systemfonts::font_feature(kern = 0L)
  )
  label <- "AVATAR To"
  expect_identical(
    vl_strwidth(label, fontfamily = fam),
    vl_strwidth(label, features = c(kern = 0L))
  )
})

test_that("labels measured together and repeated match the shaper's metrics", {
  label <- c("a", "wider label", "a", "", "wider label")
  size <- c(10, 12, 10, 12, 14)
  sh <- textshaping::shape_text(label, size = size, res = 72)$metrics
  expect_equal(vl_strwidth(label, fontsize = size, units = "pt"), sh$width)
  expect_equal(
    vl_strheight(label, fontsize = size, units = "pt"),
    sh$height
  )
  # a second time, from the cache
  expect_equal(vl_strwidth(label, fontsize = size, units = "pt"), sh$width)
  expect_identical(vl_strwidth(NA_character_, units = "pt"), 0)
})

test_that("text in an installed family whose font file does not open warns and draws in the default font", {
  # macOS lists PingFang SC, but its faces live in a file FreeType cannot
  # open; shaping text in it crashed the R session.
  skip_on_os(c("windows", "linux", "solaris"))
  sf <- systemfonts::system_fonts()
  skip_if_not("PingFang SC" %in% sf$family, "PingFang SC is not installed")
  m <- systemfonts::match_fonts("PingFang SC")
  skip_if(
    .face_loads(m$path, m$index),
    "PingFang SC's font file opens here"
  )
  res <- run_vellum_child(c(
    "fam <- 'PingFang SC'",
    "w <- tryCatch(",
    "  vl_strwidth('abc', fontfamily = fam, fontface = 'bold'),",
    "  vellum_font_missing = function(w) conditionMessage(w)",
    ")",
    "cat('warn:', grepl('cannot be loaded', w), '\\n')",
    "w <- suppressWarnings(c(",
    "  vl_strwidth('abc', fontfamily = fam),",
    "  vl_strwidth('abc', fontfamily = '')",
    "))",
    "cat('default:', w[1] == w[2], '\\n')",
    "s <- vl_scene(2, 1) |> vl_draw(vl_text_grob('4', fontfamily = fam))",
    "p <- suppressWarnings(vl_scene_raster(s))",
    "cat('drawn:', any(p[4, , ] > 0), '\\n')",
    "# the same file registered under a name of its own",
    sprintf(
      "systemfonts::register_font('VellumRegPing', plain = %s)",
      deparse(m$path)
    ),
    "w <- tryCatch(",
    "  vl_strwidth('abc', fontfamily = 'VellumRegPing'),",
    "  vellum_font_missing = function(w) conditionMessage(w)",
    ")",
    "cat('registered:', grepl('cannot be loaded', w), '\\n')"
  ))
  expect_identical(res$status, 0L)
  expect_true(any(grepl("warn: TRUE", res$output, fixed = TRUE)))
  expect_true(any(grepl("default: TRUE", res$output, fixed = TRUE)))
  expect_true(any(grepl("drawn: TRUE", res$output, fixed = TRUE)))
  expect_true(any(grepl("registered: TRUE", res$output, fixed = TRUE)))
})

test_that("SVG names the default font for the one face of a family that does not open", {
  # A family whose regular face opens and whose bold face does not: bold
  # text is drawn in the default font, and the SVG says so; regular text
  # keeps its family.
  skip_on_os(c("windows", "linux", "solaris"))
  m <- systemfonts::match_fonts("PingFang SC")
  skip_if(
    !grepl("PingFangUI", m$path) || .face_loads(m$path, m$index),
    "no font file here that does not open"
  )
  res <- run_vellum_child(c(
    "systemfonts::register_font(",
    "  'VellumHalfFamily',",
    "  plain = systemfonts::match_fonts('')$path,",
    sprintf("  bold = %s", deparse(m$path)),
    ")",
    "font_of <- function(face) {",
    "  s <- vl_scene(2, 1) |>",
    "    vl_draw(vl_text_grob('Hello', gp = vl_gpar(fontfamily = 'VellumHalfFamily', fontface = face)))",
    "  svg <- suppressWarnings(vl_scene_svg(s, text = 'native'))",
    "  regmatches(svg, regexpr('font-family=\"[^\"]*\"', svg))",
    "}",
    "cat('plain:', font_of('plain'), '\\n')",
    "cat('bold:', font_of('bold'), '\\n')"
  ))
  expect_identical(res$status, 0L)
  expect_true(any(grepl(
    "plain: font-family=\"'VellumHalfFamily'",
    res$output,
    fixed = TRUE
  )))
  bold <- grep("^bold:", res$output, value = TRUE)
  expect_length(bold, 1L)
  expect_false(grepl("VellumHalfFamily", bold, fixed = TRUE))
})

test_that("a family named like a private macOS UI font counts as not installed", {
  # The OS font matcher crashes on .AppleSystemUIFont, so such a name is
  # never passed to it.
  skip_on_os(c("windows", "linux", "solaris"))
  res <- run_vellum_child(c(
    "w <- tryCatch(",
    "  vl_strwidth('abc', fontfamily = '.AppleSystemUIFont'),",
    "  vellum_font_missing = function(w) 'warned'",
    ")",
    "cat('warn:', w, '\\n')",
    "w <- suppressWarnings(vl_strwidth('abc', fontfamily = '.AppleSystemUIFont'))",
    "cat('default:', w == vl_strwidth('abc', fontfamily = ''), '\\n')"
  ))
  expect_identical(res$status, 0L)
  expect_true(any(grepl("warn: warned", res$output, fixed = TRUE)))
  expect_true(any(grepl("default: TRUE", res$output, fixed = TRUE)))
})

test_that("a font registered under a system family's name is checked after the system family was used", {
  # The family is found on the system first; the font registered under its
  # name (in lower case, which systemfonts accepts) is the one the shaper
  # then draws in, so whether that font opens is what counts.
  base <- systemfonts::match_fonts("")
  fam <- systemfonts::font_info(path = base$path, index = base$index)$family
  skip_if(is.na(fam) || !nzchar(fam), "no family name for the default font")
  res <- run_vellum_child(c(
    sprintf("fam <- tolower(%s)", deparse(fam)),
    "bad <- tempfile(fileext = '.ttf')",
    "writeBin(as.raw(1:200), bad)",
    "w0 <- vl_strwidth('abc', fontfamily = fam)",
    "ok <- !inherits(try(systemfonts::register_font(fam, plain = bad), silent = TRUE), 'try-error')",
    "cat('registered:', ok, '\\n')",
    "if (ok) {",
    "  w <- tryCatch(",
    "    vl_strwidth('abc', fontfamily = fam),",
    "    vellum_font_missing = function(w) conditionMessage(w)",
    "  )",
    "  cat('warn:', grepl('cannot be loaded', w), '\\n')",
    "  w <- suppressWarnings(vl_strwidth('abc', fontfamily = fam))",
    "  cat('default:', w == vl_strwidth('abc', fontfamily = ''), '\\n')",
    "}"
  ))
  expect_identical(res$status, 0L)
  skip_if(
    !any(grepl("registered: TRUE", res$output, fixed = TRUE)),
    "systemfonts refuses the name"
  )
  expect_true(any(grepl("warn: TRUE", res$output, fixed = TRUE)))
  expect_true(any(grepl("default: TRUE", res$output, fixed = TRUE)))
})

test_that("SVG and PPTX name the font text in a missing family was drawn in", {
  # Text in a family that is not installed is measured in the default font;
  # naming the missing family let the viewer pick its own stand-in, at other
  # widths than the text was laid out for.
  fam <- "NoSuchFamilyVellumSvg"
  mk <- function(family) {
    vl_scene(3, 1) |>
      vl_draw(vl_text_grob("Hello", gp = vl_gpar(fontfamily = family))) |>
      vl_draw(vl_text_grob(
        vl_md("**Hi** there"),
        y = 0.2,
        gp = vl_gpar(fontfamily = family)
      ))
  }
  font_of <- function(svg) {
    regmatches(svg, gregexpr('font-family="[^"]*"', svg))[[1]]
  }
  missing <- suppressWarnings(vl_scene_svg(mk(fam), text = "native"))
  default <- vl_scene_svg(mk(""), text = "native")
  expect_false(grepl(fam, missing, fixed = TRUE))
  expect_identical(font_of(missing), font_of(default))
  typeface <- function(xml) {
    unique(regmatches(xml, gregexpr('typeface="[^"]*"', xml))[[1]])
  }
  expect_identical(
    typeface(suppressWarnings(pptx_slide(mk(fam)))),
    typeface(pptx_slide(mk("")))
  )
})

test_that("shaping a batch of new strings gives each its own glyphs", {
  # Strings shaped together in one miss batch, some with no glyphs, get the
  # same entries as strings shaped one at a time.
  labs <- c(paste0("batch", 1:30, "q"), "", " ", paste0("tail", 1:5, "z"))
  batch <- .shape_cached(labs, "", FALSE, "normal", 13.25)
  rm(
    list = setdiff(ls(.shape_cache, all.names = TRUE), ".n"),
    envir = .shape_cache
  )
  .shape_cache$.n <- 0L
  one <- lapply(labs, function(l) {
    .shape_cached(l, "", FALSE, "normal", 13.25)[[1]]
  })
  expect_identical(batch, one)
  expect_identical(batch[[31]]$n, 0L)
  expect_gt(batch[[30]]$n, 0L)
  expect_gt(batch[[33]]$n, 0L)
})

test_that("wrapping breaks each line after the longest run of words that fits", {
  # The break for each line is the one an exhaustive search over every prefix
  # of the remaining words finds, for a paragraph long enough that the
  # estimate from word widths must be corrected up and down.
  set.seed(3)
  pool <- c("a", "I", "Wavy", "AVATAR", "office", "To", "kerning", "WAW", "yo")
  words <- sample(pool, 150, TRUE)
  txt <- paste(words, collapse = " ")
  exhaustive <- function(words, width) {
    out <- character(0)
    i <- 1L
    while (i <= length(words)) {
      cand <- vapply(
        i:length(words),
        function(k) paste(words[i:k], collapse = " "),
        character(1)
      )
      w <- vapply(
        .shape_cached(cand, "", FALSE, "normal", 11),
        `[[`,
        double(1),
        "w"
      )
      take <- max(c(1L, which(w <= width)))
      out <- c(out, cand[take])
      i <- i + take
    }
    out
  }
  for (width in c(3, 40, 97.5, 180, 1e4)) {
    got <- .wrap_label(txt, width, "", FALSE, "normal", 11)
    expect_identical(got, exhaustive(words, width))
  }
})

test_that("the measuring functions take fontfamily, and family is deprecated", {
  withr::local_options(lifecycle_verbosity = "warning")
  lifecycle::expect_deprecated(w <- vl_strwidth("abc", family = "serif"))
  expect_identical(w, vl_strwidth("abc", fontfamily = "serif"))
  lifecycle::expect_deprecated(h <- vl_strheight("a\nb", family = "serif"))
  expect_identical(h, vl_strheight("a\nb", fontfamily = "serif"))
  lifecycle::expect_deprecated(m <- vl_font_metrics(family = "serif"))
  expect_identical(m, vl_font_metrics(fontfamily = "serif"))
  # positional calls read the family as before
  expect_identical(
    vl_strwidth("abc", "serif"),
    vl_strwidth("abc", fontfamily = "serif")
  )
  expect_error(
    vl_strwidth("abc", fontfamily = "serif", family = "mono"),
    "Give\\s+`fontfamily`\\s+only"
  )
})

test_that("family is silent when another package passes it", {
  withr::local_options(lifecycle_verbosity = "warning")
  withr::local_envvar(TESTTHAT_PKG = "stats")
  in_package <- new.env(parent = asNamespace("stats"))
  expect_no_warning(evalq(
    vellum::vl_strwidth("abc", family = "serif"),
    in_package
  ))
})

test_that("the measuring functions take units, as vl_unit() does, and unit is deprecated", {
  withr::local_options(lifecycle_verbosity = "warning")
  lifecycle::expect_deprecated(w <- vl_strwidth("abc", unit = "mm"))
  expect_identical(w, vl_strwidth("abc", units = "mm"))
  lifecycle::expect_deprecated(h <- vl_strheight("abc", unit = "pt"))
  expect_identical(h, vl_strheight("abc", units = "pt"))
  lifecycle::expect_deprecated(m <- vl_font_metrics(unit = "cm"))
  expect_identical(m, vl_font_metrics(units = "cm"))
  expect_error(
    vl_strwidth("abc", units = "mm", unit = "pt"),
    "Give\\s+`units`\\s+only"
  )
})

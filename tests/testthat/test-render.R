# Public pixel accessors: vl_scene_raster() (numeric array) and the as.raster()
# method (grDevices raster).

test_that("vl_scene_raster() returns a c(4, w, h) integer array with correct pixels", {
  s <- white_scene(2, 1) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  r <- vl_scene_raster(s)
  expect_equal(dim(r), c(4L, 200L, 100L)) # channels, x, y
  expect_equal(r[1:4, 100, 50], c(255L, 0L, 0L, 255L)) # centre is opaque red
})

test_that("vl_scene_raster() dispatches through as_vellum_scene()", {
  Spec <- S7::new_class("Spec2", properties = list())
  S7::method(as_vellum_scene, Spec) <- function(x, ...) {
    vl_scene(1, 1, dpi = 50, bg = "blue")
  }
  r <- vl_scene_raster(Spec())
  expect_equal(r[1:3, 25, 25], c(0L, 0L, 255L))
})

test_that("as.raster() renders correctly via grid (no shear/tiling)", {
  skip_if_not_installed("png")
  # An ASYMMETRIC scene (one corner marked) so a transpose/shear/stride bug in the
  # raster layout would change the output, not just a symmetric blob. We render the
  # raster back through grid::grid.raster() — the real consumer — and check pixels.
  s <- white_scene(4, 2) |>
    vl_draw(vl_rect_grob(
      x = 0.1,
      y = 0.85,
      width = 0.16,
      height = 0.24,
      gp = vl_gpar(fill = "red", col = NA)
    )) # top-LEFT block
  ras <- as.raster(s)
  expect_s3_class(ras, "raster")
  expect_equal(dim(ras), c(200L, 400L)) # c(height, width)

  f <- withr::local_tempfile(fileext = ".png")
  grDevices::png(f, width = 400, height = 200)
  grid::grid.newpage()
  grid::grid.raster(
    ras,
    width = grid::unit(1, "npc"),
    height = grid::unit(1, "npc")
  )
  grDevices::dev.off()
  img <- png::readPNG(f) # [h, w, c]
  expect_gt(img[30, 40, 1], 0.8) # top-left IS red: high red...
  expect_lt(img[30, 40, 3], 0.2) # ...low blue
  expect_gt(min(img[170, 360, 1:3]), 0.8) # bottom-right is white (not tiled/sheared)
  expect_gt(min(img[30, 360, 1:3]), 0.8) # top-right is white (would be red if mirrored)
})

# The as_vellum_scene() compiler-backend seam: the stable entry point a
# higher-level package (e.g. the grammar layer) implements to compile its own
# object into a vellum scene, so vl_render(x, path) works for any such x.

test_that("as_vellum_scene() is identity on a vellum_scene", {
  sc <- vl_scene(2, 1)
  expect_identical(as_vellum_scene(sc), sc)
})

test_that("vl_render() dispatches an arbitrary object through as_vellum_scene()", {
  skip_if_not_installed("png")
  # A stand-in for a downstream grammar spec: a foreign S7 class that knows how to
  # compile itself into a vellum scene. (The method registers on the package
  # generic for this test-local class; harmless to leave registered.)
  Spec <- S7::new_class("Spec", properties = list(fill = S7::class_character))
  S7::method(as_vellum_scene, Spec) <- function(x, ...) {
    white_scene(2, 1, dpi = 80) |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = x@fill, col = NA)))
  }
  f <- expect_no_error(render_file(Spec(fill = "blue"), "png"))
  px <- png::readPNG(f)
  expect_gt(px[40, 80, 3], 0.8) # centre is blue: high blue...
  expect_lt(px[40, 80, 1], 0.2) # ...low red
})

test_that("vl_hit_test() and the node functions coerce through as_vellum_scene()", {
  SpecNodes <- S7::new_class(
    "SpecNodes",
    properties = list(fill = S7::class_character)
  )
  S7::method(as_vellum_scene, SpecNodes) <- function(x, ...) {
    white_scene(2, 1, dpi = 80) |>
      vl_draw(vl_rect_grob(
        name = "bg",
        gp = vl_gpar(fill = "white", col = NA)
      )) |>
      vl_draw(vl_points_grob(
        0.5,
        0.5,
        size = vl_unit(20, "pt"),
        name = "dot",
        gp = vl_gpar(fill = x@fill, col = NA)
      ))
  }
  sp <- SpecNodes(fill = "red")
  expect_equal(vl_node_names(sp), c("bg", "dot"))
  expect_true(S7::S7_inherits(vl_get_node(sp, "dot")))
  expect_equal(vl_hit_test(sp, 0.5, 0.5), "dot")
  expect_equal(vl_hit_test(sp, 0.05, 0.05), "bg")

  edited <- vl_edit_node(sp, "dot", gp = vl_gpar(fill = "blue", col = NA))
  expect_true(S7::S7_inherits(edited, vellum_scene))
  expect_equal(vl_get_node(edited, "dot")@gp@fill, "blue")
  expect_error(vl_get_node(sp, "nope"), "No node named")
})

test_that("vellum.warn_on_degrade defaults to TRUE", {
  expect_true(isTRUE(getOption("vellum.warn_on_degrade")))
})

test_that(".emit_degrade_warnings warns by default and is silent when opted out", {
  msg <- "a tiling-pattern fill could not be rendered to PDF"
  withr::local_options(vellum.warn_on_degrade = TRUE)
  expect_warning(
    .emit_degrade_warnings(msg),
    "could not be fully reproduced"
  )
  withr::local_options(vellum.warn_on_degrade = FALSE)
  expect_no_warning(.emit_degrade_warnings(msg))
  # an empty warning set never warns, regardless of the option
  withr::local_options(vellum.warn_on_degrade = TRUE)
  expect_no_warning(.emit_degrade_warnings(character(0)))
})

test_that("a render that the backend can fully honour emits no degradation warning", {
  # A plain fill on every backend is fully reproducible -> no warning.
  s <- vl_scene(2, 2) |>
    vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "blue", col = NA)))
  for (ext in c("png", "svg", "pdf")) {
    expect_no_warning(render_file(s, ext))
  }
})

test_that("a degenerate PDF pattern warning names the role it was painting", {
  # A zero-size tile cannot become a PDF tiling pattern. As a stroke the warning
  # said "fill" and "left unfilled".
  tile <- vl_pattern(
    vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)),
    width = 0,
    height = 0.2
  )
  stroke <- vl_scene(1, 1) |>
    vl_draw(vl_segments_grob(
      0.1,
      0.5,
      0.9,
      0.5,
      gp = vl_gpar(col = tile, lwd = 10)
    ))
  fill <- vl_scene(1, 1) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = tile, col = NA)))
  withr::local_options(vellum.warn_on_degrade = TRUE)
  f <- withr::local_tempfile(fileext = ".pdf")
  w <- character(0)
  withCallingHandlers(
    vl_render(stroke, f),
    warning = function(cnd) {
      w <<- c(w, conditionMessage(cnd))
      invokeRestart("muffleWarning")
    }
  )
  w <- paste(w, collapse = "\n")
  expect_match(w, "tiling-pattern stroke", fixed = TRUE)
  expect_match(w, "left unstroked", fixed = TRUE)
  expect_no_match(w, "pattern fill", fixed = TRUE)
  expect_warning(vl_render(fill, f), "tiling-pattern fill")
})

test_that("backend identity is wired up", {
  expect_match(rs_backend_info(), "^vellum Rust backend v")
})

# vl_display(): draw a scene into the active graphics device (the RStudio/Positron
# Plots pane interactively, or any open device — png()/pdf()/knitr chunk).

test_that("vl_display() draws the scene into the active device (asymmetric, no shear)", {
  skip_if_not_installed("png")
  # A top-left red block: an asymmetric target so a transpose/shear/stride bug in
  # the draw path changes the output (a centred blob would not catch it).
  s <- vl_scene(4, 2, bg = "white") |>
    vl_draw(vl_rect_grob(
      x = 0.12,
      y = 0.82,
      width = 0.18,
      height = 0.28,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  img <- png::readPNG(display_png(s, width = 300, height = 150)) # [150, 300, c]
  expect_gt(img[25, 35, 1], 0.8) # top-left red
  expect_lt(img[25, 35, 3], 0.2)
  expect_gt(min(img[125, 270, 1:3]), 0.8) # bottom-right white
  expect_gt(min(img[25, 270, 1:3]), 0.8) # top-right white (not mirrored/tiled)
})

test_that("vl_display() fills the device at any aspect (reflow, no letterbox)", {
  skip_if_not_installed("png")
  s <- vl_scene(6, 4, bg = "white") |> # 6:4 authored aspect
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "steelblue", col = NA)))
  edges_filled <- function(W, H) {
    img <- png::readPNG(display_png(s, W, H)) # [H, W, c]; steelblue has low red, white is high red
    max(img[1, , 1]) < 0.7 &&
      max(img[H, , 1]) < 0.7 && # top, bottom rows
      max(img[, 1, 1]) < 0.7 &&
      max(img[, W, 1]) < 0.7 # left, right cols
  }
  expect_true(edges_filled(500, 500)) # square: no letterbox top/bottom
  expect_true(edges_filled(800, 300)) # wide: no letterbox left/right
})

test_that("vl_display() re-renders on resize so round markers stay round", {
  # Resizing the Plots pane replays the display list. A static bitmap would be
  # stretched (distorting circles); our makeContent grob re-renders at the new
  # size instead. Simulate a resize with recordPlot()/replayPlot() at a new aspect.
  skip_if_not_installed("png")
  s <- vl_scene(4, 4, bg = "white") |>
    vl_push(vl_viewport(xscale = c(0, 10), yscale = c(0, 10))) |>
    vl_draw(vl_points_grob(
      vl_unit(5, "native"),
      vl_unit(5, "native"),
      size = vl_unit(6, "mm"),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  f1 <- tempfile(fileext = ".png")
  f2 <- tempfile(fileext = ".png")
  grDevices::png(f1, 400, 400)
  grDevices::dev.control(displaylist = "enable")
  vl_display(s)
  p <- grDevices::recordPlot()
  grDevices::dev.off()
  grDevices::png(f2, 800, 300) # "resize" to a very different aspect
  grDevices::replayPlot(p)
  grDevices::dev.off()
  img <- png::readPNG(f2)
  red <- which(img[,, 1] > 0.7 & img[,, 2] < 0.3, arr.ind = TRUE)
  expect_gt(nrow(red), 0)
  wpx <- diff(range(red[, 2]))
  hpx <- diff(range(red[, 1]))
  expect_lt(abs(wpx - hpx), 4) # round, not stretched into an ellipse
})

# A detail-rich scene whose render sharpness scales with the dpi it is rasterized
# at. Measures a Laplacian-energy proxy (mean squared 2nd-difference over the
# greyscale image): a genuine high-dpi render has ~an order of magnitude more of
# it than a low-dpi render upscaled to the same pixel size. A 2 x 1.5 in page
# at 200 dpi keeps that contrast and renders in a fraction of a second.
.dpi_probe_scene <- function() {
  s <- vl_scene(2, 1.5, bg = "white", dpi = 96)
  withr::local_seed(1)
  for (i in seq_len(40)) {
    s <- vl_draw(
      s,
      vl_circle_grob(
        x = stats::runif(1),
        y = stats::runif(1),
        r = 0.03,
        gp = vl_gpar(fill = "tomato", col = "black")
      )
    )
  }
  s
}
.sharpness <- function(f) {
  img <- png::readPNG(f)
  g <- (img[,, 1] + img[,, 2] + img[,, 3]) / 3
  dx <- diff(g, differences = 2)
  dy <- diff(t(g), differences = 2)
  (mean(dx^2) + mean(dy^2)) * 1e4
}

test_that("vl_display() honors the authored dpi on a device that misreports px size", {
  # grDevices::png (knitr's default device) pins dev.size('px') to size_in*72 and
  # ignores its own res=, so a naive px/in ratio always yields 72. The display
  # path must distrust that and render at the scene's authored dpi instead of
  # clamping detail to 72 and upscaling a soft bitmap.
  skip_if_not_installed("png")
  # Pin that misreport: quartz png reports size_in*72, but cairo png (Linux)
  # reports true px, which would (correctly, by design) let the trustworthy
  # device density win. Mock it so this test deterministically exercises the
  # untrustworthy-device fallback on every backend.
  local_mocked_bindings(
    dev.size = function(units = "in", ...) {
      if (identical(units, "px")) c(144, 108) else c(2, 1.5)
    },
    .package = "grDevices"
  )
  s <- .dpi_probe_scene()
  lo <- S7::set_props(s, dpi = 72)
  hi <- S7::set_props(s, dpi = 200)
  render_sharp <- function(scene) {
    # emits 400x300 regardless of content dpi
    .sharpness(display_png(scene, 2, 1.5, "in", res = 200))
  }
  # Same emitted pixel size; the dpi=200 scene carries genuinely more detail.
  expect_gt(render_sharp(hi), render_sharp(lo) * 3)
})

test_that("vl_display() lets the knitr chunk dpi win when knitting", {
  skip_if_not_installed("png")
  # Pin the px misreport (see the previous test) so the non-knit render falls
  # back to the authored dpi on cairo as well as quartz.
  local_mocked_bindings(
    dev.size = function(units = "in", ...) {
      if (identical(units, "px")) c(144, 108) else c(2, 1.5)
    },
    .package = "grDevices"
  )
  s <- S7::set_props(.dpi_probe_scene(), dpi = 72) # authored low; chunk asks high
  withr::local_options(knitr.in.progress = TRUE)
  # Stub knitr::opts_current$get('dpi') -> 200 without a full knit.
  local_mocked_bindings(
    opts_current = list(get = function(name, ...) {
      if (identical(name, "dpi")) 200 else NULL
    }),
    .package = "knitr"
  )
  sharp_knit <- .sharpness(display_png(s, 2, 1.5, "in", res = 200))

  # Same scene, no knit context: falls back to the authored dpi (72) -> softer.
  withr::local_options(knitr.in.progress = NULL)
  expect_gt(sharp_knit, .sharpness(display_png(s, 2, 1.5, "in", res = 200)) * 3)
})

test_that("vl_display() renders at 300 dpi or more on a vector device", {
  f <- withr::local_tempfile(fileext = ".pdf")
  grDevices::pdf(f, 4, 3)
  on.exit(grDevices::dev.off(), add = TRUE)
  expect_identical(.display_dpi(96, 4, 3), 300)
  expect_identical(.display_dpi(600, 4, 3), 600)
  # a page too large for the pixel cap at 300 dpi gets the highest dpi that
  # fits, and never less than it would have had
  big <- .display_dpi(96, 33, 23)
  expect_lt(big, 300)
  expect_lte(33 * 23 * big^2, .display_max_px)
  expect_gt(33 * 23 * (big + 1)^2, .display_max_px)
  expect_identical(.display_dpi(50, 200, 200), 50)
  # a knitr chunk with dev = "pdf" keeps knitr's default dpi of 72
  withr::local_options(knitr.in.progress = TRUE)
  local_mocked_bindings(
    opts_current = list(get = function(name, ...) {
      if (identical(name, "dpi")) 72 else NULL
    }),
    .package = "knitr"
  )
  expect_identical(.display_dpi(96, 4, 3), 300)
})

test_that("vl_display() keeps the authored dpi on a png device", {
  f <- withr::local_tempfile(fileext = ".png")
  grDevices::png(f)
  on.exit(grDevices::dev.off(), add = TRUE)
  local_mocked_bindings(
    dev.size = function(units = "in", ...) {
      if (identical(units, "px")) c(504, 360) else c(7, 5)
    },
    .package = "grDevices"
  )
  expect_identical(.display_dpi(96), 96)
})

test_that("a scene printed into pdf() embeds a 300 dpi image", {
  s <- vl_scene(4, 3, bg = "white", dpi = 96) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue", col = NA)))
  f <- withr::local_tempfile(fileext = ".pdf")
  grDevices::pdf(f, 4, 3)
  print(s)
  grDevices::dev.off()
  bytes <- readBin(f, "raw", file.size(f))
  bytes[bytes == as.raw(0)] <- as.raw(32)
  pdf_text <- rawToChar(bytes)
  expect_true(grepl("/Width 1200\\b", pdf_text, useBytes = TRUE))
  expect_true(grepl("/Height 900\\b", pdf_text, useBytes = TRUE))
})

test_that("a displayed scene is drawn from a native raster of its pixels", {
  s <- vl_scene(0.1, 0.05, dpi = 100, bg = "white") |>
    vl_draw(vl_rect_grob(
      x = 0.25,
      width = 0.5,
      gp = vl_gpar(fill = "red", col = NA)
    ))
  nr <- .native_raster(s)
  expect_s3_class(nr, "nativeRaster")
  expect_identical(dim(nr), c(5L, 10L))
  # one packed RGBA integer per pixel, row by row, as vl_scene_raster() has them
  arr <- vl_scene_raster(s)
  px <- as.vector(unclass(nr))
  for (ch in 1:4) {
    expect_identical(
      bitwAnd(bitwShiftR(px, 8L * (ch - 1L)), 255L),
      as.vector(arr[ch, , ])
    )
  }
  # the left half is red, the right half white
  expect_identical(bitwAnd(px[c(1, 10)], 0xFFFFFFL), c(0x0000FFL, 0xFFFFFFL))
})

test_that("vl_display() accepts an integer knitr chunk dpi", {
  # A YAML `dpi: 150` chunk/execute option parses as <integer>, but @dpi is
  # declared <double> — passing it through unconverted tripped S7 validation.
  withr::local_options(knitr.in.progress = TRUE)
  local_mocked_bindings(
    opts_current = list(get = function(name, ...) {
      if (identical(name, "dpi")) 150L else NULL
    }),
    .package = "knitr"
  )
  s <- vl_scene(4, 3, bg = "white") |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue", col = NA)))
  expect_no_error(display_png(s, 4, 3, "in", res = 150))
})

test_that("print() and plot() dispatch to vl_display()", {
  f <- withr::local_tempfile(fileext = ".png")
  grDevices::png(f)
  s <- vl_scene(1, 1, bg = "white") |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue", col = NA)))
  expect_no_error(print(s))
  expect_no_error(plot(s))
  grDevices::dev.off()
})

test_that("vl_display() coerces through as_vellum_scene()", {
  Spec3 <- S7::new_class("Spec3", properties = list())
  S7::method(as_vellum_scene, Spec3) <- function(x, ...) {
    vl_scene(1, 1, bg = "white") |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "green", col = NA)))
  }
  expect_no_error(display_png(Spec3()))
})

test_that("vl_display() is a no-op with no device in a non-interactive session", {
  # (we are non-interactive under testthat) close any device first
  while (grDevices::dev.cur() > 1L) {
    grDevices::dev.off()
  }
  s <- vl_scene(1, 1) |> vl_draw(vl_rect_grob())
  expect_no_error(vl_display(s)) # must not error or spawn Rplots.pdf
  expect_equal(unname(grDevices::dev.cur()), 1L) # still the null device
})

test_that("vl_display(compile =) lays the scene out at the size it is drawn at", {
  sizes <- list()
  compile <- function(width, height) {
    sizes[[length(sizes) + 1L]] <<- c(width, height)
    vl_scene(width, height, bg = "white") |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "blue", col = NA)))
  }
  f1 <- withr::local_tempfile(fileext = ".png")
  f2 <- withr::local_tempfile(fileext = ".png")
  grDevices::png(f1, 3, 2, units = "in", res = 72)
  grDevices::dev.control(displaylist = "enable")
  expect_null(vl_display(compile = compile))
  # a redraw at the same size reuses the scene
  grid::grid.refresh()
  rec <- grDevices::recordPlot()
  grDevices::dev.off()
  expect_equal(sizes, list(c(3, 2)))
  # a resize compiles once for the new size
  grDevices::png(f2, 5, 4, units = "in", res = 72)
  grDevices::replayPlot(rec)
  grid::grid.refresh()
  grDevices::dev.off()
  expect_equal(sizes, list(c(3, 2), c(5, 4)))
})

test_that("vl_display(compile =) keeps the current and the previous size only", {
  n <- 0L
  compile <- function(width, height) {
    n <<- n + 1L
    vl_scene(width, height) |> vl_draw(vl_rect_grob())
  }
  cache <- new.env(parent = emptyenv())
  for (w in c(3, 4, 5, 4, 3)) {
    .scene_for_size(compile, cache, w, 2)
  }
  # 4 is the previous size when 5 is current, so it is reused; 3 was dropped
  expect_equal(n, 4L)
  expect_setequal(names(cache$scenes), c("4.00x2.00", "3.00x2.00"))
})

test_that("vl_display(compile =) that fails leaves the page as it was", {
  f <- withr::local_tempfile(fileext = ".png")
  grDevices::png(f, 3, 2, units = "in", res = 72)
  on.exit(grDevices::dev.off())
  grDevices::dev.control(displaylist = "enable")
  vl_display(vl_scene(3, 2) |> vl_draw(vl_rect_grob()))
  before <- grDevices::recordPlot()
  expect_error(
    vl_display(compile = function(width, height) stop("no layout")),
    "no layout"
  )
  expect_identical(grDevices::recordPlot()[[1]], before[[1]])
})

test_that("vl_display(compile =) warns from the first compile only", {
  compile <- function(width, height) {
    warning("laid out at ", width, " in")
    vl_scene(width, height) |> vl_draw(vl_rect_grob())
  }
  f <- withr::local_tempfile(fileext = ".png")
  grDevices::png(f, 3, 2, units = "in", res = 72)
  grDevices::dev.control(displaylist = "enable")
  expect_warning(vl_display(compile = compile), "laid out at 3 in")
  rec <- grDevices::recordPlot()
  grDevices::dev.off()
  grDevices::png(f, 5, 2, units = "in", res = 72)
  on.exit(grDevices::dev.off())
  expect_no_warning(grDevices::replayPlot(rec))
})

test_that("vl_display() needs a scene or a compile function", {
  expect_error(vl_display(), "scene")
  expect_error(vl_display(compile = "x"), "must be a function")
})

test_that("vl_render() writes a TIFF of the PNG's pixels at the scene's resolution", {
  s <- vl_scene(1, 0.5, dpi = 40) |>
    vl_draw(vl_rect_grob(
      width = vl_unit(0.5, "npc"),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  f <- withr::local_tempfile(fileext = ".tiff")
  vl_render(s, f)
  b <- readBin(f, "raw", file.size(f))
  expect_identical(rawToChar(b[1:2]), "II")
  tags <- tiff_tags(b)
  val <- function(tag) tags$value[tags$tag == tag]
  expect_identical(c(val(256), val(257)), c(40, 20)) # width, height
  expect_identical(val(277), 3) # RGB on an opaque page
  expect_identical(tiff_dpi(b), 40)
  strip <- b[val(273) + seq_len(val(279))]
  px <- memDecompress(strip, "gzip", asChar = FALSE)
  expect_length(px, 40 * 20 * 3)
  # the PNG's raster, RGBA by pixel in rows from the top, less its alpha
  r <- vl_scene_raster(s)
  expect_identical(as.integer(px), as.vector(r[1:3, , ]))
  # a .tif extension writes the same file
  f2 <- withr::local_tempfile(fileext = ".tif")
  vl_render(s, f2)
  expect_identical(readBin(f2, "raw", file.size(f2)), b)
  # colour-vision simulation applies to a TIFF too
  expect_no_warning(vl_render(s, f2, cvd = "deuteranopia"))
  expect_false(identical(readBin(f2, "raw", file.size(f2)), b))
})

test_that("vl_render() writes a transparent page's TIFF as RGBA", {
  s <- vl_scene(1, 0.5, dpi = 72.5, bg = NA) |>
    vl_draw(vl_circle_grob(gp = vl_gpar(fill = "red", col = NA)))
  f <- withr::local_tempfile(fileext = ".tiff")
  vl_render(s, f)
  b <- readBin(f, "raw", file.size(f))
  tags <- tiff_tags(b)
  expect_identical(tags$value[tags$tag == 277], 4) # samples per pixel
  expect_identical(tags$value[tags$tag == 338], 2) # unassociated alpha
  # a fractional resolution is kept
  expect_identical(tiff_dpi(b), 72.5)
})

test_that("vl_render() writes a JPEG of the PNG's pixels at the scene's resolution", {
  s <- vl_scene(1, 0.5, dpi = 40) |>
    vl_draw(vl_rect_grob(
      width = vl_unit(0.5, "npc"),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  f <- withr::local_tempfile(fileext = ".jpg")
  vl_render(s, f)
  b <- readBin(f, "raw", file.size(f))
  expect_identical(b[1:3], as.raw(c(0xFF, 0xD8, 0xFF)))
  # dots per inch, then width and height
  expect_identical(jpeg_info(b), c(1, 40, 40, 20))
  # a .jpeg extension writes the same file
  f2 <- withr::local_tempfile(fileext = ".jpeg")
  vl_render(s, f2)
  expect_identical(readBin(f2, "raw", file.size(f2)), b)
  # a lower quality is a smaller file
  vl_render(s, f2, quality = 20)
  expect_lt(file.size(f2), file.size(f))
  # colour-vision simulation applies to a JPEG too
  expect_no_warning(vl_render(s, f2, cvd = "deuteranopia"))
  expect_false(identical(readBin(f2, "raw", file.size(f2)), b))

  skip_if_not_installed("magick")
  px <- as.integer(magick::image_data(magick::image_read(f), "rgb"))
  r <- vl_scene_raster(s)
  # the PNG's raster, within the loss of the compression
  png_px <- aperm(r[1:3, , ], c(3, 2, 1))
  expect_lt(mean(abs(px - png_px)), 3)
})

test_that("vl_render() flattens a transparent page's JPEG on white", {
  s <- vl_scene(1, 0.5, dpi = 72.5, bg = NA) |>
    vl_draw(vl_circle_grob(
      r = vl_unit(0.2, "npc"),
      gp = vl_gpar(fill = "red", col = NA)
    ))
  f <- withr::local_tempfile(fileext = ".jpg")
  vl_render(s, f)
  b <- readBin(f, "raw", file.size(f))
  # a fractional resolution is rounded to whole dots per inch
  expect_identical(jpeg_info(b)[1:2], c(1, 73))
  skip_if_not_installed("magick")
  px <- as.integer(magick::image_data(magick::image_read(f), "rgb"))
  expect_true(all(px[1, 1, ] >= 250)) # the corner is white
})

test_that("vl_render() checks the JPEG quality with one message", {
  s <- vl_scene(1, 0.5, dpi = 20) |> vl_draw(vl_rect_grob())
  f <- withr::local_tempfile(fileext = ".jpg")
  msg <- "must be a whole number from 1 to 100"
  for (q in list(0, 101, 50.5, NA_real_, Inf, "high", c(50, 60))) {
    expect_error(vl_render(s, f, quality = q), msg)
  }
  # every bound is a valid quality
  expect_no_error(vl_render(s, f, quality = 1))
  expect_no_error(vl_render(s, f, quality = 100))
})

test_that("vl_render() checks the quality before it builds the scene", {
  bad <- structure(list(), class = "not_a_scene")
  expect_error(
    vl_render(bad, withr::local_tempfile(fileext = ".jpeg"), quality = 0),
    "quality"
  )
})

test_that("vl_render() rejects unknown output formats", {
  f <- withr::local_tempfile(fileext = ".bmp")
  expect_error(vl_render(vl_scene(), f), "Unsupported\\s+output\\s+format")
  expect_false(file.exists(f))
})

test_that("vl_render() checks the format before cvd, dpi and the scene", {
  bad <- structure(list(), class = "not_a_scene")
  # no cvd warning, and no attempt to coerce the scene, before the error
  expect_no_warning(expect_error(
    vl_render(bad, "x.gif", cvd = "protanopia", dpi = -1),
    "Unsupported\\s+output\\s+format"
  ))
  expect_error(
    vl_render(bad, "plot"),
    "`path`\\s+has\\s+no\\s+file\\s+extension"
  )
  expect_error(vl_render(bad, 1), "`path`")
})

test_that("vl_render() ignores the quality for formats other than JPEG", {
  s <- vl_scene(1, 0.5, dpi = 20) |> vl_draw(vl_rect_grob())
  for (ext in c(".png", ".svg", ".pdf")) {
    expect_no_condition(
      vl_render(s, withr::local_tempfile(fileext = ext), quality = 0)
    )
  }
})

test_that("a PNG declares the scene's resolution in a pHYs chunk", {
  # 300 dpi = 11811 px per metre, which Word, PowerPoint and LaTeX read to place
  # a 2-inch figure at 2 inches.
  s <- vl_scene(2, 1, dpi = 300) |> vl_draw(vl_rect_grob())
  expect_identical(png_phys(render_file(s, "png")), c(11811, 11811, 1))
  expect_identical(png_phys(vl_scene_png(s)), c(11811, 11811, 1))
  # A cached raster is written with the same chunk.
  expect_identical(png_phys(render_file(s, "png")), c(11811, 11811, 1))
  # `scale` multiplies the dpi, so the physical size stays the same.
  expect_identical(png_phys(vl_scene_png(s, scale = 2)), c(23622, 23622, 1))
  expect_identical(
    png_phys(vl_scene_png(s, layer = "keyed")),
    c(11811, 11811, 1)
  )
})

test_that("vl_render() renders at the dpi it is given, multiplied by scale", {
  skip_if_not_installed("png")
  s <- vl_scene(2, 1, dpi = 96) |> vl_draw(vl_rect_grob())
  f <- withr::local_tempfile(fileext = ".png")
  vl_render(s, f, dpi = 150)
  expect_identical(dim(png::readPNG(f))[1:2], c(150L, 300L))
  expect_identical(png_phys(f)[1], 5906)
  vl_render(s, f, dpi = 150, scale = 2)
  expect_identical(dim(png::readPNG(f))[1:2], c(300L, 600L))
  # the scene's own dpi when none is given
  vl_render(s, f)
  expect_identical(dim(png::readPNG(f))[1:2], c(96L, 192L))
  expect_error(vl_render(s, f, dpi = 0), "dpi")
  expect_error(vl_render(s, f, dpi = "300"), "dpi")
  # checked before the input is converted
  expect_error(vl_render(list(), f, dpi = -1), "dpi")
  # an SVG's pixel size follows the dpi
  g <- withr::local_tempfile(fileext = ".svg")
  vl_render(s, g, dpi = 48)
  expect_match(readLines(g, warn = FALSE)[2], 'width="96" height="48"')
})

test_that("the scene renderers render at the dpi they are given, as vl_render() does", {
  s <- vl_scene(2, 1, dpi = 96) |> vl_draw(vl_rect_grob())
  expect_identical(dim(vl_scene_raster(s, dpi = 150)), c(4L, 300L, 150L))
  expect_identical(dim(vl_scene_raster(s)), c(4L, 192L, 96L))
  expect_match(vl_scene_svg(s, dpi = 48), 'width="96" height="48"')
  expect_identical(png_phys(vl_scene_png(s, dpi = 150))[1], 5906)
  # scale multiplies it
  expect_identical(png_phys(vl_scene_png(s, dpi = 150, scale = 2))[1], 11811)
  expect_identical(
    vl_scene_png(s, dpi = 192),
    vl_scene_png(s, scale = 2)
  )
  f <- withr::local_tempfile(fileext = ".png")
  b <- vl_scene(2, 1, dpi = 96) |>
    vl_draw(vl_rect_grob(width = 0.5, gp = vl_gpar(fill = "red")))
  vl_render_frame(list(s, b), 1, 0.5, f, dpi = 150)
  expect_identical(png_phys(f)[1], 5906)
  vl_render_frame(list(s, b), 1, 0.5, f, dpi = 150, scale = 2)
  expect_identical(png_phys(f)[1], 11811)
  for (bad in list(0, -1, "300", c(1, 2), NA)) {
    expect_error(vl_scene_raster(s, dpi = bad), "dpi")
    expect_error(vl_scene_svg(s, dpi = bad), "dpi")
    expect_error(vl_scene_png(s, dpi = bad), "dpi")
    expect_error(vl_render_frame(list(s, b), 1, 0.5, f, dpi = bad), "dpi")
  }
  # checked before the input is converted
  expect_error(vl_scene_svg(list(), dpi = -1), "dpi")
})

test_that("vl_scene_pdf() takes a dpi and matches vl_render() at that dpi", {
  # a luminance mask with a gradient reaches PDF as a raster, whose
  # resolution follows the dpi
  s <- vl_scene(1, 1, dpi = 96) |>
    vl_push(vl_viewport(
      mask = vl_as_mask(
        vl_circle_grob(
          gp = vl_gpar(fill = vl_linear_gradient(c("white", "black")))
        ),
        "luminance"
      )
    )) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red"))) |>
    vl_pop()
  f <- withr::local_tempfile(fileext = ".pdf")
  suppressWarnings(vl_render(s, f, dpi = 300))
  hi <- suppressWarnings(vl_scene_pdf(s, dpi = 300))
  expect_identical(hi, readBin(f, "raw", file.size(f)))
  expect_false(identical(hi, suppressWarnings(vl_scene_pdf(s, dpi = 50))))
  expect_identical(
    suppressWarnings(vl_scene_pdf(s)),
    suppressWarnings(vl_scene_pdf(s, dpi = 96))
  )
  expect_error(vl_scene_pdf(s, dpi = 0), "dpi")
})

test_that("vl_scene_raster() takes a scale that multiplies the dpi", {
  s <- vl_scene(2, 1, dpi = 96) |> vl_draw(vl_circle_grob())
  expect_identical(dim(vl_scene_raster(s, scale = 2)), c(4L, 384L, 192L))
  expect_identical(vl_scene_raster(s, scale = 2), vl_scene_raster(s, dpi = 192))
  expect_identical(
    dim(vl_scene_raster(s, dpi = 50, scale = 3)),
    c(4L, 300L, 150L)
  )
  expect_error(vl_scene_raster(s, scale = 0), "`scale`")
})

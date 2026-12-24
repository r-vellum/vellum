# The public vl_render_animation() wrapper over the Rust engine.

anim_keys <- function() {
  mk <- function(x, fill) {
    vl_scene(3, 2, bg = "white") |>
      vl_push(vl_viewport(
        xscale = c(0, 1),
        yscale = c(0, 1),
        name = "panel"
      )) |>
      vl_draw(vl_circle_grob(
        x = x,
        y = 0.5,
        r = vl_unit(5, "mm"),
        gp = vl_gpar(fill = fill, col = NA)
      )) |>
      vl_pop()
  }
  list(mk(0.2, "steelblue"), mk(0.5, "tomato"), mk(0.8, "gold"))
}

test_that("vl_render_animation writes a GIF across K keyframes", {
  skip_if_not_installed("magick")
  keys <- anim_keys()
  # 2 segments x 10 frames, 1-based seg.
  seg <- rep(1:2, each = 10)
  frac <- rep(seq(0, 1, length.out = 10), 2)
  out <- withr::local_tempfile(fileext = ".gif")
  res <- vl_render_animation(keys, seg, frac, out, format = "gif", fps = 20)
  expect_equal(res, out)
  info <- magick::image_info(magick::image_read(out))
  expect_equal(nrow(info), 20L)
})

test_that("vl_render_animation honours the GIF quality controls", {
  skip_if_not_installed("magick")
  keys <- anim_keys()
  seg <- rep(1:2, each = 5)
  frac <- rep(seq(0, 1, length.out = 5), 2)

  # dithered (default) and undithered both produce a valid 10-frame GIF.
  for (dither in c(TRUE, FALSE)) {
    out <- withr::local_tempfile(fileext = ".gif")
    vl_render_animation(
      keys,
      seg,
      frac,
      out,
      format = "gif",
      gif_speed = 3,
      gif_dither = dither
    )
    expect_equal(nrow(magick::image_info(magick::image_read(out))), 10L)
  }

  expect_error(
    vl_render_animation(
      keys,
      seg,
      frac,
      withr::local_tempfile(fileext = ".gif"),
      gif_speed = 0
    ),
    "1:30"
  )
  expect_error(
    vl_render_animation(
      keys,
      seg,
      frac,
      withr::local_tempfile(fileext = ".gif"),
      gif_speed = 99
    ),
    "1:30"
  )
})

test_that("vl_render_animation writes an APNG and a frame directory", {
  skip_if_not_installed("png")
  keys <- anim_keys()
  seg <- c(1L, 1L, 2L, 2L)
  frac <- c(0, 1, 0, 1)

  apng <- animation_file(keys, seg, frac, "apng", fps = 10, ext = "png")
  expect_true(file.exists(apng))

  dir <- withr::local_tempdir()
  vl_render_animation(keys, seg, frac, dir, format = "frames", fps = 10)
  expect_length(list.files(dir, pattern = "\\.png$"), 4L)
})

test_that("vl_render_animation validates its schedule", {
  keys <- anim_keys()
  out <- withr::local_tempfile(fileext = ".gif")
  expect_error(vl_render_animation(keys[1], 1L, 0, out), "at least 2 scenes")
  expect_error(vl_render_animation(keys, c(1L, 2L), 0, out), "same length")
  # seg is 1-based and must leave room for seg + 1: 3 keyframes -> seg in 1:2.
  expect_error(vl_render_animation(keys, 3L, 0.5, out), "1-based left-keyframe")
  expect_error(vl_render_animation(keys, 1L, 0.5, out, fps = 0), "positive")
})

test_that("vl_render_animation takes its format from the file extension", {
  keys <- anim_keys()
  magic <- function(f, n) readBin(f, "raw", n)
  gif <- withr::local_tempfile(fileext = ".gif")
  png <- withr::local_tempfile(fileext = ".png")
  svg <- withr::local_tempfile(fileext = ".svg")
  vl_render_animation(keys, 1L, 0.5, gif)
  vl_render_animation(keys, 1L, 0.5, png)
  vl_render_animation(keys, 1L, 0.5, svg)
  expect_identical(rawToChar(magic(gif, 3)), "GIF")
  expect_identical(magic(png, 4), as.raw(c(0x89, 0x50, 0x4e, 0x47)))
  expect_match(readLines(svg, n = 1L, warn = FALSE), "<svg|<\\?xml")

  dir <- withr::local_tempdir()
  vl_render_animation(keys, c(1L, 2L), c(0, 0), dir)
  expect_length(list.files(dir, pattern = "\\.png$"), 2L)
})

test_that("vl_render_animation refuses an extension it cannot write", {
  keys <- anim_keys()
  mp4 <- withr::local_tempfile(fileext = ".mp4")
  expect_error(vl_render_animation(keys, 1L, 0.5, mp4), "Cannot tell")
  expect_false(file.exists(mp4))
  bare <- withr::local_tempfile()
  expect_error(vl_render_animation(keys, 1L, 0.5, bare), "Cannot tell")
})

test_that("vl_render_animation refuses a format that contradicts the extension", {
  keys <- anim_keys()
  svg <- withr::local_tempfile(fileext = ".svg")
  expect_error(
    vl_render_animation(keys, 1L, 0.5, svg, format = "gif"),
    "has a \"svg\" extension"
  )
  expect_error(
    vl_render_animation(keys, 1L, 0.5, svg, format = "frames"),
    "directory"
  )
  expect_error(
    vl_render_animation(keys, 1L, 0.5, svg, format = "webp"),
    "must be one of"
  )
  apng <- withr::local_tempfile(fileext = ".apng")
  expect_no_error(vl_render_animation(keys, 1L, 0.5, apng, format = "apng"))
})

test_that("vl_render_animation refuses a non-finite fraction", {
  keys <- anim_keys()
  out <- withr::local_tempfile(fileext = ".gif")
  expect_error(vl_render_animation(keys, c(1L, 1L), c(0, NA), out), "finite")
  expect_error(vl_render_animation(keys, 1L, Inf, out), "finite")
  expect_error(
    vl_render_animation(keys, 1L, 0.5, out, frac_col = NaN),
    "frac_col"
  )
  expect_error(vl_render_frame(keys, 1L, NA, out), "finite")
  png <- withr::local_tempfile(fileext = ".png")
  expect_error(vl_render_frame(keys, 1L, 0.5, png, frac_size = Inf), "finite")
})

test_that("vl_render_frame refuses keyframes of different pixel sizes", {
  kf <- function(w) {
    vl_scene(w, 1, dpi = 30, bg = "white") |> vl_draw(vl_rect_grob())
  }
  png <- withr::local_tempfile(fileext = ".png")
  expect_error(
    vl_render_frame(list(kf(1), kf(2)), 1L, 0.5, png),
    "same pixel size"
  )
  # A pair of the same size still fails when another keyframe differs, as the
  # animation built from the same keyframes would.
  expect_error(
    vl_render_frame(list(kf(1), kf(1), kf(2)), 1L, 0.5, png),
    "keyframe 3"
  )
})

# The Rust render_animation() engine interpolates geometry (on frozen scales) and
# colour (in Oklab), renders frames in parallel, and streams them to an encoder.
# These tests assert the rendered frames directly: geometry lands where the tween
# puts it, endpoints reproduce the keyframes, colours blend, elements enter/exit,
# masks wipe, and every encoder writes a valid file.

# Two keyframes: a circle that moves, grows, and changes fill.
anim_scenes <- function() {
  mk <- function(x, r_mm, fill) {
    vl_scene(3, 2, bg = "white") |>
      vl_push(vl_viewport(
        xscale = c(0, 1),
        yscale = c(0, 1),
        name = "panel"
      )) |>
      vl_draw(vl_circle_grob(
        x = x,
        y = 0.5,
        r = vl_unit(r_mm, "mm"),
        gp = vl_gpar(fill = fill, col = NA),
        key = "c1"
      )) |>
      vl_pop()
  }
  list(a = mk(0.25, 4, "#1f77b4"), b = mk(0.75, 12, "#e6ab02"))
}

# Rust frame [h, w, 4] in 0..1 -> [channel, x, y] in 0:255, vs a scene_raster.
max_channel_diff <- function(rust_png, ref_arr) {
  rust255 <- aperm(rust_png, c(3, 2, 1)) * 255
  max(abs(rust255 - ref_arr))
}

# Horizontal centroid (npc) and pixel width of the non-white ink in a frame.
ink_stats <- function(png) {
  arr <- png::readPNG(png)
  ink <- arr[,, 1] < 0.9 | arr[,, 2] < 0.9 | arr[,, 3] < 0.9
  per_col <- colSums(ink)
  cols <- which(per_col > 0)
  list(
    cx = weighted.mean(seq_along(per_col), per_col) / ncol(ink),
    width_px = if (length(cols)) diff(range(cols)) + 1 else 0
  )
}

test_that("render_animation interpolates geometry across frames", {
  skip_if_not_installed("png")
  s <- anim_scenes() # circle: x 0.25 -> 0.75 (npc), r 4 -> 12 mm
  fracs <- c(0, 0.5, 1)
  dir <- withr::local_tempdir()
  warns <- render_animation(
    keyframes = list(
      .scene_to_backend(s$a),
      .scene_to_backend(s$b)
    ),
    seg = rep(0L, length(fracs)),
    frac = fracs,
    format = "frames",
    path = dir,
    delay_num = 1L,
    delay_den = 25L,
    gif_speed = 1L,
    gif_dither = TRUE,
    frac_col = fracs,
    frac_size = fracs,
    frac_alpha = fracs,
    text_variants = list(),
    text_frame = integer(0)
  )
  expect_length(warns, 0L)
  files <- sort(list.files(dir, pattern = "\\.png$", full.names = TRUE))
  expect_length(files, length(fracs))

  stats <- lapply(files, ink_stats)
  # Centre moves linearly 0.25 -> 0.5 -> 0.75, and the radius grows monotonically.
  expect_equal(
    vapply(stats, `[[`, numeric(1), "cx"),
    c(0.25, 0.5, 0.75),
    tolerance = 0.03
  )
  wd <- vapply(stats, `[[`, numeric(1), "width_px")
  expect_true(wd[2] > wd[1] && wd[3] > wd[2])
})

test_that("endpoints render identically to the keyframes themselves", {
  skip_if_not_installed("png")
  s <- anim_scenes()
  ba <- .scene_to_backend(s$a)
  bb <- .scene_to_backend(s$b)
  dir <- withr::local_tempdir()
  render_animation(
    list(ba, bb),
    seg = c(0L, 0L),
    frac = c(0, 1),
    format = "frames",
    path = dir,
    delay_num = 1L,
    delay_den = 25L,
    gif_speed = 1L,
    gif_dither = TRUE,
    frac_col = c(0, 1),
    frac_size = c(0, 1),
    frac_alpha = c(0, 1),
    text_variants = list(),
    text_frame = integer(0)
  )
  files <- sort(list.files(dir, pattern = "\\.png$", full.names = TRUE))
  # t = 0 is keyframe A, t = 1 is keyframe B, byte-for-byte on geometry (colour
  # is an endpoint so no interpolation happens).
  expect_lte(max_channel_diff(png::readPNG(files[1]), vl_scene_raster(s$a)), 2)
  expect_lte(max_channel_diff(png::readPNG(files[2]), vl_scene_raster(s$b)), 2)
})

test_that("render_animation writes a valid multi-frame APNG", {
  skip_if_not_installed("png")
  s <- anim_scenes()
  ba <- .scene_to_backend(s$a)
  bb <- .scene_to_backend(s$b)
  out <- withr::local_tempfile(fileext = ".png")
  render_animation(
    list(ba, bb),
    seg = rep(0L, 10),
    frac = seq(0, 1, length.out = 10),
    format = "apng",
    path = out,
    delay_num = 1L,
    delay_den = 25L,
    gif_speed = 1L,
    gif_dither = TRUE,
    frac_col = seq(0, 1, length.out = 10),
    frac_size = seq(0, 1, length.out = 10),
    frac_alpha = seq(0, 1, length.out = 10),
    text_variants = list(),
    text_frame = integer(0)
  )
  expect_true(file.exists(out))
  expect_gt(file.size(out), 100)
  # acTL chunk (animation control) marks it as an APNG, and its frame count is
  # encoded big-endian right after the chunk name.
  raw <- readBin(out, "raw", n = file.size(out))
  # locate the "acTL" chunk-type marker
  sig <- charToRaw("acTL")
  pos <- NA_integer_
  for (i in seq_len(length(raw) - 3L)) {
    if (identical(raw[i:(i + 3L)], sig)) {
      pos <- i
      break
    }
  }
  expect_false(is.na(pos))
  nframes <- sum(as.integer(raw[(pos + 4L):(pos + 7L)]) * 256^(3:0))
  expect_equal(nframes, 10L)
})

test_that("render_animation writes a valid looping GIF", {
  skip_if_not_installed("magick")
  s <- anim_scenes()
  ba <- .scene_to_backend(s$a)
  bb <- .scene_to_backend(s$b)
  out <- withr::local_tempfile(fileext = ".gif")
  render_animation(
    list(ba, bb),
    seg = rep(0L, 8),
    frac = seq(0, 1, length.out = 8),
    format = "gif",
    path = out,
    delay_num = 1L,
    delay_den = 20L,
    gif_speed = 1L,
    gif_dither = TRUE,
    frac_col = seq(0, 1, length.out = 8),
    frac_size = seq(0, 1, length.out = 8),
    frac_alpha = seq(0, 1, length.out = 8),
    text_variants = list(),
    text_frame = integer(0)
  )
  expect_true(file.exists(out))
  info <- magick::image_info(magick::image_read(out))
  expect_equal(nrow(info), 8L)
  expect_equal(info$width[1], .scene_to_backend(s$a)$dim()[1])
})

test_that("a GIF quantised in parallel keeps its frames in order", {
  skip_if_not_installed("magick")
  # More frames than one render chunk (8 per worker thread), so frames from
  # several parallel chunks must reach the encoder in schedule order: the
  # circle's ink centroid moves steadily left to right through every frame.
  s <- anim_scenes()
  n <- 150L
  out <- animation_file(
    list(s$a, s$b),
    rep(1L, n),
    seq(0, 1, length.out = n),
    "gif",
    fps = 50
  )
  im <- magick::image_read(out)
  expect_equal(length(im), n)
  cx <- vapply(
    seq_len(n),
    function(i) {
      a <- as.integer(magick::image_data(im[i], "rgb"))
      ink <- a[,, 1] < 200 | a[,, 3] < 200
      per_col <- colSums(ink)
      weighted.mean(seq_along(per_col), per_col)
    },
    numeric(1)
  )
  expect_true(all(diff(cx) >= -0.5))
  expect_gt(
    cx[n] - cx[1],
    0.4 * ncol(as.integer(magick::image_data(im[1], "rgb"))[,, 1])
  )
})

test_that("vl_render_animation's default gif_speed is 10", {
  expect_identical(formals(vl_render_animation)$gif_speed, 10)
})

test_that("keyed elements enter and exit (per-element fade)", {
  skip_if_not_installed("png")
  # One point batch, keyed. A has {a, b}; B has {b, c}: `a` exits, `c` enters,
  # `b` is matched (stays put). All steelblue on white (red channel 70 opaque).
  mk <- function(keys, xs) {
    white_scene(3, 2, dpi = 96) |>
      vl_push(vl_viewport(xscale = c(0, 1), yscale = c(0, 1), name = "p")) |>
      vl_draw(vl_points_grob(
        x = xs,
        y = rep(0.5, length(xs)),
        size = vl_unit(6, "mm"),
        gp = vl_gpar(fill = "steelblue", col = NA),
        key = keys
      )) |>
      vl_pop()
  }
  a <- mk(c("a", "b"), c(0.2, 0.5))
  b <- mk(c("b", "c"), c(0.5, 0.8))
  dir <- withr::local_tempdir()
  render_animation(
    list(.scene_to_backend(a), .scene_to_backend(b)),
    seg = c(0L, 0L, 0L),
    frac = c(0, 0.5, 1),
    format = "frames",
    path = dir,
    delay_num = 1L,
    delay_den = 10L,
    gif_speed = 1L,
    gif_dither = TRUE,
    frac_col = c(0, 0.5, 1),
    frac_size = c(0, 0.5, 1),
    frac_alpha = c(0, 0.5, 1),
    text_variants = list(),
    text_frame = integer(0)
  )
  files <- sort(list.files(dir, pattern = "\\.png$", full.names = TRUE))
  red_at <- function(png, xnpc) {
    arr <- png::readPNG(png)
    round(arr[round(0.5 * dim(arr)[1]), round(xnpc * dim(arr)[2]), 1] * 255)
  }
  # Exiting point (x = 0.2): opaque -> half -> gone (white).
  expect_lt(red_at(files[1], 0.2), 90)
  expect_gt(red_at(files[3], 0.2), 240)
  # Entering point (x = 0.8): gone -> half -> opaque.
  expect_gt(red_at(files[1], 0.8), 240)
  expect_lt(red_at(files[3], 0.8), 90)
  # Matched point (x = 0.5): present throughout.
  expect_lt(red_at(files[1], 0.5), 90)
  expect_lt(red_at(files[3], 0.5), 90)
})

test_that("viewport masks tween (a reveal wipe)", {
  skip_if_not_installed("png")
  # A full blue rect masked to the npc x-range [0, f]; the mask rect grows with f.
  mk <- function(f) {
    white_scene(3, 2, dpi = 96) |>
      vl_push(vl_viewport(
        mask = vl_as_mask(
          vl_rect_grob(
            x = vl_unit(f / 2, "npc"),
            width = vl_unit(f, "npc"),
            gp = vl_gpar(fill = "white", col = NA)
          ),
          type = "alpha"
        )
      )) |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "steelblue", col = NA))) |>
      vl_pop()
  }
  dir <- withr::local_tempdir()
  render_animation(
    list(.scene_to_backend(mk(0)), .scene_to_backend(mk(1))),
    seg = c(0L, 0L, 0L),
    frac = c(0, 0.5, 1),
    format = "frames",
    path = dir,
    delay_num = 1L,
    delay_den = 10L,
    gif_speed = 1L,
    gif_dither = TRUE,
    frac_col = c(0, 0.5, 1),
    frac_size = c(0, 0.5, 1),
    frac_alpha = c(0, 0.5, 1),
    text_variants = list(),
    text_frame = integer(0)
  )
  files <- sort(list.files(dir, pattern = "\\.png$", full.names = TRUE))
  blue <- vapply(
    files,
    function(f) {
      arr <- png::readPNG(f)
      sum(arr[,, 3] > arr[,, 1]) # bluish pixels
    },
    numeric(1)
  )
  # The unmasked (revealed) blue region grows monotonically with the tweened mask.
  expect_equal(blue[[1]], 0)
  expect_gt(blue[[2]], 0)
  expect_gt(blue[[3]], blue[[2]])
})

# --- per-aesthetic easing ----------------------------------------------------
# `frac` schedules position (and every discrete snap); `frac_col`/`frac_size`/
# `frac_alpha` schedule their own classes. All four equal == single-curve easing.

# Render one frame at an explicit set of class fractions; return its PNG path.
one_frame <- function(scenes, pos, col = pos, size = pos, alpha = pos, dir) {
  render_animation(
    list(.scene_to_backend(scenes$a), .scene_to_backend(scenes$b)),
    seg = 0L,
    frac = pos,
    format = "frames",
    path = dir,
    delay_num = 1L,
    delay_den = 25L,
    gif_speed = 1L,
    gif_dither = TRUE,
    frac_col = col,
    frac_size = size,
    frac_alpha = alpha,
    text_variants = list(),
    text_frame = integer(0)
  )
  sort(list.files(dir, pattern = "\\.png$", full.names = TRUE))[[1]]
}

test_that("equal class fractions reproduce single-curve easing byte-for-byte", {
  skip_if_not_installed("png")
  s <- anim_scenes()
  # The same frame, once with the three companions left to default and once with
  # them passed explicitly as `frac`. The engine must not be able to tell.
  d1 <- withr::local_tempdir()
  d2 <- withr::local_tempdir()
  f1 <- one_frame(s, pos = 0.37, dir = d1)
  render_animation(
    list(.scene_to_backend(s$a), .scene_to_backend(s$b)),
    seg = 0L,
    frac = 0.37,
    format = "frames",
    path = d2,
    delay_num = 1L,
    delay_den = 25L,
    gif_speed = 1L,
    gif_dither = TRUE,
    frac_col = 0.37,
    frac_size = 0.37,
    frac_alpha = 0.37,
    text_variants = list(),
    text_frame = integer(0)
  )
  f2 <- sort(list.files(d2, pattern = "\\.png$", full.names = TRUE))[[1]]
  expect_identical(readBin(f1, "raw", 1e6), readBin(f2, "raw", 1e6))
})

test_that("size eases independently of position", {
  skip_if_not_installed("png")
  # The fixture circle moves 0.25 -> 0.75 npc AND grows 4 -> 12 mm. Hold position
  # at the midpoint and drive size to each end: the ink must sit at the same
  # centroid but be the keyframes' widths, not an interpolated one.
  s <- anim_scenes()
  small <- ink_stats(one_frame(
    s,
    pos = 0.5,
    size = 0,
    dir = withr::local_tempdir()
  ))
  big <- ink_stats(one_frame(
    s,
    pos = 0.5,
    size = 1,
    dir = withr::local_tempdir()
  ))
  # Same place ...
  expect_equal(small$cx, big$cx, tolerance = 0.01)
  expect_equal(small$cx, 0.5, tolerance = 0.02)
  # ... very different size: 4 mm vs 12 mm is a 3x diameter.
  expect_gt(big$width_px / small$width_px, 2.5)
  # And each matches the width that keyframe's radius renders at on its own.
  expect_equal(
    small$width_px,
    ink_stats(one_frame(s, pos = 0, dir = withr::local_tempdir()))$width_px,
    tolerance = 1
  )
})

test_that("colour eases independently of position", {
  skip_if_not_installed("png")
  # Fill runs #1f77b4 (blue-ish, low red) -> #e6ab02 (amber, high red). Hold the
  # circle at mid-position and drive only colour.
  s <- anim_scenes()
  centre_rgb <- function(png) {
    arr <- png::readPNG(png)
    round(arr[round(dim(arr)[1] / 2), round(dim(arr)[2] / 2), 1:3] * 255)
  }
  cold <- centre_rgb(one_frame(
    s,
    pos = 0.5,
    col = 0,
    dir = withr::local_tempdir()
  ))
  warm <- centre_rgb(one_frame(
    s,
    pos = 0.5,
    col = 1,
    dir = withr::local_tempdir()
  ))
  expect_equal(cold, c(31, 119, 180), tolerance = 2) # the left keyframe's fill
  expect_equal(warm, c(230, 171, 2), tolerance = 2) # the right keyframe's fill
})

test_that("alpha eases independently, and drives the enter/exit fade", {
  skip_if_not_installed("png")
  # Two keyed points: `a` exits, `b` enters. Hold every other class at the
  # midpoint and move only alpha -- the fade must follow it, not `frac`.
  mk <- function(keys, xs) {
    white_scene(3, 2, dpi = 96) |>
      vl_push(vl_viewport(xscale = c(0, 1), yscale = c(0, 1), name = "p")) |>
      vl_draw(vl_points_grob(
        x = xs,
        y = rep(0.5, length(xs)),
        size = vl_unit(6, "mm"),
        gp = vl_gpar(fill = "steelblue", col = NA),
        key = keys
      )) |>
      vl_pop()
  }
  s <- list(a = mk("a", 0.25), b = mk("b", 0.75))
  red_at <- function(png, xnpc) {
    arr <- png::readPNG(png)
    round(arr[round(0.5 * dim(arr)[1]), round(xnpc * dim(arr)[2]), 1] * 255)
  }
  # alpha = 0: the exiting point is fully opaque, the entering one invisible.
  early <- one_frame(s, pos = 0.5, alpha = 0, dir = withr::local_tempdir())
  expect_lt(red_at(early, 0.25), 90)
  expect_gt(red_at(early, 0.75), 240)
  # alpha = 1, same `frac`: the crossfade has completed even though nothing moved.
  late <- one_frame(s, pos = 0.5, alpha = 1, dir = withr::local_tempdir())
  expect_gt(red_at(late, 0.25), 240)
  expect_lt(red_at(late, 0.75), 90)
})

test_that("vl_render_animation defaults each class schedule to frac", {
  skip_if_not_installed("png")
  s <- anim_scenes()
  d1 <- withr::local_tempdir()
  d2 <- withr::local_tempdir()
  fr <- c(0, 0.5, 1)
  vl_render_animation(list(s$a, s$b), rep(1L, 3), fr, d1, format = "frames")
  vl_render_animation(
    list(s$a, s$b),
    rep(1L, 3),
    fr,
    d2,
    format = "frames",
    frac_col = fr,
    frac_size = fr,
    frac_alpha = fr
  )
  f1 <- sort(list.files(d1, pattern = "\\.png$", full.names = TRUE))
  f2 <- sort(list.files(d2, pattern = "\\.png$", full.names = TRUE))
  expect_length(f1, 3)
  for (i in seq_along(f1)) {
    expect_identical(readBin(f1[[i]], "raw", 1e6), readBin(f2[[i]], "raw", 1e6))
  }
})

test_that("vl_render_animation rejects a mis-sized class schedule", {
  s <- anim_scenes()
  expect_error(
    vl_render_animation(
      list(s$a, s$b),
      rep(1L, 3),
      c(0, 0.5, 1),
      withr::local_tempdir(),
      format = "frames",
      frac_size = c(0, 1)
    ),
    "same length as"
  )
})

test_that("render_animation validates its inputs", {
  s <- anim_scenes()
  ba <- .scene_to_backend(s$a)
  bb <- .scene_to_backend(s$b)
  dir <- withr::local_tempdir()
  expect_error(
    render_animation(
      list(ba),
      seg = 0L,
      frac = 0,
      "frames",
      dir,
      1L,
      25L,
      1L,
      TRUE,
      0,
      0,
      0,
      list(),
      integer(0)
    ),
    "at least 2 keyframes"
  )
  expect_error(
    render_animation(
      list(ba, bb),
      seg = c(0L, 0L),
      frac = 0,
      "frames",
      dir,
      1L,
      25L,
      1L,
      TRUE,
      0,
      0,
      0,
      list(),
      integer(0)
    ),
    "same length"
  )
  expect_error(
    render_animation(
      list(ba, bb),
      seg = 5L,
      frac = 0.5,
      "frames",
      dir,
      1L,
      25L,
      1L,
      TRUE,
      0.5,
      0.5,
      0.5,
      list(),
      integer(0)
    ),
    "references keyframe pair"
  )
  expect_error(
    render_animation(
      list(ba, bb),
      seg = 0L,
      frac = 0.5,
      "webp",
      dir,
      1L,
      25L,
      1L,
      TRUE,
      0.5,
      0.5,
      0.5,
      list(),
      integer(0)
    ),
    "unknown format"
  )
})

test_that("per-frame text replaces a keyed label's string on every frame", {
  # A keyed title whose string changes on every frame though only two
  # keyframes exist: each frame's variant supplies its string, while the
  # unkeyed text and the tweened circle are left alone.
  mk <- function(x, title) {
    vl_scene(3, 2, bg = "white") |>
      vl_draw(vl_text_grob(title, y = 0.9, key = "vp:title")) |>
      vl_draw(vl_text_grob("static", y = 0.1)) |>
      vl_draw(vl_circle_grob(x = x, y = 0.5, r = 0.1, key = "c1"))
  }
  kf <- list(mk(0.2, "t = 0"), mk(0.8, "t = 1"))
  fr <- seq(0, 1, length.out = 5)
  labels <- sprintf("t = %.2f", fr)
  variants <- lapply(labels, function(l) {
    vl_scene(3, 2) |> vl_draw(vl_text_grob(l, key = "vp:title"))
  })
  out <- animation_file(
    kf,
    rep(1L, 5),
    fr,
    text_variants = variants,
    text_frame = c(1L, 2L, 3L, 0L, 5L)
  )
  doc <- xml2::read_xml(out)
  frames <- xml2::xml_find_all(
    doc,
    "/*[local-name()='svg']/*[local-name()='g']"
  )
  expect_length(frames, 5L)
  title_of <- function(g) {
    tx <- xml2::xml_text(xml2::xml_find_all(g, ".//*[local-name()='text']"))
    setdiff(tx, "static")
  }
  got <- vapply(frames, title_of, character(1))
  # Frame 4 names no variant, so it keeps the nearer keyframe's string.
  expect_identical(got, c(labels[1:3], "t = 1", labels[5]))
  # The static label is in every frame, untouched.
  expect_true(all(vapply(
    frames,
    function(g) {
      "static" %in%
        xml2::xml_text(xml2::xml_find_all(g, ".//*[local-name()='text']"))
    },
    logical(1)
  )))
})

test_that("per-frame text is validated", {
  s <- anim_scenes()
  v <- list(vl_scene(3, 2) |> vl_draw(vl_text_grob("x", key = "k")))
  dir <- withr::local_tempdir()
  go <- function(...) {
    vl_render_animation(
      list(s$a, s$b),
      rep(1L, 3),
      c(0, 0.5, 1),
      dir,
      format = "frames",
      ...
    )
  }
  expect_error(go(text_variants = v), "both")
  expect_error(go(text_variants = v, text_frame = 1:2), "one entry per frame")
  expect_error(go(text_variants = v, text_frame = c(0L, 1L, 2L)), "0:1")
  expect_silent(go(text_variants = v, text_frame = c(0L, 1L, NA)))
})

test_that("animated SVG frame windows leave no gap between frames", {
  # 100 / 3 written to 6 decimals must round UP (33.333334%): rounded to
  # nearest, three windows add up to 99.999999% and a seek can land in the
  # sliver where no frame is visible.
  s <- anim_scenes()
  out <- animation_file(list(s$a, s$b), rep(1L, 3), c(0, 0.5, 1))
  css <- paste(readLines(out, warn = FALSE), collapse = "")
  pct <- as.numeric(sub(
    ".*visible\\}([0-9.]+)%\\{visibility:hidden.*",
    "\\1",
    css
  ))
  expect_gte(pct * 3, 100)
  expect_lt(pct * 3, 100 + 1e-5)
})

test_that("animation PNGs declare the keyframes' resolution in a pHYs chunk", {
  keys <- lapply(c(0.2, 0.8), function(x) {
    vl_scene(2, 1, dpi = 150, bg = "white") |>
      vl_draw(vl_circle_grob(x = x, r = 0.2))
  })
  apng <- animation_file(keys, c(1L, 1L), c(0, 1), "apng", ext = "png")
  expect_identical(png_phys(apng), c(5906, 5906, 1))
  dir <- withr::local_tempdir()
  vl_render_animation(keys, c(1L, 1L), c(0, 1), dir, format = "frames")
  for (f in list.files(dir, full.names = TRUE)) {
    expect_identical(png_phys(f), c(5906, 5906, 1))
  }
  out <- withr::local_tempfile(fileext = ".png")
  vl_render_frame(keys, 1L, 0.5, out)
  expect_identical(png_phys(out), c(5906, 5906, 1))
})

test_that("animation threads follow R CMD check's core limit and options(mc.cores)", {
  withr::local_options(vellum.threads = NULL, mc.cores = 3L)
  withr::with_envvar(c("_R_CHECK_LIMIT_CORES_" = "TRUE"), {
    expect_identical(.render_threads(), 2L)
  })
  withr::with_envvar(c("_R_CHECK_LIMIT_CORES_" = ""), {
    expect_identical(.render_threads(), 3L)
  })
})

test_that("options(vellum.threads) sets the animation thread count", {
  for (bad in list(0, 1.5, "2", c(1, 2), NA, Inf, -Inf, NaN)) {
    withr::with_options(list(vellum.threads = bad), {
      expect_error(.render_threads(), "vellum.threads")
    })
  }
  # The option wins over R CMD check's limit of 2 (up to the machine's cores).
  n <- parallel::detectCores()
  skip_if(is.na(n) || n < 3L, "fewer than 3 cores")
  withr::local_options(vellum.threads = 3)
  withr::with_envvar(c("_R_CHECK_LIMIT_CORES_" = "TRUE"), {
    expect_identical(.render_threads(), 3L)
  })
})

test_that("options(vellum.threads) is capped at the machine's cores", {
  withr::local_options(vellum.threads = 1e5)
  n <- parallel::detectCores()
  skip_if(is.na(n), "core count unknown")
  expect_identical(.render_threads(), as.integer(n))
})

test_that("animation frames do not depend on the thread count", {
  keys <- anim_keys()
  frames <- function(n) {
    withr::local_options(vellum.threads = n)
    dir <- withr::local_tempdir()
    vl_render_animation(
      keys,
      rep(1:2, each = 5),
      rep(seq(0, 0.8, length.out = 5), 2),
      dir,
      format = "frames"
    )
    unname(tools::md5sum(sort(list.files(dir, full.names = TRUE))))
  }
  expect_identical(frames(1), frames(3))
})

# A dense line, so `options(vellum.simplify)` visibly changes the pixels, and
# dense text, so `options(vellum.glyph_bitmap)` does.
option_keyframes <- function() {
  n <- 6000
  t <- seq(0, 1, length.out = n)
  mk <- function(shift) {
    vl_scene(3, 2, dpi = 72, bg = "white") |>
      vl_draw(vl_lines_grob(
        t,
        0.5 + 0.3 * sin(300 * t) + shift,
        gp = vl_gpar(col = "black")
      )) |>
      vl_draw(vl_text_grob(
        rep("vellum", 400),
        x = rep(seq(0.05, 0.95, length.out = 20), 20),
        y = rep(seq(0.05, 0.95, length.out = 20), each = 20),
        gp = vl_gpar(fontsize = 7)
      ))
  }
  list(mk(0), mk(0.05))
}

animation_frame_md5 <- function(keys, nframes = 4L) {
  dir <- withr::local_tempdir()
  vl_render_animation(
    keys,
    rep(1L, nframes),
    rep(0.5, nframes),
    dir,
    format = "frames"
  )
  unname(tools::md5sum(sort(list.files(dir, full.names = TRUE))))
}

single_frame_md5 <- function(keys) {
  out <- withr::local_tempfile(fileext = ".png")
  vl_render_frame(keys, 1L, 0.5, out)
  unname(tools::md5sum(out))
}

test_that("animation frames are drawn with options(vellum.simplify)", {
  keys <- option_keyframes()
  for (tol in c(0, 3)) {
    withr::with_options(list(vellum.simplify = tol), {
      frames <- animation_frame_md5(keys)
      expect_identical(frames, rep(single_frame_md5(keys), length(frames)))
    })
  }
  exact <- withr::with_options(
    list(vellum.simplify = 0),
    single_frame_md5(keys)
  )
  coarse <- withr::with_options(
    list(vellum.simplify = 3),
    single_frame_md5(keys)
  )
  expect_false(identical(exact, coarse))
})

test_that("animation frames are drawn with options(vellum.glyph_bitmap)", {
  keys <- option_keyframes()
  for (mode in c("on", "off")) {
    withr::with_options(list(vellum.glyph_bitmap = mode), {
      frames <- animation_frame_md5(keys)
      expect_identical(frames, rep(single_frame_md5(keys), length(frames)))
    })
  }
})

test_that("a scene's pixel size is computed as the backend computes it", {
  for (w in c(1, 1.005, 2.5, 3.333, 0.001)) {
    for (dpi in c(30, 72, 96.5, 300)) {
      s <- vl_scene(w, vl_unit(2.5, "cm"), dpi = dpi)
      expect_identical(
        as.integer(.scene_px_dim(s)),
        .scene_to_backend(s)$dim()
      )
    }
  }
})

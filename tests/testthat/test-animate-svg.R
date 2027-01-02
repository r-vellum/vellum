# Animated SVG output: one group per frame, staggered so one frame shows at a
# time.

keyframes <- function(n = 3) {
  lapply(seq(0.12, 0.34, length.out = n), function(r) {
    white_scene(3, 2, dpi = 96) |>
      vl_draw(vl_circle_grob(
        r = r,
        gp = vl_gpar(fill = "tomato", col = "grey20")
      ))
  })
}
# Keyframes whose content sits inside a clip, so each frame emits a <clipPath>
# into <defs> -- the ids that have to stay distinct across frames.
clipped_keyframes <- function(n = 3) {
  lapply(seq(0.12, 0.34, length.out = n), function(r) {
    white_scene(3, 2, dpi = 96) |>
      vl_push(vl_viewport(width = 0.8, height = 0.8, clip = TRUE)) |>
      vl_draw(vl_circle_grob(
        r = r,
        gp = vl_gpar(fill = "tomato", col = "grey20")
      ))
  })
}
schedule <- function(k = 3, per = 8) {
  list(
    seg = rep(seq_len(k - 1), each = per),
    frac = rep(seq(0, 1, length.out = per), k - 1)
  )
}

# --- animated SVG -------------------------------------------------------------

# A frame group: its class is `<document prefix>-vf` (plus `-vs` on the frame
# held under reduced motion), namespaced so two animations can share a page.
frame_xpath <- "//*[contains(concat(@class, ' '), '-vf ')]"

test_that("animated SVG emits one group per frame", {
  sc <- schedule()
  f <- animation_file(keyframes(), sc$seg, sc$frac, fps = 24)
  txt <- paste(readLines(f, warn = FALSE), collapse = "")
  expect_equal(
    lengths(regmatches(txt, gregexpr('class="[^"]*-vf[" ]', txt))),
    length(sc$seg)
  )
})

test_that("the animated SVG is well-formed XML with the right page box", {
  skip_if_not_installed("xml2")
  sc <- schedule()
  f <- animation_file(keyframes(), sc$seg, sc$frac, fps = 24)
  x <- xml2::read_xml(f)
  expect_equal(xml2::xml_name(x), "svg")
  expect_equal(xml2::xml_attr(x, "viewBox"), "0 0 288 192") # 3x2in at 96dpi
  expect_length(xml2::xml_find_all(x, frame_xpath), length(sc$seg))
})

test_that("frames are staggered so exactly one is visible at a time", {
  skip_if_not_installed("xml2")
  sc <- schedule(per = 5)
  f <- animation_file(keyframes(), sc$seg, sc$frac, fps = 10)
  x <- xml2::read_xml(f)
  styles <- xml2::xml_attr(xml2::xml_find_all(x, frame_xpath), "style")
  delays <- as.numeric(sub(".*animation-delay:(-?[0-9.]+)s.*", "\\1", styles))
  n <- length(delays)
  # One cycle is n/fps seconds and the delays step evenly through it, negatively.
  expect_equal(delays[1], 0)
  expect_equal(min(delays), -(n - 1) / 10, tolerance = 1e-6)
  # A negative delay of -d starts the frame d seconds into the cycle, so the
  # frame reaches its visible window (the start of a cycle) at dur - d. Frames
  # must come up in source order: an offset of -i*dur/n rather than -(n-i)*dur/n
  # plays the animation backwards.
  dur <- n / 10
  onset <- ifelse(delays == 0, 0, dur + delays)
  expect_equal(onset, (seq_len(n) - 1) / 10, tolerance = 1e-6)
})

test_that("per-frame defs ids are unique across the document", {
  skip_if_not_installed("xml2")
  # Each frame is rendered independently, so its id counters restart at zero.
  # Sharing one id across frames makes every url(#...) resolve to the first
  # frame's def -- and that one lives inside a visibility:hidden group, where a
  # <clipPath> child contributes no geometry, so the clip empties and the
  # clipped content vanishes for all but one frame of the cycle.
  sc <- schedule(per = 4)
  f <- animation_file(clipped_keyframes(), sc$seg, sc$frac, fps = 12)
  x <- xml2::read_xml(f)
  ids <- xml2::xml_attr(xml2::xml_find_all(x, "//*[@id]"), "id")
  expect_gt(length(ids), 0)
  expect_equal(anyDuplicated(ids), 0L)
})

test_that("every frame's clip references resolve to one shared, visible def", {
  skip_if_not_installed("xml2")
  sc <- schedule(per = 4)
  f <- animation_file(clipped_keyframes(), sc$seg, sc$frac, fps = 12)
  x <- xml2::read_xml(f)
  # The definitions live in one document-level <defs>, outside the frames'
  # visibility:hidden groups (a hidden <clipPath> clips everything away), and
  # identical ones are written once rather than per frame.
  frames <- xml2::xml_find_all(x, frame_xpath)
  expect_length(xml2::xml_find_all(x, "//*[local-name()='defs']"), 1L)
  for (fr in frames) {
    expect_length(xml2::xml_find_all(fr, ".//*[local-name()='defs']"), 0L)
  }
  defs <- xml2::xml_find_first(x, "/*/*[local-name()='defs']")
  defined <- xml2::xml_attr(xml2::xml_find_all(defs, ".//*[@id]"), "id")
  refs <- character()
  for (fr in frames) {
    r <- xml2::xml_attr(xml2::xml_find_all(fr, ".//*[@clip-path]"), "clip-path")
    refs <- c(refs, unique(sub("^url\\(#(.*)\\)$", "\\1", r)))
  }
  expect_gt(length(refs), 0)
  expect_true(all(refs %in% defined))
  expect_lt(length(defined), length(frames))
})

test_that("glyph outlines of rich labels are defined once for all frames", {
  skip_if_not_installed("xml2")
  # A vl_tex() label is always written as glyph outlines. Every frame draws the
  # same glyphs, which the document defines once and each frame <use>s.
  kf <- lapply(c(0.3, 0.7), function(x) {
    white_scene(3, 2, dpi = 96) |>
      vl_draw(vl_text_grob(vl_tex("a^2 + b^2"), x = x, y = 0.5))
  })
  sc <- schedule(k = 2, per = 4)
  f <- animation_file(kf, sc$seg, sc$frac, fps = 12)
  x <- xml2::read_xml(f)
  defs <- xml2::xml_find_first(x, "/*/*[local-name()='defs']")
  glyphs <- xml2::xml_find_all(defs, "./*[local-name()='path']")
  frames <- xml2::xml_find_all(x, frame_xpath)
  per_frame <- length(xml2::xml_find_all(
    frames[[1]],
    ".//*[local-name()='use']"
  ))
  expect_gt(per_frame, 0)
  expect_lte(length(glyphs), per_frame)
  refs <- sub(
    "^#",
    "",
    xml2::xml_attr(xml2::xml_find_all(x, "//*[local-name()='use']"), "href")
  )
  expect_true(all(refs %in% xml2::xml_attr(glyphs, "id")))
})

test_that("the animation carries accessibility text once, not per frame", {
  skip_if_not_installed("xml2")
  sc <- schedule()
  kf <- lapply(
    keyframes(),
    vl_describe,
    title = "Growing circle",
    desc = "A circle that grows and shrinks."
  )
  f <- animation_file(kf, sc$seg, sc$frac, fps = 24)
  x <- xml2::read_xml(f)
  # Exactly one title/desc, at the document level -- repeating them per frame
  # would have a screen reader announce the figure once for every frame.
  expect_length(xml2::xml_find_all(x, "//*[local-name()='title']"), 1L)
  expect_length(xml2::xml_find_all(x, "//*[local-name()='desc']"), 1L)
})

test_that("reduced motion is honoured", {
  sc <- schedule()
  f <- animation_file(keyframes(), sc$seg, sc$frac, fps = 24)
  txt <- paste(readLines(f, warn = FALSE), collapse = "")
  expect_true(grepl("prefers-reduced-motion", txt, fixed = TRUE))
})

test_that("frame content actually differs between frames", {
  # Guards the whole thing against emitting the same frame N times.
  skip_if_not_installed("xml2")
  sc <- schedule(per = 6)
  f <- animation_file(keyframes(), sc$seg, sc$frac, fps = 12)
  x <- xml2::read_xml(f)
  bodies <- vapply(
    xml2::xml_find_all(x, frame_xpath),
    as.character,
    character(1)
  )
  expect_gt(length(unique(bodies)), length(bodies) / 2)
})

test_that("an unknown animation format is rejected", {
  sc <- schedule()
  expect_error(
    vl_render_animation(
      keyframes(),
      sc$seg,
      sc$frac,
      tempfile(),
      format = "webm"
    ),
    "must be one of"
  )
})

test_that("vl_render_animation writes the GIF and APNG formats", {
  sc <- schedule()
  for (fmt in c("gif", "apng")) {
    f <- animation_file(keyframes(), sc$seg, sc$frac, fmt, fps = 24)
    expect_gt(file.size(f), 100)
  }
})

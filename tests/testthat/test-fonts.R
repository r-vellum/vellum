# --- font pinning -------------------------------------------------------------

test_that("scene_fonts reports the faces text actually resolved to", {
  s <- vl_scene(4, 2, dpi = 96) |>
    draw(text_grob("hello", gp = vl_gpar(fontfamily = "serif")))
  f <- scene_fonts(s)
  expect_gte(nrow(f), 1L)
  expect_true(all(c("path", "index", "glyphs", "file", "exists") %in% names(f)))
  expect_true(all(f$exists))
  # One glyph per character for "hello" in any Latin font -- but a font with an
  # "ll" ligature would shape it to four, so assert the range rather than the
  # exact count.
  expect_true(sum(f$glyphs) %in% 4:5)
})

test_that("a scene with no text has no fonts", {
  expect_equal(
    nrow(scene_fonts(vl_scene(2, 1) |> draw(points_grob(0.5, 0.5)))),
    0L
  )
})

test_that("two families resolve to two faces", {
  s <- vl_scene(4, 2, dpi = 96) |>
    draw(text_grob("a", x = 0.3, gp = vl_gpar(fontfamily = "serif"))) |>
    draw(text_grob("b", x = 0.7, gp = vl_gpar(fontfamily = "mono")))
  expect_gte(nrow(scene_fonts(s)), 2L)
})

test_that("a pin matches its own scene and detects a change", {
  serif <- vl_scene(4, 2, dpi = 96) |>
    draw(text_grob("hello", gp = vl_gpar(fontfamily = "serif")))
  mono <- vl_scene(4, 2, dpi = 96) |>
    draw(text_grob("hello", gp = vl_gpar(fontfamily = "mono")))
  pin <- font_pin(serif)
  expect_equal(nrow(font_check(serif, pin)), 0L)

  diff <- suppressWarnings(font_check(mono, pin))
  expect_gt(nrow(diff), 0L)
  expect_true(all(diff$status %in% c("changed", "missing", "new")))
  expect_true("new" %in% diff$status)
})

test_that("font_check honours on_mismatch", {
  serif <- vl_scene(4, 2, dpi = 96) |>
    draw(text_grob("hello", gp = vl_gpar(fontfamily = "serif")))
  mono <- vl_scene(4, 2, dpi = 96) |>
    draw(text_grob("hello", gp = vl_gpar(fontfamily = "mono")))
  pin <- font_pin(serif)
  expect_warning(font_check(mono, pin), "do not match")
  expect_error(font_check(mono, pin, on_mismatch = "error"), "do not match")
  expect_silent(font_check(mono, pin, on_mismatch = "ignore"))
  # A matching scene never warns, whatever the setting.
  expect_silent(font_check(serif, pin, on_mismatch = "error"))
})

test_that("the pin is insensitive to how much text was set", {
  # The same face used for more glyphs is the same font. A pin that fired on
  # every label change would be ignored within a week.
  short <- vl_scene(4, 2, dpi = 96) |> draw(text_grob("a"))
  long <- vl_scene(4, 2, dpi = 96) |> draw(text_grob("a much longer label"))
  expect_equal(nrow(font_check(long, font_pin(short))), 0L)
})

test_that("font_pin rejects a non-pin and prints legibly", {
  s <- vl_scene(4, 2, dpi = 96) |> draw(text_grob("hi"))
  expect_error(font_check(s, list()), "font_pin")
  # cli writes through the condition system, not stdout, so this is a message.
  expect_message(print(font_pin(s)), "font face")
})

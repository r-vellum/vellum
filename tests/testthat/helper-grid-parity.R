# Grid parity: draw a grid grob or a ggplot on one of R's raster devices, and
# the same input through `as_vellum()`, then compare where the ink lands.
# `as_vellum()` promises grid's picture, so a viewport it does not clip, a
# marker it sizes differently or a grob it drops shows up as a mask mismatch.
#
# The reference device is `png(type = "cairo")`, which antialiases like
# vellum. Keep text out of parity cases: the font rasterisers differ, so
# glyph ink never lines up pixel for pixel.

# An RGB array (height x width x 3, 0-255) of `x` drawn by grid itself.
grid_reference <- function(x, width, height, dpi) {
  skip_if_not_installed("png")
  f <- withr::local_tempfile(fileext = ".png")
  wpx <- round(width * dpi)
  hpx <- round(height * dpi)
  skip_if_not(isTRUE(capabilities("cairo")), "no cairo PNG device")
  grDevices::png(f, wpx, hpx, res = dpi, type = "cairo", bg = "white")
  dev <- grDevices::dev.cur()
  tryCatch(
    {
      grid::grid.newpage()
      if (inherits(x, "ggplot")) {
        print(x, newpage = FALSE)
      } else {
        grid::grid.draw(x)
      }
    },
    finally = grDevices::dev.off(dev)
  )
  a <- png::readPNG(f)
  if (dim(a)[3] == 4L) {
    return(parity_over_white(a))
  }
  round(a[,, 1:3] * 255)
}

# `parity_compare()` of grid's own rendering of `x` against `as_vellum(x)`.
grid_parity <- function(x, width = 2, height = 2, dpi = 72) {
  parity_compare(
    grid_reference(x, width, height, dpi),
    parity_png(as_vellum(x, width, height, dpi))
  )
}

# Assert that `as_vellum(x)` puts ink where grid does, in the same colours.
expect_grid_parity <- function(
  x,
  width = 2,
  height = 2,
  dpi = 72,
  mismatch = 0.03,
  colour = 20,
  label = "grob"
) {
  cmp <- grid_parity(x, width, height, dpi)
  expect(cmp$ink > 0, sprintf("%s: neither rendering has ink", label))
  expect(
    cmp$mismatch <= mismatch,
    sprintf(
      "%s: as_vellum() ink differs from grid's on %.2f%% of inked pixels (limit %.2f%%)",
      label,
      100 * cmp$mismatch,
      100 * mismatch
    )
  )
  expect(
    cmp$colour <= colour,
    sprintf(
      "%s: as_vellum() colour differs from grid's by %.1f/255 on shared ink (limit %g)",
      label,
      cmp$colour,
      colour
    )
  )
  invisible(cmp)
}

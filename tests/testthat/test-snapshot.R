# Visual snapshots. The Rust raster backend is deterministic, so a
# byte-stable PNG catches any change in drawing. We snapshot only *shape* scenes
# (no text) so they don't depend on system fonts; text fidelity is covered by the
# geometry check below and in test-text.R. Skipped on CRAN/CI since pixel-exact
# PNG bytes aren't guaranteed across platforms/zlib — review locally with
# testthat::snapshot_review().
#
# Each test announces its files before it skips. Otherwise testthat treats the
# files of a skipped test as unused and deletes them, e.g. when the suite runs
# with testthat::test_dir() against an installed build. Use devtools::test().

snap <- function(scene, name) {
  path <- file.path(tempdir(), name)
  vl_render(scene, path)
  expect_snapshot_file(path, name)
}

announce_snaps <- function(names) {
  for (name in names) {
    announce_snapshot_file(name = name)
  }
}

test_that("shape rendering is byte-stable", {
  announce_snaps(c(
    "markers.png",
    "gradients.png",
    "gradients-oklab.png",
    "pattern.png",
    "mask.png",
    "clip-polygon.png",
    "curves-arrows.png"
  ))
  skip_on_cran()

  snap(
    white_scene(2.7, 1.2, dpi = 90) |>
      vl_draw(vl_points_grob(
        vl_unit(c(1:8) / 9, "npc"),
        vl_unit(0.5, "npc"),
        size = vl_unit(4, "mm"),
        shape = c(
          "circle",
          "square",
          "triangle",
          "diamond",
          "plus",
          "cross",
          "triangle_down",
          "star"
        ),
        gp = vl_gpar(fill = "steelblue", col = "navy", lwd = 2)
      )),
    "markers.png"
  )

  snap(
    white_scene(2, 2, dpi = 90) |>
      vl_draw(vl_rect_grob(
        width = 0.9,
        height = 0.45,
        gp = vl_gpar(col = NA, fill = vl_linear_gradient(c("black", "white")))
      )) |>
      vl_draw(vl_circle_grob(
        y = 0.25,
        r = 0.18,
        gp = vl_gpar(col = NA, fill = vl_radial_gradient(c("red", "yellow")))
      )),
    "gradients.png"
  )

  # Oklab-interpolated gradients (perceptual): a blue->yellow linear ramp with no
  # muddy grey dead-zone, and a red->green radial that stays vivid through the middle.
  snap(
    white_scene(2, 2, dpi = 90) |>
      vl_draw(vl_rect_grob(
        width = 0.9,
        height = 0.45,
        gp = vl_gpar(
          col = NA,
          fill = vl_linear_gradient(
            c("blue", "yellow"),
            interpolation = "oklab"
          )
        )
      )) |>
      vl_draw(vl_circle_grob(
        y = 0.25,
        r = 0.18,
        gp = vl_gpar(
          col = NA,
          fill = vl_radial_gradient(c("red", "green"), interpolation = "oklab")
        )
      )),
    "gradients-oklab.png"
  )

  tile <- list(
    vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)),
    vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "white", col = NA))
  )
  snap(
    white_scene(2, 2, dpi = 90) |>
      vl_draw(vl_rect_grob(
        gp = vl_gpar(
          col = NA,
          fill = vl_pattern(tile, width = 0.25, height = 0.25)
        )
      )),
    "pattern.png"
  )

  snap(
    vl_scene(2, 2, dpi = 90, bg = "black") |>
      vl_push(vl_viewport(
        mask = vl_as_mask(vl_circle_grob(
          r = 0.4,
          gp = vl_gpar(fill = "white", col = NA)
        ))
      )) |>
      vl_draw(vl_rect_grob(gp = vl_gpar(fill = "orange", col = NA))) |>
      vl_pop(),
    "mask.png"
  )

  tri <- vl_polygon_grob(c(0.5, 0.1, 0.9), c(0.9, 0.1, 0.1))
  snap(
    white_scene(2, 2, dpi = 90) |>
      vl_push(vl_viewport(clip = tri)) |>
      vl_draw(vl_circle_grob(r = 0.9, gp = vl_gpar(fill = "blue", col = NA))) |>
      vl_pop(),
    "clip-polygon.png"
  )

  snap(
    white_scene(3, 2, dpi = 90) |>
      vl_draw(vl_bezier_grob(
        c(0.1, 0.3, 0.6, 0.9),
        c(0.2, 0.9, 0.1, 0.8),
        gp = vl_gpar(col = "darkgreen", lwd = 3)
      )) |>
      vl_draw(vl_spline_grob(
        c(0.1, 0.4, 0.7, 0.9),
        c(0.3, 0.6, 0.3, 0.6),
        gp = vl_gpar(col = "purple", lwd = 3)
      )) |>
      vl_draw(vl_lines_grob(
        c(0.1, 0.9),
        c(0.95, 0.95),
        arrow = vl_arrow(type = "closed"),
        gp = vl_gpar(col = "red", lwd = 2)
      )),
    "curves-arrows.png"
  )
})

test_that("stroke outlines are byte-stable", {
  announce_snaps(c("stroke-outline.png", "stroke-taper.png"))
  skip_on_cran()

  # The baseline for the plain (constant-width) expansion is the byte-identity
  # gate for `vl_stroke_to_path()`: it was accepted before variable width existed,
  # so it fails if the no-profile path ever shifts.
  zig <- vl_lines_grob(
    c(0.08, 0.3, 0.52, 0.74, 0.94),
    c(0.30, 0.78, 0.28, 0.76, 0.34),
    gp = vl_gpar(col = "steelblue", lwd = 16)
  )
  fill <- vl_gpar(fill = "steelblue", col = NA)

  snap(
    white_scene(3, 1.4, dpi = 90) |>
      vl_draw(S7::set_props(
        vl_stroke_to_path(zig, width = 3, height = 1.4),
        gp = fill
      )),
    "stroke-outline.png"
  )

  snap(
    white_scene(3, 1.4, dpi = 90) |>
      vl_draw(S7::set_props(
        vl_stroke_to_path(
          zig,
          width = 3,
          height = 1.4,
          lwd_profile = c(0.15, 1, 0.15)
        ),
        gp = fill
      )),
    "stroke-taper.png"
  )
})

test_that("drawn text width matches the shaped (textshaping) width", {
  # Determinism check for text that doesn't depend on exact glyph pixels: the
  # rendered ink's horizontal extent should match the shaped advance width.
  fs <- 40
  label <- "Width"
  s <- white_scene(3, 1) |>
    vl_draw(vl_text_grob(
      label,
      x = 0.5,
      y = 0.5,
      just = "centre",
      gp = vl_gpar(fontsize = fs, col = "black")
    ))
  red <- vl_scene_raster(s)[1, , ]
  inked <- which(apply(red, 1, min) < 128) # x columns with ink
  drawn_w <- diff(range(inked)) # px
  shaped_w <- vl_strwidth(label, fontsize = fs, units = "in") * 100 # px at 100 dpi
  # ink extent ignores side bearings, so allow a few px slack
  expect_lt(abs(drawn_w - shaped_w), 8)
})

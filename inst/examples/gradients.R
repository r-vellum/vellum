# A worked vellum example: gradient fills (F1).
#
# Linear and radial gradients used as `vl_gpar(fill = ...)`. Gradient geometry is
# given in the named units and resolved against the enclosing viewport, so it
# transforms with the grob. Renders identically to PNG, SVG, and PDF — pass an
# output path with the extension you want.
#
# Run with:  Rscript inst/examples/gradients.R  [output.png|.svg|.pdf]

library(vellum)

s <- vl_scene(width = 7, height = 4, dpi = 150, bg = "white") |>
  # Sky: vertical linear gradient across the whole page.
  vl_draw(vl_rect_grob(
    gp = vl_gpar(
      col = NA,
      fill = vl_linear_gradient(
        c("#0b1e3b", "#4a76b8", "#cce0f5"),
        x1 = 0.5,
        y1 = 1,
        x2 = 0.5,
        y2 = 0
      )
    )
  )) |>
  # Sun: radial gradient, opaque yellow core fading out.
  vl_draw(vl_circle_grob(
    x = 0.78,
    y = 0.72,
    r = 0.16,
    gp = vl_gpar(
      col = NA,
      fill = vl_radial_gradient(
        c("#fff6b0", "#ffd23f", "#ffd23f00"),
        cx = 0.78,
        cy = 0.72,
        r = 0.16
      )
    )
  )) |>
  # Moon: a *focal* radial gradient — the highlight (fx/fy) sits up and to the
  # left of the disc's centre, so it reads as a sphere lit from that direction
  # rather than a flat, centred glow.
  vl_draw(vl_circle_grob(
    x = 0.20,
    y = 0.82,
    r = 0.07,
    gp = vl_gpar(
      col = NA,
      fill = vl_radial_gradient(
        c("#fdfdff", "#9aa8c4"),
        cx = 0.20,
        cy = 0.82,
        r = 0.07,
        fx = 0.17,
        fy = 0.85
      )
    )
  )) |>
  # Three "buildings": left-to-right gradients, reflected to look lit.
  vl_draw(vl_rect_grob(
    x = 0.20,
    y = 0.28,
    width = 0.12,
    height = 0.46,
    gp = vl_gpar(
      col = NA,
      fill = vl_linear_gradient(
        c("#10202a", "#3d5a6c"),
        extend = "reflect",
        x1 = 0.14,
        y1 = 0.5,
        x2 = 0.26,
        y2 = 0.5
      )
    )
  )) |>
  vl_draw(vl_rect_grob(
    x = 0.36,
    y = 0.36,
    width = 0.12,
    height = 0.62,
    gp = vl_gpar(
      col = NA,
      fill = vl_linear_gradient(
        c("#102a22", "#3d6c58"),
        extend = "reflect",
        x1 = 0.30,
        y1 = 0.5,
        x2 = 0.42,
        y2 = 0.5
      )
    )
  )) |>
  vl_draw(vl_rect_grob(
    x = 0.52,
    y = 0.24,
    width = 0.12,
    height = 0.38,
    gp = vl_gpar(
      col = NA,
      fill = vl_linear_gradient(
        c("#2a1020", "#6c3d58"),
        extend = "reflect",
        x1 = 0.46,
        y1 = 0.5,
        x2 = 0.58,
        y2 = 0.5
      )
    )
  )) |>
  vl_draw(vl_text_grob(
    "vellum gradients",
    x = 0.5,
    y = 0.06,
    gp = vl_gpar(col = "white", fontface = "bold", fontsize = 16)
  ))

args <- commandArgs(trailingOnly = TRUE)
out <- if (length(args) >= 1) {
  args[[1]]
} else {
  file.path(tempdir(), "vellum-gradients.png")
}
vl_render(s, out)
message("wrote ", out)

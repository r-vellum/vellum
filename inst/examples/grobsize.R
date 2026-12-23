# A worked vellum example: grobwidth / grobheight (grob sizing).
#
# Size a layout to its content: the left gutter is exactly as wide as the widest
# axis label, and the title row exactly as tall as the title — via vl_grob_width() /
# vl_grob_height() units, which measure a grob's drawn extent (eagerly, in mm).
#
# Run with:  Rscript inst/examples/grobsize.R  [output.png|.svg|.pdf]

library(vellum)

title <- vl_text_grob(
  "Sized to content",
  gp = vl_gpar(fontface = "bold", fontsize = 18)
)
ylab <- vl_text_grob("temperature (°C)", gp = vl_gpar(fontsize = 13))

# Columns: [y-label gutter | panel]; rows: [title | panel]. The gutter/title
# tracks are sized to the label/title; the panel takes the rest ("null").
s <- vl_scene(width = 6, height = 4, dpi = 150, bg = "white") |>
  vl_push(vl_viewport(
    layout = vl_grid_layout(
      widths = c(vl_grob_height(ylab), vl_unit(1, "null")), # rotated label -> its height is the gutter width
      heights = c(vl_grob_height(title, mult = 1.8), vl_unit(1, "null"))
    )
  ))

# Panel (row 2, col 2)
s <- s |>
  vl_push(vl_viewport(
    row = 2,
    col = 2,
    xscale = c(0, 10),
    yscale = c(0, 30)
  )) |>
  vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey97", col = "grey60"))) |>
  vl_draw(vl_lines_grob(
    vl_unit(0:10, "native"),
    vl_unit(15 + 10 * sin(seq(0, 6, length.out = 11)), "native"),
    gp = vl_gpar(col = "steelblue", lwd = 2)
  )) |>
  vl_pop() |>
  # Rotated y-label in the left gutter (row 2, col 1)
  vl_push(vl_viewport(row = 2, col = 1)) |>
  vl_draw(vl_text_grob(
    "temperature (°C)",
    rot = 90,
    gp = vl_gpar(fontsize = 13)
  )) |>
  vl_pop() |>
  # Title in the top row spanning both columns
  vl_push(vl_viewport(row = 1, col = 1, colspan = 2)) |>
  vl_draw(title) |>
  vl_pop() |>
  vl_pop()

args <- commandArgs(trailingOnly = TRUE)
out <- if (length(args) >= 1) {
  args[[1]]
} else {
  file.path(tempdir(), "vellum-grobsize.png")
}
vl_render(s, out)
message("wrote ", out)

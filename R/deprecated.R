#' Deprecated functions
#'
#' Every exported vellum function now starts with `vl_`, so that vellum's
#' names do not mask those of other packages (`spread()` from tidyr,
#' `render()` from rmarkdown) and follow one rule. The old names still work
#' for one release: each takes the same arguments as its replacement,
#' forwards them unchanged and signals a soft deprecation.
#'
#' | Old name | New name |
#' |---|---|
#' | `as_dml()` | [vl_as_dml()] |
#' | `as_mask()` | [vl_as_mask()] |
#' | `as_scene_spec()` | [vl_as_scene_spec()] |
#' | `bezier_grob()` | [vl_bezier_grob()] |
#' | `circle_grob()` | [vl_circle_grob()] |
#' | `contour_grob()` | [vl_contour_grob()] |
#' | `datashade()` | [vl_datashade()] |
#' | `datashade_lines()` | [vl_datashade_lines()] |
#' | `datashade_segments()` | [vl_datashade_segments()] |
#' | `describe()` | [vl_describe()] |
#' | `display()` | [vl_display()] |
#' | `draw()` | [vl_draw()] |
#' | `dynspread()` | [vl_dynspread()] |
#' | `edit_node()` | [vl_edit_node()] |
#' | `element_geometry()` | [vl_element_geometry()] |
#' | `font_check()` | [vl_font_check()] |
#' | `font_pin()` | [vl_font_pin()] |
#' | `from_scene_spec()` | [vl_from_scene_spec()] |
#' | `get_node()` | [vl_get_node()] |
#' | `grid_layout()` | [vl_grid_layout()] |
#' | `grobheight()` | [vl_grob_height()] |
#' | `grobwidth()` | [vl_grob_width()] |
#' | `hexagon_grob()` | [vl_hexagon_grob()] |
#' | `hit_test()` | [vl_hit_test()] |
#' | `is_unit()` | [vl_is_unit()] |
#' | `linear_gradient()` | [vl_linear_gradient()] |
#' | `lines_grob()` | [vl_lines_grob()] |
#' | `loop_grob()` | [vl_loop_grob()] |
#' | `md()` | [vl_md()] |
#' | `new_text_grob()` | [new_vl_text_grob()] |
#' | `node_names()` | [vl_node_names()] |
#' | `path_grob()` | [vl_path_grob()] |
#' | `pdf_pages()` | [vl_pdf_pages()] |
#' | `plotmath()` | [vl_plotmath()] |
#' | `points_grob()` | [vl_points_grob()] |
#' | `polygon_grob()` | [vl_polygon_grob()] |
#' | `pop()` | [vl_pop()] |
#' | `pptx_pages()` | [vl_pptx_pages()] |
#' | `profile_render()` | [vl_profile_render()] |
#' | `push()` | [vl_push()] |
#' | `radial_gradient()` | [vl_radial_gradient()] |
#' | `raster_grob()` | [vl_raster_grob()] |
#' | `rect_grob()` | [vl_rect_grob()] |
#' | `render()` | [vl_render()] |
#' | `render_all()` | [vl_render_all()] |
#' | `render_grid()` | [vl_render_grid()] |
#' | `roundrect_grob()` | [vl_roundrect_grob()] |
#' | `scene_diff()` | [vl_scene_diff()] |
#' | `scene_display_list()` | [vl_scene_display_list()] |
#' | `scene_fonts()` | [vl_scene_fonts()] |
#' | `scene_hash()` | [vl_scene_hash()] |
#' | `scene_inset()` | [vl_scene_inset()] |
#' | `scene_model()` | [vl_scene_model()] |
#' | `scene_pdf()` | [vl_scene_pdf()] |
#' | `scene_png()` | [vl_scene_png()] |
#' | `scene_raster()` | [vl_scene_raster()] |
#' | `scene_read()` | [vl_scene_read()] |
#' | `scene_stats()` | [vl_scene_stats()] |
#' | `scene_svg()` | [vl_scene_svg()] |
#' | `scene_write()` | [vl_scene_write()] |
#' | `sector_grob()` | [vl_sector_grob()] |
#' | `segments_grob()` | [vl_segments_grob()] |
#' | `sketch()` | [vl_sketch()] |
#' | `spline_grob()` | [vl_spline_grob()] |
#' | `spread()` | [vl_spread()] |
#' | `stroke_to_path()` | [vl_stroke_to_path()] |
#' | `style()` | [vl_style()] |
#' | `svg_grob()` | [vl_svg_grob()] |
#' | `tex()` | [vl_tex()] |
#' | `text_grob()` | [vl_text_grob()] |
#' | `text_path_grob()` | [vl_text_path_grob()] |
#' | `why_size()` | [vl_why_size()] |
#'
#' @return What the replacement returns.
#' @name vellum-deprecated
#' @keywords internal
NULL

# Calls the replacement `new` with the deprecated alias's own call, so every
# argument reaches it exactly as written: unevaluated, still missing where it
# was missing, and evaluated once in the caller's environment.
.forward_deprecated <- function(new) {
  call <- sys.call(-1L)
  call[[1L]] <- call("::", as.name("vellum"), as.name(new))
  eval(call, parent.frame(2L))
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
as_dml <- function(x, text = c("native", "outline"), resize = TRUE) {
  lifecycle::deprecate_soft("0.24.0", "as_dml()", "vl_as_dml()")
  .forward_deprecated("vl_as_dml")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
as_mask <- function(grob, type = c("alpha", "luminance")) {
  lifecycle::deprecate_soft("0.24.0", "as_mask()", "vl_as_mask()")
  .forward_deprecated("vl_as_mask")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
as_scene_spec <- function(scene) {
  lifecycle::deprecate_soft("0.24.0", "as_scene_spec()", "vl_as_scene_spec()")
  .forward_deprecated("vl_as_scene_spec")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
bezier_grob <- function(
  x,
  y,
  n = 60,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "bezier_grob()", "vl_bezier_grob()")
  .forward_deprecated("vl_bezier_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
circle_grob <- function(
  x = 0.5,
  y = 0.5,
  r = 0.25,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "circle_grob()", "vl_circle_grob()")
  .forward_deprecated("vl_circle_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
contour_grob <- function(
  contours,
  close = TRUE,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "native"
) {
  lifecycle::deprecate_soft("0.24.0", "contour_grob()", "vl_contour_grob()")
  .forward_deprecated("vl_contour_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
datashade <- function(
  x,
  y,
  weight = NULL,
  width = 600L,
  height = 400L,
  xlim = NULL,
  ylim = NULL,
  category = NULL,
  colors = c("#deebf7", "#08306b"),
  how = c("eq_hist", "log", "cbrt", "linear"),
  span = NULL,
  clip = NULL,
  spread = NULL,
  interpolate = FALSE,
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL
) {
  lifecycle::deprecate_soft("0.24.0", "datashade()", "vl_datashade()")
  .forward_deprecated("vl_datashade")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
datashade_lines <- function(
  x,
  y,
  group = NULL,
  weight = NULL,
  width = 600L,
  height = 400L,
  xlim = NULL,
  ylim = NULL,
  colors = c("#deebf7", "#08306b"),
  how = c("eq_hist", "log", "cbrt", "linear"),
  span = NULL,
  clip = NULL,
  spread = NULL,
  interpolate = FALSE,
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL
) {
  lifecycle::deprecate_soft(
    "0.24.0",
    "datashade_lines()",
    "vl_datashade_lines()"
  )
  .forward_deprecated("vl_datashade_lines")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
datashade_segments <- function(
  x0,
  y0,
  x1,
  y1,
  weight = NULL,
  width = 600L,
  height = 400L,
  xlim = NULL,
  ylim = NULL,
  colors = c("#deebf7", "#08306b"),
  how = c("eq_hist", "log", "cbrt", "linear"),
  span = NULL,
  clip = NULL,
  spread = NULL,
  interpolate = FALSE,
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL
) {
  lifecycle::deprecate_soft(
    "0.24.0",
    "datashade_segments()",
    "vl_datashade_segments()"
  )
  .forward_deprecated("vl_datashade_segments")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
describe <- function(scene, title, desc, id_prefix) {
  lifecycle::deprecate_soft("0.24.0", "describe()", "vl_describe()")
  .forward_deprecated("vl_describe")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
display <- function(scene, ..., compile = NULL) {
  lifecycle::deprecate_soft("0.24.0", "display()", "vl_display()")
  .forward_deprecated("vl_display")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
draw <- function(scene, grob) {
  lifecycle::deprecate_soft("0.24.0", "draw()", "vl_draw()")
  .forward_deprecated("vl_draw")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
dynspread <- function(
  grob,
  max_px = 3L,
  threshold = 0.5,
  shape = c("circle", "square"),
  how = c("over", "add")
) {
  lifecycle::deprecate_soft("0.24.0", "dynspread()", "vl_dynspread()")
  .forward_deprecated("vl_dynspread")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
edit_node <- function(scene, name, ..., all = FALSE, default_units = "npc") {
  lifecycle::deprecate_soft("0.24.0", "edit_node()", "vl_edit_node()")
  .forward_deprecated("vl_edit_node")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
element_geometry <- function(scene) {
  lifecycle::deprecate_soft(
    "0.24.0",
    "element_geometry()",
    "vl_element_geometry()"
  )
  .forward_deprecated("vl_element_geometry")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
font_check <- function(scene, pin, on_mismatch = c("warn", "error", "ignore")) {
  lifecycle::deprecate_soft("0.24.0", "font_check()", "vl_font_check()")
  .forward_deprecated("vl_font_check")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
font_pin <- function(scene) {
  lifecycle::deprecate_soft("0.24.0", "font_pin()", "vl_font_pin()")
  .forward_deprecated("vl_font_pin")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
from_scene_spec <- function(spec) {
  lifecycle::deprecate_soft(
    "0.24.0",
    "from_scene_spec()",
    "vl_from_scene_spec()"
  )
  .forward_deprecated("vl_from_scene_spec")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
get_node <- function(scene, name) {
  lifecycle::deprecate_soft("0.24.0", "get_node()", "vl_get_node()")
  .forward_deprecated("vl_get_node")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
grid_layout <- function(
  widths = vl_unit(1, "null"),
  heights = vl_unit(1, "null"),
  respect = FALSE
) {
  lifecycle::deprecate_soft("0.24.0", "grid_layout()", "vl_grid_layout()")
  .forward_deprecated("vl_grid_layout")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
grobheight <- function(grob, mult = 1) {
  lifecycle::deprecate_soft("0.24.0", "grobheight()", "vl_grob_height()")
  .forward_deprecated("vl_grob_height")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
grobwidth <- function(grob, mult = 1) {
  lifecycle::deprecate_soft("0.24.0", "grobwidth()", "vl_grob_width()")
  .forward_deprecated("vl_grob_width")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
hexagon_grob <- function(
  x = 0.5,
  y = 0.5,
  size = vl_unit(2, "mm"),
  width = NULL,
  height = NULL,
  fill = NULL,
  orientation = c("flat", "pointy"),
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "hexagon_grob()", "vl_hexagon_grob()")
  .forward_deprecated("vl_hexagon_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
hit_test <- function(scene, x, y, units = c("npc", "px")) {
  lifecycle::deprecate_soft("0.24.0", "hit_test()", "vl_hit_test()")
  .forward_deprecated("vl_hit_test")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
is_unit <- function(x) {
  lifecycle::deprecate_soft("0.24.0", "is_unit()", "vl_is_unit()")
  .forward_deprecated("vl_is_unit")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
linear_gradient <- function(
  colours,
  stops = NULL,
  x1 = 0,
  y1 = 0,
  x2 = 1,
  y2 = 0,
  units = "npc",
  extend = "pad",
  interpolation = "srgb"
) {
  lifecycle::deprecate_soft(
    "0.24.0",
    "linear_gradient()",
    "vl_linear_gradient()"
  )
  .forward_deprecated("vl_linear_gradient")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
lines_grob <- function(
  x,
  y,
  arrow = NULL,
  start_cap = NULL,
  end_cap = NULL,
  offset = NULL,
  sketch = NULL,
  lwd_profile = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "lines_grob()", "vl_lines_grob()")
  .forward_deprecated("vl_lines_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
loop_grob <- function(
  x = 0.5,
  y = 0.5,
  size = vl_unit(4, "mm"),
  foot = vl_unit(0, "mm"),
  angle = 0,
  width = 1,
  arrow = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  col = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "loop_grob()", "vl_loop_grob()")
  .forward_deprecated("vl_loop_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
md <- function(text) {
  lifecycle::deprecate_soft("0.24.0", "md()", "vl_md()")
  .forward_deprecated("vl_md")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
new_text_grob <- function(
  label,
  x = 0.5,
  y = 0.5,
  just = "centre",
  rot = 0,
  gp = new_vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  width = NULL,
  height = NULL,
  align = "left",
  fit = FALSE,
  key = NULL,
  meta = NULL,
  col = NULL,
  alpha = NULL,
  fontsize = NULL,
  fontface = NULL,
  fontfamily = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "new_text_grob()", "new_vl_text_grob()")
  .forward_deprecated("new_vl_text_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
node_names <- function(scene) {
  lifecycle::deprecate_soft("0.24.0", "node_names()", "vl_node_names()")
  .forward_deprecated("vl_node_names")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
path_grob <- function(
  x,
  y,
  path_id = NULL,
  rule = c("winding", "evenodd"),
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "path_grob()", "vl_path_grob()")
  .forward_deprecated("vl_path_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
pdf_pages <- function(scenes, path = NULL) {
  lifecycle::deprecate_soft("0.24.0", "pdf_pages()", "vl_pdf_pages()")
  .forward_deprecated("vl_pdf_pages")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
plotmath <- function(text, display = FALSE) {
  lifecycle::deprecate_soft("0.24.0", "plotmath()", "vl_plotmath()")
  .forward_deprecated("vl_plotmath")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
points_grob <- function(
  x,
  y,
  size = vl_unit(2, "mm"),
  shape = "circle",
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "points_grob()", "vl_points_grob()")
  .forward_deprecated("vl_points_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
polygon_grob <- function(
  x,
  y,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "polygon_grob()", "vl_polygon_grob()")
  .forward_deprecated("vl_polygon_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
pop <- function(scene, n = 1) {
  lifecycle::deprecate_soft("0.24.0", "pop()", "vl_pop()")
  .forward_deprecated("vl_pop")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
pptx_pages <- function(
  scenes,
  path = NULL,
  text = c("native", "outline"),
  title = NULL
) {
  lifecycle::deprecate_soft("0.24.0", "pptx_pages()", "vl_pptx_pages()")
  .forward_deprecated("vl_pptx_pages")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
profile_render <- function(scene, reps = 3) {
  lifecycle::deprecate_soft("0.24.0", "profile_render()", "vl_profile_render()")
  .forward_deprecated("vl_profile_render")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
push <- function(scene, vp) {
  lifecycle::deprecate_soft("0.24.0", "push()", "vl_push()")
  .forward_deprecated("vl_push")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
radial_gradient <- function(
  colours,
  stops = NULL,
  cx = 0.5,
  cy = 0.5,
  r = 0.5,
  fx = cx,
  fy = cy,
  fr = 0,
  units = "npc",
  extend = "pad",
  interpolation = "srgb"
) {
  lifecycle::deprecate_soft(
    "0.24.0",
    "radial_gradient()",
    "vl_radial_gradient()"
  )
  .forward_deprecated("vl_radial_gradient")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
raster_grob <- function(
  image,
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  interpolate = TRUE,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "raster_grob()", "vl_raster_grob()")
  .forward_deprecated("vl_raster_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
rect_grob <- function(
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "rect_grob()", "vl_rect_grob()")
  .forward_deprecated("vl_rect_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
render <- function(
  scene,
  path,
  text = c("native", "outline"),
  debug = FALSE,
  scale = 1,
  cvd = "none"
) {
  lifecycle::deprecate_soft("0.24.0", "render()", "vl_render()")
  .forward_deprecated("vl_render")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
render_all <- function(scenes, paths, workers = NULL, ...) {
  lifecycle::deprecate_soft("0.24.0", "render_all()", "vl_render_all()")
  .forward_deprecated("vl_render_all")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
render_grid <- function(
  x,
  path,
  width = 7,
  height = 7,
  dpi = 96,
  bg = "white",
  text = c("native", "outline")
) {
  lifecycle::deprecate_soft("0.24.0", "render_grid()", "vl_render_grid()")
  .forward_deprecated("vl_render_grid")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
roundrect_grob <- function(
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  r = 0.1,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc",
  rot = 0
) {
  lifecycle::deprecate_soft("0.24.0", "roundrect_grob()", "vl_roundrect_grob()")
  .forward_deprecated("vl_roundrect_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_diff <- function(a, b, max_depth = 40L) {
  lifecycle::deprecate_soft("0.24.0", "scene_diff()", "vl_scene_diff()")
  .forward_deprecated("vl_scene_diff")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_display_list <- function(
  scene,
  what = "keyed",
  panels = NULL,
  version = 1L,
  keys = NULL,
  precision = "f32"
) {
  lifecycle::deprecate_soft(
    "0.24.0",
    "scene_display_list()",
    "vl_scene_display_list()"
  )
  .forward_deprecated("vl_scene_display_list")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_fonts <- function(scene) {
  lifecycle::deprecate_soft("0.24.0", "scene_fonts()", "vl_scene_fonts()")
  .forward_deprecated("vl_scene_fonts")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_hash <- function(scene) {
  lifecycle::deprecate_soft("0.24.0", "scene_hash()", "vl_scene_hash()")
  .forward_deprecated("vl_scene_hash")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_inset <- function(
  host,
  guest,
  x = 0.5,
  y = 0.5,
  width = 0.3,
  height = 0.3,
  name = NULL,
  fit = c("auto", "fill", "contain"),
  ...
) {
  lifecycle::deprecate_soft("0.24.0", "scene_inset()", "vl_scene_inset()")
  .forward_deprecated("vl_scene_inset")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_model <- function(scene, meta = c("records", "columns")) {
  lifecycle::deprecate_soft("0.24.0", "scene_model()", "vl_scene_model()")
  .forward_deprecated("vl_scene_model")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_pdf <- function(scene) {
  lifecycle::deprecate_soft("0.24.0", "scene_pdf()", "vl_scene_pdf()")
  .forward_deprecated("vl_scene_pdf")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_png <- function(
  scene,
  scale = 1,
  cvd = "none",
  layer = c(
    "all",
    "unkeyed",
    "keyed",
    "unkeyed_below",
    "unkeyed_above",
    "keyed_flagged"
  ),
  panels = NULL,
  run = NULL
) {
  lifecycle::deprecate_soft("0.24.0", "scene_png()", "vl_scene_png()")
  .forward_deprecated("vl_scene_png")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_raster <- function(scene, cvd = "none") {
  lifecycle::deprecate_soft("0.24.0", "scene_raster()", "vl_scene_raster()")
  .forward_deprecated("vl_scene_raster")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_read <- function(path) {
  lifecycle::deprecate_soft("0.24.0", "scene_read()", "vl_scene_read()")
  .forward_deprecated("vl_scene_read")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_stats <- function(scene) {
  lifecycle::deprecate_soft("0.24.0", "scene_stats()", "vl_scene_stats()")
  .forward_deprecated("vl_scene_stats")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_svg <- function(
  scene,
  text = c("native", "outline"),
  layer = c(
    "all",
    "unkeyed",
    "keyed",
    "unkeyed_below",
    "unkeyed_above",
    "keyed_flagged"
  ),
  panels = NULL,
  run = NULL
) {
  lifecycle::deprecate_soft("0.24.0", "scene_svg()", "vl_scene_svg()")
  .forward_deprecated("vl_scene_svg")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_write <- function(scene, path) {
  lifecycle::deprecate_soft("0.24.0", "scene_write()", "vl_scene_write()")
  .forward_deprecated("vl_scene_write")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
sector_grob <- function(
  x = 0.5,
  y = 0.5,
  r0 = 0,
  r1 = 0.5,
  theta0 = 0,
  theta1 = 2 * pi,
  fill = NULL,
  arrow = NULL,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "sector_grob()", "vl_sector_grob()")
  .forward_deprecated("vl_sector_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
segments_grob <- function(
  x0,
  y0,
  x1,
  y1,
  arrow = NULL,
  start_cap = NULL,
  end_cap = NULL,
  offset = NULL,
  sketch = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  col = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "segments_grob()", "vl_segments_grob()")
  .forward_deprecated("vl_segments_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
sketch <- function(
  roughness = 1,
  bowing = 1,
  fill_style = c("hachure", "solid", "crosshatch", "zigzag", "dots"),
  fill_weight = NULL,
  hachure_angle = -41,
  hachure_gap = NULL,
  curve_tightness = 0,
  disable_multi_stroke = FALSE,
  preserve_vertices = FALSE,
  seed = 1L
) {
  lifecycle::deprecate_soft("0.24.0", "sketch()", "vl_sketch()")
  .forward_deprecated("vl_sketch")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
spline_grob <- function(
  x,
  y,
  shape = 1,
  n = 20,
  open = TRUE,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "spline_grob()", "vl_spline_grob()")
  .forward_deprecated("vl_spline_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
spread <- function(
  grob,
  px = 1L,
  shape = c("circle", "square"),
  how = c("over", "add")
) {
  lifecycle::deprecate_soft("0.24.0", "spread()", "vl_spread()")
  .forward_deprecated("vl_spread")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
stroke_to_path <- function(
  grob,
  width = 6,
  height = 4,
  dpi = 96,
  gp = NULL,
  lwd_profile = NULL,
  along = c("arclength", "vertex")
) {
  lifecycle::deprecate_soft("0.24.0", "stroke_to_path()", "vl_stroke_to_path()")
  .forward_deprecated("vl_stroke_to_path")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
style <- function(
  col = NULL,
  fill = NULL,
  lwd = NULL,
  alpha = NULL,
  lty = NULL,
  lineend = NULL,
  linejoin = NULL,
  linemitre = NULL,
  fontfamily = NULL,
  fontface = NULL,
  fontsize = NULL,
  cex = NULL,
  lineheight = NULL,
  halo_col = NULL,
  halo_width = NULL,
  features = NULL,
  antialias = NULL,
  crisp = NULL,
  dash_phase = NULL,
  fontweight = NULL,
  name = NULL
) {
  lifecycle::deprecate_soft("0.24.0", "style()", "vl_style()")
  .forward_deprecated("vl_style")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
svg_grob <- function(
  d,
  x = 0.5,
  y = 0.5,
  size = vl_unit(10, "mm"),
  flip_y = TRUE,
  viewbox = NULL,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "svg_grob()", "vl_svg_grob()")
  .forward_deprecated("vl_svg_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
tex <- function(x, display = FALSE) {
  lifecycle::deprecate_soft("0.24.0", "tex()", "vl_tex()")
  .forward_deprecated("vl_tex")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
text_grob <- function(
  label,
  x = 0.5,
  y = 0.5,
  just = "centre",
  rot = 0,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  width = NULL,
  height = NULL,
  align = "left",
  fit = FALSE,
  key = NULL,
  meta = NULL,
  col = NULL,
  alpha = NULL,
  fontsize = NULL,
  fontface = NULL,
  fontfamily = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "text_grob()", "vl_text_grob()")
  .forward_deprecated("vl_text_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
text_path_grob <- function(
  label,
  x,
  y,
  just = "centre",
  offset = 0,
  gp = vl_gpar(),
  name = NULL,
  vp = NULL,
  id = NULL,
  role = NULL,
  key = NULL,
  meta = NULL,
  default_units = "npc"
) {
  lifecycle::deprecate_soft("0.24.0", "text_path_grob()", "vl_text_path_grob()")
  .forward_deprecated("vl_text_path_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
why_size <- function(scene, name) {
  lifecycle::deprecate_soft("0.24.0", "why_size()", "vl_why_size()")
  .forward_deprecated("vl_why_size")
}

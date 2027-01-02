#' Deprecated functions
#'
#' Every exported vellum function now starts with `vl_`, so that vellum's
#' names do not mask those of other packages (`spread()` from tidyr,
#' `render()` from rmarkdown) and follow one rule. The old names still work
#' for one release: each takes the same arguments as its replacement,
#' forwards them unchanged and signals a soft deprecation when called from a
#' script or the console; calls from other packages stay silent.
#'
#' `style` was the S7 class of reusable styles; it is now only a function that
#' builds one. Use [vl_style] where you need the class itself, as in
#' `S7::S7_inherits(x, vl_style)` or `S7::method(f, vl_style)`.
#'
#' `new_text_grob()` is deprecated as well. It was an internal constructor,
#' not part of the public API, and goes away with the other old names; use
#' [vl_text_grob()].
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

# A soft deprecation for the alias's caller: lifecycle warns when that is a
# script, the console or the tests of the package that calls it, and stays
# silent for code inside another package.
.deprecate_alias <- function(old, new) {
  lifecycle::deprecate_soft("0.24.0", old, new, user_env = parent.frame(2L))
}

# An argument renamed from `old_name` to `new_name`: the value given under
# the old name, with a soft deprecation, else `new`. `new_given` says whether
# the caller set `new` too, which is an error. Calls from another package,
# its tests included, stay silent until it moves to the new name.
.renamed_arg <- function(
  old,
  new,
  new_given,
  fn,
  old_name,
  new_name,
  env = parent.frame(2L),
  call = parent.frame()
) {
  if (!lifecycle::is_present(old)) {
    return(new)
  }
  if (new_given) {
    cli::cli_abort(
      "Give {.arg {new_name}} only; {.arg {old_name}} is its deprecated name.",
      call = call
    )
  }
  top <- topenv(env)
  if (!isNamespace(top) || getNamespaceName(top) == "vellum") {
    lifecycle::deprecate_soft(
      "0.24.0",
      paste0(fn, "(", old_name, ")"),
      paste0(fn, "(", new_name, ")"),
      user_env = env
    )
  }
  old
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
as_dml <- function(x, text = c("native", "outline"), resize = TRUE) {
  .deprecate_alias("as_dml()", "vl_as_dml()")
  .forward_deprecated("vl_as_dml")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
as_mask <- function(grob, type = c("alpha", "luminance")) {
  .deprecate_alias("as_mask()", "vl_as_mask()")
  .forward_deprecated("vl_as_mask")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
as_scene_spec <- function(scene) {
  .deprecate_alias("as_scene_spec()", "vl_as_scene_spec()")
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
  .deprecate_alias("bezier_grob()", "vl_bezier_grob()")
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
  .deprecate_alias("circle_grob()", "vl_circle_grob()")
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
  .deprecate_alias("contour_grob()", "vl_contour_grob()")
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
  .deprecate_alias("datashade()", "vl_datashade()")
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
  .deprecate_alias("datashade_lines()", "vl_datashade_lines()")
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
  .deprecate_alias("datashade_segments()", "vl_datashade_segments()")
  .forward_deprecated("vl_datashade_segments")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
describe <- function(scene, title, desc, id_prefix) {
  .deprecate_alias("describe()", "vl_describe()")
  .forward_deprecated("vl_describe")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
display <- function(scene, ..., compile = NULL) {
  .deprecate_alias("display()", "vl_display()")
  .forward_deprecated("vl_display")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
draw <- function(scene, grob) {
  .deprecate_alias("draw()", "vl_draw()")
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
  .deprecate_alias("dynspread()", "vl_dynspread()")
  .forward_deprecated("vl_dynspread")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
edit_node <- function(scene, name, ..., all = FALSE, default_units = "npc") {
  .deprecate_alias("edit_node()", "vl_edit_node()")
  .forward_deprecated("vl_edit_node")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
element_geometry <- function(scene) {
  .deprecate_alias("element_geometry()", "vl_element_geometry()")
  .forward_deprecated("vl_element_geometry")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
font_check <- function(scene, pin, on_mismatch = c("warn", "error", "ignore")) {
  .deprecate_alias("font_check()", "vl_font_check()")
  .forward_deprecated("vl_font_check")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
font_pin <- function(scene) {
  .deprecate_alias("font_pin()", "vl_font_pin()")
  .forward_deprecated("vl_font_pin")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
from_scene_spec <- function(spec) {
  .deprecate_alias("from_scene_spec()", "vl_from_scene_spec()")
  .forward_deprecated("vl_from_scene_spec")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
get_node <- function(scene, name) {
  .deprecate_alias("get_node()", "vl_get_node()")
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
  .deprecate_alias("grid_layout()", "vl_grid_layout()")
  .forward_deprecated("vl_grid_layout")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
grobheight <- function(grob, mult = 1) {
  .deprecate_alias("grobheight()", "vl_grob_height()")
  .forward_deprecated("vl_grob_height")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
grobwidth <- function(grob, mult = 1) {
  .deprecate_alias("grobwidth()", "vl_grob_width()")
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
  orientation = c("flat", "pointy"),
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
  .deprecate_alias("hexagon_grob()", "vl_hexagon_grob()")
  .forward_deprecated("vl_hexagon_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
hit_test <- function(scene, x, y, units = c("npc", "px")) {
  .deprecate_alias("hit_test()", "vl_hit_test()")
  .forward_deprecated("vl_hit_test")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
is_unit <- function(x) {
  .deprecate_alias("is_unit()", "vl_is_unit()")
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
  .deprecate_alias("linear_gradient()", "vl_linear_gradient()")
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
  .deprecate_alias("lines_grob()", "vl_lines_grob()")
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
  key = NULL,
  meta = NULL,
  col = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
) {
  .deprecate_alias("loop_grob()", "vl_loop_grob()")
  .forward_deprecated("vl_loop_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
md <- function(text) {
  .deprecate_alias("md()", "vl_md()")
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
  .deprecate_alias("new_text_grob()", "vl_text_grob()")
  .forward_deprecated("new_vl_text_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
node_names <- function(scene) {
  .deprecate_alias("node_names()", "vl_node_names()")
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
  .deprecate_alias("path_grob()", "vl_path_grob()")
  .forward_deprecated("vl_path_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
pdf_pages <- function(scenes, path = NULL) {
  .deprecate_alias("pdf_pages()", "vl_pdf_pages()")
  .forward_deprecated("vl_pdf_pages")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
plotmath <- function(text, display = FALSE) {
  .deprecate_alias("plotmath()", "vl_plotmath()")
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
  .deprecate_alias("points_grob()", "vl_points_grob()")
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
  .deprecate_alias("polygon_grob()", "vl_polygon_grob()")
  .forward_deprecated("vl_polygon_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
pop <- function(scene, n = 1) {
  .deprecate_alias("pop()", "vl_pop()")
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
  .deprecate_alias("pptx_pages()", "vl_pptx_pages()")
  .forward_deprecated("vl_pptx_pages")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
profile_render <- function(scene, reps = 3) {
  .deprecate_alias("profile_render()", "vl_profile_render()")
  .forward_deprecated("vl_profile_render")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
push <- function(scene, vp) {
  .deprecate_alias("push()", "vl_push()")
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
  .deprecate_alias("radial_gradient()", "vl_radial_gradient()")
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
  .deprecate_alias("raster_grob()", "vl_raster_grob()")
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
  .deprecate_alias("rect_grob()", "vl_rect_grob()")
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
  cvd = "none",
  dpi = NULL,
  quality = 90
) {
  .deprecate_alias("render()", "vl_render()")
  .forward_deprecated("vl_render")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
render_all <- function(scenes, paths, workers = NULL, ...) {
  .deprecate_alias("render_all()", "vl_render_all()")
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
  .deprecate_alias("render_grid()", "vl_render_grid()")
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
  rot = 0,
  default_units = "npc"
) {
  .deprecate_alias("roundrect_grob()", "vl_roundrect_grob()")
  .forward_deprecated("vl_roundrect_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_diff <- function(a, b, max_depth = 40L) {
  .deprecate_alias("scene_diff()", "vl_scene_diff()")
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
  .deprecate_alias("scene_display_list()", "vl_scene_display_list()")
  .forward_deprecated("vl_scene_display_list")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_fonts <- function(scene) {
  .deprecate_alias("scene_fonts()", "vl_scene_fonts()")
  .forward_deprecated("vl_scene_fonts")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_hash <- function(scene) {
  .deprecate_alias("scene_hash()", "vl_scene_hash()")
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
  .deprecate_alias("scene_inset()", "vl_scene_inset()")
  .forward_deprecated("vl_scene_inset")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_model <- function(scene, meta = c("records", "columns")) {
  .deprecate_alias("scene_model()", "vl_scene_model()")
  .forward_deprecated("vl_scene_model")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_pdf <- function(scene, dpi = NULL) {
  .deprecate_alias("scene_pdf()", "vl_scene_pdf()")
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
  run = NULL,
  dpi = NULL
) {
  .deprecate_alias("scene_png()", "vl_scene_png()")
  .forward_deprecated("vl_scene_png")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_raster <- function(scene, cvd = "none", dpi = NULL, scale = 1) {
  .deprecate_alias("scene_raster()", "vl_scene_raster()")
  .forward_deprecated("vl_scene_raster")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_read <- function(path) {
  .deprecate_alias("scene_read()", "vl_scene_read()")
  .forward_deprecated("vl_scene_read")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_stats <- function(scene) {
  .deprecate_alias("scene_stats()", "vl_scene_stats()")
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
  run = NULL,
  dpi = NULL
) {
  .deprecate_alias("scene_svg()", "vl_scene_svg()")
  .forward_deprecated("vl_scene_svg")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
scene_write <- function(scene, path) {
  .deprecate_alias("scene_write()", "vl_scene_write()")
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
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  default_units = "npc"
) {
  .deprecate_alias("sector_grob()", "vl_sector_grob()")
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
  .deprecate_alias("segments_grob()", "vl_segments_grob()")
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
  .deprecate_alias("sketch()", "vl_sketch()")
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
  .deprecate_alias("spline_grob()", "vl_spline_grob()")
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
  .deprecate_alias("spread()", "vl_spread()")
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
  .deprecate_alias("stroke_to_path()", "vl_stroke_to_path()")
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
  .deprecate_alias("style()", "vl_style()")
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
  .deprecate_alias("svg_grob()", "vl_svg_grob()")
  .forward_deprecated("vl_svg_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
tex <- function(x, display = FALSE) {
  .deprecate_alias("tex()", "vl_tex()")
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
  .deprecate_alias("text_grob()", "vl_text_grob()")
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
  .deprecate_alias("text_path_grob()", "vl_text_path_grob()")
  .forward_deprecated("vl_text_path_grob")
}

#' @rdname vellum-deprecated
#' @usage NULL
#' @export
why_size <- function(scene, name) {
  .deprecate_alias("why_size()", "vl_why_size()")
  .forward_deprecated("vl_why_size")
}

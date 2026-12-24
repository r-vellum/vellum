# Deprecated functions

Every exported vellum function now starts with `vl_`, so that vellum's
names do not mask those of other packages (`spread()` from tidyr,
`render()` from rmarkdown) and follow one rule. The old names still work
for one release: each takes the same arguments as its replacement,
forwards them unchanged and signals a soft deprecation when called from
a script or the console; calls from other packages stay silent.

## Value

What the replacement returns.

## Details

`style` was the S7 class of reusable styles; it is now only a function
that builds one. Use
[vl_style](https://r-vellum.github.io/vellum/reference/vl_style.md)
where you need the class itself, as in `S7::S7_inherits(x, vl_style)` or
`S7::method(f, vl_style)`.

|  |  |
|----|----|
| Old name | New name |
| `as_dml()` | [`vl_as_dml()`](https://r-vellum.github.io/vellum/reference/vl_as_dml.md) |
| `as_mask()` | [`vl_as_mask()`](https://r-vellum.github.io/vellum/reference/vl_as_mask.md) |
| `as_scene_spec()` | [`vl_as_scene_spec()`](https://r-vellum.github.io/vellum/reference/vl_as_scene_spec.md) |
| `bezier_grob()` | [`vl_bezier_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `circle_grob()` | [`vl_circle_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `contour_grob()` | [`vl_contour_grob()`](https://r-vellum.github.io/vellum/reference/vl_contour.md) |
| `datashade()` | [`vl_datashade()`](https://r-vellum.github.io/vellum/reference/vl_datashade.md) |
| `datashade_lines()` | [`vl_datashade_lines()`](https://r-vellum.github.io/vellum/reference/vl_datashade_lines.md) |
| `datashade_segments()` | [`vl_datashade_segments()`](https://r-vellum.github.io/vellum/reference/vl_datashade_lines.md) |
| `describe()` | [`vl_describe()`](https://r-vellum.github.io/vellum/reference/vl_describe.md) |
| `display()` | [`vl_display()`](https://r-vellum.github.io/vellum/reference/vl_display.md) |
| `draw()` | [`vl_draw()`](https://r-vellum.github.io/vellum/reference/vl_scene.md) |
| `dynspread()` | [`vl_dynspread()`](https://r-vellum.github.io/vellum/reference/vl_dynspread.md) |
| `edit_node()` | [`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md) |
| `element_geometry()` | [`vl_element_geometry()`](https://r-vellum.github.io/vellum/reference/vl_element_geometry.md) |
| `font_check()` | [`vl_font_check()`](https://r-vellum.github.io/vellum/reference/vl_font_pin.md) |
| `font_pin()` | [`vl_font_pin()`](https://r-vellum.github.io/vellum/reference/vl_font_pin.md) |
| `from_scene_spec()` | [`vl_from_scene_spec()`](https://r-vellum.github.io/vellum/reference/vl_as_scene_spec.md) |
| `get_node()` | [`vl_get_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md) |
| `grid_layout()` | [`vl_grid_layout()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md) |
| `grobheight()` | [`vl_grob_height()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md) |
| `grobwidth()` | [`vl_grob_width()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md) |
| `hexagon_grob()` | [`vl_hexagon_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `hit_test()` | [`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md) |
| `is_unit()` | [`vl_is_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md) |
| `linear_gradient()` | [`vl_linear_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md) |
| `lines_grob()` | [`vl_lines_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `loop_grob()` | [`vl_loop_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `md()` | [`vl_md()`](https://r-vellum.github.io/vellum/reference/vl_md.md) |
| `new_text_grob()` | [`new_vl_text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-unchecked.md) |
| `node_names()` | [`vl_node_names()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md) |
| `path_grob()` | [`vl_path_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `pdf_pages()` | [`vl_pdf_pages()`](https://r-vellum.github.io/vellum/reference/vl_pdf_pages.md) |
| `plotmath()` | [`vl_plotmath()`](https://r-vellum.github.io/vellum/reference/vl_plotmath.md) |
| `points_grob()` | [`vl_points_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `polygon_grob()` | [`vl_polygon_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `pop()` | [`vl_pop()`](https://r-vellum.github.io/vellum/reference/vl_scene.md) |
| `pptx_pages()` | [`vl_pptx_pages()`](https://r-vellum.github.io/vellum/reference/vl_pptx_pages.md) |
| `profile_render()` | [`vl_profile_render()`](https://r-vellum.github.io/vellum/reference/vl_profile_render.md) |
| `push()` | [`vl_push()`](https://r-vellum.github.io/vellum/reference/vl_scene.md) |
| `radial_gradient()` | [`vl_radial_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md) |
| `raster_grob()` | [`vl_raster_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `rect_grob()` | [`vl_rect_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `render()` | [`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md) |
| `render_all()` | [`vl_render_all()`](https://r-vellum.github.io/vellum/reference/vl_render_all.md) |
| `render_grid()` | [`vl_render_grid()`](https://r-vellum.github.io/vellum/reference/as_vellum.md) |
| `roundrect_grob()` | [`vl_roundrect_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `scene_diff()` | [`vl_scene_diff()`](https://r-vellum.github.io/vellum/reference/vl_scene_diff.md) |
| `scene_display_list()` | [`vl_scene_display_list()`](https://r-vellum.github.io/vellum/reference/vl_scene_display_list.md) |
| `scene_fonts()` | [`vl_scene_fonts()`](https://r-vellum.github.io/vellum/reference/vl_scene_fonts.md) |
| `scene_hash()` | [`vl_scene_hash()`](https://r-vellum.github.io/vellum/reference/vl_scene_hash.md) |
| `scene_inset()` | [`vl_scene_inset()`](https://r-vellum.github.io/vellum/reference/vl_scene_inset.md) |
| `scene_model()` | [`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md) |
| `scene_pdf()` | [`vl_scene_pdf()`](https://r-vellum.github.io/vellum/reference/vl_scene_png.md) |
| `scene_png()` | [`vl_scene_png()`](https://r-vellum.github.io/vellum/reference/vl_scene_png.md) |
| `scene_raster()` | [`vl_scene_raster()`](https://r-vellum.github.io/vellum/reference/vl_scene_raster.md) |
| `scene_read()` | [`vl_scene_read()`](https://r-vellum.github.io/vellum/reference/vl_scene_write.md) |
| `scene_stats()` | [`vl_scene_stats()`](https://r-vellum.github.io/vellum/reference/vl_scene_stats.md) |
| `scene_svg()` | [`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md) |
| `scene_write()` | [`vl_scene_write()`](https://r-vellum.github.io/vellum/reference/vl_scene_write.md) |
| `sector_grob()` | [`vl_sector_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `segments_grob()` | [`vl_segments_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `sketch()` | [`vl_sketch()`](https://r-vellum.github.io/vellum/reference/vl_sketch.md) |
| `spline_grob()` | [`vl_spline_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `spread()` | [`vl_spread()`](https://r-vellum.github.io/vellum/reference/vl_spread.md) |
| `stroke_to_path()` | [`vl_stroke_to_path()`](https://r-vellum.github.io/vellum/reference/vl_stroke_to_path.md) |
| `style()` | [`vl_style()`](https://r-vellum.github.io/vellum/reference/vl_style.md) |
| `svg_grob()` | [`vl_svg_grob()`](https://r-vellum.github.io/vellum/reference/vl_svg_path.md) |
| `tex()` | [`vl_tex()`](https://r-vellum.github.io/vellum/reference/vl_tex.md) |
| `text_grob()` | [`vl_text_grob()`](https://r-vellum.github.io/vellum/reference/grob.md) |
| `text_path_grob()` | [`vl_text_path_grob()`](https://r-vellum.github.io/vellum/reference/vl_text_path_grob.md) |
| `why_size()` | [`vl_why_size()`](https://r-vellum.github.io/vellum/reference/vl_why_size.md) |

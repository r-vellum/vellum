# Package index

## Building & rendering scenes

Build a scene functionally with
[`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
and a pipeline of
[`vl_push()`](https://r-vellum.github.io/vellum/reference/vl_scene.md) /
[`vl_draw()`](https://r-vellum.github.io/vellum/reference/vl_scene.md) /
[`vl_pop()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
then render it.
[`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
picks the backend (PNG / SVG / PDF / PowerPoint) from the file
extension.

- [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  [`vl_push()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  [`vl_draw()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  [`vl_pop()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  [`vl_render()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  : Build and render a scene
- [`vl_describe()`](https://r-vellum.github.io/vellum/reference/vl_describe.md)
  : Set a scene's accessibility name and description
- [`vl_display()`](https://r-vellum.github.io/vellum/reference/vl_display.md)
  : Display a scene in the active graphics device
- [`vl_scene_raster()`](https://r-vellum.github.io/vellum/reference/vl_scene_raster.md)
  : Read a rendered scene back as pixels
- [`vl_scene_svg()`](https://r-vellum.github.io/vellum/reference/vl_scene_svg.md)
  : Render a scene to an SVG string
- [`vl_scene_png()`](https://r-vellum.github.io/vellum/reference/vl_scene_png.md)
  [`vl_scene_pdf()`](https://r-vellum.github.io/vellum/reference/vl_scene_png.md)
  : Render a scene to PNG or PDF bytes
- [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  : Coerce an object to a vellum scene
- [`vl_render_scope()`](https://r-vellum.github.io/vellum/reference/vl_render_scope.md)
  : Show render warnings once per render

## Animation

Keyframe animation: tween between finished scenes on a schedule and
encode the frames as GIF, APNG, animated SVG or PNG files, or draw one
frame as a still. See [Keyframe
animation](https://r-vellum.github.io/vellum/articles/animation.md).

- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  : Render a keyframe animation
- [`vl_render_frame()`](https://r-vellum.github.io/vellum/reference/vl_render_frame.md)
  : Render one frame of a keyframe animation
- [`vl_tween_pairing()`](https://r-vellum.github.io/vellum/reference/vl_tween_pairing.md)
  : Check how adjacent keyframes will tween

## Graphical objects (grobs)

The drawable primitives. Most are vectorised and batch internally.

- [`vl_rect_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_roundrect_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_lines_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_polygon_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_bezier_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_spline_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_circle_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_points_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_hexagon_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_sector_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_loop_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_segments_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_path_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_raster_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  [`vl_text_grob()`](https://r-vellum.github.io/vellum/reference/grob.md)
  : Graphical objects (grobs)
- [`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md)
  : Arrowheads
- [`vl_stroke_to_path()`](https://r-vellum.github.io/vellum/reference/vl_stroke_to_path.md)
  : Freeze a stroke into a fillable outline

## Units, viewports & layout

Coordinate systems, nested viewports with scales, clipping and rotation,
and the row/column layout solver.

- [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  [`vl_is_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  : Units of measurement
- [`vl_convert()`](https://r-vellum.github.io/vellum/reference/vl_convert.md)
  : Convert a unit to another unit, in a scene's context
- [`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md)
  [`vl_grid_layout()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md)
  : Viewports and layouts
- [`vl_grob_width()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)
  [`vl_grob_height()`](https://r-vellum.github.io/vellum/reference/vl_grob_width.md)
  : Size a unit by a grob's extent
- [`vl_why_size()`](https://r-vellum.github.io/vellum/reference/vl_why_size.md)
  : Explain why a node has its resolved size

## Inspecting a scene

Static analysis, coverage statistics, and render profiling — all reading
the resolved geometry the renderer draws with.

- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  : Check a scene for likely mistakes
- [`vl_lint_assert()`](https://r-vellum.github.io/vellum/reference/vl_lint_assert.md)
  : Fail on lint findings
- [`vl_lint_overlay()`](https://r-vellum.github.io/vellum/reference/vl_lint_overlay.md)
  : Draw lint findings onto the scene
- [`vl_lint_rule()`](https://r-vellum.github.io/vellum/reference/vl_lint_rule.md)
  [`vl_lint_rules()`](https://r-vellum.github.io/vellum/reference/vl_lint_rule.md)
  : Register a lint rule
- [`vl_lint_finding()`](https://r-vellum.github.io/vellum/reference/vl_lint_finding.md)
  : Build a lint finding
- [`vl_scene_stats()`](https://r-vellum.github.io/vellum/reference/vl_scene_stats.md)
  : Ink and overplotting statistics for a scene
- [`vl_profile_render()`](https://r-vellum.github.io/vellum/reference/vl_profile_render.md)
  : Where a scene spends its render time
- [`vl_as_scene_spec()`](https://r-vellum.github.io/vellum/reference/vl_as_scene_spec.md)
  [`vl_from_scene_spec()`](https://r-vellum.github.io/vellum/reference/vl_as_scene_spec.md)
  : Convert a scene to and from a plain list
- [`vl_scene_write()`](https://r-vellum.github.io/vellum/reference/vl_scene_write.md)
  [`vl_scene_read()`](https://r-vellum.github.io/vellum/reference/vl_scene_write.md)
  : Write and read a scene
- [`vl_scene_hash()`](https://r-vellum.github.io/vellum/reference/vl_scene_hash.md)
  : A content fingerprint for a scene
- [`vl_scene_diff()`](https://r-vellum.github.io/vellum/reference/vl_scene_diff.md)
  : What changed between two scenes
- [`vl_scene_inset()`](https://r-vellum.github.io/vellum/reference/vl_scene_inset.md)
  : Inset one scene inside another

## Paint & appearance

The paint model shared across all backends: gradients, tiling patterns,
masks, reusable styles, and hand-drawn rendering.

- [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)
  : Graphical parameters
- [`vl_style()`](https://r-vellum.github.io/vellum/reference/vl_style.md)
  : Reusable style classes
- [`vl_linear_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md)
  [`vl_radial_gradient()`](https://r-vellum.github.io/vellum/reference/gradients.md)
  : Gradient fills
- [`vl_pattern()`](https://r-vellum.github.io/vellum/reference/vl_pattern.md)
  : Tiling-pattern fills
- [`vl_hatch()`](https://r-vellum.github.io/vellum/reference/vl_hatch.md)
  : Hatch fill
- [`vl_as_mask()`](https://r-vellum.github.io/vellum/reference/vl_as_mask.md)
  : Masks
- [`vl_shadow()`](https://r-vellum.github.io/vellum/reference/vl_shadow.md)
  : Drop shadow for a viewport group
- [`vl_sketch()`](https://r-vellum.github.io/vellum/reference/vl_sketch.md)
  : Hand-drawn ("sketch") rendering

## Text

Device-independent shaping and measurement, font weights, Markdown-style
rich labels, math typeset from TeX or plotmath notation
([`vl_tex()`](https://r-vellum.github.io/vellum/reference/vl_tex.md),
inline `$...$` in
[`vl_md()`](https://r-vellum.github.io/vellum/reference/vl_md.md),
[`vl_plotmath()`](https://r-vellum.github.io/vellum/reference/vl_plotmath.md)),
and layout: text wrapped to a box or set along a curve.

- [`vl_strwidth()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
  [`vl_strheight()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
  : Measure text
- [`vl_font_metrics()`](https://r-vellum.github.io/vellum/reference/vl_font_metrics.md)
  : Font metrics
- [`vl_md()`](https://r-vellum.github.io/vellum/reference/vl_md.md) :
  Rich-text labels (markdown subset)
- [`vl_tex()`](https://r-vellum.github.io/vellum/reference/vl_tex.md) :
  Math labels (a TeX subset)
- [`vl_plotmath()`](https://r-vellum.github.io/vellum/reference/vl_plotmath.md)
  : Math labels from R's plotmath notation
- [`vl_text_path_grob()`](https://r-vellum.github.io/vellum/reference/vl_text_path_grob.md)
  : Text set along a path

## Placement

Geometry services over a scene’s resolved boxes: move labels apart, find
the emptiest region, outline and buffer a group.

- [`vl_place()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  [`vl_repel()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  : Move labels so they stop overlapping
- [`vl_empty_region()`](https://r-vellum.github.io/vellum/reference/vl_empty_region.md)
  : Find the largest empty rectangle in a scene
- [`vl_hull()`](https://r-vellum.github.io/vellum/reference/vl_hull.md)
  : Hull of a point set
- [`vl_buffer()`](https://r-vellum.github.io/vellum/reference/vl_buffer.md)
  : Buffer a polygon outward

## Geometry operations

Producing paths: boolean combinations, contours from a grid, and SVG
path data imported as real vector geometry.

- [`vl_path_op()`](https://r-vellum.github.io/vellum/reference/vl_path_op.md)
  : Boolean operations on paths
- [`vl_contour()`](https://r-vellum.github.io/vellum/reference/vl_contour.md)
  [`vl_contour_grob()`](https://r-vellum.github.io/vellum/reference/vl_contour.md)
  : Contour lines from a grid
- [`vl_svg_path()`](https://r-vellum.github.io/vellum/reference/vl_svg_path.md)
  [`vl_svg_grob()`](https://r-vellum.github.io/vellum/reference/vl_svg_path.md)
  : SVG path data as scene geometry

## Output reach

Destinations for a finished scene beyond a single file: a multi-page PDF
document, a batch rendered across cores, and editable PowerPoint slides,
written directly or through officer (see [Editable PowerPoint
output](https://r-vellum.github.io/vellum/articles/powerpoint.md)).

- [`vl_pdf_pages()`](https://r-vellum.github.io/vellum/reference/vl_pdf_pages.md)
  : Write several scenes as the pages of one PDF
- [`vl_render_all()`](https://r-vellum.github.io/vellum/reference/vl_render_all.md)
  : Render many scenes in parallel
- [`as_vellum_pages()`](https://r-vellum.github.io/vellum/reference/as_vellum_pages.md)
  : Split an object into pages
- [`vl_as_dml()`](https://r-vellum.github.io/vellum/reference/vl_as_dml.md)
  : Editable PowerPoint output via officer
- [`vl_pptx_pages()`](https://r-vellum.github.io/vellum/reference/vl_pptx_pages.md)
  : Write several scenes as the slides of one PowerPoint file

## Accessibility & fonts

Tagged PDF output from the per-mark metadata channel, and a check on the
one part of the determinism claim vellum does not control.

- [`vl_scene_fonts()`](https://r-vellum.github.io/vellum/reference/vl_scene_fonts.md)
  : Which fonts a scene actually used
- [`vl_font_pin()`](https://r-vellum.github.io/vellum/reference/vl_font_pin.md)
  [`vl_font_check()`](https://r-vellum.github.io/vellum/reference/vl_font_pin.md)
  : Pin a scene's fonts, and check them later

## Big data

Aggregate-then-shade rendering for large point clouds, dense timeseries,
and network edges.

- [`vl_datashade()`](https://r-vellum.github.io/vellum/reference/vl_datashade.md)
  : Aggregate-then-shade a large point cloud (datashader-style)
- [`vl_datashade_lines()`](https://r-vellum.github.io/vellum/reference/vl_datashade_lines.md)
  [`vl_datashade_segments()`](https://r-vellum.github.io/vellum/reference/vl_datashade_lines.md)
  : Aggregate-then-shade dense lines and segments (datashader-style)
- [`vl_spread()`](https://r-vellum.github.io/vellum/reference/vl_spread.md)
  : Spread (dilate) the pixels of a raster grob
- [`vl_dynspread()`](https://r-vellum.github.io/vellum/reference/vl_dynspread.md)
  : Dynamically spread a raster grob to a target density

## Querying & editing scenes

A solved scene reports its geometry: a per-element model with data keys
and device-pixel boxes, picking by point, and editing by node name.

- [`vl_node_names()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
  [`vl_get_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
  [`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
  : Inspect and edit a scene by node name
- [`vl_hit_test()`](https://r-vellum.github.io/vellum/reference/vl_hit_test.md)
  : Hit-test a scene
- [`vl_scene_model()`](https://r-vellum.github.io/vellum/reference/vl_scene_model.md)
  : A serializable, per-element model of a scene
- [`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md)
  : Find the marks nearest a point, by true geometry
- [`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
  [`vl_lasso()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
  : Select the marks in a rectangle or a lasso, by true geometry
- [`vl_element_geometry()`](https://r-vellum.github.io/vellum/reference/vl_element_geometry.md)
  : The true geometry of a scene's addressable elements

## Grid & ggplot2 interop

Render an existing grid grob tree — including ggplot2 and lattice —
through the vellum backend.

- [`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
  [`vl_render_grid()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
  : Render grid graphics (ggplot2 / lattice / grid) through vellum

## Caches & diagnostics

- [`vl_clear_render_cache()`](https://r-vellum.github.io/vellum/reference/vl_clear_render_cache.md)
  : Clear the render cache

## Package

- [`vellum`](https://r-vellum.github.io/vellum/reference/vellum-package.md)
  [`vellum-package`](https://r-vellum.github.io/vellum/reference/vellum-package.md)
  : vellum: Low-Level Graphics with Device-Independent Layout and
  Queryable Scenes

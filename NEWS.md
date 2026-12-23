<!-- NEWS.md is maintained by https://fledge.cynkra.com, contributors should not edit this file -->

# vellum (development version)


# vellum 0.23.0

## Features

- `display()` takes a `compile` function that lays the scene out again for each size the device takes, so vellumplot lays a plot in RStudio's or Positron's Plots pane out afresh when the pane is resized (#219).

## Performance

- A small plot compiles about a quarter faster: text measurement shapes each label once per font and size (#224, #229), and internal constructors without argument checks let vellumplot build its axes and panels faster (#225).

## Bug fixes

### Fonts

- Text in an installed font family whose file cannot be loaded warns and draws in the default font, where it crashed R on macOS (#217).

- A font registered under the name of a system family is used, and checked for whether it opens, even after the system family was drawn (#226).

### SVG text

- SVG text in a named font family falls back to that font's generic family (serif, sans-serif or monospace) where the viewer lacks the font (#228).

- SVG text in a font family that is not installed names the default font it was drawn in, not the missing family (#221).

- SVG text writes the lines of right- or centre-aligned multi-line text with `text-anchor` `end` or `middle`, so they stay aligned in a browser's fallback font (#220), and keeps right-aligned lines flush when a line ends in white space (#223).

- `text_grob(align =)` aligns the lines of a multi-line `md()` label too (#218).

### Right-to-left text

- `vl_lint()`, `vl_place()` and `vl_repel()` set each line of a label in its own direction by Unicode bidi class, and leave a leading direction mark (#227) and trailing white space (#222) out of the label's box.


# vellum 0.22.0

## Breaking changes

- Breaking change: `vl_font_metrics()` takes several font sizes and always returns a data frame, with one row per size (#205, #209).

- Breaking change: `vl_strwidth()` and `vl_strheight()` refuse a size or face that `vl_gpar()` refuses (#205).

## Features

- `vl_font_metrics()` reports a font's ascent, descent, line height, cap height and x-height as vellum draws it (#195).

- `roundrect_grob()` takes `rot`, turning each box about its centre by its own angle (#206).

## Bug fixes

### Text and fonts

- Text in a font family that is not installed warns and draws in the default font, where a bold face crashed R on macOS (#212).

- `text_grob(align =)` aligns the lines of a multi-line label that has no `width` (#213).

- SVG text names the font its family matched, followed by the CSS generic family, so browsers draw it in the font it was measured in (#208, #214).

### Lint and label placement

- `vl_lint()` finds overlapping labels by their inked glyphs, so labels whose line boxes only touch are no longer flagged (#211).

- `vl_lint()`, `vl_place()` and `vl_repel()` measure a label by its text: a title set across the page no longer overlaps labels beside its words, and trailing white space is left out of the box (#210, #216).

### Output

- `render_all()` no longer crashes its workers on macOS, where it renders in turn by default and on socket workers when `workers` is given. An error while rendering in turn keeps the classes of the error that stopped it (#207, #215).

- `vl_render_animation()` and `vl_render_frame()` blend a viewport's `gp` between keyframes, as they do a grob's (#200).

- `vl_render_animation()` raises an error when the last bytes of a GIF cannot be written, instead of leaving a truncated file (#197).

- PowerPoint output raises the "raster too large" error, as PNG output does, when a mask, blend mode, effect, group opacity or a raster under a path clip would need a raster over the pixel cap (#198, #202).

- After `vl_clear_render_cache()`, a scene and the scenes `edit_node()` derived from it still reuse each other's cached repaint boundaries (#201).

### Other fixes

- `sector_grob()` reports `r0` \> `r1` for vector radii instead of failing while building its message (#203).

- On webR, an error from vellum's Rust code raises an R error instead of aborting the session (#196).

## Performance

- A scene keeps its materialised tree and repaint boundaries when more than `2 * vellum.cache_size` other scenes are rendered (#204).

## Documentation

- `?vl_viewport` says a cached subtree can differ from inline drawing by a channel step or two at anti-aliased edges (#199).

# vellum 0.21.0

## Breaking changes

- Breaking change: the batched grobs take `col`, `fill`, `lwd`, `lty` and `alpha` per element and check their lengths when built. A style vector whose length matches neither 1 nor the number of elements is now an error (#177).

- Breaking change: `vl_render_animation()` takes its format from the file extension and refuses a `format` that contradicts it (#147).

## Features

- `rect_grob()`, `circle_grob()` and `points_grob()` take a `col` and `fill` per element and `segments_grob()` a `gp$col` per segment, so `as_vellum()` draws a colour-mapped scatter as one grob (#169).

- `text_grob()` takes `col`, `alpha`, `fontsize`, `fontface` and `fontfamily` per label (#182).

- `vl_arrow()` takes a `fill` for closed heads, one colour or one per element (#186).

- Every grob takes `key` and `meta`, and `path_grob()` groups rings by `path_id`, leaving `id` for the semantic id (#176).

- `edit_node()` checks values as the grob constructors do, takes `col` and `fill` per element and edits every match with `all = TRUE` (#148, #171).

- `vl_scene()` and `describe()` set the ids of a scene's SVG with `id_prefix` (#145).

## Bug fixes

### `as_vellum()` matches grid more closely

`as_vellum()` is now checked against grid's own rendering (#155), and draws:

- clipping to viewports with `clip = "on"`, so ggplot2 panels no longer spill into the margins, including viewports turned by 90 or 270 degrees (#156, #166);
- overlapping elements in grid's paint order (#160);
- rects, text, rasters and gradient fills turned with a rotated viewport (#162, #167);
- the `gp` of a viewport applied to everything drawn in it, with nested `alpha`, `cex` and `lex` multiplied as grid does (#163, #158);
- bold and italic text, and a gTree's `makeContent()` and units under the gTree's font (#164, #181, #188);
- grid's linear and radial gradient fills, rounded rects, X-splines and path holes, with a warning for grobs it leaves out (#159, #161);
- points at grid's size and shape for every `pch`, a negative `pch` as the Unicode character `-pch`, and a `pch = "."` dot scaled by `cex` (#157, #168, #170);
- an npc circle radius fitted to the shorter side of a non-square viewport (#165);
- a gTree's children outside its `childrenvp`, with `vpPath` navigation into it (#179);
- grid arrows whose `ends`, `type`, `angle` or `length` vary per segment, each closed arrowhead filled with its own line's `fill`, and a later segment's line over an earlier arrowhead (#183, #184, #189);
- every segment of a `segmentsGrob()` whose start and end points differ in length (#192).

### Other fixes

- A colour given as a palette index follows the current `palette()` (#153).

- `segments_grob()` draws each arrowhead in its own segment's `col` and `lwd`, also when sketched; raster outlines a default closed arrowhead along all three edges (#139, #140, #190).

- `text_grob()` counts a list of rich labels one per label, and sizes `char` and `line` units by its `gp` font size (#185).

- `vl_lint()` judges `alpha`, `lwd`, `invisible_fill`, `double_draw` and `occluded` per element, and a scene spec with per-element style asks older vellum to upgrade (#171, #178).

- SVG and PDF output draw a viewport mask as vector geometry instead of a page-sized image (#152).

- PNG output records the scene's dpi, so Word, PowerPoint and LaTeX place a figure at its physical size (#143).

- Animations follow `options(vellum.simplify)` and `options(vellum.glyph_bitmap)`, and redraw the content of a `vl_viewport(cache = TRUE)` subtree in every frame (#141, #142).

- `render_all()` errors when a parallel render fails, and a failed `render()` or `vl_render_animation()` frees its memory and threads first (#146, #151).

- vellum builds on 64-bit Windows with current Rust, and installing it compiles its Rust dependencies once (#150, #154).

## Performance

- `as_vellum()` draws text with a size or colour per label as one `text_grob()`, and `text_grob()` shapes once per 1/64 pt instead of once per label, so `geom_text(aes(size = ))` compiles faster (#191, #193, #194).

- Raster draws a large `points_grob()` or `circle_grob()` cloud with per-element colours from sprites, and `segments_grob()` and `roundrect_grob()` with a style per element render faster (#172, #187).

- `vl_render_animation()` renders on at most `options(vellum.threads)` threads and holds less memory (#144).

- `hit_test()` answers from the render's compiled scene instead of compiling it again (#175).

- `vl_lint()` is fast again on large batches with per-element colours (#180).

- vellum's memo of parsed colours is capped, and `vl_clear_render_cache()` empties it (#149).

# vellum 0.20.0

## Breaking changes

* `vl_hatch()` turns its rules counter-clockwise from horizontal, as
  documented, so `angle = 45` draws rules rising to the right. Earlier
  versions turned them clockwise; hatches drawn with an angle other than 0
  or 90 now point the other way. Use `angle = -angle` to keep the old look
  (#138).


# vellum 0.19.0

## Breaking changes

* `vl_strheight()` measures a multi-line string at the spacing it is drawn
  with, as `grobheight()` does. A new `lineheight` argument sets the spacing,
  and a `"strheight"` unit passes the `lineheight` in its `data` on to it.
  Single lines, widths and `md()` labels at the default spacing are unchanged.

## New features

* PowerPoint output writes a layer of points as a few editable freeforms
  instead of one shape per point, keeping the stacking order.
* `md()` labels are editable text in PowerPoint output, one run per styled
  span, with raised and lowered runs for superscripts and subscripts. Labels
  with inline math, `tex()` labels, halos and `text = "outline"` stay outlines.

## Minor improvements and fixes

* Multi-line plain, wrapped and `md()` labels draw and measure at their gp's
  `lineheight` (default 1.2), in `grobheight()`, `"line"` units and PowerPoint
  output too. `as_vellum()` output of multi-line ggplot2 and grid text changes
  accordingly, and an invalid `lineheight` is an error.
* `"char"` and `"line"` units resolved against a grob use the font size and
  `cex` of the grob's own `gp`; a font size inherited from an enclosing
  viewport is not seen.
* Labels longer than 10,000 bytes compile.
* A grob's own viewport keeps its mask, opacity, blend, blur and shadow, as
  when the same viewport is pushed around the grob; `cache` still needs a
  pushed viewport.
* A leaf grob with a named viewport of its own can be drawn, and
  `scene_model()` attributes its elements to that viewport's panel.
* A text grob with its own viewport no longer leaves that viewport pushed for
  the grobs drawn after it.
* `scene_model()` ignores viewports inside a `vl_pattern()` tile.
* `scene_model()` keeps every panel when several viewports share a name: the
  new `instance` column of `panels` and `panel_instance` column of `elements`
  tell them apart.
* PowerPoint text boxes are anchored at their bottom edge, so labels sit
  within a couple of pixels of vellum's placement in LibreOffice and Keynote
  for most fonts (PowerPoint itself is unchecked).
* The paragraph alignment of a multi-line PowerPoint label follows its
  `hjust`.
* PowerPoint output keeps vellum's line spacing in labels with blank lines,
  trailing newlines or CRLF line breaks.
* `scene_display_list()` lists a hatched point marker of any shape as exact
  geometry, as it does a hatched circle.
* The picking outline of `roundrect_grob()` follows its drawn corners.
* A numeric `fontweight` prefers a family's normal-width faces, so
  `fontweight = 900` with Helvetica Neue draws Bold rather than Condensed
  Black.
* `vl_pattern()` accepts `vl_unit()` cell sizes and positions, and errors
  clearly on a combination that cannot work.
* Large circles, sectors and round-rect corners follow their arcs to within a
  fraction of a pixel in PNG and PDF; a large dashed circle in SVG is a dashed
  `<circle>`.
* Geometry far from the origin keeps its precision: viewport placement is
  composed in double precision, and far markers, sectors, circles, rects and
  hexagons are built in double precision.
* Geometry reaching far past the page (shapes, strokes, clips and raster
  images) is cut to the page before drawing, so its visible part appears in
  the right place in PNG, SVG, PDF and PowerPoint, and PNG no longer panics.
* `scene_display_list()` is smaller for huge arcs off the page.
* A clip that cannot be represented (a non-finite box, an empty clip polygon)
  clips everything away on every backend.
* Known issue: on macOS the variable font Skia can crash R inside textshaping
  once `systemfonts::system_fonts()` has run, as a numeric `fontweight` does.
  Avoid Skia until this is fixed upstream.

## Documentation

* New articles "Editable PowerPoint output" (`vignette("powerpoint")`) and
  "Keyframe animation in the engine" (`vignette("animation")`), and a new
  Animation section in the reference.
* The output-formats matrix gains a PowerPoint column, and the typography,
  scene-contract, retained-mode, scenes-as-values and coming-from-grid
  articles cover font weights, split render layers, `vl_brush()`,
  `scene_inset(fit =)` and `default_units`.
* `?scene_display_list`, `?scene_svg` and the scene-contract article explain
  how hatched fills are listed.

# vellum 0.18.0

## New features

* A DrawingML backend writes a scene as editable PowerPoint shapes: paths as
  freeforms, rectangles and circles as presets, rasters as pictures, text as
  native text runs sized to vellum's measurement, and panels as named groups.
* `officer::ph_with()` places a `vl_scene()` on a slide, and `as_dml()` wraps
  anything `as_vellum_scene()` compiles for the same call. officer stays in
  Suggests.
* `as_dml()` and `ph_with()` take `resize` (`resize = FALSE` keeps the scene's
  size) and `text = "outline"`; the scene's title and description become the
  group's name and alt text.
* PowerPoint output honours clipping by cutting geometry to the clip region in
  advance; native text crossing a clip edge is drawn whole, with a warning.
* PowerPoint output draws gradients and patterns natively, and masks, blend
  modes and effects as pictures of the region they cover, with a warning.
* `render(scene, "deck.pptx")` writes a PowerPoint file and `pptx_pages()` a
  deck with one slide per scene, without officer. The files are reproducible
  byte for byte.

## Minor improvements and fixes

* PDF output no longer aborts R on a point marker or circle with a missing or
  infinite size; every backend, `element_geometry()` and `hit_test()` skip
  such elements.
* A text size above 10,000 points is an error instead of a crash in
  textshaping.

# vellum 0.17.0

## New features

* `vl_gpar(fontweight =)` takes a numeric weight from 100 to 900 or a CSS name
  (`"light"`, `"semi-bold"`, ...) and draws text, `md()` and `tex()` labels in
  that face of a multi-weight family.
* Measurement (`vl_strwidth(fontweight =)`, `grobwidth()`) follows the weight,
  and a `**bold**` run in a rich label is drawn at weight 700 or more.

# vellum 0.16.0

## New features

* `tex()` typesets math labels, such as `tex("E = mc^2")`, without a LaTeX
  installation, wherever an `md()` label goes; `tex(display = TRUE)` sets
  display style. The bundled default font is
  STIX Two Math; `options(vellum.math_font =)` picks another.
* `tex()` learns `\over`, `\atop`, `\choose`, `\phantom`, `\textit`,
  `\textbf`, `\boldsymbol`, `\mathring` and related commands.
* `md()` labels take inline math between `$` signs, following pandoc's rules,
  so prices such as `"costs $5 to $10"` stay prose; `\$` is a literal dollar.
* `plotmath()` reads strings in R's plotmath notation, and `tex()` accepts
  unevaluated plotmath (`tex(quote(x[i]^2))`, `expression()`, `bquote()`).
* `text_grob()` accepts a list of rich labels, one per position, which may mix
  rich labels with plain strings.

## Minor improvements and fixes

* Multi-line `md()` labels stay inside their box under a top or bottom
  `vjust`.
* Rich labels with the same plain text but different styling no longer draw
  alike, and an empty `md("")` in a list works.

# vellum 0.15.0

## New features

* `scene_inset()` gains `fit = c("auto", "fill", "contain")`: a guest with a
  fixed-aspect content box (the `vellum_content_fit` attribute) is fitted
  inside the region instead of framing empty bands.

## Minor improvements and fixes

* `scene_model()` lists every named viewport that carries `meta` in `panels`,
  even when no element sits in it.
* PDF output draws each run of an `md()` label at its own size, so
  superscripts and subscripts no longer overprint.
* A space before a styled run of an `md()` label keeps its width.

# vellum 0.14.0

## New features

* `vl_render_animation()` matches marks across keyframes by their data keys,
  fading keyed marks in and out when they come or go; `vl_tween_pairing()`
  gains `exited` and `entered` counts.
* Keyed hexagons, sectors and segments are matched by key across keyframes,
  like points, circles and rectangles.
* A line, polygon or path whose number of vertices changes between keyframes
  morphs instead of switching whole. Shapes in mixed units, with an
  `lwd_profile`, with a broken line or with different sub-path counts still
  switch at the midpoint.
* `vl_render_frame()` renders one frame of a keyframe animation to a PNG, SVG
  or PDF file.
* `vl_render_animation()` gains per-frame text (`text_variants`,
  `text_frame`), so a label can change on every frame.
* `vl_tween_pairing()` reports which adjacent keyframes tween node by node and
  which cut at the midpoint.

## Minor improvements and fixes

* An animated SVG writes each distinct definition once instead of in every
  frame, which makes it much smaller.
* GIF encoding runs in parallel, and the `gif_speed` default moves from 1 to
  10.
* Rects, round rects, non-regular hexagons and images sized in `native` units
  on a reversed axis are drawn again.
* When two keyframes draw a different number of nodes, frames switch to the
  later keyframe at the midpoint instead of never showing it.
* A changed text label switches at the midpoint while its position tweens, so
  the final keyframe's text is shown.
* Overlapping marks whose stacking order changes between keyframes switch
  order at the midpoint.
* Two animated SVGs on one HTML page no longer drive each other's timing.
* Under `prefers-reduced-motion`, an animated SVG holds its last frame when
  the schedule ends on the final keyframe.
* Easing overshoot no longer drives sizes, widths or opacity out of range.
* `fps` is no longer rounded to a whole number; a GIF above 50 fps warns.
* Animated SVG frames no longer leave a blank gap between them.
* Per-node metadata and pick ids stay aligned with the drawn nodes while a
  keyed batch enters and exits.

## Documentation

* The `vl_render_animation()` example no longer repeats boundary keyframes and
  holds on the last keyframe.

# vellum 0.13.0

## New features

* `scene_display_list()` gains `precision` for compact, quantised coordinates;
  the default `"f32"` is unchanged.

## Minor improvements and fixes

* PDF output composites a blend-mode group as a unit, as PNG and SVG do.
* A cached viewport holding a blend-mode viewport that composites against the
  page is drawn inline in PNG, so it blends like SVG and PDF.
* The raster backend no longer isolates a group with no mask, opacity, blend
  or effect.

# vellum 0.12.0

## New features

* A grob's `meta` can be a data frame with one row per element, and
  `scene_model()` gains `meta = c("records", "columns")`.
* `scene_display_list()` gains `keys`, so a caller that already has the keys
  does not ship them twice.

## Minor improvements and fixes

* Large clouds of fill-only circles are drawn in PNG from a sub-pixel sprite,
  closer to exact and faster.

# vellum 0.11.1

## New features

* `scene_display_list(version = 2)` splits flagged runs where a blend mode
  starts or ends and reports each run's `run_blend`.

## Minor improvements and fixes

* `scene_svg()` keeps blend modes, group opacity, masks and effects inside
  named panels.

# vellum 0.11.0

## New features

* `scene_display_list()` gains `version = 2`, which lists gradient fills, path
  and rotated clips, and opacity groups exactly instead of flagging them.
* `scene_png()` and `scene_svg()` gain `layer = "keyed_flagged"` and `run`,
  drawing only the flagged keyed marks, in paint-order runs.

# vellum 0.10.1

## Minor improvements and fixes

* `vl_strwidth()`, `vl_strheight()` and text shaping error on a missing or
  non-finite text size instead of returning platform-dependent widths.

# vellum 0.10.0

## New features

* `scene_svg()` and `scene_png()` gain `layer = c("all", "unkeyed", "keyed")`
  for a split render: the keyed marks on a transparent page laid over the
  rest reproduce the full render. `panels` restricts the mark layer.
* `layer = "unkeyed_below"` and `layer = "unkeyed_above"` split the unkeyed
  layer by paint order, so annotations drawn over the marks stay on top.
* `scene_display_list()` (for vellumwidget) resolves every keyed mark to
  device-pixel geometry, a paint and its key, in compact columnar arrays. The
  format is private to vellumwidget and may change.
* `scene_display_list()` lists keyed marks that paint nothing, with a
  pick-only flag (`16`), so they can be hit-tested in raster mode.

## Minor improvements and fixes

* Large clouds of filled-and-stroked points rasterise from a sprite, which is
  much faster.
* A keyed batch of circles reaches the backend as one batch.
* In a pannable clipped panel, SVG output always puts the panel clip on the
  panel group, so it no longer moves with the data.

# vellum 0.9.0

## New features

* `vl_brush()` and `vl_lasso()` return the keyed elements that meet a
  rectangle or free-form polygon, measured against their true geometry, with
  `mode = c("intersect", "contain", "centre")`.

## Minor improvements and fixes

* `vl_nearest()`, `vl_brush()` and `vl_lasso()` answer from a spatial index
  cached on the scene, so repeated queries are fast enough for hover.
* A filled, outlined shape is one SVG element instead of two, roughly halving
  the size of scatter plot SVGs. vellumwidget needs 0.11.0.9000 or later to
  draw full selection rings on it.

# vellum 0.8.1

## Minor improvements and fixes

* The same scene renders to byte-identical SVG every time, and SVG ids are
  unique between different scenes on one page; a scene's `a11y_prefix`
  replaces the id prefix when set.
* SVG output is much smaller and faster to render: circular points are
  `<circle>` elements, transforms are baked into coordinates and coordinates
  are rounded to 0.01 px.

# vellum 0.8.0

## Breaking changes

* A bare number means `"npc"` in every constructor, as in grid. The line and
  polygon family, hexagon sizes and sector radii used `"native"`; pass
  `default_units = "native"` or `vl_unit(x, "native")` for the old behaviour.
* A bare sector radius changes even on the default scale, since an npc radius
  is a fraction of the viewport's shorter side, so a pie in a wide viewport
  draws smaller.

## New features

* Every constructor, `vl_viewport()` and `svg_grob()` take `default_units`,
  as grid's `default.units`.
* `hit_test()`, `node_names()`, `get_node()` and `edit_node()` accept anything
  with an `as_vellum_scene()` method.
* `vl_path_op()` returns its result in the operands' unit.

## Minor improvements and fixes

* `hit_test()` is much faster when called repeatedly on one scene, since the
  compiled pick backend is memoised (`options(vellum.cache = FALSE)` turns it
  off).
* Bad inputs to `hit_test()`, `vl_nearest()`, `vl_scene()`, `vl_viewport()`,
  `vl_arrow()`, `vl_gpar()`, `sector_grob()`, `loop_grob()`, `draw()` and the
  constructors fail where they are passed, with an error naming the argument.
* `vl_gpar()` accepts a numeric `fontface` (grid's `1:4`).
* `text_grob(width =)` and `height =` take one length.
* `sector_grob()` and `hexagon_grob()` take a per-element `gp$fill` vector.
* Unary minus negates a compound unit's offset.
* `strwidth` and `strheight` units take a vector label.
* Inputs that crashed or hung the renderer now draw or fail with a clear
  error: sketched sectors with paint fills, hexagon tweens, out-of-range
  layout cells, mismatched animation frame sizes, huge sweeps, sketch fills
  and blur radii.
* Raster renders over 2^28 pixels, and very large `datashade()`,
  `vl_empty_region()` and PNG image grids, error instead of exhausting memory.
* PNG files read by `raster_grob()` keep their colours when they use a
  palette or fewer than 8 bits per sample.
* Long PNG lines no longer show a faint bead where their stroke runs meet.
* The PDF warning for a pattern it cannot render says whether it was a fill
  or a stroke.

## Documentation

* `vignette("scene-contract")` matches the code again.

# vellum 0.7.2

## Breaking changes

* A point in a polygon's hole no longer counts as a hit: containment follows
  the shape's fill rule. `element_geometry()` gains a `rule` column.
* `key` and `meta` of a batched grob must have length 1 or the element count,
  instead of being silently truncated or recycled.
* `vl_pattern(extend = "pad")` and a `vl_hatch()` given to `col` are errors.

## Minor improvements and fixes

* An odd-length dash pattern draws the same on every backend, and negative or
  infinite dash lengths are an error.
* Thin, densely sampled lines no longer look stippled in PNG.
* Pattern strokes and reflected patterns draw the same on every backend.
* `scene_write()` keeps names and other attributes on a scene's vectors, so
  named `features` and `meta` survive a round trip.
* Keyed batched marks with a scalar `x` and a vector `y` no longer break
  `scene_model()`.
* `element_geometry()`, `vl_nearest()`, `hit_test()`, `scene_model()` and the
  linter all report what is drawn, including offset and capped segments,
  rotated text, hexagons and sectors.

# vellum 0.7.1

## Minor improvements and fixes

* `vl_gpar(features = c(liga = 0))` no longer errors.
* A multi-label `text_grob()` with keys no longer breaks `scene_model()`.

# vellum 0.7.0

## New features

* `lines_grob()` takes `lwd_profile`, a per-vertex width multiplier for a
  stroke whose width varies along the line, resolved at render time.
* `element_geometry()` gains a `ring` column, so a multi-ring path's
  boundaries can be recovered.

## Minor improvements and fixes

* A mitre or bevel join on a strongly tapered stroke no longer leaves a
  pinhole at the apex.

# vellum 0.6.9

## New features

* `stroke_to_path()` gains `lwd_profile` and `along` for an outline whose
  width varies along the line, tapering to a point where the profile is 0.
* `vl_render_animation()` gains `frac_col`, `frac_size` and `frac_alpha`, so
  colour, size and opacity can follow their own easing.

## Minor improvements and fixes

* A described scene whose nodes are all decorative keeps its tagged `Figure`
  and alt text in PDF output.

# vellum 0.6.8

## New features

* `vl_lint()` gains thirteen rules: `truncated`, `cvd_collision`,
  `font_fallback`, `invisible_fill`, `occluded`, `label_on_mark`,
  `overplotted`, `hairline`, `subpixel`, `bleed`, `duplicate_name`,
  `double_draw` and `blank_label`.
* `vl_lint_assert()` turns a lint into a test or CI gate.
* `vl_lint_overlay()` draws the findings onto the scene.
* `vl_lint()` gains `exclude` to suppress findings for named nodes and
  `severity` to override a rule's severity.
* Lint findings carry the node's device-pixel box.
* Custom lint rules see more: `ctx$elements()`, `ctx$region()`, more node
  table columns, and `kinds`, `needs_pixels` and `tags` in `vl_lint_rule()`.
* `tiny_text` also fires below `min_text_pt` (default 6), so small text is
  caught at print resolution.

## Minor improvements and fixes

* `label_overlap` is much faster on scenes with many labels.
* `invisible_fill` exempts a mark that fills its whole viewport and `bleed`
  exempts text, so ordinary plots lint clean.
* A failing lint rule is reported as a `rule_error` finding instead of
  aborting the lint.
* The lint node table reports light colours correctly, so `low_contrast`
  measures them right.
* `invisible` catches a fill that is fully transparent.
* Knitting a scene with a `dpi` chunk option no longer errors.

## Documentation

* `vignette("inspecting-scenes")` covers every lint rule.

# vellum 0.6.7

* Animated SVGs no longer go blank after the first frame, and their frames no
  longer play in reverse.
* A gradient or pattern `col` follows the outline of circles instead of
  collapsing to its first stop.
* `svg_grob()` gains `viewbox` to size an icon by its box rather than its ink,
  and reads a whole `<svg>` element given as `d` (needs xml2).

# vellum 0.6.6

* `element_geometry()` and `vl_nearest()` report device pixels in viewports
  away from the page origin.
* `vignette("placement")` places labels before drawing leader lines, so the
  leaders point the right way.

# vellum 0.6.5

* `vl_lint()`'s contrast rule no longer flags ordinary axis text that grazes a
  tick or gridline.
* Nodes with `role = "grid"` are artifacts in tagged PDF.

# vellum 0.6.4

* `grobwidth()` and `grobheight()` of a `text_grob()` with a `width` measure
  the wrapped and fitted label.

# vellum 0.6.3

* A keyed `roundrect_grob()` with several boxes keeps all its keys and no
  longer breaks `scene_model()`.

# vellum 0.6.2

## Breaking changes

* `vl_contour()` matches base R and reads rows of `z` as x. If you transposed
  your matrix to work around this, stop.

# vellum 0.6.1

* Node bounding boxes are in device coordinates, so `vl_repel()`, `vl_lint()`
  and `vl_nearest()` work in viewports away from the page origin.

# vellum 0.6.0

## New features

* `lines_grob()`, `polygon_grob()`, `path_grob()`, `roundrect_grob()` and
  `text_grob()` gain `key` and `meta`, so every mark family can be addressed
  by an interactive host.
* `vl_nearest()` measures distance to the real geometry of a mark, and
  `element_geometry()` returns that geometry for hosts that compute distances
  themselves.
* `vl_render_animation()` interpolates between compiled keyframe scenes and
  encodes a GIF, APNG or PNG frames in one parallel pass.
* `vl_render_animation(format = "svg")` writes an animated SVG that honours
  `prefers-reduced-motion`.
* `vl_render_animation()` gives cleaner GIFs by default, with new `gif_speed`
  and `gif_dither` arguments.
* `pdf_pages()` writes several scenes as the pages of one PDF.
* `render_all()` renders many scenes in parallel.
* Scenes marked up with `id`, `role` and `name` produce tagged PDF, with a
  `Figure` carrying the `describe()` text.
* `scene_fonts()`, `font_pin()` and `font_check()` report and pin the fonts a
  scene's text resolved to.
* `vl_path_op()` computes union, intersection, difference and exclusive-or of
  closed paths.
* `vl_contour()` and `contour_grob()` compute contours from a grid as chained
  polylines.
* `svg_grob()` and `vl_svg_path()` read SVG path data as scene geometry.
* `vl_place()` and `vl_repel()` solve label collisions over a scene's resolved
  geometry and report labels they cannot place.
* `vl_empty_region()` finds the largest empty rectangle in a scene.
* `vl_hull()` and `vl_buffer()` compute convex and concave hulls and outward
  offsets of rings.
* `element_table()` gains `name`, `kind` and a node index that joins it to
  `lint_table()`.
* `text_grob()` gains `width`, `align` and `fit` to wrap a label to an
  absolute width and shrink it to fit a box.
* `text_path_grob()` sets text along a curve.
* `segments_grob()` takes one `col` and `lwd` per segment.
* `vl_hatch()` fills shapes with ruled lines drawn as real geometry.
* `scene_write()`, `scene_read()`, `as_scene_spec()` and `from_scene_spec()`
  save and restore scenes; `scene_hash()` fingerprints and `scene_diff()`
  compares them.
* `scene_inset()` places one scene inside a region of another.
* `vl_gpar(col =)` takes a gradient to stroke with.
* `vl_gpar(dash_phase =)` sets where a dash pattern starts.
* Dense paths are simplified at render resolution, controlled by
  `options(vellum.simplify)`.
* `stroke_to_path()` converts a stroke into the path it covers.
* `vl_lint()` checks a scene for off-canvas, clipped, invisible, tiny,
  overlapping and low-contrast marks; `vl_lint_rule()` adds rules.
* `scene_stats()` reports ink coverage, distinct colours and an overplotting
  index.
* `profile_render()` attributes render time to marks and phases.
* `render()`, `scene_png()` and `scene_raster()` gain `cvd` to simulate
  colour-vision deficiency.
* `vl_viewport()` gains `blur` and `shadow` (`vl_shadow()`) group effects.
* `vl_gpar()` gains `crisp` to snap axis-parallel strokes to the pixel grid
  and `antialias`.
* `vl_gpar()` gains `halo_col` and `halo_width` for text halos (#13).
* `vl_gpar(features =)` passes OpenType features to shaping and measurement.
* `vl_gpar(cex =)` multiplies `fontsize`, as in grid.
* `vl_convert()` converts a unit to a number in another unit.
* `scene_png()` and `scene_pdf()` return the document as a raw vector.
* `render(scale =)` and `scene_png(scale =)` render at a multiple of the
  device pixels at the same physical size.
* `raster_grob()` reads a PNG file directly.

## Minor improvements and fixes

* `raster_grob()` converts numeric RGB and RGBA arrays faster.
* Text with many distinct labels, `edit_node()` and conversions between the
  build tree and the scene tree are much faster.
* `vl_repel()` ignores obstacles that wholly contain a label, such as a panel
  background, and no longer pushes labels off the page.
* A halo no longer covers neighbouring glyphs in `text_path_grob()`.
* `render_all()` respects `_R_CHECK_LIMIT_CORES_`.
* A tagged multi-page PDF keeps every page's structure.
* `draw()` draws each grob of a list.
* `lines_grob()` rejects a multi-value `id`.
* Multi-line text is justified correctly about its anchor, which changes the
  rendering of existing multi-line labels.
* Multi-line text keeps its line breaks in SVG.
* `gp$fill` reaches `hexagon_grob()` and `sector_grob()`, so gradients,
  patterns and hatches work on them.
* `print()` works again on gradients, patterns, masks and `why_size()`
  results.

## Documentation

* New articles `vignette("typography")` and `vignette("scenes-as-values")`,
  and new examples in `inst/examples/`.
* `vignette("scene-and-paint")` gains sections on hatching, gradient strokes,
  dash phase, filling a line and dense paths.

# vellum 0.5.1

* `sector_grob()` and `loop_grob()` follow the counter-clockwise, y-up angle
  convention instead of drawing vertically mirrored (#14).

# vellum 0.5.0

## New features

* `vl_viewport(pannable = TRUE)` writes a named panel to SVG as a clipped
  outer group around an inner group a host can transform to pan and zoom.
* `vl_viewport(meta =)` attaches free-form metadata to a panel, returned in
  `scene_model()$panels`.
* `scene_model()$panels` gains each panel's device-pixel rectangle, native
  scale ranges and `meta`.

## Minor improvements and fixes

* `scene_model()` no longer forces a second compile of the scene.

# vellum 0.4.0

## New features

* `datashade_lines()` and `datashade_segments()` datashade dense lines and
  segments.
* `spread()` and `dynspread()` dilate the pixels of a raster grob, also
  available as `spread =` on the `datashade*()` functions.
* `radial_gradient()` gains `fx`, `fy` and `fr` for a focal circle, as in
  grid's `radialGradient()`.
* `linear_gradient()` and `radial_gradient()` gain
  `interpolation = c("srgb", "oklab", "oklch")`.
* `points_grob(shape =)` accepts `"triangle_down"` and `"star"`, and
  `as_vellum()` maps `pch` 6, 25 and 8 to them.
* `vl_strwidth()` and `vl_strheight()` measure `md()` labels.

## Minor improvements and fixes

* Keyed SVG output is faster.
* The vendored Rust dependency tree is smaller.

# vellum 0.3.0

* `datashade()` gains `category` to colour each cell by the categories it
  holds.
* `datashade()` gains `span` and `clip` to clamp the density range.

# vellum 0.2.0

## Breaking changes

* Exports that collided with grid gain a `vl_` prefix: `vl_gpar()`,
  `vl_unit()`, `vl_viewport()`, `vl_arrow()` and `vl_pattern()`. The old names
  are removed.

## New features

* `text_grob()` labels may contain newlines, and `md()` is vectorised and
  supports multi-line labels.
* `vl_scene(title =, desc =)` and `describe()` attach alt text to a scene,
  written to SVG and to tagged PDF.

## Minor improvements and fixes

* `datashade(weight =)` recycles a scalar and errors on a wrong length.

# vellum 0.1.1

* Adding an absolute unit to a `"native"` or `"npc"` unit forms a compound
  unit, such as `unit(1, "native") + unit(2, "mm")`.

# vellum 0.1.0

* First release: a low-level graphics framework in the spirit of grid, with
  the scene graph, units, layout and rendering in Rust.
* `vl_scene()`, `push()`, `draw()` and `pop()` build an immutable scene, and
  `render()` draws it to PNG, SVG or PDF.
* `display()` draws a scene on the active graphics device; `scene_raster()`
  and `scene_svg()` return it in memory.
* Vectorised drawing primitives, a unit system, nested viewports with scales,
  rotation and path clipping, and a row and column layout solver.
* Gradients, tiling patterns, masks, group opacity, reusable `style()`s and
  hand-drawn `sketch()` rendering on every backend.
* Text shaping and measurement through textshaping and systemfonts, with rich
  labels via `md()`.
* `datashade()` aggregates millions of points into a density raster.
* `node_names()`, `get_node()`, `edit_node()`, `hit_test()` and
  `scene_model()` query and edit the retained scene.
* `as_vellum()` and `render_grid()` render grid grob trees, including ggplot2
  and lattice plots.

# Changelog

## vellum (development version)

## vellum 0.23.0

### Features

- [`display()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  takes a `compile` function that lays the scene out again for each size
  the device takes, so vellumplot lays a plot in RStudio’s or Positron’s
  Plots pane out afresh when the pane is resized
  ([\#219](https://github.com/r-vellum/vellum/issues/219)).

### Performance

- A small plot compiles about a quarter faster: text measurement shapes
  each label once per font and size
  ([\#224](https://github.com/r-vellum/vellum/issues/224),
  [\#229](https://github.com/r-vellum/vellum/issues/229)), and internal
  constructors without argument checks let vellumplot build its axes and
  panels faster
  ([\#225](https://github.com/r-vellum/vellum/issues/225)).

### Bug fixes

#### Fonts

- Text in an installed font family whose file cannot be loaded warns and
  draws in the default font, where it crashed R on macOS
  ([\#217](https://github.com/r-vellum/vellum/issues/217)).

- A font registered under the name of a system family is used, and
  checked for whether it opens, even after the system family was drawn
  ([\#226](https://github.com/r-vellum/vellum/issues/226)).

#### SVG text

- SVG text in a named font family falls back to that font’s generic
  family (serif, sans-serif or monospace) where the viewer lacks the
  font ([\#228](https://github.com/r-vellum/vellum/issues/228)).

- SVG text in a font family that is not installed names the default font
  it was drawn in, not the missing family
  ([\#221](https://github.com/r-vellum/vellum/issues/221)).

- SVG text writes the lines of right- or centre-aligned multi-line text
  with `text-anchor` `end` or `middle`, so they stay aligned in a
  browser’s fallback font
  ([\#220](https://github.com/r-vellum/vellum/issues/220)), and keeps
  right-aligned lines flush when a line ends in white space
  ([\#223](https://github.com/r-vellum/vellum/issues/223)).

- `text_grob(align =)` aligns the lines of a multi-line
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  label too ([\#218](https://github.com/r-vellum/vellum/issues/218)).

#### Right-to-left text

- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md),
  [`vl_place()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  and
  [`vl_repel()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  set each line of a label in its own direction by Unicode bidi class,
  and leave a leading direction mark
  ([\#227](https://github.com/r-vellum/vellum/issues/227)) and trailing
  white space ([\#222](https://github.com/r-vellum/vellum/issues/222))
  out of the label’s box.

## vellum 0.22.0

### Breaking changes

- Breaking change:
  [`vl_font_metrics()`](https://r-vellum.github.io/vellum/reference/vl_font_metrics.md)
  takes several font sizes and always returns a data frame, with one row
  per size ([\#205](https://github.com/r-vellum/vellum/issues/205),
  [\#209](https://github.com/r-vellum/vellum/issues/209)).

- Breaking change:
  [`vl_strwidth()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
  and
  [`vl_strheight()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
  refuse a size or face that
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)
  refuses ([\#205](https://github.com/r-vellum/vellum/issues/205)).

### Features

- [`vl_font_metrics()`](https://r-vellum.github.io/vellum/reference/vl_font_metrics.md)
  reports a font’s ascent, descent, line height, cap height and x-height
  as vellum draws it
  ([\#195](https://github.com/r-vellum/vellum/issues/195)).

- [`roundrect_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  takes `rot`, turning each box about its centre by its own angle
  ([\#206](https://github.com/r-vellum/vellum/issues/206)).

### Bug fixes

#### Text and fonts

- Text in a font family that is not installed warns and draws in the
  default font, where a bold face crashed R on macOS
  ([\#212](https://github.com/r-vellum/vellum/issues/212)).

- `text_grob(align =)` aligns the lines of a multi-line label that has
  no `width` ([\#213](https://github.com/r-vellum/vellum/issues/213)).

- SVG text names the font its family matched, followed by the CSS
  generic family, so browsers draw it in the font it was measured in
  ([\#208](https://github.com/r-vellum/vellum/issues/208),
  [\#214](https://github.com/r-vellum/vellum/issues/214)).

#### Lint and label placement

- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  finds overlapping labels by their inked glyphs, so labels whose line
  boxes only touch are no longer flagged
  ([\#211](https://github.com/r-vellum/vellum/issues/211)).

- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md),
  [`vl_place()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  and
  [`vl_repel()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  measure a label by its text: a title set across the page no longer
  overlaps labels beside its words, and trailing white space is left out
  of the box ([\#210](https://github.com/r-vellum/vellum/issues/210),
  [\#216](https://github.com/r-vellum/vellum/issues/216)).

#### Output

- [`render_all()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  no longer crashes its workers on macOS, where it renders in turn by
  default and on socket workers when `workers` is given. An error while
  rendering in turn keeps the classes of the error that stopped it
  ([\#207](https://github.com/r-vellum/vellum/issues/207),
  [\#215](https://github.com/r-vellum/vellum/issues/215)).

- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  and
  [`vl_render_frame()`](https://r-vellum.github.io/vellum/reference/vl_render_frame.md)
  blend a viewport’s `gp` between keyframes, as they do a grob’s
  ([\#200](https://github.com/r-vellum/vellum/issues/200)).

- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  raises an error when the last bytes of a GIF cannot be written,
  instead of leaving a truncated file
  ([\#197](https://github.com/r-vellum/vellum/issues/197)).

- PowerPoint output raises the “raster too large” error, as PNG output
  does, when a mask, blend mode, effect, group opacity or a raster under
  a path clip would need a raster over the pixel cap
  ([\#198](https://github.com/r-vellum/vellum/issues/198),
  [\#202](https://github.com/r-vellum/vellum/issues/202)).

- After
  [`vl_clear_render_cache()`](https://r-vellum.github.io/vellum/reference/vl_clear_render_cache.md),
  a scene and the scenes
  [`edit_node()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  derived from it still reuse each other’s cached repaint boundaries
  ([\#201](https://github.com/r-vellum/vellum/issues/201)).

#### Other fixes

- [`sector_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  reports `r0` \> `r1` for vector radii instead of failing while
  building its message
  ([\#203](https://github.com/r-vellum/vellum/issues/203)).

- On webR, an error from vellum’s Rust code raises an R error instead of
  aborting the session
  ([\#196](https://github.com/r-vellum/vellum/issues/196)).

### Performance

- A scene keeps its materialised tree and repaint boundaries when more
  than `2 * vellum.cache_size` other scenes are rendered
  ([\#204](https://github.com/r-vellum/vellum/issues/204)).

### Documentation

- [`?vl_viewport`](https://r-vellum.github.io/vellum/reference/vl_viewport.md)
  says a cached subtree can differ from inline drawing by a channel step
  or two at anti-aliased edges
  ([\#199](https://github.com/r-vellum/vellum/issues/199)).

## vellum 0.21.0

### Breaking changes

- Breaking change: the batched grobs take `col`, `fill`, `lwd`, `lty`
  and `alpha` per element and check their lengths when built. A style
  vector whose length matches neither 1 nor the number of elements is
  now an error ([\#177](https://github.com/r-vellum/vellum/issues/177)).

- Breaking change:
  [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  takes its format from the file extension and refuses a `format` that
  contradicts it
  ([\#147](https://github.com/r-vellum/vellum/issues/147)).

### Features

- [`rect_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`circle_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`points_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  take a `col` and `fill` per element and
  [`segments_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  a `gp$col` per segment, so
  [`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
  draws a colour-mapped scatter as one grob
  ([\#169](https://github.com/r-vellum/vellum/issues/169)).

- [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  takes `col`, `alpha`, `fontsize`, `fontface` and `fontfamily` per
  label ([\#182](https://github.com/r-vellum/vellum/issues/182)).

- [`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md)
  takes a `fill` for closed heads, one colour or one per element
  ([\#186](https://github.com/r-vellum/vellum/issues/186)).

- Every grob takes `key` and `meta`, and
  [`path_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  groups rings by `path_id`, leaving `id` for the semantic id
  ([\#176](https://github.com/r-vellum/vellum/issues/176)).

- [`edit_node()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  checks values as the grob constructors do, takes `col` and `fill` per
  element and edits every match with `all = TRUE`
  ([\#148](https://github.com/r-vellum/vellum/issues/148),
  [\#171](https://github.com/r-vellum/vellum/issues/171)).

- [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  and
  [`describe()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  set the ids of a scene’s SVG with `id_prefix`
  ([\#145](https://github.com/r-vellum/vellum/issues/145)).

### Bug fixes

#### `as_vellum()` matches grid more closely

[`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
is now checked against grid’s own rendering
([\#155](https://github.com/r-vellum/vellum/issues/155)), and draws:

- clipping to viewports with `clip = "on"`, so ggplot2 panels no longer
  spill into the margins, including viewports turned by 90 or 270
  degrees ([\#156](https://github.com/r-vellum/vellum/issues/156),
  [\#166](https://github.com/r-vellum/vellum/issues/166));
- overlapping elements in grid’s paint order
  ([\#160](https://github.com/r-vellum/vellum/issues/160));
- rects, text, rasters and gradient fills turned with a rotated viewport
  ([\#162](https://github.com/r-vellum/vellum/issues/162),
  [\#167](https://github.com/r-vellum/vellum/issues/167));
- the `gp` of a viewport applied to everything drawn in it, with nested
  `alpha`, `cex` and `lex` multiplied as grid does
  ([\#163](https://github.com/r-vellum/vellum/issues/163),
  [\#158](https://github.com/r-vellum/vellum/issues/158));
- bold and italic text, and a gTree’s
  [`makeContent()`](https://rdrr.io/r/grid/makeContent.html) and units
  under the gTree’s font
  ([\#164](https://github.com/r-vellum/vellum/issues/164),
  [\#181](https://github.com/r-vellum/vellum/issues/181),
  [\#188](https://github.com/r-vellum/vellum/issues/188));
- grid’s linear and radial gradient fills, rounded rects, X-splines and
  path holes, with a warning for grobs it leaves out
  ([\#159](https://github.com/r-vellum/vellum/issues/159),
  [\#161](https://github.com/r-vellum/vellum/issues/161));
- points at grid’s size and shape for every `pch`, a negative `pch` as
  the Unicode character `-pch`, and a `pch = "."` dot scaled by `cex`
  ([\#157](https://github.com/r-vellum/vellum/issues/157),
  [\#168](https://github.com/r-vellum/vellum/issues/168),
  [\#170](https://github.com/r-vellum/vellum/issues/170));
- an npc circle radius fitted to the shorter side of a non-square
  viewport ([\#165](https://github.com/r-vellum/vellum/issues/165));
- a gTree’s children outside its `childrenvp`, with `vpPath` navigation
  into it ([\#179](https://github.com/r-vellum/vellum/issues/179));
- grid arrows whose `ends`, `type`, `angle` or `length` vary per
  segment, each closed arrowhead filled with its own line’s `fill`, and
  a later segment’s line over an earlier arrowhead
  ([\#183](https://github.com/r-vellum/vellum/issues/183),
  [\#184](https://github.com/r-vellum/vellum/issues/184),
  [\#189](https://github.com/r-vellum/vellum/issues/189));
- every segment of a
  [`segmentsGrob()`](https://rdrr.io/r/grid/grid.segments.html) whose
  start and end points differ in length
  ([\#192](https://github.com/r-vellum/vellum/issues/192)).

#### Other fixes

- A colour given as a palette index follows the current
  [`palette()`](https://rdrr.io/r/grDevices/palette.html)
  ([\#153](https://github.com/r-vellum/vellum/issues/153)).

- [`segments_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  draws each arrowhead in its own segment’s `col` and `lwd`, also when
  sketched; raster outlines a default closed arrowhead along all three
  edges ([\#139](https://github.com/r-vellum/vellum/issues/139),
  [\#140](https://github.com/r-vellum/vellum/issues/140),
  [\#190](https://github.com/r-vellum/vellum/issues/190)).

- [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  counts a list of rich labels one per label, and sizes `char` and
  `line` units by its `gp` font size
  ([\#185](https://github.com/r-vellum/vellum/issues/185)).

- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  judges `alpha`, `lwd`, `invisible_fill`, `double_draw` and `occluded`
  per element, and a scene spec with per-element style asks older vellum
  to upgrade ([\#171](https://github.com/r-vellum/vellum/issues/171),
  [\#178](https://github.com/r-vellum/vellum/issues/178)).

- SVG and PDF output draw a viewport mask as vector geometry instead of
  a page-sized image
  ([\#152](https://github.com/r-vellum/vellum/issues/152)).

- PNG output records the scene’s dpi, so Word, PowerPoint and LaTeX
  place a figure at its physical size
  ([\#143](https://github.com/r-vellum/vellum/issues/143)).

- Animations follow `options(vellum.simplify)` and
  `options(vellum.glyph_bitmap)`, and redraw the content of a
  `vl_viewport(cache = TRUE)` subtree in every frame
  ([\#141](https://github.com/r-vellum/vellum/issues/141),
  [\#142](https://github.com/r-vellum/vellum/issues/142)).

- [`render_all()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  errors when a parallel render fails, and a failed
  [`render()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  or
  [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  frees its memory and threads first
  ([\#146](https://github.com/r-vellum/vellum/issues/146),
  [\#151](https://github.com/r-vellum/vellum/issues/151)).

- vellum builds on 64-bit Windows with current Rust, and installing it
  compiles its Rust dependencies once
  ([\#150](https://github.com/r-vellum/vellum/issues/150),
  [\#154](https://github.com/r-vellum/vellum/issues/154)).

### Performance

- [`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
  draws text with a size or colour per label as one
  [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  and
  [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  shapes once per 1/64 pt instead of once per label, so
  `geom_text(aes(size = ))` compiles faster
  ([\#191](https://github.com/r-vellum/vellum/issues/191),
  [\#193](https://github.com/r-vellum/vellum/issues/193),
  [\#194](https://github.com/r-vellum/vellum/issues/194)).

- Raster draws a large
  [`points_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  or
  [`circle_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  cloud with per-element colours from sprites, and
  [`segments_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`roundrect_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  with a style per element render faster
  ([\#172](https://github.com/r-vellum/vellum/issues/172),
  [\#187](https://github.com/r-vellum/vellum/issues/187)).

- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  renders on at most `options(vellum.threads)` threads and holds less
  memory ([\#144](https://github.com/r-vellum/vellum/issues/144)).

- [`hit_test()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  answers from the render’s compiled scene instead of compiling it again
  ([\#175](https://github.com/r-vellum/vellum/issues/175)).

- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  is fast again on large batches with per-element colours
  ([\#180](https://github.com/r-vellum/vellum/issues/180)).

- vellum’s memo of parsed colours is capped, and
  [`vl_clear_render_cache()`](https://r-vellum.github.io/vellum/reference/vl_clear_render_cache.md)
  empties it ([\#149](https://github.com/r-vellum/vellum/issues/149)).

## vellum 0.20.0

### Breaking changes

- [`vl_hatch()`](https://r-vellum.github.io/vellum/reference/vl_hatch.md)
  turns its rules counter-clockwise from horizontal, as documented, so
  `angle = 45` draws rules rising to the right. Earlier versions turned
  them clockwise; hatches drawn with an angle other than 0 or 90 now
  point the other way. Use `angle = -angle` to keep the old look
  ([\#138](https://github.com/r-vellum/vellum/issues/138)).

## vellum 0.19.0

### Breaking changes

- [`vl_strheight()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
  measures a multi-line string at the spacing it is drawn with, as
  [`grobheight()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  does. A new `lineheight` argument sets the spacing, and a
  `"strheight"` unit passes the `lineheight` in its `data` on to it.
  Single lines, widths and
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels at the default spacing are unchanged.

### New features

- PowerPoint output writes a layer of points as a few editable freeforms
  instead of one shape per point, keeping the stacking order.
- [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels are editable text in PowerPoint output, one run per styled
  span, with raised and lowered runs for superscripts and subscripts.
  Labels with inline math,
  [`tex()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels, halos and `text = "outline"` stay outlines.

### Minor improvements and fixes

- Multi-line plain, wrapped and
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels draw and measure at their gp’s `lineheight` (default 1.2), in
  [`grobheight()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  `"line"` units and PowerPoint output too.
  [`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
  output of multi-line ggplot2 and grid text changes accordingly, and an
  invalid `lineheight` is an error.
- `"char"` and `"line"` units resolved against a grob use the font size
  and `cex` of the grob’s own `gp`; a font size inherited from an
  enclosing viewport is not seen.
- Labels longer than 10,000 bytes compile.
- A grob’s own viewport keeps its mask, opacity, blend, blur and shadow,
  as when the same viewport is pushed around the grob; `cache` still
  needs a pushed viewport.
- A leaf grob with a named viewport of its own can be drawn, and
  [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  attributes its elements to that viewport’s panel.
- A text grob with its own viewport no longer leaves that viewport
  pushed for the grobs drawn after it.
- [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  ignores viewports inside a
  [`vl_pattern()`](https://r-vellum.github.io/vellum/reference/vl_pattern.md)
  tile.
- [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  keeps every panel when several viewports share a name: the new
  `instance` column of `panels` and `panel_instance` column of
  `elements` tell them apart.
- PowerPoint text boxes are anchored at their bottom edge, so labels sit
  within a couple of pixels of vellum’s placement in LibreOffice and
  Keynote for most fonts (PowerPoint itself is unchecked).
- The paragraph alignment of a multi-line PowerPoint label follows its
  `hjust`.
- PowerPoint output keeps vellum’s line spacing in labels with blank
  lines, trailing newlines or CRLF line breaks.
- [`scene_display_list()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  lists a hatched point marker of any shape as exact geometry, as it
  does a hatched circle.
- The picking outline of
  [`roundrect_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  follows its drawn corners.
- A numeric `fontweight` prefers a family’s normal-width faces, so
  `fontweight = 900` with Helvetica Neue draws Bold rather than
  Condensed Black.
- [`vl_pattern()`](https://r-vellum.github.io/vellum/reference/vl_pattern.md)
  accepts
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md)
  cell sizes and positions, and errors clearly on a combination that
  cannot work.
- Large circles, sectors and round-rect corners follow their arcs to
  within a fraction of a pixel in PNG and PDF; a large dashed circle in
  SVG is a dashed `<circle>`.
- Geometry far from the origin keeps its precision: viewport placement
  is composed in double precision, and far markers, sectors, circles,
  rects and hexagons are built in double precision.
- Geometry reaching far past the page (shapes, strokes, clips and raster
  images) is cut to the page before drawing, so its visible part appears
  in the right place in PNG, SVG, PDF and PowerPoint, and PNG no longer
  panics.
- [`scene_display_list()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  is smaller for huge arcs off the page.
- A clip that cannot be represented (a non-finite box, an empty clip
  polygon) clips everything away on every backend.
- Known issue: on macOS the variable font Skia can crash R inside
  textshaping once
  [`systemfonts::system_fonts()`](https://systemfonts.r-lib.org/reference/system_fonts.html)
  has run, as a numeric `fontweight` does. Avoid Skia until this is
  fixed upstream.

### Documentation

- New articles “Editable PowerPoint output”
  ([`vignette("powerpoint")`](https://r-vellum.github.io/vellum/articles/powerpoint.md))
  and “Keyframe animation in the engine”
  ([`vignette("animation")`](https://r-vellum.github.io/vellum/articles/animation.md)),
  and a new Animation section in the reference.
- The output-formats matrix gains a PowerPoint column, and the
  typography, scene-contract, retained-mode, scenes-as-values and
  coming-from-grid articles cover font weights, split render layers,
  [`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md),
  `scene_inset(fit =)` and `default_units`.
- [`?scene_display_list`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`?scene_svg`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and the scene-contract article explain how hatched fills are listed.

## vellum 0.18.0

### New features

- A DrawingML backend writes a scene as editable PowerPoint shapes:
  paths as freeforms, rectangles and circles as presets, rasters as
  pictures, text as native text runs sized to vellum’s measurement, and
  panels as named groups.
- [`officer::ph_with()`](https://davidgohel.github.io/officer/reference/ph_with.html)
  places a
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md)
  on a slide, and
  [`as_dml()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  wraps anything
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  compiles for the same call. officer stays in Suggests.
- [`as_dml()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and `ph_with()` take `resize` (`resize = FALSE` keeps the scene’s
  size) and `text = "outline"`; the scene’s title and description become
  the group’s name and alt text.
- PowerPoint output honours clipping by cutting geometry to the clip
  region in advance; native text crossing a clip edge is drawn whole,
  with a warning.
- PowerPoint output draws gradients and patterns natively, and masks,
  blend modes and effects as pictures of the region they cover, with a
  warning.
- `render(scene, "deck.pptx")` writes a PowerPoint file and
  [`pptx_pages()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  a deck with one slide per scene, without officer. The files are
  reproducible byte for byte.

### Minor improvements and fixes

- PDF output no longer aborts R on a point marker or circle with a
  missing or infinite size; every backend,
  [`element_geometry()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`hit_test()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  skip such elements.
- A text size above 10,000 points is an error instead of a crash in
  textshaping.

## vellum 0.17.0

### New features

- `vl_gpar(fontweight =)` takes a numeric weight from 100 to 900 or a
  CSS name (`"light"`, `"semi-bold"`, …) and draws text,
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`tex()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels in that face of a multi-weight family.
- Measurement (`vl_strwidth(fontweight =)`,
  [`grobwidth()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md))
  follows the weight, and a `**bold**` run in a rich label is drawn at
  weight 700 or more.

## vellum 0.16.0

### New features

- [`tex()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  typesets math labels, such as `tex("E = mc^2")`, without a LaTeX
  installation, wherever an
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  label goes; `tex(display = TRUE)` sets display style. The bundled
  default font is STIX Two Math; `options(vellum.math_font =)` picks
  another.
- [`tex()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  learns `\over`, `\atop`, `\choose`, `\phantom`, `\textit`, `\textbf`,
  `\boldsymbol`, `\mathring` and related commands.
- [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels take inline math between `$` signs, following pandoc’s rules,
  so prices such as `"costs $5 to $10"` stay prose; `\$` is a literal
  dollar.
- [`plotmath()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  reads strings in R’s plotmath notation, and
  [`tex()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  accepts unevaluated plotmath (`tex(quote(x[i]^2))`,
  [`expression()`](https://rdrr.io/r/base/expression.html),
  [`bquote()`](https://rdrr.io/r/base/bquote.html)).
- [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  accepts a list of rich labels, one per position, which may mix rich
  labels with plain strings.

### Minor improvements and fixes

- Multi-line
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels stay inside their box under a top or bottom `vjust`.
- Rich labels with the same plain text but different styling no longer
  draw alike, and an empty `md("")` in a list works.

## vellum 0.15.0

### New features

- [`scene_inset()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `fit = c("auto", "fill", "contain")`: a guest with a
  fixed-aspect content box (the `vellum_content_fit` attribute) is
  fitted inside the region instead of framing empty bands.

### Minor improvements and fixes

- [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  lists every named viewport that carries `meta` in `panels`, even when
  no element sits in it.
- PDF output draws each run of an
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  label at its own size, so superscripts and subscripts no longer
  overprint.
- A space before a styled run of an
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  label keeps its width.

## vellum 0.14.0

### New features

- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  matches marks across keyframes by their data keys, fading keyed marks
  in and out when they come or go;
  [`vl_tween_pairing()`](https://r-vellum.github.io/vellum/reference/vl_tween_pairing.md)
  gains `exited` and `entered` counts.
- Keyed hexagons, sectors and segments are matched by key across
  keyframes, like points, circles and rectangles.
- A line, polygon or path whose number of vertices changes between
  keyframes morphs instead of switching whole. Shapes in mixed units,
  with an `lwd_profile`, with a broken line or with different sub-path
  counts still switch at the midpoint.
- [`vl_render_frame()`](https://r-vellum.github.io/vellum/reference/vl_render_frame.md)
  renders one frame of a keyframe animation to a PNG, SVG or PDF file.
- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  gains per-frame text (`text_variants`, `text_frame`), so a label can
  change on every frame.
- [`vl_tween_pairing()`](https://r-vellum.github.io/vellum/reference/vl_tween_pairing.md)
  reports which adjacent keyframes tween node by node and which cut at
  the midpoint.

### Minor improvements and fixes

- An animated SVG writes each distinct definition once instead of in
  every frame, which makes it much smaller.
- GIF encoding runs in parallel, and the `gif_speed` default moves from
  1 to
  10. 
- Rects, round rects, non-regular hexagons and images sized in `native`
  units on a reversed axis are drawn again.
- When two keyframes draw a different number of nodes, frames switch to
  the later keyframe at the midpoint instead of never showing it.
- A changed text label switches at the midpoint while its position
  tweens, so the final keyframe’s text is shown.
- Overlapping marks whose stacking order changes between keyframes
  switch order at the midpoint.
- Two animated SVGs on one HTML page no longer drive each other’s
  timing.
- Under `prefers-reduced-motion`, an animated SVG holds its last frame
  when the schedule ends on the final keyframe.
- Easing overshoot no longer drives sizes, widths or opacity out of
  range.
- `fps` is no longer rounded to a whole number; a GIF above 50 fps
  warns.
- Animated SVG frames no longer leave a blank gap between them.
- Per-node metadata and pick ids stay aligned with the drawn nodes while
  a keyed batch enters and exits.

### Documentation

- The
  [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  example no longer repeats boundary keyframes and holds on the last
  keyframe.

## vellum 0.13.0

### New features

- [`scene_display_list()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `precision` for compact, quantised coordinates; the default
  `"f32"` is unchanged.

### Minor improvements and fixes

- PDF output composites a blend-mode group as a unit, as PNG and SVG do.
- A cached viewport holding a blend-mode viewport that composites
  against the page is drawn inline in PNG, so it blends like SVG and
  PDF.
- The raster backend no longer isolates a group with no mask, opacity,
  blend or effect.

## vellum 0.12.0

### New features

- A grob’s `meta` can be a data frame with one row per element, and
  [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `meta = c("records", "columns")`.
- [`scene_display_list()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `keys`, so a caller that already has the keys does not ship them
  twice.

### Minor improvements and fixes

- Large clouds of fill-only circles are drawn in PNG from a sub-pixel
  sprite, closer to exact and faster.

## vellum 0.11.1

### New features

- `scene_display_list(version = 2)` splits flagged runs where a blend
  mode starts or ends and reports each run’s `run_blend`.

### Minor improvements and fixes

- [`scene_svg()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  keeps blend modes, group opacity, masks and effects inside named
  panels.

## vellum 0.11.0

### New features

- [`scene_display_list()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `version = 2`, which lists gradient fills, path and rotated
  clips, and opacity groups exactly instead of flagging them.
- [`scene_png()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`scene_svg()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gain `layer = "keyed_flagged"` and `run`, drawing only the flagged
  keyed marks, in paint-order runs.

## vellum 0.10.1

### Minor improvements and fixes

- [`vl_strwidth()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md),
  [`vl_strheight()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
  and text shaping error on a missing or non-finite text size instead of
  returning platform-dependent widths.

## vellum 0.10.0

### New features

- [`scene_svg()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`scene_png()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gain `layer = c("all", "unkeyed", "keyed")` for a split render: the
  keyed marks on a transparent page laid over the rest reproduce the
  full render. `panels` restricts the mark layer.
- `layer = "unkeyed_below"` and `layer = "unkeyed_above"` split the
  unkeyed layer by paint order, so annotations drawn over the marks stay
  on top.
- [`scene_display_list()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  (for vellumwidget) resolves every keyed mark to device-pixel geometry,
  a paint and its key, in compact columnar arrays. The format is private
  to vellumwidget and may change.
- [`scene_display_list()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  lists keyed marks that paint nothing, with a pick-only flag (`16`), so
  they can be hit-tested in raster mode.

### Minor improvements and fixes

- Large clouds of filled-and-stroked points rasterise from a sprite,
  which is much faster.
- A keyed batch of circles reaches the backend as one batch.
- In a pannable clipped panel, SVG output always puts the panel clip on
  the panel group, so it no longer moves with the data.

## vellum 0.9.0

### New features

- [`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
  and
  [`vl_lasso()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
  return the keyed elements that meet a rectangle or free-form polygon,
  measured against their true geometry, with
  `mode = c("intersect", "contain", "centre")`.

### Minor improvements and fixes

- [`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md),
  [`vl_brush()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
  and
  [`vl_lasso()`](https://r-vellum.github.io/vellum/reference/vl_brush.md)
  answer from a spatial index cached on the scene, so repeated queries
  are fast enough for hover.
- A filled, outlined shape is one SVG element instead of two, roughly
  halving the size of scatter plot SVGs. vellumwidget needs 0.11.0.9000
  or later to draw full selection rings on it.

## vellum 0.8.1

### Minor improvements and fixes

- The same scene renders to byte-identical SVG every time, and SVG ids
  are unique between different scenes on one page; a scene’s
  `a11y_prefix` replaces the id prefix when set.
- SVG output is much smaller and faster to render: circular points are
  `<circle>` elements, transforms are baked into coordinates and
  coordinates are rounded to 0.01 px.

## vellum 0.8.0

### Breaking changes

- A bare number means `"npc"` in every constructor, as in grid. The line
  and polygon family, hexagon sizes and sector radii used `"native"`;
  pass `default_units = "native"` or `vl_unit(x, "native")` for the old
  behaviour.
- A bare sector radius changes even on the default scale, since an npc
  radius is a fraction of the viewport’s shorter side, so a pie in a
  wide viewport draws smaller.

### New features

- Every constructor,
  [`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md)
  and
  [`svg_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  take `default_units`, as grid’s `default.units`.
- [`hit_test()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`node_names()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`get_node()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`edit_node()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  accept anything with an
  [`as_vellum_scene()`](https://r-vellum.github.io/vellum/reference/as_vellum_scene.md)
  method.
- [`vl_path_op()`](https://r-vellum.github.io/vellum/reference/vl_path_op.md)
  returns its result in the operands’ unit.

### Minor improvements and fixes

- [`hit_test()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  is much faster when called repeatedly on one scene, since the compiled
  pick backend is memoised (`options(vellum.cache = FALSE)` turns it
  off).
- Bad inputs to
  [`hit_test()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md),
  [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  [`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md),
  [`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md),
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md),
  [`sector_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`loop_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`draw()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and the constructors fail where they are passed, with an error naming
  the argument.
- [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)
  accepts a numeric `fontface` (grid’s `1:4`).
- `text_grob(width =)` and `height =` take one length.
- [`sector_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`hexagon_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  take a per-element `gp$fill` vector.
- Unary minus negates a compound unit’s offset.
- `strwidth` and `strheight` units take a vector label.
- Inputs that crashed or hung the renderer now draw or fail with a clear
  error: sketched sectors with paint fills, hexagon tweens, out-of-range
  layout cells, mismatched animation frame sizes, huge sweeps, sketch
  fills and blur radii.
- Raster renders over 2^28 pixels, and very large
  [`datashade()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`vl_empty_region()`](https://r-vellum.github.io/vellum/reference/vl_empty_region.md)
  and PNG image grids, error instead of exhausting memory.
- PNG files read by
  [`raster_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  keep their colours when they use a palette or fewer than 8 bits per
  sample.
- Long PNG lines no longer show a faint bead where their stroke runs
  meet.
- The PDF warning for a pattern it cannot render says whether it was a
  fill or a stroke.

### Documentation

- [`vignette("scene-contract")`](https://r-vellum.github.io/vellum/articles/scene-contract.md)
  matches the code again.

## vellum 0.7.2

### Breaking changes

- A point in a polygon’s hole no longer counts as a hit: containment
  follows the shape’s fill rule.
  [`element_geometry()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains a `rule` column.
- `key` and `meta` of a batched grob must have length 1 or the element
  count, instead of being silently truncated or recycled.
- `vl_pattern(extend = "pad")` and a
  [`vl_hatch()`](https://r-vellum.github.io/vellum/reference/vl_hatch.md)
  given to `col` are errors.

### Minor improvements and fixes

- An odd-length dash pattern draws the same on every backend, and
  negative or infinite dash lengths are an error.
- Thin, densely sampled lines no longer look stippled in PNG.
- Pattern strokes and reflected patterns draw the same on every backend.
- [`scene_write()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  keeps names and other attributes on a scene’s vectors, so named
  `features` and `meta` survive a round trip.
- Keyed batched marks with a scalar `x` and a vector `y` no longer break
  [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md).
- [`element_geometry()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md),
  [`hit_test()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and the linter all report what is drawn, including offset and capped
  segments, rotated text, hexagons and sectors.

## vellum 0.7.1

### Minor improvements and fixes

- `vl_gpar(features = c(liga = 0))` no longer errors.
- A multi-label
  [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  with keys no longer breaks
  [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md).

## vellum 0.7.0

### New features

- [`lines_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  takes `lwd_profile`, a per-vertex width multiplier for a stroke whose
  width varies along the line, resolved at render time.
- [`element_geometry()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains a `ring` column, so a multi-ring path’s boundaries can be
  recovered.

### Minor improvements and fixes

- A mitre or bevel join on a strongly tapered stroke no longer leaves a
  pinhole at the apex.

## vellum 0.6.9

### New features

- [`stroke_to_path()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `lwd_profile` and `along` for an outline whose width varies
  along the line, tapering to a point where the profile is 0.
- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  gains `frac_col`, `frac_size` and `frac_alpha`, so colour, size and
  opacity can follow their own easing.

### Minor improvements and fixes

- A described scene whose nodes are all decorative keeps its tagged
  `Figure` and alt text in PDF output.

## vellum 0.6.8

### New features

- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  gains thirteen rules: `truncated`, `cvd_collision`, `font_fallback`,
  `invisible_fill`, `occluded`, `label_on_mark`, `overplotted`,
  `hairline`, `subpixel`, `bleed`, `duplicate_name`, `double_draw` and
  `blank_label`.
- [`vl_lint_assert()`](https://r-vellum.github.io/vellum/reference/vl_lint_assert.md)
  turns a lint into a test or CI gate.
- [`vl_lint_overlay()`](https://r-vellum.github.io/vellum/reference/vl_lint_overlay.md)
  draws the findings onto the scene.
- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  gains `exclude` to suppress findings for named nodes and `severity` to
  override a rule’s severity.
- Lint findings carry the node’s device-pixel box.
- Custom lint rules see more: `ctx$elements()`, `ctx$region()`, more
  node table columns, and `kinds`, `needs_pixels` and `tags` in
  [`vl_lint_rule()`](https://r-vellum.github.io/vellum/reference/vl_lint_rule.md).
- `tiny_text` also fires below `min_text_pt` (default 6), so small text
  is caught at print resolution.

### Minor improvements and fixes

- `label_overlap` is much faster on scenes with many labels.
- `invisible_fill` exempts a mark that fills its whole viewport and
  `bleed` exempts text, so ordinary plots lint clean.
- A failing lint rule is reported as a `rule_error` finding instead of
  aborting the lint.
- The lint node table reports light colours correctly, so `low_contrast`
  measures them right.
- `invisible` catches a fill that is fully transparent.
- Knitting a scene with a `dpi` chunk option no longer errors.

### Documentation

- [`vignette("inspecting-scenes")`](https://r-vellum.github.io/vellum/articles/inspecting-scenes.md)
  covers every lint rule.

## vellum 0.6.7

- Animated SVGs no longer go blank after the first frame, and their
  frames no longer play in reverse.
- A gradient or pattern `col` follows the outline of circles instead of
  collapsing to its first stop.
- [`svg_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `viewbox` to size an icon by its box rather than its ink, and
  reads a whole `<svg>` element given as `d` (needs xml2).

## vellum 0.6.6

- [`element_geometry()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md)
  report device pixels in viewports away from the page origin.
- [`vignette("placement")`](https://r-vellum.github.io/vellum/articles/placement.md)
  places labels before drawing leader lines, so the leaders point the
  right way.

## vellum 0.6.5

- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)’s
  contrast rule no longer flags ordinary axis text that grazes a tick or
  gridline.
- Nodes with `role = "grid"` are artifacts in tagged PDF.

## vellum 0.6.4

- [`grobwidth()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`grobheight()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  of a
  [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  with a `width` measure the wrapped and fitted label.

## vellum 0.6.3

- A keyed
  [`roundrect_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  with several boxes keeps all its keys and no longer breaks
  [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md).

## vellum 0.6.2

### Breaking changes

- [`vl_contour()`](https://r-vellum.github.io/vellum/reference/vl_contour.md)
  matches base R and reads rows of `z` as x. If you transposed your
  matrix to work around this, stop.

## vellum 0.6.1

- Node bounding boxes are in device coordinates, so
  [`vl_repel()`](https://r-vellum.github.io/vellum/reference/vl_place.md),
  [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  and
  [`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md)
  work in viewports away from the page origin.

## vellum 0.6.0

### New features

- [`lines_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`polygon_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`path_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`roundrect_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gain `key` and `meta`, so every mark family can be addressed by an
  interactive host.
- [`vl_nearest()`](https://r-vellum.github.io/vellum/reference/vl_nearest.md)
  measures distance to the real geometry of a mark, and
  [`element_geometry()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  returns that geometry for hosts that compute distances themselves.
- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  interpolates between compiled keyframe scenes and encodes a GIF, APNG
  or PNG frames in one parallel pass.
- `vl_render_animation(format = "svg")` writes an animated SVG that
  honours `prefers-reduced-motion`.
- [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  gives cleaner GIFs by default, with new `gif_speed` and `gif_dither`
  arguments.
- [`pdf_pages()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  writes several scenes as the pages of one PDF.
- [`render_all()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  renders many scenes in parallel.
- Scenes marked up with `id`, `role` and `name` produce tagged PDF, with
  a `Figure` carrying the
  [`describe()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  text.
- [`scene_fonts()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`font_pin()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`font_check()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  report and pin the fonts a scene’s text resolved to.
- [`vl_path_op()`](https://r-vellum.github.io/vellum/reference/vl_path_op.md)
  computes union, intersection, difference and exclusive-or of closed
  paths.
- [`vl_contour()`](https://r-vellum.github.io/vellum/reference/vl_contour.md)
  and
  [`contour_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  compute contours from a grid as chained polylines.
- [`svg_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`vl_svg_path()`](https://r-vellum.github.io/vellum/reference/vl_svg_path.md)
  read SVG path data as scene geometry.
- [`vl_place()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  and
  [`vl_repel()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  solve label collisions over a scene’s resolved geometry and report
  labels they cannot place.
- [`vl_empty_region()`](https://r-vellum.github.io/vellum/reference/vl_empty_region.md)
  finds the largest empty rectangle in a scene.
- [`vl_hull()`](https://r-vellum.github.io/vellum/reference/vl_hull.md)
  and
  [`vl_buffer()`](https://r-vellum.github.io/vellum/reference/vl_buffer.md)
  compute convex and concave hulls and outward offsets of rings.
- `element_table()` gains `name`, `kind` and a node index that joins it
  to `lint_table()`.
- [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `width`, `align` and `fit` to wrap a label to an absolute width
  and shrink it to fit a box.
- [`text_path_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  sets text along a curve.
- [`segments_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  takes one `col` and `lwd` per segment.
- [`vl_hatch()`](https://r-vellum.github.io/vellum/reference/vl_hatch.md)
  fills shapes with ruled lines drawn as real geometry.
- [`scene_write()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`scene_read()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`as_scene_spec()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`from_scene_spec()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  save and restore scenes;
  [`scene_hash()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  fingerprints and
  [`scene_diff()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  compares them.
- [`scene_inset()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  places one scene inside a region of another.
- `vl_gpar(col =)` takes a gradient to stroke with.
- `vl_gpar(dash_phase =)` sets where a dash pattern starts.
- Dense paths are simplified at render resolution, controlled by
  `options(vellum.simplify)`.
- [`stroke_to_path()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  converts a stroke into the path it covers.
- [`vl_lint()`](https://r-vellum.github.io/vellum/reference/vl_lint.md)
  checks a scene for off-canvas, clipped, invisible, tiny, overlapping
  and low-contrast marks;
  [`vl_lint_rule()`](https://r-vellum.github.io/vellum/reference/vl_lint_rule.md)
  adds rules.
- [`scene_stats()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  reports ink coverage, distinct colours and an overplotting index.
- [`profile_render()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  attributes render time to marks and phases.
- [`render()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`scene_png()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`scene_raster()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gain `cvd` to simulate colour-vision deficiency.
- [`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md)
  gains `blur` and `shadow`
  ([`vl_shadow()`](https://r-vellum.github.io/vellum/reference/vl_shadow.md))
  group effects.
- [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)
  gains `crisp` to snap axis-parallel strokes to the pixel grid and
  `antialias`.
- [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md)
  gains `halo_col` and `halo_width` for text halos
  ([\#13](https://github.com/r-vellum/vellum/issues/13)).
- `vl_gpar(features =)` passes OpenType features to shaping and
  measurement.
- `vl_gpar(cex =)` multiplies `fontsize`, as in grid.
- [`vl_convert()`](https://r-vellum.github.io/vellum/reference/vl_convert.md)
  converts a unit to a number in another unit.
- [`scene_png()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`scene_pdf()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  return the document as a raw vector.
- `render(scale =)` and `scene_png(scale =)` render at a multiple of the
  device pixels at the same physical size.
- [`raster_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  reads a PNG file directly.

### Minor improvements and fixes

- [`raster_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  converts numeric RGB and RGBA arrays faster.
- Text with many distinct labels,
  [`edit_node()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and conversions between the build tree and the scene tree are much
  faster.
- [`vl_repel()`](https://r-vellum.github.io/vellum/reference/vl_place.md)
  ignores obstacles that wholly contain a label, such as a panel
  background, and no longer pushes labels off the page.
- A halo no longer covers neighbouring glyphs in
  [`text_path_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md).
- [`render_all()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  respects `_R_CHECK_LIMIT_CORES_`.
- A tagged multi-page PDF keeps every page’s structure.
- [`draw()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  draws each grob of a list.
- [`lines_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  rejects a multi-value `id`.
- Multi-line text is justified correctly about its anchor, which changes
  the rendering of existing multi-line labels.
- Multi-line text keeps its line breaks in SVG.
- `gp$fill` reaches
  [`hexagon_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`sector_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  so gradients, patterns and hatches work on them.
- [`print()`](https://rdrr.io/r/base/print.html) works again on
  gradients, patterns, masks and
  [`why_size()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  results.

### Documentation

- New articles
  [`vignette("typography")`](https://r-vellum.github.io/vellum/articles/typography.md)
  and
  [`vignette("scenes-as-values")`](https://r-vellum.github.io/vellum/articles/scenes-as-values.md),
  and new examples in `inst/examples/`.
- [`vignette("scene-and-paint")`](https://r-vellum.github.io/vellum/articles/scene-and-paint.md)
  gains sections on hatching, gradient strokes, dash phase, filling a
  line and dense paths.

## vellum 0.5.1

- [`sector_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`loop_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  follow the counter-clockwise, y-up angle convention instead of drawing
  vertically mirrored
  ([\#14](https://github.com/r-vellum/vellum/issues/14)).

## vellum 0.5.0

### New features

- `vl_viewport(pannable = TRUE)` writes a named panel to SVG as a
  clipped outer group around an inner group a host can transform to pan
  and zoom.
- `vl_viewport(meta =)` attaches free-form metadata to a panel, returned
  in `scene_model()$panels`.
- `scene_model()$panels` gains each panel’s device-pixel rectangle,
  native scale ranges and `meta`.

### Minor improvements and fixes

- [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  no longer forces a second compile of the scene.

## vellum 0.4.0

### New features

- [`datashade_lines()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`datashade_segments()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  datashade dense lines and segments.
- [`spread()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`dynspread()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  dilate the pixels of a raster grob, also available as `spread =` on
  the `datashade*()` functions.
- [`radial_gradient()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `fx`, `fy` and `fr` for a focal circle, as in grid’s
  [`radialGradient()`](https://rdrr.io/r/grid/patterns.html).
- [`linear_gradient()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`radial_gradient()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gain `interpolation = c("srgb", "oklab", "oklch")`.
- `points_grob(shape =)` accepts `"triangle_down"` and `"star"`, and
  [`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
  maps `pch` 6, 25 and 8 to them.
- [`vl_strwidth()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
  and
  [`vl_strheight()`](https://r-vellum.github.io/vellum/reference/vl_strwidth.md)
  measure
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels.

### Minor improvements and fixes

- Keyed SVG output is faster.
- The vendored Rust dependency tree is smaller.

## vellum 0.3.0

- [`datashade()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `category` to colour each cell by the categories it holds.
- [`datashade()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  gains `span` and `clip` to clamp the density range.

## vellum 0.2.0

### Breaking changes

- Exports that collided with grid gain a `vl_` prefix:
  [`vl_gpar()`](https://r-vellum.github.io/vellum/reference/vl_gpar.md),
  [`vl_unit()`](https://r-vellum.github.io/vellum/reference/vl_unit.md),
  [`vl_viewport()`](https://r-vellum.github.io/vellum/reference/vl_viewport.md),
  [`vl_arrow()`](https://r-vellum.github.io/vellum/reference/vl_arrow.md)
  and
  [`vl_pattern()`](https://r-vellum.github.io/vellum/reference/vl_pattern.md).
  The old names are removed.

### New features

- [`text_grob()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  labels may contain newlines, and
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  is vectorised and supports multi-line labels.
- `vl_scene(title =, desc =)` and
  [`describe()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  attach alt text to a scene, written to SVG and to tagged PDF.

### Minor improvements and fixes

- `datashade(weight =)` recycles a scalar and errors on a wrong length.

## vellum 0.1.1

- Adding an absolute unit to a `"native"` or `"npc"` unit forms a
  compound unit, such as `unit(1, "native") + unit(2, "mm")`.

## vellum 0.1.0

- First release: a low-level graphics framework in the spirit of grid,
  with the scene graph, units, layout and rendering in Rust.
- [`vl_scene()`](https://r-vellum.github.io/vellum/reference/vl_scene.md),
  [`push()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`draw()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`pop()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  build an immutable scene, and
  [`render()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  draws it to PNG, SVG or PDF.
- [`display()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  draws a scene on the active graphics device;
  [`scene_raster()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`scene_svg()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  return it in memory.
- Vectorised drawing primitives, a unit system, nested viewports with
  scales, rotation and path clipping, and a row and column layout
  solver.
- Gradients, tiling patterns, masks, group opacity, reusable
  [`style()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)s
  and hand-drawn
  [`sketch()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  rendering on every backend.
- Text shaping and measurement through textshaping and systemfonts, with
  rich labels via
  [`md()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md).
- [`datashade()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  aggregates millions of points into a density raster.
- [`node_names()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`get_node()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`edit_node()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md),
  [`hit_test()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  and
  [`scene_model()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  query and edit the retained scene.
- [`as_vellum()`](https://r-vellum.github.io/vellum/reference/as_vellum.md)
  and
  [`render_grid()`](https://r-vellum.github.io/vellum/reference/vellum-deprecated.md)
  render grid grob trees, including ggplot2 and lattice plots.

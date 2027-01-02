#' @include grob-class.R
NULL

# --- friendly constructors --------------------------------------------------

#' @rdname grob
#' @param x,y Coordinates ([vl_unit()] or numeric, read in `default_units`).
#' @param width,height Grob size ([vl_unit()] or numeric, read in
#'   `default_units`), recycled like `x`/`y`.
#'   For most grobs the drawn rectangle size. For [vl_hexagon_grob()], the optional
#'   per-hexagon **full** corner-to-corner extent along x/y: when both are given
#'   they override `size` (resolved per-axis, so a hexagon can be *non-regular*
#'   and tile a non-square lattice — e.g. `"native"` units tile in data space
#'   regardless of device aspect); a *regular* flat hexagon is
#'   `height == width * sqrt(3) / 2`; leave both `NULL` to use circumradius
#'   `size`; must be given together. For [vl_loop_grob()], `width` is instead a
#'   dimensionless lateral petal scale in `(0, 1]` (recycled per loop): `1`
#'   (default) is the full teardrop, smaller narrows the petal's **waist**
#'   without shortening it (the igraph "narrowing" factor).
#'
#'   For [vl_text_grob()] these mean something different: `width` is an
#'   **absolute** wrapping measure (`mm`/`cm`/`in`/`pt`), and giving it breaks
#'   the label into lines that fit, making the drawn block a box of exactly that
#'   width — so `just` anchors the box rather than the longest line. `height` is
#'   used only by `fit`. Relative units are rejected there on purpose: wrapping
#'   happens when the grob is built, and a viewport has no size in
#'   `npc`/`native` until render time.
#' @param gp Graphical parameters, from [vl_gpar()].
#' @param name Optional name (for [vl_edit_node()]).
#' @param vp Optional [vl_viewport()] to draw this grob inside.
#' @param role Optional ARIA role, emitted by the SVG backend as `role=` for
#'   accessibility (ignored by the raster and PDF backends).
#' @param default_units Unit a **bare numeric** is read in, for the position
#'   and size arguments (`x`, `y`, `width`, `height`, `x0`..`y1`, `r`,
#'   `r0`/`r1`), as grid's `default.units`. Defaults to `"npc"` in every
#'   constructor; pass `"native"` to read bare numbers on the viewport's
#'   `xscale`/`yscale`, or an absolute unit such as `"mm"`. A [vl_unit()] keeps
#'   its own unit. Arguments with a physical default of their own ignore it: a
#'   bare `size` on [vl_points_grob()], [vl_hexagon_grob()] and [vl_loop_grob()], and
#'   `foot`, `start_cap`, `end_cap` and `offset`, stay `"mm"`; an arrow
#'   `length` stays `"in"`. See **Units** below for how a relative length
#'   resolves.
#' @export
vl_rect_grob <- function(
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
  du <- .check_default_units(default_units)
  v <- list(
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    width = .check_extent(.as_unit_arg(width, "width", du), "width"),
    height = .check_extent(.as_unit_arg(height, "height", du), "height")
  )
  n <- .elem_n(v)
  st <- .elem_style(gp, n, col, fill, lwd, lty, alpha)
  grob_rect(
    x = v$x,
    y = v$y,
    width = v$width,
    height = v$height,
    sketch = sketch,
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n),
    efill = st$fill,
    ecol = st$col,
    elwd = st$lwd,
    elty = st$lty,
    ealpha = st$alpha
  )
}

# A text `just`: one or two names or numbers that `.just_to_hv()` reads,
# checked when the grob is built rather than when it is drawn.
.check_just <- function(just, call = parent.frame()) {
  ok <- (is.character(just) || is.numeric(just)) &&
    length(just) %in% 1:2 &&
    !anyNA(just) &&
    !inherits(try(.just_to_hv(just), silent = TRUE), "try-error")
  if (!ok) {
    cli::cli_abort(
      c(
        "{.arg just} must be one or two justifications.",
        i = "Use names ({.val left}, {.val centre}, {.val right}, {.val bottom}, {.val top}) or numbers, such as {.code c(0, 1)}."
      ),
      call = call
    )
  }
  invisible(just)
}

# A rounded rect's turn: finite degrees, one or one per box. An upright
# batch records no angles (NULL), so its scene stays readable by a vellum
# that knows none.
.check_rot <- function(rot, call = parent.frame()) {
  if (is.null(rot)) {
    return(NULL)
  }
  if (!is.numeric(rot) || !length(rot) || !all(is.finite(rot))) {
    cli::cli_abort("{.arg rot} must be finite numbers of degrees.", call = call)
  }
  if (any(rot != 0)) as.numeric(rot)
}

#' @rdname grob
#' @param r Corner radius ([vl_unit()] or numeric, read in `default_units`).
#'   An `"npc"` radius is isotropic (a fraction of the shorter side, like grid's `"snpc"`), so corners
#'   stay circular on non-square rectangles; clamped to half the shorter side.
#' @export
vl_roundrect_grob <- function(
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
  du <- .check_default_units(default_units)
  v <- list(
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    width = .check_extent(.as_unit_arg(width, "width", du), "width"),
    height = .check_extent(.as_unit_arg(height, "height", du), "height"),
    r = .check_extent(.as_unit_arg(r, "r", du), "r"),
    rot = .check_rot(rot)
  )
  # A roundrect grob is a *batch*: one box per (x, y, w, h, r) element, like
  # `vl_rect_grob()`. Recycle keys/meta to that element count (not to 1, which
  # silently dropped every key past the first on a multi-box grob).
  n <- .elem_n(v)
  st <- .elem_style(gp, n, col, fill, lwd, lty, alpha)
  grob_roundrect(
    x = v$x,
    y = v$y,
    width = v$width,
    height = v$height,
    r = v$r,
    rot = v$rot,
    sketch = sketch,
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n),
    efill = st$fill,
    ecol = st$col,
    elwd = st$lwd,
    elty = st$lty,
    ealpha = st$alpha
  )
}

#' @rdname grob
#' @param arrow A [vl_arrow()] spec to draw heads on the line/segment ends, or
#'   `NULL` for none.
#' @param start_cap,end_cap Optional **absolute-length** [vl_unit()]s (`mm`/`cm`/
#'   `in`/`pt`; a bare numeric is taken as `mm`) that shorten the drawn line
#'   inward from its start/end by that physical amount, resolved **at render** in
#'   device space — so the gap is exact at any size, dpi, and aspect ratio, with
#'   no reliance on the native scale. For [vl_segments_grob()] the caps are
#'   per-element (scalar or length-n, recycled like the coordinates); for
#'   [vl_lines_grob()] a single (scalar) cap trims each end of the whole polyline.
#'   `NULL` (default) leaves the endpoint untouched. When a [vl_arrow()] is also
#'   present its head is placed at the *capped* end, so the tip lands on the
#'   boundary (e.g. a node marker) rather than under it. This is what lets a
#'   directed edge stop at a node's radius. See the acceptance notes in the
#'   package for the degenerate cases (a cap `>=` the segment length draws
#'   nothing; a zero-length segment is skipped).
#' @param offset Optional **absolute-length** [vl_unit()] (`mm`/`cm`/`in`/`pt`; a bare
#'   numeric is `mm`) that shifts the line **perpendicular** to its own direction by
#'   that physical amount, resolved **at render** in device space. The sign picks
#'   the side (`+` left of the direction of travel, `−` right). For
#'   [vl_segments_grob()] it is per-element (scalar or length-n) — passing a vector
#'   spreads parallel/reciprocal edges by a fixed physical spacing that tracks mm
#'   node sizes at any figure size; for [vl_lines_grob()] a single (scalar) offset
#'   rigidly translates the whole polyline along the perpendicular of its overall
#'   direction. Applied **before** `start_cap`/`end_cap` and the arrowhead (offset,
#'   then cap, then head). `NULL`/`0` (default) leaves the geometry untouched.
#' @param sketch Optional [vl_sketch()] spec for a hand-drawn look; `NULL` = crisp.
#' @param lwd_profile For [vl_lines_grob()], an optional numeric vector of **one
#'   width multiplier per vertex**, turning the polyline into a variable-width
#'   stroke that tapers smoothly between vertices. Each value scales the resolved
#'   `lwd`, so `c(1, 2, 0)` runs from the nominal width, through double, to a
#'   point. Resolved **at render**, inside the grob's viewport, so the taper is
#'   correct at any figure size and moves with a panel that is laid out later --
#'   which is the difference from [vl_stroke_to_path()], whose outline is baked at a
#'   page size you supply. `NULL` (default) draws an ordinary uniform stroke, and
#'   is byte-for-byte the output you got before this argument existed.
#'
#'   A varying-width stroke is generated as an outline and **filled** (no backend
#'   can stroke one path at several widths), so PNG, SVG and PDF all get the same
#'   geometry -- it degrades nowhere. The stroke colour paints the ribbon. A
#'   dashed `lty` cuts the line into its dashes along its length, each a
#'   tapered piece with the line's caps and joins; the pattern scales by the
#'   line's mean width, as a constant-width dash scales by its width. A
#'   zero-length dash (`lty = "03"`) is a dot under round or square caps, and
#'   a `"blank"` `lty` draws nothing. A pattern that would cut the line into
#'   more than 100,000 dashes is drawn solid, with a warning. Each ribbon is
#'   unique geometry, so it opts out of the batching fast paths -- fine for
#'   the low element counts this is meant for, not for a million points.
#'   Cannot be combined with `sketch`. For a profile spread by **arc length** rather than
#'   per vertex, see [vl_stroke_to_path()]'s `along` argument.
#' @export
vl_lines_grob <- function(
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
  .check_gp_single(gp, "vl_lines_grob")
  du <- .check_default_units(default_units)
  n <- .coord_n(x, y)
  # `id` is the semantic identifier, NOT a grouping variable like
  # `vl_path_grob(path_id=)`, which splits points into rings. Passing a grouping
  # vector by analogy would draw one polyline through every group, joining
  # them with straight lines; catch it rather than silently drawing that.
  if (length(id) > 1L) {
    cli::cli_abort(c(
      "{.arg id} is an accessibility identifier and must be a single value.",
      i = "{.fn vl_lines_grob} draws ONE polyline. Unlike {.fn vl_path_grob}, it has no grouping argument.",
      i = "To draw several polylines, pass a list of grobs; see {.fn vl_contour_grob} for an example."
    ))
  }
  start_cap <- .check_cap(start_cap, "start_cap", scalar = TRUE)
  end_cap <- .check_cap(end_cap, "end_cap", scalar = TRUE)
  offset <- .check_cap(offset, "offset", scalar = TRUE, nonneg = FALSE)
  lwd_profile <- .check_vertex_profile(lwd_profile, n, sketch)
  .check_arrow_fill(arrow, 1L)
  v <- .recycle_elems(
    list(x = .as_unit_arg(x, "x", du), y = .as_unit_arg(y, "y", du)),
    n
  )
  grob_lines(
    x = v$x,
    y = v$y,
    arrow = arrow,
    start_cap = start_cap,
    end_cap = end_cap,
    offset = offset,
    sketch = sketch,
    lwd_profile = lwd_profile,
    gp = gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, 1L),
    meta = .recycle_meta(meta, 1L)
  )
}

# Validate a render-time per-vertex `lwd_profile` for `vl_lines_grob()`. The value
# checks (numeric, finite, non-negative, not all zero) are the SHARED ones from
# `.check_lwd_profile()`, so the two entry points cannot drift; only the two
# render-time-specific rules live here.
#
# `sketch` is refused alongside a profile. A sketched variable-width stroke is
# two different pictures -- a wobbly pen versus a wobbly silhouette -- and
# neither is obviously the one meant, so this asks rather than guesses.
.check_vertex_profile <- function(profile, n, sketch) {
  if (is.null(profile)) {
    return(NULL)
  }
  if (!is.null(sketch)) {
    cli::cli_abort(c(
      "{.arg sketch} and {.arg lwd_profile} cannot be combined.",
      i = "A sketched ribbon would jitter the stroke's outline, not the pen that drew it -- a wobbly silhouette rather than a hand-drawn line.",
      i = "Draw the sketch and the tapered stroke as separate grobs if you want both."
    ))
  }
  .check_lwd_profile(profile)
  # No arc-length option here: spreading a profile along the drawn length needs
  # resolved device px, which a grob does not have when it is constructed. That
  # mode stays with `vl_stroke_to_path()`, which resolves at a page size you give it.
  if (length(profile) != 1L && length(profile) != n) {
    cli::cli_abort(c(
      "{.arg lwd_profile} must have one value per vertex.",
      x = "Got {length(profile)} value{?s} for {n} vertex/vertices.",
      i = 'For a profile spread evenly ALONG the line, use {.fn vl_stroke_to_path} with {.code along = "arclength"}.'
    ))
  }
  rep_len(as.numeric(profile), n)
}

# Validate a cap/offset argument: NULL passes through; otherwise it must resolve
# to an absolute unit (mm/cm/in/pt — derived kinds already resolve to mm).
# `scalar = TRUE` (lines: whole-path amount) requires a single value; segments
# allow a length-n vector (recycled by the caller). `nonneg = TRUE` (caps, radii)
# rejects negatives; `nonneg = FALSE` (a signed perpendicular `offset`) allows
# them — the sign picks the side.
.check_cap <- function(cap, arg, scalar = FALSE, nonneg = TRUE) {
  if (is.null(cap)) {
    return(NULL)
  }
  cap <- as_unit(cap, "mm")
  if (nonneg) {
    .check_extent(cap, arg)
  }
  abs_codes <- unname(.unit_codes[c("mm", "in", "pt")])
  if (!all(vctrs::field(cap, "unit") %in% abs_codes)) {
    cli::cli_abort(c(
      "{.arg {arg}} must be an absolute-length {.cls unit} ({.val mm}/{.val cm}/{.val in}/{.val pt}).",
      i = "Caps are resolved in device space at render, so a {.val native}/{.val npc} length is not allowed."
    ))
  }
  if (scalar && .vsize(cap) > 1L) {
    cli::cli_abort(
      "{.arg {arg}} on a {.fn vl_lines_grob} must be a single value (it trims the whole-path ends)."
    )
  }
  cap
}

#' Arrowheads
#'
#' Describe arrowheads to draw on the ends of a [vl_lines_grob()] or
#' [vl_segments_grob()] (pass as their `arrow =` argument).
#'
#' @param angle Half-angle of the head at the tip, in degrees, strictly between
#'   0 and 180 (default 30).
#' @param length Head length as a single, non-negative absolute [vl_unit()]
#'   (`mm`/`cm`/`in`/`pt`; a bare number is inches). Default `vl_unit(0.25, "in")`.
#' @param ends Which ends get a head: `"last"` (default), `"first"`, or `"both"`.
#' @param type `"open"` (a two-barb V) or `"closed"` (a filled triangle).
#' @param fill The fill of closed heads. `NULL` (default) fills each head with
#'   its line's colour. Otherwise one colour, or one per element of a
#'   [vl_segments_grob()], [vl_sector_grob()] or [vl_loop_grob()] (a [vl_lines_grob()]
#'   takes one); `NA` leaves a head hollow. The head is outlined in the line's
#'   colour and takes the line's `alpha`, as grid draws a closed head with the
#'   line's `fill`. Heads with a fill of their own are drawn element by
#'   element, so a later head covers an earlier one. Open heads have no fill.
#' @return A `vellum_arrow` object.
#' @examples
#' vl_lines_grob(c(0.1, 0.9), c(0.1, 0.9), arrow = vl_arrow(type = "closed"))
#' # hollow heads, and one fill per segment
#' vl_segments_grob(
#'   0.1, c(0.3, 0.7), 0.9, c(0.3, 0.7),
#'   arrow = vl_arrow(type = "closed", fill = c(NA, "gold"))
#' )
#' @export
vl_arrow <- function(
  angle = 30,
  length = vl_unit(0.25, "in"),
  ends = c("last", "first", "both"),
  type = c("open", "closed"),
  fill = NULL
) {
  ends <- .check_choice(ends, c("last", "first", "both"), "ends")
  type <- .check_choice(type, c("open", "closed"), "type")
  .check_colour(fill, "fill", allow_null = TRUE)
  .check_scalar(angle, "angle", "numeric")
  .check_range(angle, "angle", min = 0, max = 180, inclusive = c(FALSE, FALSE))
  # The head is sized in device space at render, so only an absolute length
  # works; check it here rather than failing when the scene is rendered.
  .abs_length_mm(
    length,
    "length",
    default_units = "in",
    why = "Arrowheads are sized in device space at render, so a {.val npc}/{.val native} length is not allowed."
  )
  len <- as_unit(length, "in")
  a <- list(angle = as.numeric(angle), length = len, ends = ends, type = type)
  # Left out when unset, so an arrow without a fill is stored (and a scene
  # spec written) exactly as before.
  if (!is.null(fill)) {
    a$fill <- fill
  }
  structure(a, class = "vellum_arrow")
}

# An arrow's fill is one colour, or one per element of a batch of `n` (a
# polyline, `n = 1`, has one).
.check_arrow_fill <- function(arrow, n, call = parent.frame()) {
  fill <- arrow$fill
  if (is.null(fill) || length(fill) %in% c(1L, n)) {
    return(invisible(arrow))
  }
  if (n == 1L) {
    cli::cli_abort(
      "{.arg arrow$fill} must be a single colour for one line, not {length(fill)}.",
      call = call
    )
  }
  .check_len1n(fill, n, "arrow$fill", call = call)
}

# Encode an arrow (or NULL) into the scalars the backend takes, and its fill
# as RGBA quads: none (each head takes its line's colour), one, or one per
# element of a batch of `n`.
.encode_arrow <- function(a, n = 1L) {
  if (is.null(a)) {
    return(list(angle = 0, len = 0, ends = 0L, closed = FALSE, fill = NULL))
  }
  fill <- a$fill
  list(
    angle = a$angle,
    len = .to_inches(a$length, "length"),
    ends = switch(a$ends, first = 1L, last = 2L, both = 3L),
    closed = identical(a$type, "closed"),
    fill = if (!is.null(fill)) {
      .elem_rgba(fill, if (length(fill) == 1L) 1L else n)
    }
  )
}

# Fill-style names -> the integer codes `sketch.rs` decodes (FillStyle::from_code).
.sketch_fill_codes <- c(
  solid = 0L,
  hachure = 1L,
  crosshatch = 2L,
  zigzag = 3L,
  dots = 4L
)

#' Hand-drawn ("sketch") rendering
#'
#' Attach to a grob's `sketch` argument to render it in a hand-drawn, sketchy
#' style (the [Rough.js](https://roughjs.com) look): wobbly outlines and hachure
#' fills. Supported by [vl_rect_grob()], [vl_polygon_grob()], [vl_lines_grob()], and
#' [vl_circle_grob()]. Output is deterministic given `seed`.
#'
#' Sketch is a deliberate exception to vellum's crisp, fidelity-first defaults:
#' it trades exact geometry for an informal look, so it suits sketches and
#' teaching figures rather than plots read for precise values. Text is never
#' sketched.
#'
#' @param roughness Wobble amount (`>= 0`; `0` is nearly crisp, `1` the default
#'   hand-drawn look, higher is wilder).
#' @param bowing How much straight edges bow (0 disables bowing).
#' @param fill_style One of `"hachure"` (default), `"solid"`, `"crosshatch"`,
#'   `"zigzag"`, `"dots"`. Non-solid styles paint the fill colour as line work.
#' @param fill_weight Stroke width of fill/hachure lines, in `lwd` units
#'   (1 == 1/96 inch); `NULL` derives it from the grob's `lwd`.
#' @param hachure_angle Hachure line angle in degrees.
#' @param hachure_gap Gap between hachure lines, in `lwd` units; `NULL` = auto.
#' @param curve_tightness Curve fit tightness for round shapes (circles, arcs).
#' @param disable_multi_stroke If `TRUE`, draw single (not doubled) outline
#'   strokes — a cleaner, less sketchy line.
#' @param preserve_vertices If `TRUE`, keep shape vertices exact (only edges wobble).
#' @param seed Integer seed for the wobble (same seed => identical output).
#' @return A `vellum_sketch` object for a grob's `sketch` argument.
#' @examples
#' vl_rect_grob(gp = vl_gpar(fill = "steelblue", col = "black"), sketch = vl_sketch())
#' @export
vl_sketch <- function(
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
  fill_style <- match.arg(fill_style)
  if (
    !is.numeric(roughness) ||
      length(roughness) != 1L ||
      is.na(roughness) ||
      roughness < 0
  ) {
    cli::cli_abort("{.arg roughness} must be a single number >= 0.")
  }
  structure(
    list(
      roughness = as.numeric(roughness)[1],
      bowing = as.numeric(bowing)[1],
      fill_style = fill_style,
      fill_weight = if (is.null(fill_weight)) {
        -1
      } else {
        as.numeric(fill_weight)[1]
      },
      hachure_angle = as.numeric(hachure_angle)[1],
      hachure_gap = if (is.null(hachure_gap)) {
        -1
      } else {
        as.numeric(hachure_gap)[1]
      },
      curve_tightness = as.numeric(curve_tightness)[1],
      disable_multi_stroke = isTRUE(disable_multi_stroke),
      preserve_vertices = isTRUE(preserve_vertices),
      seed = as.numeric(seed)[1]
    ),
    class = "vellum_sketch"
  )
}

# Encode a sketch (or NULL) into the scalars the backend takes. `roughness = -1`
# is the "no sketch" sentinel (sketch_from returns None), so a scene without any
# sketch is byte-for-byte unchanged.
.encode_sketch <- function(s) {
  if (is.null(s)) {
    return(list(
      roughness = -1,
      bowing = 0,
      fill_style = 0L,
      fill_weight = -1,
      hachure_angle = 0,
      hachure_gap = -1,
      curve_tightness = 0,
      disable_multi = FALSE,
      preserve = FALSE,
      seed = 1
    ))
  }
  if (!inherits(s, "vellum_sketch")) {
    cli::cli_abort(
      "{.arg sketch} must be a {.fn vl_sketch} object or {.code NULL}."
    )
  }
  list(
    roughness = s$roughness,
    bowing = s$bowing,
    fill_style = unname(.sketch_fill_codes[[s$fill_style]]),
    fill_weight = s$fill_weight,
    hachure_angle = s$hachure_angle,
    hachure_gap = s$hachure_gap,
    curve_tightness = s$curve_tightness,
    disable_multi = s$disable_multi_stroke,
    preserve = s$preserve_vertices,
    seed = s$seed
  )
}

# Encode a cap unit (or NULL) into the parallel (value, code) streams the backend
# resolves. `NULL` -> empty streams, the backend's "no cap" signal (so a scene
# without caps is byte-for-byte unchanged). Caps are validated absolute upstream,
# so the backend resolves them to a device length exactly like `size`/`r`.
.encode_cap <- function(cap) {
  if (is.null(cap)) {
    return(list(value = numeric(0), code = integer(0)))
  }
  list(
    value = vctrs::field(cap, "value"),
    code = as.integer(vctrs::field(cap, "unit"))
  )
}

#' @rdname grob
#' @export
vl_polygon_grob <- function(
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
  .check_gp_single(gp, "vl_polygon_grob")
  du <- .check_default_units(default_units)
  n <- .coord_n(x, y)
  v <- .recycle_elems(
    list(x = .as_unit_arg(x, "x", du), y = .as_unit_arg(y, "y", du)),
    n
  )
  grob_polygon(
    x = v$x,
    y = v$y,
    sketch = sketch,
    gp = gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, 1L),
    meta = .recycle_meta(meta, 1L)
  )
}

#' @rdname grob
#' @param n Number of points to sample the curve at (flattened to a polyline).
#' @export
vl_bezier_grob <- function(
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
  .check_gp_single(gp, "vl_bezier_grob")
  du <- .check_default_units(default_units)
  ax <- .axis_unit(x, du)
  ay <- .axis_unit(y, du)
  if (length(ax$value) != length(ay$value)) {
    cli::cli_abort("{.arg x} and {.arg y} must have the same length.")
  }
  if (length(ax$value) < 2L) {
    cli::cli_abort("A Bezier needs at least 2 control points.")
  }
  t <- seq(0, 1, length.out = max(2L, n))
  vl_lines_grob(
    vl_unit(.bezier_eval(ax$value, t), ax$unit),
    vl_unit(.bezier_eval(ay$value, t), ay$unit),
    gp = gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    key = key,
    meta = meta
  )
}

#' @rdname grob
#' @param shape Spline smoothness in `[0, 1]`: `1` (default) a smooth
#'   Catmull-Rom curve through the points, `0` straight segments.
#' @param open If `FALSE`, the spline is closed (wraps end to start).
#' @export
vl_spline_grob <- function(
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
  .check_gp_single(gp, "vl_spline_grob")
  du <- .check_default_units(default_units)
  ax <- .axis_unit(x, du)
  ay <- .axis_unit(y, du)
  if (length(ax$value) != length(ay$value)) {
    cli::cli_abort("{.arg x} and {.arg y} must have the same length.")
  }
  tension <- 1 - max(0, min(1, shape))
  fx <- .cardinal(ax$value, tension, max(1L, n), !open)
  fy <- .cardinal(ay$value, tension, max(1L, n), !open)
  vl_lines_grob(
    vl_unit(fx, ax$unit),
    vl_unit(fy, ay$unit),
    gp = gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    key = key,
    meta = meta
  )
}

#' @rdname grob
#' @param r Radius ([vl_unit()] or numeric, read in `default_units`). An
#'   `"npc"` radius is a fraction of the viewport's shorter side, so the circle
#'   stays round.
#' @export
vl_circle_grob <- function(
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
  du <- .check_default_units(default_units)
  v <- list(
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    r = .check_extent(.as_unit_arg(r, "r", du), "r")
  )
  n <- .elem_n(v)
  v <- .recycle_elems(v, n)
  st <- .elem_style(gp, n, col, fill, lwd, lty, alpha)
  grob_circle(
    x = v$x,
    y = v$y,
    r = v$r,
    sketch = sketch,
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n),
    efill = st$fill,
    ecol = st$col,
    elwd = st$lwd,
    elty = st$lty,
    ealpha = st$alpha
  )
}

#' @rdname grob
#' @param size Point size ([vl_unit()] or numeric; a bare numeric is `"mm"`,
#'   whatever `default_units` says).
#' @param shape Marker shape(s): `"circle"` (default), `"square"`, `"triangle"`,
#'   `"diamond"`, `"plus"`, `"cross"`, `"triangle_down"`, or `"star"`, recycled per
#'   point. Filled shapes (all but `"plus"`/`"cross"`) paint `gp$fill` and outline
#'   with `gp$col`, so an *open* marker is `fill = NA` with a `col`, a *filled* one
#'   sets `fill`; `"plus"`/`"cross"` are stroke-only line glyphs.
#' @export
vl_points_grob <- function(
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
  du <- .check_default_units(default_units)
  shape <- as.character(shape)
  v <- list(
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    # `size` keeps its own physical default: a bare number is millimetres.
    size = .check_extent(.as_unit_arg(size, "size", "mm"), "size"),
    shape = shape
  )
  n <- .elem_n(v)
  # `match()` against the few marker names is much cheaper than `unique()`
  # over a million shapes; the unknown ones are collected only to report them.
  if (anyNA(match(shape, names(.marker_codes)))) {
    bad <- setdiff(unique(shape), names(.marker_codes))
    cli::cli_abort(
      "Unknown point {.arg shape}: {.val {bad}}. Use {.or {names(.marker_codes)}}."
    )
  }
  v <- .recycle_elems(v, n)
  st <- .elem_style(gp, n, col, fill, lwd, lty, alpha)
  grob_points(
    x = v$x,
    y = v$y,
    size = v$size,
    shape = v$shape,
    sketch = sketch,
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n),
    efill = st$fill,
    ecol = st$col,
    elwd = st$lwd,
    elty = st$lty,
    ealpha = st$alpha
  )
}

#' @rdname grob
#' @param orientation Hexagon orientation: `"flat"` (default, flat top/bottom edge)
#'   or `"pointy"` (vertex at top). `size` is the circumradius (centre to vertex).
#' @export
vl_hexagon_grob <- function(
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
  orientation <- .check_choice(orientation, c("flat", "pointy"), "orientation")
  du <- .check_default_units(default_units)
  if (is.null(width) != is.null(height)) {
    cli::cli_abort("{.arg width} and {.arg height} must be supplied together.")
  }
  v <- list(
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    # `size` keeps its own physical default: a bare number is millimetres.
    size = .check_extent(.as_unit_arg(size, "size", "mm"), "size"),
    width = .check_extent(
      .as_unit_arg(width, "width", du, allow_null = TRUE),
      "width"
    ),
    height = .check_extent(
      .as_unit_arg(height, "height", du, allow_null = TRUE),
      "height"
    )
  )
  n <- .elem_n(v)
  v <- .recycle_elems(v, n)
  st <- .elem_style(gp, n, col, fill, lwd, lty, alpha)
  grob_hexagon(
    x = v$x,
    y = v$y,
    size = v$size,
    width = v$width,
    height = v$height,
    orientation = orientation,
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n),
    efill = st$fill,
    ecol = st$col,
    elwd = st$lwd,
    elty = st$lty,
    ealpha = st$alpha
  )
}

# The per-element style every batched mark takes: a constructor argument of
# each name, or a vector in `gp`, stored on the grob as `e<field>`.
.elem_fields <- c("col", "fill", "lwd", "lty", "alpha")

# The fields of a mark that is only stroked (segments, loops).
.stroke_fields <- c("col", "lwd", "lty", "alpha")

# The fields a text grob takes per label.
.text_fields <- c("col", "alpha", "fontsize", "fontface", "fontfamily")

# Every field some grob takes per element, each stored as `e<field>`.
.all_elem_fields <- c(.elem_fields, "fontsize", "fontface", "fontfamily")

# Whether a `gp` value is a per-element vector rather than one shared value.
# A numeric `lty` vector is one dash pattern (see `vl_gpar()`), so for `lty`
# only a character vector or a list counts.
.gp_per_elem <- function(v, field) {
  if (is.null(v) || .is_paint(v)) {
    return(FALSE)
  }
  if (identical(field, "lty")) {
    return(is.list(v) || (is.character(v) && length(v) > 1L))
  }
  length(v) > 1L
}

# Check the values of a per-element style field, naming `arg` in the error.
.check_elem_field <- function(v, field, arg, call) {
  switch(
    field,
    col = ,
    fill = .check_colour(v, arg, call = call),
    lwd = .check_range(v, arg, min = 0, allow_na = TRUE, call = call),
    alpha = .check_range(
      v,
      arg,
      min = 0,
      max = 1,
      allow_na = TRUE,
      call = call
    ),
    fontsize = .check_range(
      v,
      arg,
      min = 0,
      inclusive = c(FALSE, TRUE),
      allow_na = TRUE,
      call = call
    ),
    fontface = .check_fontface(v, arg, call = call),
    fontfamily = if (!is.character(v)) {
      cli::cli_abort(
        "{.arg {arg}} must be a character vector of font families.",
        call = call
      )
    },
    lty = for (l in unique(v)) {
      ok <- (length(l) == 1L && is.na(l)) ||
        !is.null(l) &&
          (length(l) == 1L || is.numeric(l)) &&
          !inherits(try(.encode_lty(l), silent = TRUE), "try-error")
      if (!ok) {
        cli::cli_abort(
          c(
            "{.arg {arg}} must give one line type per element.",
            i = "A line type is a name such as {.val dashed}, a code {.code 0:6}, a hex string such as {.val 44}, or (in a list) a numeric vector of dash lengths."
          ),
          call = call
        )
      }
    }
  )
  invisible(v)
}

# Per-element style for the batched marks. For each field in `fields`, an
# explicit argument wins, else a per-element vector in `gp` (see
# `.gp_per_elem()`); either must have length 1 or `n`. A vector becomes the
# grob's `e<field>` and its field leaves `gp`, whose single value it
# replaces; one value or a paint (gradient/pattern) goes into `gp` instead,
# so a one-style grob is stored exactly as before. `own` names the fields
# whose explicit argument stays per element even when it is one value (a
# segment's `col` strokes each segment on its own). An `lty` given per element
# is a list of line types: an atomic vector holds one line type per entry. A
# text grob's font fields (`fontsize`, `fontface`, `fontfamily`) follow the
# same rules. Returns `gp` and one entry per field given per element.
.elem_style <- function(
  gp,
  n,
  col = NULL,
  fill = NULL,
  lwd = NULL,
  lty = NULL,
  alpha = NULL,
  fields = .elem_fields,
  own = character(),
  fontsize = NULL,
  fontface = NULL,
  fontfamily = NULL,
  call = parent.frame()
) {
  given <- list(
    col = col,
    fill = fill,
    lwd = lwd,
    lty = lty,
    alpha = alpha,
    fontsize = fontsize,
    fontface = fontface,
    fontfamily = fontfamily
  )
  out <- list(gp = gp)
  for (f in fields) {
    v <- given[[f]]
    arg <- f
    explicit <- !is.null(v)
    if (!explicit) {
      v <- S7::prop(gp, f)
      arg <- paste0("gp$", f)
      if (!.gp_per_elem(v, f)) {
        next
      }
    }
    if (f %in% c("col", "fill") && .is_paint(v)) {
      S7::prop(out$gp, f) <- v
      next
    }
    if (identical(f, "lty")) {
      v <- if (is.list(v)) v else as.list(v)
    } else if (
      f %in% c("lwd", "alpha", "fontsize") && is.logical(v) && all(is.na(v))
    ) {
      v <- rep(NA_real_, length(v))
    }
    .check_elem_field(v, f, arg, call)
    if (identical(f, "fontface")) {
      v <- .check_fontface(v, arg, call = call)
    }
    .check_len1n(v, n, arg, call = call)
    if (length(v) == 1L && !(explicit && f %in% own)) {
      S7::prop(out$gp, f) <- if (is.list(v)) v[[1L]] else v
    } else {
      # A text grob keeps a base font size in gp, for `char` and `line` units
      # resolved against it: gp's own size, or the first of a gp vector, as
      # grid takes it (none when that is missing, so the default applies).
      S7::prop(out$gp, f) <- if (identical(f, "fontsize")) {
        .base_fontsize(S7::prop(gp, f))
      }
      out[f] <- list(rep_len(v, n))
    }
  }
  out
}

# The first of font sizes `v` when it is a finite number, else NULL.
.base_fontsize <- function(v) {
  v <- suppressWarnings(as.numeric(v[1L]))
  if (length(v) && is.finite(v)) v
}

# The constructors that take a per-element style.
.styled_marks <- c(
  "vl_rect_grob",
  "vl_roundrect_grob",
  "vl_circle_grob",
  "vl_points_grob",
  "vl_hexagon_grob",
  "vl_sector_grob",
  "vl_segments_grob",
  "vl_loop_grob"
)

# Any other grob draws in one style, so its `gp` style fields take one value
# each. Checked at construction so the error names the argument instead of
# coming from deep in the compile. `fields` are the ones to check: a text
# grob takes its colour and opacity per label, so it checks only the rest.
.check_gp_single <- function(
  gp,
  fn,
  fields = .elem_fields,
  call = parent.frame()
) {
  for (f in fields) {
    v <- S7::prop(gp, f)
    single <- if (identical(f, "lty")) {
      !.gp_per_elem(v, f)
    } else {
      is.null(v) || .is_paint(v) || length(v) == 1L
    }
    if (!single) {
      arg <- paste0("gp$", f)
      cli::cli_abort(
        c(
          "{.arg {arg}} must be a single value for {.fn {fn}}, not {length(v)}.",
          i = "Only the batched marks take one value per element: {.fn {(.styled_marks)}}."
        ),
        call = call
      )
    }
  }
  invisible(gp)
}

# An annular sector needs `r0 <= r1`. Only elements whose two radii share a
# unit (and offset) are comparable before render; mixed units resolve later.
.check_radii <- function(r0, r1, call = parent.frame()) {
  .check_extent(r0, "r0", call = call)
  .check_extent(r1, "r1", call = call)
  same <- vctrs::field(r0, "unit") == vctrs::field(r1, "unit") &
    vctrs::field(r0, "offset") == vctrs::field(r1, "offset")
  bad <- which(same & vctrs::field(r0, "value") > vctrs::field(r1, "value"))
  if (length(bad)) {
    # cli pluralises on the last value it interpolates, so the message names
    # one index and counts the rest instead of interpolating the vector.
    first <- bad[[1L]]
    more <- length(bad) - 1L
    cli::cli_abort(
      c(
        "{.arg r0} must not exceed {.arg r1} (the inner radius is inside the outer one).",
        x = "Element {first} has {.arg r0} > {.arg r1}.",
        i = if (more) "{more} more element{?s} {?does/do} too."
      ),
      call = call
    )
  }
  invisible()
}

#' @rdname grob
#' @param r0,r1 Inner and outer radius of each sector ([vl_unit()] or numeric,
#'   read in `default_units`; an `"npc"` radius is a fraction of the viewport's
#'   shorter side). `r0 = 0` gives a pie slice; `r0 == r1`
#'   gives an arc outline (stroke only, no fill).
#' @param theta0,theta1 Start and end angle of each sector, in **radians**, with 0
#'   at 3 o'clock and increasing counter-clockwise.
#' @param fill Fill colour of each element of a batched mark (see
#'   **Per-element style**): one colour, or one per element. `NULL` (default)
#'   uses `gp$fill`. A hexagon or sector without a fill fills nothing; it does
#'   not inherit one.
#' @details
#' `vl_sector_grob()` draws a batch of annular sectors (pie / donut / rose wedges) in a
#' single call. `fill` (or a colour vector in `gp$fill`) recycles per sector, as
#' does the stroke style. `r0` must not exceed `r1`.
#'
#' Passing `r0 == r1` gives an **open arc** (stroke only). Combined with an
#' absolute (`mm`) radius at a `"native"` centre and a [vl_arrow()], the radius is
#' resolved to a device length at render (like a marker `size`), so the arc tracks
#' an mm size at any page size or dpi; the arrowhead sits tangent to the outer arc's
#' end. (For node-link **self-loops**, prefer [vl_loop_grob()] — a teardrop, not a
#' ring.)
#' @export
vl_sector_grob <- function(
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
  du <- .check_default_units(default_units)
  v <- list(
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    r0 = .as_unit_arg(r0, "r0", du),
    r1 = .as_unit_arg(r1, "r1", du),
    theta0 = .check_finite_num(theta0, "theta0"),
    theta1 = .check_finite_num(theta1, "theta1")
  )
  n <- .elem_n(v)
  .check_arrow_fill(arrow, n)
  v <- .recycle_elems(v, n)
  .check_radii(v$r0, v$r1)
  st <- .elem_style(gp, n, col, fill, lwd, lty, alpha)
  grob_sector(
    x = v$x,
    y = v$y,
    r0 = v$r0,
    r1 = v$r1,
    theta0 = v$theta0,
    theta1 = v$theta1,
    arrow = arrow,
    sketch = sketch,
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n),
    efill = st$fill,
    ecol = st$col,
    elwd = st$lwd,
    elty = st$lty,
    ealpha = st$alpha
  )
}

#' @rdname grob
#' @param size Loop extent: an **absolute** [vl_unit()] (`mm`/`cm`/`in`/`pt`; a bare
#'   numeric is `mm`), resolved to a device length **at render** so the loop tracks
#'   a node's mm size at any page size/dpi. Nested loops on one vertex pass growing
#'   `size` (same `x`/`y`/`angle`) for concentric teardrops. Recycled per loop.
#' @param foot Node radius the loop's two **feet** attach at (an **absolute**
#'   [vl_unit()]; `0` = both feet at the vertex, like igraph). A positive `foot` puts
#'   the feet on the node's boundary so the loop visibly leaves and re-enters the
#'   node edge, and a directed loop's head lands on the boundary rather than under
#'   the marker. Recycled per loop.
#' @param angle Outward direction of the loop in **radians** (which way the teardrop
#'   bulges away from the vertex, e.g. away from the layout centroid).
#' @details
#' `vl_loop_grob()` draws **self-loops** for node-link diagrams as an igraph-style cubic
#' **Bézier teardrop**: it leaves the vertex `(x, y)` (a `"native"` anchor), bulges
#' out to `size` along `angle`, and returns, with an optional [vl_arrow()] head tangent
#' to the curve at the returning foot. `size` and `foot` are absolute and resolved to
#' device px **at render**, so the loop is a fixed physical size that scales with the
#' mm node markers — no native-per-mm estimation, exact at any figure size/dpi.
#' @export
vl_loop_grob <- function(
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
  du <- .check_default_units(default_units)
  v <- list(
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    # `size`/`foot` are absolute (a bare number is mm), whatever `default_units`.
    size = .check_cap(size, "size"),
    foot = .check_cap(foot, "foot"),
    angle = .check_finite_num(angle, "angle"),
    width = .check_range(width, "width", min = 0)
  )
  n <- .elem_n(v)
  .check_arrow_fill(arrow, n)
  v <- .recycle_elems(v, n)
  # A loop is a stroke: it has no fill.
  st <- .elem_style(gp, n, col, NULL, lwd, lty, alpha, fields = .stroke_fields)
  grob_loop(
    x = v$x,
    y = v$y,
    size = v$size,
    foot = v$foot,
    angle = v$angle,
    width = v$width,
    arrow = arrow,
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    ecol = st$col,
    elwd = st$lwd,
    elty = st$lty,
    ealpha = st$alpha,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n)
  )
}

#' @rdname grob
#' @param x0,y0,x1,y1 Segment start/end coordinates ([vl_unit()] or numeric,
#'   read in `default_units`).
#' @export
vl_segments_grob <- function(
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
  du <- .check_default_units(default_units)
  v <- list(
    x0 = .as_unit_arg(x0, "x0", du),
    y0 = .as_unit_arg(y0, "y0", du),
    x1 = .as_unit_arg(x1, "x1", du),
    y1 = .as_unit_arg(y1, "y1", du),
    # Caps and offset are absolute (a bare number is mm), whatever
    # `default_units`.
    start_cap = .check_cap(start_cap, "start_cap"),
    end_cap = .check_cap(end_cap, "end_cap"),
    offset = .check_cap(offset, "offset", nonneg = FALSE)
  )
  n <- .elem_n(v)
  .check_arrow_fill(arrow, n)
  v <- .recycle_elems(v, n)
  # An explicit style argument is per segment even when it is one value (each
  # segment stroked on its own); a vector in `gp` is per segment too.
  st <- .elem_style(
    gp,
    n,
    col,
    NULL,
    lwd,
    lty,
    alpha,
    fields = .stroke_fields,
    own = .stroke_fields
  )
  grob_segments(
    x0 = v$x0,
    y0 = v$y0,
    x1 = v$x1,
    y1 = v$y1,
    arrow = arrow,
    start_cap = v$start_cap,
    end_cap = v$end_cap,
    offset = v$offset,
    sketch = sketch,
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n),
    ecol = st$col,
    elwd = st$lwd,
    elty = st$lty,
    ealpha = st$alpha
  )
}

#' @rdname grob
#' @param id An optional semantic identifier, emitted by the SVG backend as
#'   `data-vellum-id` (for interactivity, accessibility, and testing; ignored
#'   by raster/PDF).
#' @param path_id **`vl_path_grob()` only**: groups points (one value per point)
#'   into closed sub-paths, as `id` does in grid's [grid::pathGrob()]: all
#'   points sharing a `path_id` form one sub-path (so a hole is a separate
#'   `path_id`), in first-appearance order. `NULL` makes a single sub-path. Before it existed,
#'   `id` did this; an `id` with one value per point still does, with a
#'   deprecation warning.
#' @param rule Fill rule: `"winding"` (non-zero, default) or `"evenodd"`.
#' @param col,lwd,lty,alpha Stroke colour, line width, line type and opacity
#'   of each element of a batched mark (see **Per-element style**): one value,
#'   or one per element. `NULL` (default) uses the value in `gp`. For
#'   [vl_text_grob()], `col` and `alpha` are each label's colour and opacity. An `lty`
#'   given per element holds one line type per entry: a character vector of
#'   names or hex strings, a vector of integer codes, or a list, which can
#'   also hold a numeric vector of dash lengths.
#'
#'   On `vl_segments_grob()` and `vl_loop_grob()` these are the whole style (they
#'   have no fill), and on `vl_segments_grob()` an explicit value strokes each
#'   segment on its own even when it is one value. Reach for them instead of
#'   building one grob per segment: varying width or colour that way costs an
#'   R-side grob each, which is the dominant expense on scenes made of many
#'   small marks. No backend can stroke segments differently in a single call,
#'   so the saving is in R, not in the output size.
#'
#'   These vary the width *per element*, so the width steps between segments
#'   and the joins show. For width varying smoothly *along* one line, with no
#'   joins to give it away, see `lwd_profile` in [vl_stroke_to_path()].
#' @section Per-element style:
#' The batched marks, `vl_rect_grob()`, `vl_roundrect_grob()`, `vl_circle_grob()`,
#' `vl_points_grob()`, `vl_hexagon_grob()`, `vl_sector_grob()`, `vl_segments_grob()` and
#' `vl_loop_grob()`, take `col`, `fill`, `lwd`, `lty` and `alpha` per element
#' (segments and loops have no `fill`). Each is one value or one per element,
#' recycled to the element count, and comes from the argument of that name or,
#' when that is `NULL`, from `gp`: a colour, width or opacity vector in `gp`, or
#' a character vector or list of line types in `gp$lty` (a numeric `gp$lty` is
#' one dash pattern), is taken per element too. Any other length is an error
#' that names the argument, raised when the grob is built.
#'
#' One value is the same as setting it in `gp`, so a one-style grob is stored
#' and drawn exactly as one built with `gp` alone. A batch whose elements
#' differ in style stays one grob and paints its elements in order, so
#' overlapping elements stack as they are listed. An element's `alpha`
#' multiplies the alpha of the viewports above it, as `gp$alpha` does. A
#' missing value (`NA`) draws nothing for a colour, a width or a line type, and
#' keeps the opacity of the enclosing viewports for `alpha`.
#'
#' [vl_text_grob()] takes `col`, `alpha`, `fontsize`, `fontface` and
#' `fontfamily` per label under the same rules: an argument of that name or a
#' vector in `gp`, of length 1 or one per label. A label with a missing
#' `fontsize` or `col` draws nothing. A `gp$fontsize` per label is scaled by
#' `gp$cex`, and `gp$fontweight` applies to every label. Auto-fit (`fit`)
#' picks one size for every label, so it needs one font. A `"char"` or
#' `"line"` unit resolved against such a grob (see [vl_unit()]) uses its base
#' size: the first of a `gp$fontsize` vector, as grid does, or a single
#' `gp$fontsize` given with per-label `fontsize`, else the default 12 pt; a
#' missing one also falls back to 12 pt. A list of labels counts one element per
#' label; a single [vl_md()] or [vl_tex()] label is drawn at every position. Labels
#' with a size per label are shaped at their size rounded to 1/64 pt and scaled
#' to it, so a continuous size per label costs one shaping pass per 1/64 pt
#' rather than one per label. Each glyph keeps its exact size. Its position
#' is no less accurate than shaping at the exact size: HarfBuzz rounds every
#' advance to 1/64 pt at whatever size it shapes, and those roundings add up
#' along a label either way. Against the font's unrounded advances, the end
#' of a 40-character label between 6 and 30 pt lands within about 0.25 pt
#' when shaped this way, and within about 0.4 pt when shaped at its exact
#' size.
#'
#' The other grobs draw in one style, so a vector in their `gp` is an error.
#' @param key Optional data key(s): one per element for the batched marks
#'   (points, circles, rects, rounded rects, hexagons, sectors, segments,
#'   loops, text labels), recycled to the element count like `fill`, and one
#'   for a grob that draws one shape (lines, polygons, paths, Béziers, splines,
#'   rasters, text along a path). Every grob takes one. Emitted by the SVG
#'   backend as `data-key` on each element and surfaced by [vl_scene_model()],
#'   [vl_nearest()] and [vl_brush()] — the join key a host uses to map an
#'   interaction back to a datum — and the identity an animation pairs marks
#'   by. `NULL` (default) emits nothing (a static render is unchanged).
#'   Ignored by raster/PDF. Character or integer keys are used as they are; a
#'   whole double key below 2^53 is written in full, without an exponent (`1e5`
#'   is `"100000"`), and any other double as by [as.character()] (`0.1 + 0.2`
#'   is `"0.3"`).
#' @param meta Optional free-form per-element metadata, one record per
#'   element as for `key`: a
#'   list with one entry (record) per element (recycled), e.g. tooltip text or
#'   field values, or a data frame with one row per element and one column per
#'   field (columnar, cheaper for many elements; row `i` stands for the record
#'   of its values, a `NULL` list-column entry leaving its field out). It never
#'   reaches the backend (nothing drawn changes); it rides on the scene and is
#'   returned by [vl_scene_model()]. `NULL` (default) = none.
#' @export
vl_path_grob <- function(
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
  .check_gp_single(gp, "vl_path_grob")
  rule <- .check_choice(rule, c("winding", "evenodd"), "rule")
  du <- .check_default_units(default_units)
  n <- .coord_n(x, y)
  # `id` once grouped the points into sub-paths. One value per point is still
  # read that way; one value is the semantic id every other grob takes.
  if (is.null(path_id) && length(id) > 1L && length(id) == n) {
    .deprecated_path_id(rlang::caller_env())
    path_id <- id
    id <- NULL
  }
  .check_semantic_id(id)
  v <- .recycle_elems(
    list(x = .as_unit_arg(x, "x", du), y = .as_unit_arg(y, "y", du)),
    n
  )
  xu <- v$x
  yu <- v$y
  if (is.null(path_id)) {
    nper <- n
  } else {
    if (length(path_id) != n) {
      cli::cli_abort("{.arg path_id} must have one value per point ({n}).")
    }
    grp <- match(path_id, unique(path_id)) # group index in first-appearance order
    ord <- order(grp, seq_along(grp)) # stable: gather each id's points together
    xu <- xu[ord]
    yu <- yu[ord]
    nper <- tabulate(grp)
  }
  grob_path(
    x = xu,
    y = yu,
    nper = as.integer(nper),
    rule = rule,
    sketch = sketch,
    gp = gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, 1L),
    meta = .recycle_meta(meta, 1L)
  )
}

# Warn that `vl_path_grob()` read an `id` with one value per point as `path_id`.
# Soft: only code run outside a package (a script, the console) or in vellum's
# own tests is told, so a package that still passes `id` does not warn its
# users.
.deprecated_path_id <- function(env) {
  lifecycle::deprecate_soft(
    "0.21.0",
    "vl_path_grob(id = 'should not group points into sub-paths')",
    "vl_path_grob(path_id)",
    details = "`id` is now the semantic id, as in every other grob.",
    user_env = env
  )
}

# A semantic id is one value (or none).
.check_semantic_id <- function(id, call = parent.frame()) {
  if (length(id) > 1L) {
    cli::cli_abort(
      "{.arg id} must be a single value, not {length(id)}.",
      call = call
    )
  }
  invisible(id)
}

#' @rdname grob
#' @param image A raster image. Either a [grDevices::as.raster()]-compatible
#'   object — a matrix/array of colours or greyscale values, or a `raster` — or a
#'   **path to a PNG file**, decoded in the Rust backend so no R image package is
#'   needed. A numeric RGB/RGBA array in `[0, 1]` (what `png::readPNG()` returns)
#'   takes a fast path that skips the per-pixel colour-string round-trip
#'   `as.raster()` would otherwise do; the pixels are identical either way.
#' @param interpolate Smoothly interpolate when scaling (default `TRUE`)? `FALSE`
#'   keeps hard pixel edges.
#' @export
vl_raster_grob <- function(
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
  du <- .check_default_units(default_units)
  px <- .image_to_rgba(image)
  grob_raster(
    rgba = px$rgba,
    iw = px$iw,
    ih = px$ih,
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    width = .as_unit_arg(width, "width", du),
    height = .as_unit_arg(height, "height", du),
    interpolate = isTRUE(interpolate),
    gp = gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, 1L),
    meta = .recycle_meta(meta, 1L)
  )
}

#' @rdname grob
#' @param label Character string(s) to draw, a rich label ([vl_md()], [vl_tex()]),
#'   or a list of labels, one per position. A list may mix rich labels with
#'   plain strings, which are drawn literally (no markup is read).
#' @param just Justification: `c(hjust, vjust)` as names (`"left"`, `"centre"`,
#'   `"right"`, `"bottom"`, `"top"`) or numbers in `[0, 1]`.
#' @param rot Rotation in degrees, counter-clockwise. A text label turns about
#'   its anchor; a [vl_roundrect_grob()] box turns about its centre, one angle or
#'   one per box, so a batch of turned label boxes is one grob.
#' @param align Alignment of lines within the box: `"left"` (default),
#'   `"centre"`/`"center"`, `"right"`, or `"justify"` (flush both edges, last
#'   line of each paragraph left as-is). Without a `width`, the lines of a
#'   multi-line label align within its widest line, and `"justify"` sets them
#'   left.
#' @param fit Auto-fit sizing. `FALSE` (default) keeps `gp$fontsize`. `TRUE`
#'   shrinks the font — never grows it — until the wrapped block fits
#'   `width` × `height`, down to a floor of 4 pt; a number sets that floor
#'   instead. Requires `width`, and one font for every label.
#' @param fontsize,fontface,fontfamily **`vl_text_grob()` only**: each label's
#'   font size (points), face and family (see **Per-element style**): one
#'   value, or one per label. `NULL` (default) uses the value in `gp`.
#' @export
vl_text_grob <- function(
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
  .check_gp_single(gp, "vl_text_grob", setdiff(.elem_fields, .text_fields))
  du <- .check_default_units(default_units)
  # Rich labels (one, or a list of them: one per datum) pass through
  # untouched -- plain strings in such a list are drawn literally; everything
  # else coerces to character.
  if (.is_mixed_label_list(label)) {
    label <- .as_label_list(label)
  }
  if (!.is_rich_label(label)) {
    label <- as.character(label)
  }
  align <- match.arg(align, c("left", "centre", "center", "right", "justify"))
  if (!isFALSE(fit) && is.null(width)) {
    cli::cli_abort("{.arg fit} needs a {.arg width} to fit into.")
  }
  x <- .as_unit_arg(x, "x", du)
  y <- .as_unit_arg(y, "y", du)
  n <- .text_n(label, x, y)
  .check_just(just)
  # A non-finite angle is allowed: that label is left out, as one at a
  # non-finite position is.
  if (!is.numeric(rot) && !(is.logical(rot) && all(is.na(rot)))) {
    cli::cli_abort(
      "{.arg rot} must be numbers of degrees, not {.obj_type_friendly {rot}}."
    )
  }
  .check_len1n(rot, n, "rot")
  st <- .elem_style(
    gp,
    n,
    col = col,
    alpha = alpha,
    fontsize = fontsize,
    fontface = fontface,
    fontfamily = fontfamily,
    fields = .text_fields
  )
  if (!isFALSE(fit)) {
    font <- intersect(c("fontsize", "fontface", "fontfamily"), names(st))
    if (length(font)) {
      cli::cli_abort(c(
        "{.arg fit} picks one font size for every label, so {.arg {font[1]}} must be a single value.",
        i = "Give {.arg {font[1]}} one value, or draw each style as its own {.fn vl_text_grob}."
      ))
    }
  }
  grob_text(
    label = label,
    x = x,
    y = y,
    just = as.character(just),
    rot = as.numeric(rot),
    width = .abs_mm(
      .as_unit_arg(width, "width", du, allow_null = TRUE),
      "width"
    ),
    height = .abs_mm(
      .as_unit_arg(height, "height", du, allow_null = TRUE),
      "height"
    ),
    align = align,
    fit = if (isFALSE(fit)) {
      NA_real_
    } else if (isTRUE(fit)) {
      4
    } else {
      as.numeric(fit)
    },
    gp = st$gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, n),
    meta = .recycle_meta(meta, n),
    ecol = st$col,
    ealpha = st$alpha,
    efontsize = st$fontsize,
    efontface = st$fontface,
    efontfamily = st$fontfamily
  )
}

#' Text set along a path
#'
#' `vl_text_path_grob()` places a label along a polyline baseline instead of at a
#' point: each glyph keeps the pen position shaping gave it and is drawn at that
#' distance along the path, rotated to the local tangent. Use it for labels that
#' follow an arc, a contour, a river or a curved axis.
#'
#' The path is a sequence of points, exactly like [vl_lines_grob()] — pass the
#' output of [vl_bezier_grob()]-style control points already flattened, or any
#' polyline. Arc length is measured on the *rendered* path, so the result adapts
#' to the viewport the grob is drawn in.
#'
#' `just` does double duty: the horizontal component slides the run along the
#' baseline (`"left"` starts at the first point, `"centre"` centres it,
#' `"right"` ends at the last), and the vertical component positions the glyphs
#' against the baseline as it would for ordinary text. For finer control of the
#' standoff — a label riding just above a curve rather than sitting on it — use
#' `offset`.
#'
#' Glyphs follow the tangent, as in SVG `textPath`: a label on the underside
#' of a closed curve reads upside-down. That is the honest result of the
#' geometry, and the fix is to reverse the path rather than the glyphs — set the
#' lower arc as a second `vl_text_path_grob()` whose points run the other way.
#'
#' Glyphs are placed one per character. For Latin text that is exact; scripts
#' where shaping produces a different number of glyphs than characters (Arabic,
#' Devanagari, and ligature-heavy fonts) will still draw, but the per-glyph
#' text recovered by PDF copy-paste and by SVG native text degrades to the whole
#' label on the first glyph.
#'
#' @inheritParams grob
#' @param label A single character string.
#' @param x,y The baseline path, as [vl_unit()] or numeric vectors (read in
#'   `default_units`) of equal length.
#' @param offset Perpendicular standoff from the baseline in points; positive is
#'   to the left of the direction of travel.
#' @return A grob.
#' @examples
#' th <- seq(pi, 0, length.out = 60)
#' vl_scene(4, 2.2, dpi = 96, bg = "white") |>
#'   vl_draw(vl_text_path_grob(
#'     "text that follows a curve",
#'     x = 0.5 + 0.42 * cos(th), y = 0.15 + 0.7 * sin(th),
#'     offset = 3, gp = vl_gpar(fontsize = 13)
#'   ))
#' @export
vl_text_path_grob <- function(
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
  .check_gp_single(gp, "vl_text_path_grob")
  du <- .check_default_units(default_units)
  label <- as.character(label)
  if (length(label) != 1L) {
    cli::cli_abort("{.arg label} must be a single string; got {length(label)}.")
  }
  grob_textpath(
    label = label,
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    just = as.character(just),
    offset = as.numeric(offset),
    gp = gp,
    name = name,
    vp = vp,
    id = id,
    role = role,
    keys = .recycle_keys(key, 1L),
    meta = .recycle_meta(meta, 1L)
  )
}

# Resolve a text-box dimension to millimetres, insisting it be a single
# absolute length. NULL stays NA (unset). The box is one per grob (wrapping is
# done per label against the same width), so a vector is an error rather than
# silently using its first element.
.abs_mm <- function(u, arg, call = parent.frame()) {
  if (is.null(u)) {
    return(NA_real_)
  }
  .abs_length_mm(
    u,
    arg,
    why = "Text is wrapped when the grob is built, and {.val npc}/{.val native} have no size until render time.",
    call = call
  )
}

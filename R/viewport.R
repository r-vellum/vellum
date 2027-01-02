#' Viewports and layouts
#'
#' A `viewport` is a rectangular region that establishes its own coordinate
#' systems (its `xscale`/`yscale` for `"native"` units), optionally rotated,
#' clipped, and carrying inheritable graphical parameters. Push one onto a scene
#' with [vl_push()]. A viewport may define a row/column [vl_grid_layout()]; child
#' viewports are then placed into cells via `row`/`col`.
#'
#' The group effects (`mask`, `alpha`, `blend`, `blur`, `shadow`) apply the
#' same way whether the viewport is pushed with [vl_push()] or given as a single
#' grob's own `vp`.
#'
#' @param x,y Centre of the viewport ([vl_unit()] or numeric, in the parent).
#' @param width,height Size ([vl_unit()] or numeric, in the parent).
#' @param xscale,yscale Length-2 native coordinate ranges of finite numbers
#'   (the ends may be reversed to flip an axis). A zero-width range such as
#'   `c(1, 1)` has no native extent; it resolves as `c(0, 1)`.
#' @param angle Rotation in degrees, counter-clockwise about the centre.
#' @param clip Clip drawing to this viewport: `TRUE`/`FALSE` for the viewport
#'   rectangle, or a [vl_polygon_grob()]/[vl_path_grob()] (in this viewport's
#'   coordinates) to clip to an arbitrary path.
#' @param gp Inheritable graphical parameters, from [vl_gpar()].
#' @param layout An optional [vl_grid_layout()].
#' @param row,col Cell (1-based) of the parent's layout to place into.
#' @param rowspan,colspan Number of cells to span.
#' @param mask An optional mask: a grob (or list of grobs), or a [vl_as_mask()]
#'   result. The viewport's contents are rendered as an isolated layer and the
#'   mask modulates their visibility.
#' @param alpha Optional group opacity in `[0, 1]`. The viewport's contents are
#'   composited as a single isolated layer at this opacity, so overlapping
#'   elements do not accumulate (unlike per-element `vl_gpar(alpha=)`). `NULL`
#'   (default) means fully opaque.
#' @param blend Optional blend mode for compositing the viewport's contents (as an
#'   isolated layer) onto the backdrop below it. One of `"normal"` (default),
#'   `"multiply"`, `"screen"`, `"overlay"`, `"darken"`, `"lighten"`,
#'   `"color-dodge"`, `"color-burn"`, `"hard-light"`, `"soft-light"`,
#'   `"difference"`, `"exclusion"`, `"hue"`, `"saturation"`, `"color"`, or
#'   `"luminosity"` (the CSS `mix-blend-mode` set). `NULL`/`"normal"` is ordinary
#'   over-compositing.
#' @param blur Optional Gaussian blur radius in points, applied to the
#'   viewport's contents as one isolated layer. Because it is a *group* effect,
#'   overlapping shapes inside the viewport blur together rather than each
#'   blurring over the others. `NULL`/`0` (default) means no blur. Raster
#'   convolves it; SVG emits a native `feGaussianBlur` and stays vector; PDF has
#'   no filter model and warns.
#' @param shadow Optional drop shadow from [vl_shadow()], cast by the viewport's
#'   contents as one silhouette. A shadow with no offset is a glow. Same
#'   per-backend behaviour as `blur`.
#' @param name Optional name (for [vl_edit_node()]).
#' @param meta Optional free-form metadata for this viewport (any R object,
#'   default `NULL`). Like a grob's `meta`, it never crosses to the rendering
#'   backend --- it rides on the R scene and surfaces, for a *named* viewport, as
#'   the `meta` column of `vl_scene_model()`'s `panels` table. A host (e.g.
#'   `vellumwidget`) reads it; `vellum` neither inspects nor validates it. This is
#'   the panel-level counterpart of the per-element grob `meta` channel, intended
#'   for panel-scoped conventions such as axis/scale descriptors.
#' @param pannable Emit this named panel as a **clip-stable pannable group**
#'   (default `FALSE`): an outer `<g data-vellum-panel>` carrying the panel's clip
#'   (untransformed, so the clip stays fixed) wrapping an inner
#'   `<g data-vellum-pan>` that holds the content. A host (e.g. `vellumwidget`) can
#'   set a `transform` on the inner group to pan/zoom the marks while the clip and
#'   the surrounding axes stay put. SVG only; requires a named viewport. No effect
#'   on the rendered (static) output — the extra inner group is inert until a host
#'   transforms it.
#' @param cache Repaint boundary (`TRUE`/`FALSE`, default `FALSE`). Flag this
#'   viewport's subtree as a cached sub-raster: on render it is rasterised once to
#'   its own layer and, on later renders where the subtree is **unchanged**, the
#'   cached pixels are composited instead of re-drawing the subtree. This makes
#'   partial redraw cheap — highlight/hover ([vl_edit_node()] one element and
#'   re-render) or animation (one subtree changes, others static) re-rasterise
#'   only what changed. Raster/[vl_display()] only; SVG/PDF ignore it and render the
#'   subtree as vector (no fidelity loss). The subtree is drawn into its own
#'   8-bit layer, so its pixels can differ from drawing it inline: by a channel
#'   step or two at anti-aliased edges on an opaque page, and on a translucent
#'   page by up to about four, inside shapes too. Ignored when the viewport also
#'   sets a non-normal `blend` (a blend needs the live backdrop). Ignored on a grob's
#'   own viewport (`vp =` on a single grob): a repaint boundary caches a pushed
#'   viewport's subtree. See [vl_clear_render_cache()].
#' @param default_units Unit a bare numeric `x`, `y`, `width` or `height` is
#'   read in, as grid's `default.units`. Defaults to `"npc"` (fractions of the
#'   parent), as in every grob constructor. `width` resolves against the
#'   parent's width and `height` against its height.
#' @return A `viewport` object.
#' @examples
#' vl_viewport(xscale = c(0, 10), yscale = c(0, 100))
#' @export
vl_viewport <- function(
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  xscale = c(0, 1),
  yscale = c(0, 1),
  angle = 0,
  clip = FALSE,
  gp = vl_gpar(),
  layout = NULL,
  row = NULL,
  col = NULL,
  rowspan = 1,
  colspan = 1,
  mask = NULL,
  alpha = NULL,
  blend = NULL,
  blur = NULL,
  shadow = NULL,
  name = NULL,
  meta = NULL,
  pannable = FALSE,
  cache = FALSE,
  default_units = "npc"
) {
  du <- .check_default_units(default_units)
  .check_cell(row, "row")
  .check_cell(col, "col")
  .check_cell(rowspan, "rowspan", allow_null = FALSE)
  .check_cell(colspan, "colspan", allow_null = FALSE)
  if (
    !is.null(alpha) &&
      (!is.numeric(alpha) ||
        length(alpha) != 1L ||
        is.na(alpha) ||
        alpha < 0 ||
        alpha > 1)
  ) {
    cli::cli_abort(
      "{.arg alpha} must be a single number in {.val {c(0, 1)}} or NULL."
    )
  }
  if (!is.null(blend)) {
    blend <- .check_choice(blend, names(.blend_codes), "blend")
  }
  .check_scalar(cache, "cache", "logical")
  .check_scalar(pannable, "pannable", "logical")
  .check_scalar(angle, "angle", "numeric")
  .check_range(angle, "angle")
  xscale <- .check_scale(xscale, "xscale")
  yscale <- .check_scale(yscale, "yscale")
  .check_number(blur, "blur", min = 0, allow_inf = TRUE, allow_null = TRUE)
  if (!isTRUE(clip) && !isFALSE(clip) && !S7::S7_inherits(clip, grob)) {
    cli::cli_abort(
      "{.arg clip} must be {.code TRUE}, {.code FALSE} or a path-like grob, not {.obj_type_friendly {clip}}."
    )
  }
  if (!is.null(layout) && !S7::S7_inherits(layout, class_grid_layout)) {
    cli::cli_abort(
      "{.arg layout} must be {.code NULL} or a layout from {.fn vl_grid_layout}, not {.obj_type_friendly {layout}}."
    )
  }
  .check_vp_mask(mask)
  .check_string(name, "name")
  width <- .check_extent(.as_unit_arg(width, "width", du), "width")
  height <- .check_extent(.as_unit_arg(height, "height", du), "height")
  class_viewport(
    x = .as_unit_arg(x, "x", du),
    y = .as_unit_arg(y, "y", du),
    width = width,
    height = height,
    xscale = as.numeric(xscale),
    yscale = as.numeric(yscale),
    angle = as.numeric(angle),
    clip = clip,
    gp = gp,
    layout = layout,
    row = row,
    col = col,
    rowspan = as.integer(rowspan),
    colspan = as.integer(colspan),
    mask = mask,
    alpha = alpha,
    blend = blend,
    blur = blur,
    shadow = shadow,
    name = name,
    meta = meta,
    pannable = as.logical(pannable),
    cache = cache
  )
}

# A viewport `mask`: NULL, a `vl_as_mask()` result, a grob, or a plain list of
# grobs, as `.encode_mask()` reads it at render.
.check_vp_mask <- function(mask, call = parent.frame()) {
  if (is.null(mask) || inherits(mask, "vellum_mask")) {
    return(invisible(mask))
  }
  is_g <- function(g) S7::S7_inherits(g, grob)
  ok <- is_g(mask) ||
    (is.list(mask) &&
      !S7::S7_inherits(mask) &&
      all(vapply(mask, is_g, logical(1))))
  if (!ok) {
    cli::cli_abort(
      "{.arg mask} must be {.code NULL}, a grob, a list of grobs or a {.fn vl_as_mask} result, not {.obj_type_friendly {mask}}.",
      call = call
    )
  }
  invisible(mask)
}

# A layout cell index or span: a single whole number >= 1 (or NULL when
# `allow_null`).
.check_cell <- function(v, arg, allow_null = TRUE, call = parent.frame()) {
  if (is.null(v) && allow_null) {
    return(invisible())
  }
  if (!is.numeric(v) || length(v) != 1L || is.na(v) || v < 1 || v != round(v)) {
    cli::cli_abort(
      "{.arg {arg}} must be a single positive whole number (1-based){if (allow_null) ' or NULL' else ''}.",
      call = call
    )
  }
  invisible()
}

# Blend-mode codes. Part of the R<->Rust ABI: MUST match `BlendKind::from_code`
# in `src/rust/src/render.rs`.
.blend_codes <- c(
  normal = 0L,
  multiply = 1L,
  screen = 2L,
  overlay = 3L,
  darken = 4L,
  lighten = 5L,
  `color-dodge` = 6L,
  `color-burn` = 7L,
  `hard-light` = 8L,
  `soft-light` = 9L,
  difference = 10L,
  exclusion = 11L,
  hue = 12L,
  saturation = 13L,
  color = 14L,
  luminosity = 15L
)

class_viewport <- S7::new_class(
  "class_viewport",
  package = "vellum",
  properties = list(
    x = .unit_prop(),
    y = .unit_prop(),
    width = .unit_prop("vl_unit(1, \"npc\")"),
    height = .unit_prop("vl_unit(1, \"npc\")"),
    xscale = S7::new_property(S7::class_double, default = quote(c(0, 1))),
    yscale = S7::new_property(S7::class_double, default = quote(c(0, 1))),
    angle = S7::new_property(S7::class_double, default = 0),
    clip = S7::new_property(S7::class_any, default = FALSE),
    gp = S7::new_property(vl_gpar, default = quote(vl_gpar())),
    layout = S7::new_property(S7::class_any, default = NULL),
    row = S7::new_property(S7::class_any, default = NULL),
    col = S7::new_property(S7::class_any, default = NULL),
    rowspan = S7::new_property(S7::class_integer, default = 1L),
    colspan = S7::new_property(S7::class_integer, default = 1L),
    mask = S7::new_property(S7::class_any, default = NULL),
    alpha = S7::new_property(S7::class_any, default = NULL),
    blend = S7::new_property(S7::class_any, default = NULL),
    blur = S7::new_property(S7::class_any, default = NULL),
    shadow = S7::new_property(S7::class_any, default = NULL),
    name = S7::new_property(S7::class_any, default = NULL),
    meta = S7::new_property(S7::class_any, default = NULL),
    pannable = S7::new_property(S7::class_logical, default = FALSE),
    cache = S7::new_property(S7::class_logical, default = FALSE)
  )
)

#' @rdname vl_viewport
#' @param widths,heights Track sizes as a [vl_unit()] vector. Use `"null"` units for
#'   flexible tracks that share leftover space in proportion to their value.
#' @param respect Logical; if `TRUE`, lock the layout's aspect grid-style: one unit
#'   of `"null"` width is forced to the same physical (device) size as one unit of
#'   `"null"` height. The axis whose `null` unit would be larger shrinks to match
#'   and the whole grid is centered in its parent (so absolute gutter tracks stay
#'   attached to the flexible cells). Encode a desired cell aspect in the `null`
#'   track weights — a cell of `null` width-weight `w` by height-weight `h` then
#'   renders with device aspect `w:h`. Default `FALSE` (tracks just fill the
#'   parent). This is how a fixed-aspect panel (e.g. `coord_fixed()`, maps) is
#'   built on top of vellum.
#' @return `vl_grid_layout()`: a layout object.
#' @export
vl_grid_layout <- function(
  widths = vl_unit(1, "null"),
  heights = vl_unit(1, "null"),
  respect = FALSE
) {
  tracks <- list(widths = widths, heights = heights)
  for (arg in names(tracks)) {
    u <- tracks[[arg]]
    if (!vl_is_unit(u)) {
      cli::cli_abort(
        c(
          "{.arg {arg}} must be a {.fn vl_unit} vector, not {.obj_type_friendly {u}}.",
          i = "For flexible tracks use {.code vl_unit(c(1, 2), \"null\")}."
        )
      )
    }
  }
  if (length(respect) != 1L || is.na(respect) || !is.logical(respect)) {
    cli::cli_abort("{.arg respect} must be a single {.cls logical}.")
  }
  class_grid_layout(widths = widths, heights = heights, respect = respect)
}

class_grid_layout <- S7::new_class(
  "class_grid_layout",
  package = "vellum",
  properties = list(
    widths = S7::new_property(S7::new_S3_class("vellum_unit")),
    heights = S7::new_property(S7::new_S3_class("vellum_unit")),
    respect = S7::new_property(S7::class_logical, default = FALSE)
  )
)

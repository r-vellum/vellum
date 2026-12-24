#' Constructors without argument checks (internal API)
#'
#' @description
#' Internal API for vellumplot: these functions may change or go away without
#' notice, and other code should not use them.
#'
#' `new_vl_gpar()`, `new_vl_unit()`, `new_vl_viewport()` and `new_vl_text_grob()`
#' take the arguments of [vl_gpar()], [vl_unit()], [vl_viewport()] and
#' [vl_text_grob()] and build the same object, but skip the argument checks and
#' the S7 validation. A caller that builds many of them from inputs it has
#' already checked (a plot's axes, gridlines and panels) saves most of their
#' cost. A wrong input is not caught here; it fails later, at render time, or
#' draws something other than intended. `new_vl_unit()` and `new_vl_text_grob()`
#' hand anything beyond their plain case (a derived unit, a text grob set in a
#' box or styled per label) to the checked constructor. Once per session they
#' are compared with the checked constructors on default inputs; if they build
#' anything else (an S7 release that stores objects differently, say), every
#' call goes to the checked constructor.
#'
#' @inheritParams vl_gpar
#' @inheritParams vl_viewport
#' @inheritParams vl_text_grob
#' @param values,units As in [vl_unit()].
#' @return As the checked constructor.
#' @keywords internal
#' @name vellum-unchecked
NULL

# The object `S7::new_object()` gives of class `cls` with property values
# `args` (all of the class's properties, in its constructor's order), without
# validating them. Only for classes whose properties have no setters, so every
# value is stored as an attribute of its own name. The attributes S7 puts
# before the properties (the class vector it dispatches on, its own class
# reference and version) are copied once from a default instance, so the
# result does not depend on how an S7 version names them.
.s7_meta <- new.env(parent = emptyenv())
.s7_build <- function(cls, args) {
  meta <- .s7_meta[[cls@name]]
  if (is.null(meta)) {
    a <- attributes(cls())
    meta <- a[!names(a) %in% names(cls@properties)]
    .s7_meta[[cls@name]] <- meta
  }
  object <- S7::S7_object()
  attributes(object) <- c(meta, args)
  object
}

# Whether the unchecked constructors build what the checked ones do. They
# store each property as an attribute of its own name next to S7's attributes
# copied from a default instance; an S7 release that stored objects otherwise
# would make them build something else. So they are compared with the checked
# constructors once per session, on default inputs, and every unchecked
# constructor hands its call to the checked one if any of them differs.
.unchecked <- new.env(parent = emptyenv())
.unchecked_ok <- function() {
  ok <- .unchecked$ok
  if (is.null(ok)) {
    # The comparison builds through the unchecked path itself.
    .unchecked$ok <- TRUE
    ok <- tryCatch(
      identical(new_vl_gpar(), vl_gpar()) &&
        identical(new_vl_unit(c(1, 2), "mm"), vl_unit(c(1, 2), "mm")) &&
        identical(new_vl_viewport(), vl_viewport()) &&
        identical(new_vl_text_grob("a"), vl_text_grob("a")),
      error = function(e) FALSE
    )
    .unchecked$ok <- ok
  }
  ok
}

#' @rdname vellum-unchecked
#' @export
new_vl_gpar <- function(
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
  fontweight = NULL
) {
  if (!.unchecked_ok()) {
    return(vl_gpar(
      col = col,
      fill = fill,
      lwd = lwd,
      alpha = alpha,
      lty = lty,
      lineend = lineend,
      linejoin = linejoin,
      linemitre = linemitre,
      fontfamily = fontfamily,
      fontface = fontface,
      fontsize = fontsize,
      cex = cex,
      lineheight = lineheight,
      halo_col = halo_col,
      halo_width = halo_width,
      features = features,
      antialias = antialias,
      crisp = crisp,
      dash_phase = dash_phase,
      fontweight = fontweight
    ))
  }
  # A face given by number and a weight given by name are stored as
  # `vl_gpar()` stores them.
  if (is.numeric(fontface)) {
    fontface <- .check_fontface(fontface)
  }
  if (!is.null(fontweight)) {
    fontweight <- .check_fontweight(fontweight)
  }
  .s7_build(
    vl_gpar,
    list(
      col = col,
      fill = fill,
      lwd = lwd,
      alpha = alpha,
      lty = lty,
      lineend = lineend,
      linejoin = linejoin,
      linemitre = linemitre,
      fontfamily = fontfamily,
      fontface = fontface,
      fontweight = fontweight,
      fontsize = fontsize,
      cex = cex,
      lineheight = lineheight,
      halo_col = halo_col,
      halo_width = halo_width,
      features = features,
      antialias = antialias,
      crisp = crisp,
      dash_phase = dash_phase
    )
  )
}

#' @rdname vellum-unchecked
#' @export
new_vl_unit <- function(values, units = "npc") {
  n <- length(values)
  code <- .unit_codes[units]
  if (
    n == 0L ||
      !.unchecked_ok() ||
      !is.double(values) ||
      is.object(values) ||
      anyNA(code) ||
      !length(units) %in% c(1L, n)
  ) {
    return(vl_unit(values, units))
  }
  new_unit(values, rep_len(unname(code), n))
}

# `x` as a unit, numbers read in `default_units`, as `.as_unit_arg()` takes it.
.as_unit_fast <- function(x, default_units) {
  if (vl_is_unit(x)) x else new_vl_unit(as.double(x), default_units)
}

#' @rdname vellum-unchecked
#' @export
new_vl_viewport <- function(
  x = 0.5,
  y = 0.5,
  width = 1,
  height = 1,
  xscale = c(0, 1),
  yscale = c(0, 1),
  angle = 0,
  clip = FALSE,
  gp = new_vl_gpar(),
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
  if (!.unchecked_ok()) {
    return(vl_viewport(
      x = x,
      y = y,
      width = width,
      height = height,
      xscale = xscale,
      yscale = yscale,
      angle = angle,
      clip = clip,
      gp = gp,
      layout = layout,
      row = row,
      col = col,
      rowspan = rowspan,
      colspan = colspan,
      mask = mask,
      alpha = alpha,
      blend = blend,
      blur = blur,
      shadow = shadow,
      name = name,
      meta = meta,
      pannable = pannable,
      cache = cache,
      default_units = default_units
    ))
  }
  if (!is.null(blend)) {
    blend <- .check_choice(blend, names(.blend_codes), "blend")
  }
  .s7_build(
    class_viewport,
    list(
      x = .as_unit_fast(x, default_units),
      y = .as_unit_fast(y, default_units),
      width = .as_unit_fast(width, default_units),
      height = .as_unit_fast(height, default_units),
      xscale = as.double(xscale),
      yscale = as.double(yscale),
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
  )
}

#' @rdname vellum-unchecked
#' @export
new_vl_text_grob <- function(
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
  # A label set in a box, styled per label or carrying per-label keys takes
  # the checked path, which sizes, splits and recycles them.
  plain <- .unchecked_ok() &&
    is.null(width) &&
    is.null(height) &&
    isFALSE(fit) &&
    is.null(key) &&
    is.null(meta) &&
    is.null(col) &&
    is.null(alpha) &&
    is.null(fontsize) &&
    is.null(fontface) &&
    is.null(fontfamily) &&
    length(align) == 1L &&
    align %in% c("left", "centre", "center", "right", "justify")
  if (plain) {
    for (f in .text_fields) {
      if (.gp_per_elem(attr(gp, f, exact = TRUE), f)) {
        plain <- FALSE
        break
      }
    }
  }
  if (!plain) {
    return(vl_text_grob(
      label,
      x = x,
      y = y,
      just = just,
      rot = rot,
      gp = gp,
      name = name,
      vp = vp,
      id = id,
      role = role,
      width = width,
      height = height,
      align = align,
      fit = fit,
      key = key,
      meta = meta,
      col = col,
      alpha = alpha,
      fontsize = fontsize,
      fontface = fontface,
      fontfamily = fontfamily,
      default_units = default_units
    ))
  }
  if (.is_mixed_label_list(label)) {
    label <- .as_label_list(label)
  }
  if (!.is_rich_label(label)) {
    label <- as.character(label)
  }
  .s7_build(
    grob_text,
    list(
      name = name,
      gp = gp,
      vp = vp,
      id = id,
      role = role,
      keys = NULL,
      meta = NULL,
      label = label,
      x = .as_unit_fast(x, default_units),
      y = .as_unit_fast(y, default_units),
      just = as.character(just),
      rot = as.numeric(rot),
      width = NA_real_,
      height = NA_real_,
      align = align,
      fit = NA_real_,
      ecol = NULL,
      ealpha = NULL,
      efontsize = NULL,
      efontface = NULL,
      efontfamily = NULL
    )
  )
}

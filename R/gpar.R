# The shared empty gpar that `vl_gpar()` returns when called with no
# arguments.
.empty_gpar <- new.env(parent = emptyenv())

#' Graphical parameters
#'
#' Builds a set of graphical parameters attached to a grob or viewport. Any field
#' left `NULL` is inherited from the enclosing viewport; `alpha` multiplies down
#' the viewport tree. A colour value sets it; `NA` means "no paint".
#'
#' @param col Stroke/text colour, or a gradient from [vl_linear_gradient()] /
#'   [vl_radial_gradient()] or a [vl_pattern()] to **stroke with a gradient or
#'   pattern** — the same paint model as `fill`, applied to the stroked region
#'   instead of the enclosed one. A gradient here affects stroked paths; text
#'   and markers fall back to its first stop, since a glyph run has no path to
#'   run a ramp along. A [vl_hatch()] is fill-only and is an error here.
#' @param fill Fill colour, or a gradient from [vl_linear_gradient()] /
#'   [vl_radial_gradient()]. A colour (for `col` or `fill`) may be a vector, which
#'   the batched grobs take per element (see **Per-element style** in
#'   [grob]), but not an empty one: use `NA` for no paint or `NULL` to
#'   inherit.
#' @param lwd Line width (1 == 1/96 inch), non-negative; `0` draws no stroke.
#'   A vector is taken per element by the batched grobs, as a colour is.
#' @param alpha Opacity multiplier in `[0, 1]`. A vector is taken per element
#'   by the batched grobs, as a colour is.
#' @param lty Line type: a name (`"solid"`, `"dashed"`, `"dotted"`, `"dotdash"`,
#'   `"longdash"`, `"twodash"`), an integer code `0:6` (larger whole numbers
#'   cycle back through `1:6`, as in grid), a hex dash string (e.g.
#'   `"44"`), or a numeric vector of on/off dash lengths. Dash lengths scale with
#'   `lwd`. A character vector of several line types, or a list of them, is
#'   taken per element by the batched grobs.
#' @param lineend Line cap: `"round"` (default), `"butt"`, or `"square"`.
#' @param linejoin Line join: `"round"` (default), `"mitre"`, or `"bevel"`.
#' @param linemitre Mitre limit (>= 1) for mitre joins; default 10.
#' @param fontfamily Font family (text grobs).
#' @param fontface One of `"plain"`, `"bold"`, `"italic"`, `"bold.italic"`
#'   (also `"oblique"`/`"bold.oblique"`), or grid's integer code `1:4` for the
#'   first four. Anything else is an error.
#' @param fontweight Font weight, for families that ship more than regular and
#'   bold: a number from `100` to `900` in steps of 100 (CSS numbering: 300 is
#'   light, 400 regular, 600 semi-bold, 700 bold, 900 black), or one of the
#'   CSS names `"thin"`, `"extra-light"`, `"light"`, `"normal"`/`"regular"`,
#'   `"medium"`, `"semi-bold"`, `"bold"`, `"extra-bold"`, `"black"` (hyphens
#'   and spaces optional, so `"semibold"` works). It picks the face file
#'   through \pkg{systemfonts}; a family without that exact weight uses its
#'   nearest one (fonts added for the session with
#'   [systemfonts::add_fonts()] or [systemfonts::require_font()] included).
#'   When set it replaces the weight `fontface` implies; the italic part of
#'   `fontface` still applies, so `fontface = "italic", fontweight = 300` is
#'   light italic. A `**bold**` run in a rich label is drawn at least 700.
#'   `NULL` (default) keeps `fontface` alone.
#' @param fontsize Font size in points (positive).
#' @param cex Multiplier applied to `fontsize` (grid semantics), so a theme can
#'   ask for a relative size without knowing the base one. `cex = 2` is exactly
#'   equivalent to doubling `fontsize`: it scales drawn text, `char`/`line`
#'   units, and [vl_grob_width()]/[vl_grob_height()] measurement alike. `NULL` (the
#'   default) means 1.
#' @param halo_col Halo colour for text (a "shadowtext" outline drawn *under*
#'   the glyphs, so a label stays legible over dense marks or map imagery).
#'   `NULL` (default) means no halo. Needs `halo_width` to be visible.
#' @param halo_width Halo thickness in points -- the visible width outside the
#'   glyph. `NULL` or `0` means no halo. A good starting point is roughly an
#'   eighth of `fontsize`.
#' @param features OpenType font features, as a named numeric vector of
#'   four-character feature tags -- e.g. `c(tnum = 1)` for tabular (fixed-width)
#'   figures so axis labels stop jittering between ticks, `c(smcp = 1)` for small
#'   caps, `c(onum = 1)` for oldstyle figures, `c(liga = 0)` to switch ligatures
#'   off, or `c(kern = 0)` to disable kerning. `NULL` (default) uses the font's
#'   own defaults. A feature the font does not carry is silently ignored --
#'   that is HarfBuzz's behaviour, not something vellum can check for you.
#' @param antialias Anti-alias this element's edges? `NULL` (default) inherits;
#'   the root default is `TRUE`. `FALSE` gives hard pixel edges, which is what
#'   pixel art, QR codes, and heatmap cells that must tile without a seam want.
#' @param crisp Snap axis-parallel strokes onto the pixel grid? `NULL` (default)
#'   inherits; the root default is `FALSE`. A 1-px rule at a fractional
#'   coordinate straddles two pixel rows and renders as two grey ones rather than
#'   one solid — the reason gridlines look muddy on screen. `TRUE` snaps
#'   horizontal and vertical runs so they land on whole pixels. Diagonals are
#'   unaffected (there is no grid to snap them to), and it only applies to raster
#'   output — a vector format has no pixel grid.
#' @param dash_phase How far into the dash pattern a dashed line starts, as a
#'   multiple of `lwd` (so it scales with the line width exactly as the dash
#'   nibbles do). Use it to line up dashes across adjacent strokes, or animate it
#'   for marching ants. `NULL` (default) means 0. Ignored for a solid line.
#' @param lineheight Line-height multiple: the distance between the baselines
#'   of a multi-line label's lines, as a multiple of the font size, as in grid.
#'   `NULL` (default) means 1.2; 0 draws the lines on top of each other, as
#'   grid does. A text grob's [vl_grob_height()] measures its lines
#'   at the same spacing they are drawn at.
#' @return A `gpar` object.
#' @examples
#' vl_gpar(col = "steelblue", lwd = 2, lty = "dashed", lineend = "round")
#' @export
vl_gpar <- S7::new_class(
  "vl_gpar",
  package = "vellum",
  properties = list(
    col = S7::new_property(S7::class_any, default = NULL),
    fill = S7::new_property(S7::class_any, default = NULL),
    lwd = S7::new_property(S7::class_any, default = NULL),
    alpha = S7::new_property(S7::class_any, default = NULL),
    lty = S7::new_property(S7::class_any, default = NULL),
    lineend = S7::new_property(S7::class_any, default = NULL),
    linejoin = S7::new_property(S7::class_any, default = NULL),
    linemitre = S7::new_property(S7::class_any, default = NULL),
    fontfamily = S7::new_property(S7::class_any, default = NULL),
    fontface = S7::new_property(S7::class_any, default = NULL),
    fontweight = S7::new_property(S7::class_any, default = NULL),
    fontsize = S7::new_property(S7::class_any, default = NULL),
    cex = S7::new_property(S7::class_any, default = NULL),
    lineheight = S7::new_property(S7::class_any, default = NULL),
    halo_col = S7::new_property(S7::class_any, default = NULL),
    halo_width = S7::new_property(S7::class_any, default = NULL),
    features = S7::new_property(S7::class_any, default = NULL),
    antialias = S7::new_property(S7::class_any, default = NULL),
    crisp = S7::new_property(S7::class_any, default = NULL),
    dash_phase = S7::new_property(S7::class_any, default = NULL)
  ),
  # The constructor validates the user-facing arguments with cli errors that
  # name `vl_gpar()`; the validator below still guards later `@<-` writes.
  constructor = function(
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
    # Every grob and viewport constructor defaults to `gp = vl_gpar()`, so the
    # empty set is built once and shared: building and validating it costs
    # more than the rest of a simple grob's construction, and a gpar is never
    # modified in place, so one copy serves every caller.
    if (nargs() == 0L && !is.null(.empty_gpar$gp)) {
      return(.empty_gpar$gp)
    }
    .check_gpar_fields(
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
        fontsize = fontsize,
        cex = cex,
        lineheight = lineheight,
        halo_col = halo_col,
        halo_width = halo_width,
        features = features,
        antialias = antialias,
        crisp = crisp,
        dash_phase = dash_phase
      ),
      call = environment()
    )
    fontface <- .check_fontface(fontface, "fontface")
    fontweight <- .check_fontweight(fontweight, "fontweight")
    # The fields were checked just above; the validator need not check
    # them again for this object.
    .gpar_checked$on <- TRUE
    on.exit(assign("on", FALSE, envir = .gpar_checked))
    out <- S7::new_object(
      S7::S7_object(),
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
    if (nargs() == 0L) {
      .empty_gpar$gp <- out
    }
    out
  },
  # A field changed with `@<-` is checked as the constructor checks it, with
  # the same cli error.
  validator = function(self) {
    if (isTRUE(.gpar_checked$on)) {
      return(NULL)
    }
    p <- S7::props(self)
    .check_gpar_fields(p, call = NULL)
    .check_fontface(p$fontface, call = NULL)
    .check_fontweight(p$fontweight, call = NULL)
    NULL
  }
)

# TRUE for one colour name or hex string `.col2rgba()` has already parsed.
.seen_colour <- function(x) {
  is.character(x) &&
    length(x) == 1L &&
    !is.na(x) &&
    !is.null(.col_cache[[paste0("character", x)]])
}

# Set by the constructor while it builds an object it has already checked.
.gpar_checked <- new.env(parent = emptyenv())

# Check the fields of a gpar, given as a named list, with cli errors that
# name the field. `fontface` and `fontweight` are checked (and normalised) by
# their own helpers. An all-`NA` value means "inherit", as `NULL` does.
.check_gpar_fields <- function(f, call) {
  # Every grob built with a gpar validates it again, so a colour already
  # parsed and a named line type skip their full checks.
  if (!is.null(f$col) && !.is_paint(f$col) && !.seen_colour(f$col)) {
    .check_colour(f$col, "col", call = call)
  }
  if (!is.null(f$fill) && !.is_paint(f$fill) && !.seen_colour(f$fill)) {
    .check_colour(f$fill, "fill", call = call)
  }
  if (!is.null(f$halo_col)) {
    .check_colour(f$halo_col, "halo_col", call = call)
  }
  # Numeric fields: NA elements are allowed (the renderer reads them as
  # unset), and an all-NA logical vector inherits.
  num <- list(
    lwd = list(min = 0),
    alpha = list(min = 0, max = 1),
    linemitre = list(min = 1),
    cex = list(min = 0),
    halo_width = list(min = 0),
    dash_phase = list()
  )
  for (arg in names(num)) {
    v <- f[[arg]]
    if (is.null(v) || .all_na_lgl(v)) {
      next
    }
    .check_range(
      v,
      arg,
      min = num[[arg]]$min %||% -Inf,
      max = num[[arg]]$max %||% Inf,
      allow_na = TRUE,
      call = call
    )
  }
  lty <- f$lty
  if (!(is.character(lty) && length(lty) == 1L && lty %in% .lty_names)) {
    .check_gp_lty(lty, call = call)
  }
  .check_gp_code(f$lineend, .lineend_codes, "lineend", call = call)
  .check_gp_code(f$linejoin, .linejoin_codes, "linejoin", call = call)
  ff <- f$fontfamily
  if (!is.null(ff) && !is.character(ff) && !.all_na_lgl(ff)) {
    cli::cli_abort(
      "{.arg fontfamily} must be a character vector of font families, not {.obj_type_friendly {ff}}.",
      call = call
    )
  }
  .check_features(f$features, call = call)
  .check_scalar(
    f$antialias,
    "antialias",
    "logical",
    allow_null = TRUE,
    call = call
  )
  .check_scalar(f$crisp, "crisp", "logical", allow_null = TRUE, call = call)
  .check_range(
    f$fontsize,
    "fontsize",
    min = 0,
    inclusive = c(FALSE, TRUE),
    allow_null = TRUE,
    call = call
  )
  # 0 is allowed, as in grid: the lines are drawn on top of each other.
  .check_lineheight(f$lineheight, call = call)
  invisible(f)
}

# TRUE for a non-empty all-`NA` logical vector, which a gpar field reads as
# "inherit", as it does `NULL`.
.all_na_lgl <- function(x) {
  is.logical(x) && length(x) && all(is.na(x))
}

# A gpar `lty`: one line type, or (for the batched marks) a character vector
# or list of them, one per element. Each must be one `.encode_lty()` accepts.
.check_gp_lty <- function(lty, call = parent.frame()) {
  if (is.null(lty)) {
    return(invisible(NULL))
  }
  if (.gp_per_elem(lty, "lty")) {
    .check_elem_field(as.list(lty), "lty", "lty", call)
    return(invisible(lty))
  }
  ok <- (is.numeric(lty) || is.character(lty) || .all_na_lgl(lty)) &&
    length(lty) > 0L &&
    !inherits(try(.encode_lty(lty), silent = TRUE), "try-error")
  if (!ok) {
    cli::cli_abort(
      c(
        "{.arg lty} must be a line type.",
        i = "A line type is a name such as {.val dashed}, a code {.code 0:6}, a hex string such as {.val 44}, or a numeric vector of dash lengths."
      ),
      call = call
    )
  }
  invisible(lty)
}

# A gpar `lineend`/`linejoin`: one name from `table`, or one of its integer
# codes, as `.encode_code()` reads them at render.
.check_gp_code <- function(x, table, arg, call = parent.frame()) {
  if (is.null(x)) {
    return(invisible(NULL))
  }
  if (
    is.numeric(x) &&
      length(x) == 1L &&
      !is.na(x) &&
      x %in% unique(unname(table))
  ) {
    return(invisible(x))
  }
  .check_choice(x, names(table), arg, call = call)
}

# Font faces the text stack understands (`.rs_face()` reads bold/italic/oblique
# out of the name). Grid's integer codes 1:4 map to the first four.
.fontfaces <- c(
  "plain",
  "bold",
  "italic",
  "bold.italic",
  "oblique",
  "bold.oblique"
)

# Validate `fontface` and normalise it to character: NULL passes through, a
# whole number in 1:4 becomes its grid name, a string must be a known face.
.check_fontface <- function(x, arg = "fontface", call = parent.frame()) {
  if (is.null(x)) {
    return(NULL)
  }
  if (is.numeric(x)) {
    if (length(x) == 0L || anyNA(x) || !all(x %in% 1:4)) {
      cli::cli_abort(
        c(
          "{.arg {arg}} given as a number must be a whole number in 1 to 4.",
          i = "1 = plain, 2 = bold, 3 = italic, 4 = bold.italic."
        ),
        call = call
      )
    }
    return(.fontfaces[as.integer(x)])
  }
  bad <- if (is.character(x)) unique(x[is.na(x) | !x %in% .fontfaces]) else x
  if (!is.character(x) || length(x) == 0L || length(bad)) {
    cli::cli_abort(
      c(
        "{.arg {arg}} must be one of {.or {.val {(.fontfaces)}}} (or 1 to 4).",
        x = if (is.character(x) && length(bad)) "Not a font face: {.val {bad}}."
      ),
      call = call
    )
  }
  x
}

# CSS weight names -> numeric weights (the names brand.yml and CSS accept,
# compared with hyphens, underscores and spaces removed).
.fontweight_names <- c(
  thin = 100L,
  hairline = 100L,
  extralight = 200L,
  ultralight = 200L,
  light = 300L,
  normal = 400L,
  regular = 400L,
  medium = 500L,
  semibold = 600L,
  demibold = 600L,
  bold = 700L,
  extrabold = 800L,
  ultrabold = 800L,
  black = 900L,
  heavy = 900L
)

# Validate `fontweight` and normalise it to a single integer in 100..900 (a
# multiple of 100): NULL passes through, a name maps through
# `.fontweight_names`.
.check_fontweight <- function(x, arg = "fontweight", call = parent.frame()) {
  if (is.null(x)) {
    return(NULL)
  }
  ok <- length(x) == 1L && !is.na(x)
  if (ok && is.character(x)) {
    w <- .fontweight_names[gsub("[-_ ]", "", tolower(x))]
    ok <- !is.na(w)
    x <- unname(w)
  } else if (ok && is.numeric(x)) {
    ok <- x >= 100 && x <= 900 && x %% 100 == 0
  } else {
    ok <- FALSE
  }
  if (!ok) {
    cli::cli_abort(
      c(
        "{.arg {arg}} must be a single weight from 100 to 900 in steps of 100, or a weight name.",
        i = "Names: {.or {.val {names(.fontweight_names)}}}."
      ),
      class = "vellum_error_fontweight",
      call = call
    )
  }
  as.integer(x)
}

# The face string the text stack carries for `gp`: `fontface` alone, or with
# the numeric weight appended as `"<face>@<weight>"` when `fontweight` is set.
# `.rs_face()` and the SVG backend read the suffix; with no weight the string
# is exactly the old `fontface %||% "plain"`, so unweighted text is unchanged.
.gp_face <- function(gp) {
  .face_weight(gp@fontface %||% "plain", gp@fontweight)
}

.face_weight <- function(fontface, fontweight = NULL) {
  if (is.null(fontweight)) {
    return(fontface)
  }
  paste0(as.character(fontface)[1], "@", fontweight)
}

# The effective type size for a gpar: `fontsize` scaled by `cex`, matching grid
# (where `cex` is a multiplier on the base size, not a size itself). Both default
# to "unset", so a plain gpar gives 12pt exactly as before. This is the single
# place the two combine -- text drawing, `char`/`line` unit resolution, and grob
# measurement all route through it so they cannot disagree.
.gp_fontsize <- function(gp) {
  (gp@fontsize %||% 12) * .gp_cex(gp)
}

# `gp@cex`, or 1 when it is unset (`NULL` or all `NA`).
.gp_cex <- function(gp) {
  cex <- gp@cex
  if (is.null(cex) || all(is.na(cex))) 1 else cex
}

# The baseline-to-baseline spacing of a multi-line label, as a multiple of the
# font size: `gp@lineheight`, or vellum's (and grid's) 1.2 when unset. Text
# drawing and grob measurement both read it here, so they cannot disagree.
.gp_lineheight <- function(gp) {
  gp@lineheight %||% .LINEHEIGHT
}

# Normalise `gp@features` to a named integer vector, or NULL. Accepts a named
# numeric/logical vector; a `font_feature()` object from systemfonts passes
# straight through (it is what `textshaping::shape_text()` wants anyway).
.gp_features <- function(gp) {
  f <- gp@features
  if (is.null(f) || length(f) == 0L) {
    return(NULL)
  }
  if (inherits(f, "font_feature")) {
    return(f)
  }
  .check_features(f)
  stats::setNames(as.integer(f), names(f))
}

# `features` is NULL, a `font_feature()` object, or a named numeric/logical
# vector of four-character OpenType tags.
.check_features <- function(f, call = parent.frame()) {
  if (is.null(f) || length(f) == 0L || inherits(f, "font_feature")) {
    return(invisible(f))
  }
  nm <- names(f)
  if (
    !(is.numeric(f) || is.logical(f)) ||
      anyNA(f) ||
      is.null(nm) ||
      !all(nzchar(nm))
  ) {
    cli::cli_abort(
      c(
        "{.arg features} must be a {.emph named} numeric vector of OpenType tags.",
        i = "For example {.code c(tnum = 1)} or {.code c(liga = 0)}."
      ),
      call = call
    )
  }
  bad <- nm[nchar(nm) != 4L]
  if (length(bad)) {
    cli::cli_abort(
      c(
        "{.arg features} tags are exactly four characters.",
        x = "Not a tag: {.val {bad}}."
      ),
      call = call
    )
  }
  invisible(f)
}

# The text halo as `list(col, width_pt)`, or NULL when there is none. A halo needs
# both a colour and a positive width; either alone is a no-op, so the backends
# never see a half-specified halo.
.gp_halo <- function(gp) {
  col <- gp@halo_col
  w <- gp@halo_width %||% 0
  if (
    is.null(col) || length(col) == 0L || all(is.na(col)) || !isTRUE(w[1] > 0)
  ) {
    return(NULL)
  }
  list(col = col[1], width = as.numeric(w[1]))
}

# The `gp` property of grobs and viewports. It is typed `class_any` with a
# class-only check because a property typed `vl_gpar` runs the full gpar
# validator on every grob and viewport built, which costs several per cent of
# a plot's build; the gpar was checked when it was made.
.gp_prop <- function() {
  S7::new_property(
    S7::class_any,
    default = quote(vl_gpar()),
    validator = function(value) {
      if (!S7::S7_inherits(value, vl_gpar)) "must be a <vellum::vl_gpar>"
    }
  )
}

# An S7 property typed as a `unit` vector, with a quoted default evaluated at
# construction (so it works regardless of file collation order). Shared by grob
# and viewport classes; lives here because gpar.R is collated first.
.unit_prop <- function(default = "vl_unit(0.5, \"npc\")") {
  S7::new_property(S7::new_S3_class("vellum_unit"), default = str2lang(default))
}

#' Measure text
#'
#' `vl_strwidth()` / `vl_strheight()` return the rendered width/height of each
#' string, using the same shaping (\pkg{textshaping}/HarfBuzz + \pkg{systemfonts})
#' the renderer uses, so measurements match drawn text. Device-independent (does
#' not need an open scene). Vectorised over `label`. (Named `vl_*` to avoid masking
#' `grDevices::strwidth()`.)
#'
#' @param label Character vector of strings to measure, or a rich label from
#'   [vl_md()] (or a list of them). Rich labels are measured with the same run
#'   composition the renderer draws, so super/subscripts and bold runs are
#'   accounted for; `fontfamily`/`fontface`/`fontsize` then supply the *base*
#'   style the label's runs are relative to.
#' @param fontfamily Font family (e.g. `"sans"`, `"serif"`, `"mono"`, or a
#'   specific family name), as [vl_gpar()]'s `fontfamily`. `""` uses the
#'   system default.
#' @param family `r lifecycle::badge("deprecated")` Use `fontfamily`.
#' @param fontface One of `"plain"`, `"bold"`, `"italic"`, `"bold.italic"`,
#'   or a number from 1 to 4 for them, as in [vl_gpar()].
#' @param fontsize Font size in points, positive. Recycled over `label`.
#' @param cex Multiplier applied to `fontsize`, positive.
#' @param features OpenType features as a named vector of four-character tags
#'   (e.g. `c(tnum = 1)`), matching [vl_gpar()]'s `features`. Measurement must
#'   use the same features as drawing, or reserved space will not match.
#' @param units Output unit: one of `"in"`, `"pt"`, `"mm"`, `"cm"`, named as
#'   [vl_unit()]'s `units` is.
#' @param unit `r lifecycle::badge("deprecated")` Use `units`.
#' @param fontweight Font weight, `100` to `900` or a CSS weight name, as in
#'   [vl_gpar()]. `NULL` (default) uses the weight `fontface` implies.
#' @param lineheight Distance between the baselines of a multi-line label, as
#'   a multiple of the font size, as [vl_gpar()]'s `lineheight`. `NULL`
#'   (default) uses 1.2, the spacing text is drawn at when its gp sets none.
#'   A multi-line label measures as the stacked block it draws as, the same
#'   height [vl_grob_height()] reports for it.
#' @return A numeric vector (one per `label`) of widths/heights in `units`.
#' @examples
#' vl_strwidth(c("short", "a longer label"), fontsize = 14)
#' @export
vl_strwidth <- function(
  label,
  fontfamily = "",
  fontface = "plain",
  fontsize = 12,
  cex = 1,
  units = "in",
  features = NULL,
  fontweight = NULL,
  family = lifecycle::deprecated(),
  unit = lifecycle::deprecated()
) {
  fontfamily <- .renamed_arg(
    family,
    fontfamily,
    !missing(fontfamily),
    "vl_strwidth",
    "family",
    "fontfamily"
  )
  units <- .renamed_arg(
    unit,
    units,
    !missing(units),
    "vl_strwidth",
    "unit",
    "units"
  )
  fontface <- .check_measure_args(fontfamily, fontface, fontsize, cex)
  face <- .face_weight(fontface, .check_fontweight(fontweight))
  .text_metric(label, fontfamily, face, fontsize, cex, units, "width", features)
}

#' @rdname vl_strwidth
#' @export
vl_strheight <- function(
  label,
  fontfamily = "",
  fontface = "plain",
  fontsize = 12,
  cex = 1,
  units = "in",
  features = NULL,
  fontweight = NULL,
  lineheight = NULL,
  family = lifecycle::deprecated(),
  unit = lifecycle::deprecated()
) {
  fontfamily <- .renamed_arg(
    family,
    fontfamily,
    !missing(fontfamily),
    "vl_strheight",
    "family",
    "fontfamily"
  )
  units <- .renamed_arg(
    unit,
    units,
    !missing(units),
    "vl_strheight",
    "unit",
    "units"
  )
  fontface <- .check_measure_args(fontfamily, fontface, fontsize, cex)
  face <- .face_weight(fontface, .check_fontweight(fontweight))
  lineheight <- .check_lineheight(lineheight) %||% .LINEHEIGHT
  .text_metric(
    label,
    fontfamily,
    face,
    fontsize,
    cex,
    units,
    "height",
    features,
    lineheight
  )
}

#' Font metrics
#'
#' `vl_font_metrics()` reports the vertical metrics of a font as vellum draws
#' it: the font is resolved and shaped exactly as a text grob with the same
#' `fontfamily`, `fontface`, `fontweight` and size is, so the numbers describe the
#' line box drawn text sits in. Use it to place things relative to a baseline,
#' or to size a box on the font's ascent rather than on the whole line box.
#'
#' A single line of text is `ascent + descent` tall: that is what
#' [vl_strheight()] and [vl_grob_height()] report for it, with the baseline
#' `descent` above the bottom of the box. Lines of a multi-line label are
#' `line_height` apart, baseline to baseline.
#'
#' grid measures text differently: its height of a one-line string is the
#' height of a capital letter, so it corresponds to `cap_height`, not
#' `ascent` (Helvetica at 8 pt: grid 2.026 mm, `cap_height` 2.026 mm,
#' `ascent` 2.172 mm). ggplot2 4.0's `geom_label()` sizes its box on that
#' height, and lifts the text by half the ink depth of `"gjpqyQ"` below the
#' baseline, which corresponds to `descender`, not to the line box's
#' `descent`.
#'
#' @inheritParams vl_strwidth
#' @param fontsize Font size in points: one positive number, or several to
#'   get the metrics of each.
#' @param cex Multiplier applied to `fontsize`, positive; recycled with it.
#' @param lineheight Distance between the baselines of a multi-line label, as
#'   a multiple of the font size, as [vl_gpar()]'s `lineheight`. `NULL`
#'   (default) uses 1.2, the spacing text is drawn at when its gp sets none.
#' @return A data frame in `units`, one row per size, in order (one row for a
#'   single size), with these columns:
#'   * `ascent`: from the baseline up to the top of the line box.
#'   * `descent`: from the baseline down to the bottom of the line box
#'     (positive).
#'   * `line_height`: the distance between the baselines of consecutive lines.
#'   * `cap_height`: the height of a capital letter ("H") above the baseline.
#'   * `x_height`: the height of a lowercase "x" above the baseline.
#'   * `descender`: how far the letters of `"gjpqyQ"` reach below the
#'     baseline (positive), the ink depth of descending letters.
#' @examples
#' vl_font_metrics(fontsize = 8, units = "mm")
#' # One line of text is ascent + descent tall
#' m <- vl_font_metrics(fontfamily = "serif", fontsize = 20, units = "pt")
#' m[["ascent"]] + m[["descent"]]
#' vl_strheight("Text", fontfamily = "serif", fontsize = 20, units = "pt")
#' # One row per size
#' vl_font_metrics(fontsize = c(8, 10, 12), units = "mm")
#' @export
vl_font_metrics <- function(
  fontfamily = "",
  fontface = "plain",
  fontsize = 12,
  cex = 1,
  units = "in",
  features = NULL,
  fontweight = NULL,
  lineheight = NULL,
  family = lifecycle::deprecated(),
  unit = lifecycle::deprecated()
) {
  fontfamily <- .renamed_arg(
    family,
    fontfamily,
    !missing(fontfamily),
    "vl_font_metrics",
    "family",
    "fontfamily"
  )
  units <- .renamed_arg(
    unit,
    units,
    !missing(units),
    "vl_font_metrics",
    "unit",
    "units"
  )
  units <- match.arg(units, c("in", "pt", "mm", "cm"))
  fontface <- .check_measure_args(fontfamily, fontface, fontsize, cex)
  lineheight <- .check_lineheight(lineheight) %||% .LINEHEIGHT
  face <- .rs_face(.face_weight(fontface, .check_fontweight(fontweight)))
  n <- max(length(fontsize), length(cex))
  size <- rep_len(fontsize, n) * rep_len(cex, n)
  uniq <- unique(size)
  pt <- vapply(
    uniq,
    .font_metrics_pt,
    numeric(6),
    family = fontfamily,
    face = face,
    features = features,
    lineheight = lineheight
  )
  pt <- pt[, match(size, uniq), drop = FALSE]
  as.data.frame(t(.pt_to_unit(pt, units)))
}

# The metrics `vl_font_metrics()` reports, in points, for one size.
.font_metrics_pt <- function(size, family, face, features, lineheight) {
  # The line box is taken from a shaped "x", as `.tex_strut()` takes it for
  # vl_md() and vl_tex() labels: the shaped height is the line box a plain label
  # measures, and the first glyph's offset is where its baseline sits.
  sh <- .shape_cached(
    "x",
    family,
    face$italic,
    face$weight,
    size,
    features
  )[[1]]
  descent <- if (sh$n > 0L) sh$yoff[1] else 0
  ascent <- sh$h - descent
  # Glyph heights come from the font file the shaper chose, read at 1000 px
  # per em so hinting does not round them to whole pixels of a small size.
  ink <- c(0, 0, 0)
  if (sh$n > 0L) {
    gi <- systemfonts::glyph_info(
      c("H", "x", strsplit("gjpqyQ", "")[[1]]),
      path = sh$fpath[1],
      index = sh$findex[1],
      size = 1000,
      res = 72
    )
    top <- vapply(gi$bbox, `[[`, numeric(1), "ymax")
    bottom <- vapply(gi$bbox, `[[`, numeric(1), "ymin")
    ink <- c(top[1:2], max(0, -bottom[-(1:2)])) / 1000 * size
  }
  c(
    ascent = ascent,
    descent = descent,
    line_height = lineheight * size,
    cap_height = ink[1],
    x_height = ink[2],
    descender = ink[3]
  )
}

# The arguments the text measuring functions share, checked as `vl_gpar()`
# checks them, so a size or face that cannot be drawn cannot be measured
# either: one family, positive finite sizes and one font face. Returns the
# face as a name, so a numeric face measures as the face it draws as.
.check_measure_args <- function(
  fontfamily,
  fontface,
  fontsize,
  cex,
  call = parent.frame()
) {
  if (
    !is.character(fontfamily) || length(fontfamily) != 1L || is.na(fontfamily)
  ) {
    cli::cli_abort("{.arg fontfamily} must be a single string.", call = call)
  }
  args <- list(fontsize = fontsize, cex = cex)
  for (arg in names(args)) {
    v <- args[[arg]]
    # A logical NA falls through to the finite-size check below.
    if (!is.null(v) && !is.numeric(v) && !(is.logical(v) && all(is.na(v)))) {
      cli::cli_abort("{.arg {arg}} must be a positive number.", call = call)
    }
  }
  .check_font_size(as.numeric(fontsize) * as.numeric(cex), call = call)
  for (arg in names(args)) {
    if (any(args[[arg]] <= 0)) {
      cli::cli_abort(
        c(
          "{.arg {arg}} must be a positive number.",
          x = "Got {format(args[[arg]][args[[arg]] <= 0][1])}."
        ),
        call = call
      )
    }
  }
  if (length(fontface) != 1L) {
    cli::cli_abort("{.arg fontface} must be a single font face.", call = call)
  }
  .check_fontface(fontface, call = call)
}

# `lineheight` as `vl_gpar()` takes it: NULL, or one non-negative finite number
# (0 draws the lines on top of each other, as in grid).
.check_lineheight <- function(
  lineheight,
  arg = "lineheight",
  call = parent.frame()
) {
  if (
    !is.null(lineheight) &&
      (!is.numeric(lineheight) ||
        length(lineheight) != 1L ||
        !is.finite(lineheight) ||
        lineheight < 0)
  ) {
    cli::cli_abort(
      "{.arg {arg}} must be a single non-negative finite number or {.code NULL}.",
      call = call
    )
  }
  lineheight
}

# Shared width/height measurement (vectorised over `label`); `which` is the
# `shape_text` metric column ("width"/"height"). `res = 72` => points.
.text_metric <- function(
  label,
  family,
  fontface,
  fontsize,
  cex,
  unit,
  which,
  features = NULL,
  lineheight = .LINEHEIGHT
) {
  unit <- match.arg(unit, c("in", "pt", "mm", "cm"))
  .check_font_size(fontsize * cex)
  if (.is_mixed_label_list(label)) {
    label <- .as_label_list(label)
  }
  # Rich vl_md() labels are measured through the same composition path the renderer
  # draws (`.label_extent_pt`), so reserved layout space matches drawn glyphs. A
  # single label or a list of them is accepted; family/fontface/fontsize give the
  # base style the label's runs are relative to.
  if (.is_md_labelish(label)) {
    labs <- if (S7::S7_inherits(label, vellum_label)) list(label) else label
    col <- if (which == "width") 1L else 2L
    pt <- vapply(
      labs,
      function(l) {
        .label_extent_pt(
          l,
          family,
          fontface,
          fontsize * cex,
          features,
          lineheight
        )[col]
      },
      numeric(1)
    )
    return(.pt_to_unit(pt, unit))
  }
  label <- as.character(label)
  if (length(label) == 0L) {
    return(numeric(0))
  }
  # textshaping measures a multi-line width itself and breaks only at a line
  # feed, so the other line breaks are written as one first.
  label <- .lf_breaks(label)
  face <- .rs_face(fontface)
  # Measurement must use the same features as drawing, or a `grobwidth`-sized
  # track reserves the wrong space for the glyphs that actually get drawn.
  # The shape cache resolves the family as drawing does.
  # Labels are measured through the shape cache, once per distinct label and
  # size: layout measures the same tick and legend labels on every pass.
  # `fontsize` and `cex` recycle over the labels, as textshaping takes them.
  size <- rep_len(fontsize * cex, length(label))
  field <- if (which == "width") "w" else "h"
  pt <- double(length(label))
  for (sz in unique(size)) {
    at <- size == sz
    u <- unique(label[at])
    sh <- .shape_cached(u, family, face$italic, face$weight, sz, features)
    pt[at] <- vapply(sh, `[[`, double(1), field)[match(label[at], u)]
  }
  # A multi-line label's height is the block `.draw_text_batch()` draws: its
  # lines stacked `lineheight` font sizes apart, as `vl_grob_height()` measures it.
  # textshaping spaces lines differently (a fifth of the font size per extra
  # line closer) and knows no lineheight. Single lines, and every
  # width, keep textshaping's metrics.
  multi <- which == "height" & .has_line_break(label)
  if (any(multi)) {
    # The lines are composed once per distinct size.
    for (sz in unique(size[multi])) {
      at <- multi & size == sz
      ext <- .compose_plain_batch(
        label[at],
        family,
        face$italic,
        face$weight,
        sz,
        features,
        lineheight
      )
      pt[at] <- vapply(ext, `[[`, double(1), "h")
    }
  }
  .pt_to_unit(pt, unit)
}

# A text size (points) must be a finite number. textshaping turns a missing or
# infinite size into a 26.6 fixed-point integer, which is platform-dependent
# undefined behaviour: on x86_64 Linux it becomes INT_MIN, so a string measured
# -33554432 pt (about -1.2e7 mm), while arm64 saturates to 0. A NULL
# `fontsize` reaches here as `numeric(0)`.
.check_font_size <- function(size, call = parent.frame()) {
  if (!is.numeric(size) || !length(size) || !all(is.finite(size))) {
    shown <- if (is.numeric(size) && length(size)) {
      format(size[!is.finite(size)][1])
    } else {
      "missing"
    }
    cli::cli_abort(
      c(
        "Text size must be a finite number of points.",
        x = "Got {shown} ({.arg fontsize} * {.arg cex})."
      ),
      call = call
    )
  }
  if (any(size > .MAX_FONT_SIZE)) {
    cli::cli_abort(
      c(
        "Text size must be at most {(.MAX_FONT_SIZE)} points.",
        x = "Got {format(max(size))} ({.arg fontsize} * {.arg cex})."
      ),
      call = call
    )
  }
  invisible(size)
}

# The largest type size (points) text is shaped at. FreeType sizes a face in
# 16-bit pixels per em, and textshaping crashes the R process (rather than
# erroring) on a size past that, about 65,000 px. 10,000 pt, a
# letter over three metres tall, is far beyond any real use.
.MAX_FONT_SIZE <- 10000

# TRUE for a single vl_md() label or a non-empty list of them.
# A list of labels may mix rich labels with plain strings (one per datum, as
# a legend's or a text mark's labels do). The strings are drawn literally:
# each becomes a markup-free md label (no `**`, `_` or `$` is read), shaped
# exactly as the plain string. A list with no rich label is left alone.
.is_mixed_label_list <- function(x) {
  is.list(x) &&
    length(x) > 0L &&
    any(vapply(x, S7::S7_inherits, logical(1), vellum_label)) &&
    all(vapply(
      x,
      function(l) {
        S7::S7_inherits(l, vellum_label) || (is.atomic(l) && length(l) == 1L)
      },
      logical(1)
    ))
}
.as_label_list <- function(x) {
  lapply(x, function(l) {
    if (S7::S7_inherits(l, vellum_label)) l else .md_literal(l)
  })
}

# A plain string as an md label, literally: one unstyled run per line.
.md_literal <- function(x) {
  x <- as.character(x)
  if (is.na(x)) {
    x <- ""
  }
  lines <- .split_lines(x)
  if (!length(lines)) {
    lines <- ""
  }
  runs <- list()
  for (i in seq_along(lines)) {
    if (i > 1L) {
      runs[[length(runs) + 1L]] <- list(brk = TRUE)
    }
    runs[[length(runs) + 1L]] <- .md_run(lines[i], .md_style())
  }
  vellum_md_label(runs = runs, text = x)
}

.is_md_labelish <- function(x) {
  S7::S7_inherits(x, vellum_label) ||
    (is.list(x) &&
      length(x) &&
      all(vapply(x, S7::S7_inherits, logical(1), vellum_label)))
}

# Convert points to an output unit (one of "pt"/"in"/"mm"/"cm").
.pt_to_unit <- function(pt, unit) {
  switch(
    unit,
    pt = pt,
    "in" = pt / 72,
    mm = pt / 72 * 25.4,
    cm = pt / 72 * 2.54
  )
}

# A per-string shape cache. Shaping is the dominant render-side cost for
# text-heavy plots, and the *same* strings recur across grobs (axis ticks,
# legend labels, facet strips) and across the layout passes that measure them.
# We memoise the shaped glyph run + metrics per (string, font file and face,
# features, size), in POINT space (dpi-independent — the caller scales by
# dpi/72). The key names the file the family resolves to (`.font_file()`), not
# the family, so a family registered again with another file shapes afresh.
# Entries are immutable (shaping a file is deterministic); a crude size cap
# bounds memory.
.shape_cache <- new.env(parent = emptyenv())
.shape_cache$.n <- 0L
.SHAPE_CACHE_CAP <- 50000L
# Keys longer than this many bytes are hashed (see `.shape_cached()`), well
# under R's 10,000-byte limit on a symbol.
.SHAPE_KEY_MAX <- 1000L

# Shape `uniq` strings, returning a list aligned with `uniq`. Each element is
# `list(w, h, n[, index, xoff, yoff, fsize, fpath, findex])` (the glyph fields are
# present only when n > 0). Cache-missing strings are shaped together in one call.
.shape_cached <- function(uniq, family, italic, weight, size, features = NULL) {
  .check_font_size(size)
  # The face a system family was matched to while checking that it opens is
  # the one to shape with, unless the family fell back to the default or the
  # weight snapped to another.
  matched <- new.env(parent = emptyenv())
  asked <- family
  family <- .font_family(family, italic, weight, matched)
  snapped <- .snap_weight(family, italic, weight)
  font <- if (
    !is.null(matched$face) &&
      identical(family, asked) &&
      identical(snapped, weight)
  ) {
    matched$face
  } else {
    .font_file(family, italic, snapped)
  }
  weight <- snapped
  # A registered variant's own features come first, as the shaper puts them
  # when it matches the family itself.
  features <- c(font$features, .as_font_feature(features))
  # The feature set is part of the font's identity for shaping: the same string
  # in the same font shapes to different glyphs under `smcp` or `onum`, so it
  # must be in the key, or a second grob would be served the first one's glyphs.
  keys <- paste(
    font$path,
    font$index,
    size,
    .feature_key(features),
    uniq,
    sep = ""
  )
  # An environment key is a symbol, and R limits those to 10,000 bytes, so a
  # long label (a caption of a few thousand words, or ~3,600 CJK characters)
  # failed to compile. Keys past a threshold are hashed. A hashed key
  # starts with the separator, which a plain key never does (it starts with the
  # font's file path), so the two never collide.
  long <- nchar(keys, type = "bytes") > .SHAPE_KEY_MAX
  if (any(long)) {
    keys[long] <- paste0(
      "\037",
      vapply(keys[long], rlang::hash, character(1), USE.NAMES = FALSE)
    )
  }
  # A missing string pastes as "NA" but shapes to nothing, so its key starts
  # with a separator of its own.
  if (anyNA(uniq)) {
    keys[is.na(uniq)] <- paste0("\036", keys[is.na(uniq)])
  }
  if (.shape_cache$.n > .SHAPE_CACHE_CAP) {
    # memory backstop: drop everything
    rm(
      list = setdiff(ls(.shape_cache, all.names = TRUE), ".n"),
      envir = .shape_cache
    )
    .shape_cache$.n <- 0L
  }
  hit <- vapply(
    keys,
    exists,
    logical(1),
    envir = .shape_cache,
    inherits = FALSE
  )
  miss <- which(!hit)
  if (length(miss)) {
    sh <- textshaping::shape_text(
      uniq[miss],
      size = size,
      features = features,
      path = font$path,
      index = font$index
    )
    g <- sh$shape
    # Glyph rows per shaped string, one list element per string (empty for a
    # string with no glyphs), so the loop indexes by position: a lookup by
    # name scans the names and makes filling the cache quadratic.
    by_id <- split(
      seq_len(nrow(g)),
      factor(g$metric_id, levels = seq_along(miss))
    )
    for (j in seq_along(miss)) {
      r <- by_id[[j]]
      entry <- if (length(r) == 0L) {
        list(w = sh$metrics$width[j], h = sh$metrics$height[j], n = 0L)
      } else {
        list(
          w = sh$metrics$width[j],
          h = sh$metrics$height[j],
          n = length(r),
          index = as.integer(g$index[r]),
          xoff = as.numeric(g$x_offset[r]),
          yoff = as.numeric(g$y_offset[r]),
          fsize = as.numeric(g$font_size[r]),
          fpath = as.character(g$font_path[r]),
          findex = as.integer(g$font_index[r])
        )
      }
      assign(keys[miss[j]], entry, envir = .shape_cache)
    }
    .shape_cache$.n <- .shape_cache$.n + length(miss)
  }
  lapply(keys, get, envir = .shape_cache, inherits = FALSE)
}

# The font file, face index and registered features (`list(path, index,
# features)`) that the shaper draws `family` in a face from: what
# `systemfonts::match_fonts()` answers. It is asked on every call rather than
# remembered, because fonts added for the session with
# `systemfonts::add_fonts()` or `require_font()` change the answer and
# systemfonts offers no cheap way to notice that: a bold face added after the
# family was drawn in regular must be drawn from then on.
.font_file <- function(family, italic, weight) {
  m <- systemfonts::match_fonts(family, italic = italic, weight = weight)
  list(path = m$path[1], index = m$index[1], features = m$features[[1]])
}

# A stable string for a feature set, for the shape-cache key. NULL and an empty
# set collapse to "" so a scene that asks for no features keys exactly as before.
.feature_key <- function(features) {
  if (is.null(features) || length(features) == 0L) {
    return("")
  }
  if (inherits(features, "font_feature")) {
    # a font_feature holds its tags and their values side by side
    tags <- unlist(features[[1]])
    features <- unlist(features[[2]])
    names(features) <- tags
  }
  o <- order(names(features))
  paste0(names(features)[o], "=", features[o], collapse = ",")
}

# Convert our named-integer feature form to what `textshaping::shape_text()`
# wants. A `font_feature()` object the caller built themselves passes through.
.as_font_feature <- function(features) {
  if (is.null(features) || length(features) == 0L) {
    return(systemfonts::font_feature())
  }
  if (inherits(features, "font_feature")) {
    return(features)
  }
  # Pass systemfonts' own named formals explicitly (as NULL) so a tag is never
  # partial-matched onto one: `liga` would otherwise bind to `ligatures`, and
  # `lett`/`numb` to `letters`/`numbers`, and systemfonts would read the setting
  # as a ligature/letter/number *name*.
  do.call(
    systemfonts::font_feature,
    c(list(ligatures = NULL, letters = NULL, numbers = NULL), as.list(features))
  )
}

# Line spacing as a multiple of the font size (baseline-to-baseline), matching
# grid's default `lineheight`.
.LINEHEIGHT <- 1.2
# TeX's \lineskip (1pt at 10pt), as a fraction of the font size: the least
# gap between two line boxes that the leading would set too close.
.LINESKIP <- 0.1

# Split a label into its lines, matching `strsplit()`'s handling of a trailing or
# lone separator (a label is never empty here — callers filter those out).
# A label breaks into lines at a line feed, a carriage return, a CRLF pair (one
# break), and the Unicode line and paragraph separators U+2028 and U+2029. The
# patterns match UTF-8 bytes, so a label that is not valid UTF-8 still splits
# at its line feeds rather than failing in the regex engine.
.LINE_BREAK_SPLIT <- "\r\n|[\n\r]|\xe2\x80[\xa8\xa9]"
.LINE_BREAK_FIND <- "[\n\r]|\xe2\x80[\xa8\xa9]"

.has_line_break <- function(x) {
  grepl(.LINE_BREAK_FIND, x, perl = TRUE, useBytes = TRUE)
}

.split_lines <- function(x) {
  lines <- strsplit(x, .LINE_BREAK_SPLIT, perl = TRUE, useBytes = TRUE)[[1]]
  # Splitting by bytes drops the encoding mark; the lines keep the label's.
  Encoding(lines) <- Encoding(x)
  lines
}

# The label with every line break written as a line feed, the one break
# textshaping knows.
.lf_breaks <- function(x) {
  enc <- Encoding(x)
  x <- gsub("\r\n|\r|\xe2\x80[\xa8\xa9]", "\n", x, perl = TRUE, useBytes = TRUE)
  Encoding(x) <- enc
  x
}

.label_lines <- function(label) {
  lines <- .split_lines(label)
  if (!length(lines)) "" else lines
}

# Stack already-shaped lines baseline-to-baseline, centred symmetrically about
# y = 0, into one flat glyph set (points). `sh` is a list of `.shape_cached`
# entries, one per line, in order.
#
# `align` shifts each line horizontally within the block. The default "left"
# adds nothing at all, so an ordinary multi-line label is byte-for-byte what it
# was before alignment existed. `box_w`, when given, is the block width to align
# against (the wrap width), so a short line in a fixed-width box still aligns to
# the box edge rather than to the longest line.
.stack_lines <- function(
  sh,
  size,
  align = "left",
  box_w = NULL,
  lineheight = .LINEHEIGHT
) {
  nl <- length(sh)
  lead <- size * lineheight
  idx <- integer(0)
  xo <- numeric(0)
  yo <- numeric(0)
  fs <- numeric(0)
  fp <- character(0)
  fi <- integer(0)
  wmax <- 0
  hmax <- 0
  for (i in seq_len(nl)) {
    wmax <- max(wmax, sh[[i]]$w)
    hmax <- max(hmax, sh[[i]]$h)
  }
  block <- box_w %||% wmax
  for (i in seq_len(nl)) {
    e <- sh[[i]]
    # Line i's baseline, measured UP from the block's LAST line -- not centred
    # about zero.
    #
    # The renderer places a glyph at `ay - (gy - vjust*h)`, where `h` is the
    # whole block's height. That term already accounts for the block's extent,
    # so pre-centring the per-line offsets about zero double-counts it: the top
    # line lands exactly where a single centred line would and every other line
    # stacks below it, hanging an `nl`-line block (nl-1)*lead/2 too low. Anchored
    # at the last line instead, all three vertical justifications come out right
    # -- bottom puts the final baseline where a single bottom-justified line
    # would sit, top does the same for the first, and centre puts the block's
    # mean baseline where a single centred line's is.
    off <- ((nl - 1) - (i - 1)) * lead
    dx <- switch(
      align,
      centre = ,
      center = (block - e$w) / 2,
      right = block - e$w,
      0
    )
    if (e$n > 0L) {
      idx <- c(idx, e$index)
      xo <- c(xo, e$xoff + dx)
      yo <- c(yo, e$yoff + off)
      fs <- c(fs, e$fsize)
      fp <- c(fp, e$fpath)
      fi <- c(fi, e$findex)
    }
  }
  list(
    w = block,
    h = (nl - 1) * lead + hmax,
    n = length(idx),
    index = idx,
    xoff = xo,
    yoff = yo,
    fsize = fs,
    fpath = fp,
    findex = fi
  )
}

# --- width-constrained text -------------------------------------------------

# Break `label` into lines no wider than `width` points, honouring any hard
# "\n" already in it.
#
# The break decision is made on the *shaped* width of each candidate line, not
# on a sum of per-word advances, so kerning and any active OpenType feature are
# accounted for and a line can never render wider than it measured.
#
# Shaping every prefix of the remaining words for each line is cubic in the
# paragraph length, so the words are shaped once and their advances, joined by
# the width of a space, give an estimate of where the line breaks. Only a few
# candidate lines around that estimate are shaped; the window moves up or down
# until it holds the longest candidate that fits. Where the shaped width grows
# with each added word, that is the break an exhaustive search over every
# prefix finds. Bidirectional text or a zero-width joiner can shape a longer
# prefix narrower than a shorter one; there the window can stop at a shorter
# run of words than the longest one that fits.
#
# A word that cannot fit on a line of its own is placed anyway rather than being
# broken: hyphenation needs a dictionary, and a silently clipped label is worse
# than one that overflows visibly.
.wrap_label <- function(
  label,
  width,
  family,
  italic,
  weight,
  size,
  features = NULL
) {
  shaped_w <- function(x) {
    vapply(
      .shape_cached(x, family, italic, weight, size, features),
      `[[`,
      double(1),
      "w"
    )
  }
  out <- character(0)
  for (para in .label_lines(label)) {
    words <- strsplit(para, "[ \t]+")[[1]]
    words <- words[nzchar(words)]
    if (!length(words)) {
      out <- c(out, "") # a blank line is a paragraph break, and must survive
      next
    }
    n <- length(words)
    word_w <- shaped_w(words)
    space_w <- shaped_w(" ")
    i <- 1L
    while (i <= n) {
      est <- cumsum(word_w[i:n] + space_w) - space_w
      k <- i - 1L + max(1L, sum(est <= width))
      lo <- max(i, k - 1L)
      hi <- min(n, k + 1L)
      step <- 2L
      take <- NA_integer_ # the longest candidate known to fit so far
      repeat {
        m <- lo:hi
        cand <- vapply(
          m,
          function(e) paste(words[i:e], collapse = " "),
          character(1)
        )
        ok <- m[shaped_w(cand) <= width]
        if (length(ok) == length(m) && hi < n) {
          take <- hi
          lo <- hi + 1L
          hi <- min(n, hi + step)
        } else if (!length(ok) && lo > i && is.na(take)) {
          hi <- lo - 1L
          lo <- max(i, lo - step)
        } else {
          if (length(ok)) {
            take <- max(ok)
          } else if (is.na(take)) {
            take <- i
          }
          break
        }
        step <- step * 2L
      }
      out <- c(out, paste(words[i:take], collapse = " "))
      i <- take + 1L
    }
  }
  out
}

# Justify one line to exactly `width` by distributing the slack between its
# words. Words are shaped individually and re-placed, which drops kerning across
# the space -- there is essentially none, and the alternative is guessing which
# glyphs are spaces in an already-shaped run.
.justify_line <- function(
  line,
  width,
  family,
  italic,
  weight,
  size,
  features = NULL
) {
  words <- strsplit(line, " ", fixed = TRUE)[[1]]
  words <- words[nzchar(words)]
  if (length(words) < 2L) {
    return(NULL) # nothing to stretch; caller keeps the plain line
  }
  e <- .shape_cached(words, family, italic, weight, size, features)
  ww <- vapply(e, `[[`, double(1), "w")
  gap <- (width - sum(ww)) / (length(words) - 1)
  if (gap < 0) {
    return(NULL) # already over-full; stretching would only make it worse
  }
  at <- cumsum(c(0, ww[-length(ww)] + gap))
  keep <- vapply(e, `[[`, integer(1), "n") > 0L
  list(
    w = width,
    h = max(vapply(e, `[[`, double(1), "h")),
    n = sum(vapply(e[keep], `[[`, integer(1), "n")),
    index = unlist(lapply(e[keep], `[[`, "index"), use.names = FALSE),
    xoff = unlist(
      Map(function(g, d) g$xoff + d, e[keep], at[keep]),
      use.names = FALSE
    ),
    yoff = unlist(lapply(e[keep], `[[`, "yoff"), use.names = FALSE),
    fsize = unlist(lapply(e[keep], `[[`, "fsize"), use.names = FALSE),
    fpath = unlist(lapply(e[keep], `[[`, "fpath"), use.names = FALSE),
    findex = unlist(lapply(e[keep], `[[`, "findex"), use.names = FALSE)
  )
}

# Compose one label wrapped to `width` points. Returns a `.shape_cached`-shaped
# entry whose `w` is the box width, so justification against the anchor treats
# the block as a box of the requested width rather than as ragged lines.
.compose_wrapped <- function(
  label,
  width,
  align,
  family,
  italic,
  weight,
  size,
  features = NULL,
  lineheight = .LINEHEIGHT
) {
  lines <- .wrap_label(label, width, family, italic, weight, size, features)
  sh <- .shape_cached(lines, family, italic, weight, size, features)
  if (identical(align, "justify")) {
    # The last line of each paragraph stays ragged, as in any typesetter: a
    # two-word final line stretched to full width is the classic ugly artifact.
    last <- c(which(!nzchar(lines)) - 1L, length(lines))
    for (i in seq_along(lines)) {
      if (i %in% last) {
        next
      }
      j <- .justify_line(
        lines[i],
        width,
        family,
        italic,
        weight,
        size,
        features
      )
      if (!is.null(j)) sh[[i]] <- j
    }
    align <- "left" # words are already positioned absolutely
  }
  # `lines` rides along so the caller can send the backend the label it actually
  # drew (see `.draw_text_batch`).
  c(
    .stack_lines(
      sh,
      size,
      align = align,
      box_w = width,
      lineheight = lineheight
    ),
    list(lines = lines)
  )
}

# Largest font size in [`min`, `size`] at which `label` wrapped to `width` still
# fits `width` x `height` points. Bisection on a continuous size to 0.1 pt: the
# wrap depends on the size, so each probe re-wraps.
.fit_size <- function(
  label,
  width,
  height,
  align,
  family,
  italic,
  weight,
  size,
  min_size,
  features = NULL,
  lineheight = .LINEHEIGHT
) {
  fits <- function(s) {
    e <- .compose_wrapped(
      label,
      width,
      align,
      family,
      italic,
      weight,
      s,
      features,
      lineheight
    )
    e$w <= width + 1e-6 && (is.null(height) || e$h <= height + 1e-6)
  }
  if (fits(size)) {
    return(size)
  }
  lo <- min_size
  hi <- size
  while (hi - lo > 0.1) {
    mid <- (lo + hi) / 2
    if (fits(mid)) lo <- mid else hi <- mid
  }
  lo
}

# Compose one (possibly multi-line) plain label into a single flat glyph set.
# A single-line label delegates straight to the cache, so it is byte-for-byte
# identical to the pre-multi-line path. Returns the same shape as a
# `.shape_cached` entry (w/h/n + glyph arrays), in points.
#
# Prefer `.compose_plain_batch()` when composing many labels: this one shapes a
# single label per call, which defeats `.shape_cached()`'s miss-batching.
.compose_plain <- function(
  label,
  family,
  italic,
  weight,
  size,
  features = NULL,
  lineheight = .LINEHEIGHT
) {
  if (!.has_line_break(label)) {
    return(.shape_cached(label, family, italic, weight, size, features)[[1]])
  }
  .stack_lines(
    .shape_cached(.label_lines(label), family, italic, weight, size, features),
    size,
    lineheight = lineheight
  )
}

# Compose MANY plain labels, shaping every distinct line across ALL of them in a
# single `.shape_cached()` call.
#
# Composing label-by-label would send one string per call to `.shape_cached()`,
# so its "shape the misses together" path would never fire and every distinct
# label would re-resolve its font through `systemfonts`. At 5000 distinct labels
# that would cost ~4x (1.57 s vs 0.39 s) and would make font resolution 56% of
# a cold render. Multi-line support is kept — the lines are simply pooled with
# every other label's before shaping, then re-stacked per label.
#
# Returns a list aligned with `labels`, each element a `.shape_cached`-shaped entry.
.compose_plain_batch <- function(
  labels,
  family,
  italic,
  weight,
  size,
  features = NULL,
  lineheight = .LINEHEIGHT,
  align = "left"
) {
  multi <- .has_line_break(labels)
  # Common case: nothing to split, so each label is its own only line and the
  # cache call is exactly the pre-e6d4d19 one.
  if (!any(multi)) {
    return(.shape_cached(labels, family, italic, weight, size, features))
  }
  parts <- as.list(labels)
  parts[multi] <- lapply(labels[multi], .label_lines)
  # One shaping call for the union of every line of every label. Lines are looked
  # up by POSITION, not by name: a blank line ("a\n\nb") is the empty string, and
  # `x[""]` never matches a name, so a named lookup would silently drop it.
  need <- unique(unlist(parts, use.names = FALSE))
  sh <- .shape_cached(need, family, italic, weight, size, features)
  at <- lapply(parts, match, table = need)
  out <- vector("list", length(labels))
  out[!multi] <- sh[unlist(at[!multi], use.names = FALSE)]
  out[multi] <- lapply(at[multi], function(i) {
    .stack_lines(sh[i], size, align = align, lineheight = lineheight)
  })
  out
}

# Shape and emit many labels (a vectorised text grob). Unique strings are
# shaped once per font via the cache, then one FFI call builds one text node
# per label from the flat glyph arrays. `x`/`y` are unit vectors recycled to
# the label count; `rot` is per-label. `family`, `fontface` and `fontsize` are
# one value or one per label: labels are shaped in one pass per distinct font.
# `ecol`/`ealpha` are per-label colours and opacities over the shared
# `col`/`alpha` (NULL when the labels share them). A label with a missing size
# draws nothing. Labels may contain "\n" (multi-line); each unique label is
# composed once per font.
.draw_text_batch <- function(
  scene,
  labels,
  x,
  y,
  hjust,
  vjust,
  rot,
  family,
  fontface,
  fontsize,
  col,
  alpha,
  halo = NULL,
  features = NULL,
  wrap = NULL,
  keys = NULL,
  lineheight = .LINEHEIGHT,
  ecol = NULL,
  ealpha = NULL,
  align = "left"
) {
  labels <- as.character(labels)
  n <- length(labels)
  keep <- !is.na(labels) & nzchar(labels)
  per_font <- length(family) > 1L ||
    length(fontface) > 1L ||
    length(fontsize) > 1L
  if (per_font) {
    family <- rep_len(family, n)
    family[is.na(family)] <- ""
    fontface <- rep_len(fontface, n)
    fontsize <- rep_len(fontsize, n)
    keep <- keep & !is.na(fontsize)
  }
  if (!any(keep)) {
    return(invisible())
  }
  scale <- scene$dpi() / 72
  # Each label's shaped entry, and the label as drawn (wrapped, if it was).
  ent_all <- vector("list", n)
  if (per_font) {
    # Each distinct size costs a shaping call, so a continuous size per label
    # (a size scale) would shape every label on its own. Unwrapped labels are
    # shaped at their size rounded to `.SHAPE_QUANTUM` and scaled to it: each
    # glyph keeps its exact size, and its position moves by less than the
    # rounding HarfBuzz itself applies to every advance.
    shape_size <- fontsize
    if (is.null(wrap)) {
      q <- round(fontsize / .SHAPE_QUANTUM) * .SHAPE_QUANTUM
      ok <- !is.na(q) & q > 0
      shape_size[ok] <- q[ok]
    }
    font <- paste(family, fontface, format(shape_size, digits = 15), sep = "\r")
    # One pass over the labels groups them by font, so many fonts (a size
    # per label) cost no more than one scan.
    for (i in split(which(keep), font[keep])) {
      sh <- .shape_text_set(
        labels[i],
        family[i[1L]],
        fontface[i[1L]],
        shape_size[i[1L]],
        features,
        wrap,
        lineheight,
        align
      )
      labels[i] <- sh$label
      if (is.null(wrap)) {
        k <- fontsize[i] / shape_size[i]
        moved <- k != 1
        sh$ent[moved] <- Map(.scale_shaped, sh$ent[moved], k[moved])
      } else {
        fontsize[i] <- sh$size
      }
      ent_all[i] <- sh$ent
    }
  } else {
    sh <- .shape_text_set(
      labels[keep],
      family,
      fontface,
      fontsize,
      features,
      wrap,
      lineheight,
      align
    )
    ent_all[keep] <- sh$ent
    labels[keep] <- sh$label
    # auto-fit may have picked a smaller size than the one asked for
    fontsize <- sh$size
  }
  # Drawn labels: those kept that shaped to >= 1 glyph (drops e.g. control chars).
  drawn <- which(keep)
  nper <- vapply(ent_all[drawn], `[[`, integer(1), "n")
  ok <- nper > 0L
  drawn <- drawn[ok]
  ent <- ent_all[drawn] # cached entries for drawn labels, in draw order
  nper <- nper[ok]
  if (length(drawn) == 0L) {
    return(invisible())
  }
  cx <- .coord(x, "npc", n)
  cy <- .coord(y, "npc", n)
  rot <- vctrs::vec_recycle(as.numeric(rot), n)
  at <- function(v) if (length(v) > 1L) v[drawn] else v
  estyle <- if (!is.null(ecol) || !is.null(ealpha)) {
    list(
      col = .elem_rgba(if (!is.null(ecol)) ecol[drawn], length(drawn)),
      alpha = .elem_num(if (!is.null(ealpha)) ealpha[drawn], length(drawn))
    )
  }
  fam <- .shaped_family(at(family), at(fontface))
  # One FFI call builds one text node per label from the flat glyph arrays.
  scene$texts(
    cx$value[drawn],
    cy$value[drawn],
    cx$code[drawn],
    cx$offset[drawn],
    cy$code[drawn],
    cy$offset[drawn],
    rot[drawn],
    hjust,
    vjust,
    vapply(ent, `[[`, double(1), "w") * scale,
    vapply(ent, `[[`, double(1), "h") * scale,
    as.integer(nper),
    unlist(lapply(ent, `[[`, "index"), use.names = FALSE),
    unlist(lapply(ent, `[[`, "xoff"), use.names = FALSE) * scale,
    unlist(lapply(ent, `[[`, "yoff"), use.names = FALSE) * scale,
    unlist(lapply(ent, `[[`, "fsize"), use.names = FALSE) * scale,
    unlist(lapply(ent, `[[`, "fpath"), use.names = FALSE),
    unlist(lapply(ent, `[[`, "findex"), use.names = FALSE),
    labels[drawn],
    fam,
    .primary_family(fam, at(fontface)),
    at(fontface),
    as.numeric(at(fontsize)),
    .rs_col_inh(col),
    .rs_num_inh(alpha),
    estyle,
    .rs_col_inh(halo$col),
    (halo$width %||% 0) * scale,
    if (is.null(keys)) character(0) else keys[drawn],
    lineheight
  )
  invisible()
}

# The step, in points, that `.draw_text_batch()` rounds per-label font sizes
# to for shaping.
.SHAPE_QUANTUM <- 1 / 64

# A shaped entry (see `.shape_cached()`) scaled by `k`, as shaping at `k`
# times the size would lay it out.
.scale_shaped <- function(e, k) {
  e$w <- e$w * k
  e$h <- e$h * k
  if (e$n > 0L) {
    e$xoff <- e$xoff * k
    e$yoff <- e$yoff * k
    e$fsize <- e$fsize * k
  }
  e
}

# Shape labels that share one font: `.compose_plain_batch()` for unwrapped
# labels, else each wrapped to `wrap$width` (and auto-fit, if asked). Returns
# `list(ent, label, size)`: each label's shaped entry, the label as drawn, and
# the font size they were shaped at (the fitted one under auto-fit). `align`
# places the lines of an unwrapped multi-line label within its widest line.
.shape_text_set <- function(
  labels,
  family,
  fontface,
  fontsize,
  features,
  wrap,
  lineheight,
  align = "left"
) {
  face <- .rs_face(fontface)
  uniq <- unique(labels)
  if (is.null(wrap)) {
    shaped <- .compose_plain_batch(
      uniq,
      family,
      face$italic,
      face$weight,
      fontsize,
      features,
      lineheight,
      align
    )
    return(list(
      ent = shaped[match(labels, uniq)],
      label = labels,
      size = fontsize
    ))
  }
  # Auto-fit picks ONE size for the whole grob -- the smallest any label needs.
  # Per-label sizes would render fine (glyph sizes are per glyph) but a row of
  # labels at four different sizes is a defect, not a feature.
  if (!is.null(wrap$fit)) {
    fontsize <- min(vapply(
      uniq,
      .fit_size,
      double(1),
      width = wrap$width,
      height = wrap$height,
      align = wrap$align,
      family = family,
      italic = face$italic,
      weight = face$weight,
      size = fontsize,
      min_size = wrap$fit,
      features = features,
      lineheight = lineheight,
      USE.NAMES = FALSE
    ))
  }
  shaped <- lapply(
    uniq,
    .compose_wrapped,
    width = wrap$width,
    align = wrap$align,
    family = family,
    italic = face$italic,
    weight = face$weight,
    size = fontsize,
    features = features,
    lineheight = lineheight
  )
  # The label travelling to the backend is the *wrapped* one, with the chosen
  # breaks as newlines. It is metadata -- PDF `ToUnicode`, SVG native `<text>`
  # -- and it has to describe what was actually drawn: the SVG backend splits
  # it per line and matches the parts against the glyph baselines, so the
  # unwrapped string would not line up and would cost native text.
  wrapped_lab <- vapply(
    shaped,
    function(e) paste(e$lines, collapse = "\n"),
    character(1)
  )
  m <- match(labels, uniq)
  list(ent = shaped[m], label = wrapped_lab[m], size = fontsize)
}

# Shape one label and hand it to the backend with a baseline path. The glyph
# arrays are exactly what `.draw_text_batch()` builds for a single label; only
# the anchor differs, so on-path text inherits halos, features and every
# backend without any of them knowing about it.
#
# A newline is meaningless on a curve (there is no second baseline to stack
# onto), so the label is flattened to one line.
.draw_text_path <- function(
  scene,
  label,
  x,
  y,
  hjust,
  vjust,
  offset,
  family,
  fontface,
  fontsize,
  col,
  alpha,
  halo = NULL,
  features = NULL,
  key = ""
) {
  label <- as.character(label)
  enc <- Encoding(label)
  label <- gsub(
    "(?:[\n\r]|\xe2\x80[\xa8\xa9])+",
    " ",
    label,
    perl = TRUE,
    useBytes = TRUE
  )
  Encoding(label) <- enc
  if (is.na(label) || !nzchar(label)) {
    return(invisible())
  }
  scale <- scene$dpi() / 72
  face <- .rs_face(fontface)
  e <- .shape_cached(
    label,
    family,
    face$italic,
    face$weight,
    fontsize,
    features
  )[[1]]
  if (e$n == 0L) {
    return(invisible())
  }
  cx <- .coord(x, "npc", length(x))
  cy <- .coord(y, "npc", length(y))
  fam <- .shaped_family(family, fontface)
  scene$text_path(
    cx$value,
    cy$value,
    cx$code,
    cx$offset,
    cy$code,
    cy$offset,
    offset,
    hjust,
    vjust,
    e$w * scale,
    e$h * scale,
    e$index,
    e$xoff * scale,
    e$yoff * scale,
    e$fsize * scale,
    e$fpath,
    e$findex,
    label,
    fam,
    .primary_family(fam, fontface),
    fontface,
    fontsize,
    .rs_col_inh(col),
    .rs_num_inh(alpha),
    .rs_col_inh(halo$col),
    (halo$width %||% 0) * scale,
    key
  )
  invisible()
}

# --- rich (markdown) labels -------------------------------------------------

#' Rich-text labels (markdown subset)
#'
#' `vl_md()` builds a styled label from a small markdown/HTML-free subset, for use as
#' the `label` of [vl_text_grob()] (and anywhere a label is measured with
#' [vl_grob_width()]/[vl_grob_height()]). The base font/size/colour come from `gp`; markup
#' spans override per run.
#'
#' Supported markup:
#' * `**bold**`
#' * `*italic*` or `_italic_`
#' * `^sup^` (superscript) and `~sub~` (subscript)
#' * `[text]{#c00}` — a coloured span (any R colour: name or hex)
#' * `$...$` — inline math in [vl_tex()]'s notation, typeset by the same engine
#'   and set on the line's baseline (`"electron mass $m_e$ in **kg**"`)
#'
#' Math follows pandoc's rules for `$`, with a stricter close: the opening `$`
#' must be followed by a non-space, and the closing `$` preceded by a non-space
#' and not followed by a letter or a digit (pandoc only rules out a digit). So
#' prices stay prose: `"costs $5 to $10"`, `"Revenue ($M) vs cost ($K)"` and
#' `"(US$bn) and (US$m)"` have no math. Write `\\$` for a literal dollar
#' sign. Display math (`$$...$$`) is not supported; `$$` is kept as literal
#' text. Markup inside `$...$` is TeX, not markdown; the formula takes its
#' span's colour and size, and a tall formula makes its line taller. Math that
#' does not parse is an error naming its position in the label.
#'
#' Spans nest (e.g. `**a^2^**`). `vl_md()` with no markup is equivalent to the plain
#' string. Embedded newlines (`\n`) start a new line (stacked baseline-to-baseline).
#'
#' `vl_md()` is vectorised: a length-1 input returns a single `vellum_md_label`; a
#' longer vector returns a list of them (one per element), so a `vellumplot` mark can
#' carry a per-datum rich label.
#'
#' @param text A markup string (or a character vector for per-element labels).
#' @return A `vellum_md_label` (length-1 `text`) or a list of them (length > 1).
#' @examples
#' lab <- vl_md("R^2^ = **0.91**")
#' labs <- vl_md(c("*a*", "**b**")) # a list of two labels
#' vl_md("kinetic energy $\\frac{1}{2}mv^2$ in **J**")
#' @export
vl_md <- function(text) {
  text <- as.character(text)
  if (length(text) == 0L) {
    return(list())
  }
  if (length(text) == 1L) {
    return(.md_one(text, call = environment()))
  }
  lapply(text, .md_one, call = environment())
}

# Build one `vellum_md_label` from a single markup string, splitting on "\n" into
# lines whose run lists are joined by a break marker (`list(brk = TRUE)`).
.md_one <- function(text, call = parent.frame()) {
  if (is.na(text)) {
    text <- ""
  }
  lines <- .split_lines(text)
  if (!length(lines)) {
    lines <- ""
  }
  runs <- list()
  for (i in seq_along(lines)) {
    if (i > 1L) {
      runs[[length(runs) + 1L]] <- list(brk = TRUE)
    }
    # Inline math first: each `$...$` span becomes one placeholder character,
    # so the markdown delimiters inside math (`_`, `^`, `*`) are never seen by
    # the markdown parser. A line without `$` passes through untouched.
    ex <- .md_math_extract(lines[i], call = call)
    line_runs <- .md_parse(ex$text)
    if (length(ex$math) || ex$escaped) {
      line_runs <- .md_math_splice(line_runs, ex$math)
    }
    runs <- c(runs, line_runs)
  }
  plain <- paste0(
    vapply(runs, function(r) r$text %||% "\n", character(1)),
    collapse = ""
  )
  vellum_md_label(runs = runs, text = plain)
}

# --- inline math in vl_md() ------------------------------------------------------

# Placeholders: a math span is one private-use character U+E000 + k; an escaped
# `\$` is U+E0FF until the runs are spliced, then a literal "$".
.MD_MATH_BASE <- 0xE000L
.MD_DOLLAR <- intToUtf8(0xE0FFL)

# Find the `$...$` math spans of one line with pandoc's rules, the close made
# stricter: an opening `$` has a non-space right after it; a closing `$` has a
# non-space right before it and no letter or digit right after it (pandoc bans
# only a digit; currency such as "($M) vs ($K)" is common in axis titles); `\$` is a literal dollar; `$$` (display
# math, unsupported) stays two literal dollars. A `$` that opens nothing is
# literal, so "costs $5 to $10" is plain text. Each span's TeX is checked here,
# so a bad formula fails at vl_md() time like vl_tex() does.
.md_math_extract <- function(text, call = parent.frame()) {
  none <- list(text = text, math = character(0), escaped = FALSE)
  if (!grepl("$", text, fixed = TRUE)) {
    return(none)
  }
  ch <- strsplit(text, "", fixed = TRUE)[[1]]
  n <- length(ch)
  out <- character(0)
  math <- character(0)
  escaped <- FALSE
  is_space <- function(x) grepl("^[[:space:]]$", x)
  i <- 1L
  while (i <= n) {
    c <- ch[i]
    if (c == "\\" && i < n && ch[i + 1L] == "$") {
      out <- c(out, .MD_DOLLAR)
      escaped <- TRUE
      i <- i + 2L
      next
    }
    if (c != "$") {
      out <- c(out, c)
      i <- i + 1L
      next
    }
    if (i < n && ch[i + 1L] == "$") {
      out <- c(out, "$", "$")
      i <- i + 2L
      next
    }
    close <- NA_integer_
    if (i < n && !is_space(ch[i + 1L])) {
      j <- i + 2L
      while (j <= n) {
        if (
          ch[j] == "$" &&
            ch[j - 1L] != "\\" &&
            !is_space(ch[j - 1L]) &&
            !(j < n && grepl("[[:alnum:]]", ch[j + 1L]))
        ) {
          close <- j
          break
        }
        j <- j + 1L
      }
    }
    if (is.na(close)) {
      out <- c(out, "$")
      i <- i + 1L
      next
    }
    src <- paste(ch[(i + 1L):(close - 1L)], collapse = "")
    bad <- rs_math_check(src)
    if (!is.null(bad)) {
      cli::cli_abort(
        c(
          "Can't parse the math in the {.fn vl_md} label.",
          x = "{bad$message} at position {i + bad$position} of the label.",
          i = "In {.code {text}}."
        ),
        call = call,
        class = "vellum_tex_error"
      )
    }
    math <- c(math, src)
    if (length(math) > 255L) {
      cli::cli_abort(
        "An {.fn vl_md} label line can hold at most 255 formulas.",
        call = call
      )
    }
    out <- c(out, intToUtf8(.MD_MATH_BASE + length(math) - 1L))
    i <- close + 1L
  }
  list(text = paste(out, collapse = ""), math = math, escaped = escaped)
}

# Split parsed runs at the math placeholders: text pieces keep their run's
# style; each placeholder becomes a math run (`math` = the TeX source, `text`
# = "$source$" for the label's plain text) with the same size, baseline shift
# and colour, so `^$x$^` or `[$y$]{red}` style the formula too.
.md_math_splice <- function(runs, math) {
  out <- list()
  pat <- sprintf(
    "([%s-%s])",
    intToUtf8(.MD_MATH_BASE),
    intToUtf8(.MD_MATH_BASE + 254L)
  )
  for (r in runs) {
    pieces <- regmatches(r$text, gregexpr(pat, r$text), invert = NA)[[1]]
    for (p in pieces) {
      if (!nzchar(p)) {
        next
      }
      code <- utf8ToInt(p)
      if (
        length(code) == 1L &&
          code >= .MD_MATH_BASE &&
          code < .MD_MATH_BASE + 255L
      ) {
        src <- math[code - .MD_MATH_BASE + 1L]
        mr <- r
        mr$text <- paste0("$", src, "$")
        mr$math <- src
        out[[length(out) + 1L]] <- mr
      } else {
        tr <- r
        tr$text <- gsub(.MD_DOLLAR, "$", p, fixed = TRUE)
        out[[length(out) + 1L]] <- tr
      }
    }
  }
  if (!length(out)) list(.md_run("", .md_style())) else out
}

# A run-style descriptor. `size` is a multiplier on the base fontsize; `dy` is a
# baseline shift in base-em (fraction of the base fontsize, +up); `col` is NA to
# inherit the base colour.
.md_style <- function(
  bold = FALSE,
  italic = FALSE,
  size = 1,
  dy = 0,
  col = NA_character_
) {
  list(bold = bold, italic = italic, size = size, dy = dy, col = col)
}
.md_run <- function(text, st) {
  list(
    text = text,
    bold = st$bold,
    italic = st$italic,
    size = st$size,
    dy = st$dy,
    col = st$col
  )
}

# First index >= `from` where the fixed substring `delim` occurs, or NA.
.md_find <- function(text, delim, from) {
  n <- nchar(text)
  if (from > n) {
    return(NA_integer_)
  }
  hay <- substr(text, from, n)
  p <- regexpr(delim, hay, fixed = TRUE)
  if (p[1] < 0) NA_integer_ else from + p[1] - 1L
}

# A `[inner]{colour}` span starting at `[` at index `i`. Returns list(inner, col,
# end) where `end` is the index of the closing `}`, or NULL if not a colour span.
.md_find_colspan <- function(text, i) {
  br <- .md_find(text, "]{", i + 1L)
  if (is.na(br)) {
    return(NULL)
  }
  brace <- .md_find(text, "}", br + 2L)
  if (is.na(brace)) {
    return(NULL)
  }
  list(
    inner = substr(text, i + 1L, br - 1L),
    col = substr(text, br + 2L, brace - 1L),
    end = brace
  )
}

# Parse a markup string into a flat list of styled runs. Recursive descent: each
# opening delimiter's matching close bounds an inner region parsed with the
# augmented style, so spans nest. Unmatched delimiters are treated as literals.
.md_parse <- function(text) {
  runs <- .md_parse_region(text, .md_style())
  runs <- Filter(function(r) nzchar(r$text), runs)
  if (length(runs) == 0L) list(.md_run("", .md_style())) else runs
}

.md_parse_region <- function(text, st) {
  runs <- list()
  buf <- ""
  n <- nchar(text)
  i <- 1L
  # The pending literal text as a run (none when empty), after `runs`.
  emit <- function(runs, buf) {
    if (nzchar(buf)) c(runs, list(.md_run(buf, st))) else runs
  }
  while (i <= n) {
    two <- substr(text, i, i + 1L)
    one <- substr(text, i, i)
    if (two == "**") {
      close <- .md_find(text, "**", i + 2L)
      if (!is.na(close)) {
        runs <- emit(runs, buf)
        buf <- ""
        inner <- substr(text, i + 2L, close - 1L)
        runs <- c(
          runs,
          .md_parse_region(inner, utils::modifyList(st, list(bold = TRUE)))
        )
        i <- close + 2L
        next
      }
    }
    if (one == "*" || one == "_") {
      close <- .md_find(text, one, i + 1L)
      if (!is.na(close)) {
        runs <- emit(runs, buf)
        buf <- ""
        inner <- substr(text, i + 1L, close - 1L)
        runs <- c(
          runs,
          .md_parse_region(inner, utils::modifyList(st, list(italic = TRUE)))
        )
        i <- close + 1L
        next
      }
    }
    if (one == "^") {
      close <- .md_find(text, "^", i + 1L)
      if (!is.na(close)) {
        runs <- emit(runs, buf)
        buf <- ""
        inner <- substr(text, i + 1L, close - 1L)
        sub <- utils::modifyList(
          st,
          list(size = st$size * 0.7, dy = st$dy + 0.35 * st$size)
        )
        runs <- c(runs, .md_parse_region(inner, sub))
        i <- close + 1L
        next
      }
    }
    if (one == "~") {
      close <- .md_find(text, "~", i + 1L)
      if (!is.na(close)) {
        runs <- emit(runs, buf)
        buf <- ""
        inner <- substr(text, i + 1L, close - 1L)
        sub <- utils::modifyList(
          st,
          list(size = st$size * 0.7, dy = st$dy - 0.15 * st$size)
        )
        runs <- c(runs, .md_parse_region(inner, sub))
        i <- close + 1L
        next
      }
    }
    if (one == "[") {
      cs <- .md_find_colspan(text, i)
      if (!is.null(cs)) {
        runs <- emit(runs, buf)
        buf <- ""
        runs <- c(
          runs,
          .md_parse_region(cs$inner, utils::modifyList(st, list(col = cs$col)))
        )
        i <- cs$end + 1L
        next
      }
    }
    buf <- paste0(buf, one)
    i <- i + 1L
  }
  emit(runs, buf)
}

# Combine the base fontface with a run's bold/italic flags. A weighted base
# (`"<face>@<weight>"`, see `.gp_face()`) keeps its weight, raised to at least
# 700 by a bold run, so `**x**` still stands out from a light or regular base.
.md_run_face <- function(base, run) {
  base <- tolower(as.character(base)[1])
  if (grepl("@", base, fixed = TRUE)) {
    w <- as.integer(sub(".*@", "", base))
    it <- isTRUE(run$italic) || grepl("italic|oblique", base)
    if (isTRUE(run$bold)) {
      w <- max(w, 700L)
    }
    return(paste0(if (it) "italic" else "plain", "@", w))
  }
  b <- isTRUE(run$bold) || grepl("bold", base)
  it <- isTRUE(run$italic) || grepl("italic|oblique", base)
  if (b && it) {
    "bold.italic"
  } else if (b) {
    "bold"
  } else if (it) {
    "italic"
  } else {
    "plain"
  }
}

# Shape every run of a markdown label and concatenate into one advance-accumulated
# glyph set. Returns flat per-glyph arrays (index/xoff/yoff/fsize/fpath/findex), a
# per-glyph colour character vector, and the composed extent (w, h). All lengths
# are in points (the caller scales by dpi/72 for drawing, or converts for
# measurement). `base_col` resolves a run's inherited colour.
.md_compose <- function(
  label,
  family,
  fontface,
  fontsize,
  base_col,
  features = NULL,
  lineheight = .LINEHEIGHT,
  align = "left"
) {
  # A label with inline math takes the math-aware composer; every other label
  # keeps this path exactly, so its glyphs (and scenes) are unchanged.
  if (any(vapply(label@runs, function(r) !is.null(r$math), logical(1)))) {
    return(.md_compose_math(
      label,
      family,
      fontface,
      fontsize,
      base_col,
      features,
      lineheight,
      align
    ))
  }
  # Split the flat run list into lines at the `brk` markers (single-line labels
  # yield one line and a zero line-offset, so their output is unchanged).
  lines <- list()
  cur <- list()
  for (run in label@runs) {
    if (isTRUE(run$brk)) {
      lines[[length(lines) + 1L]] <- cur
      cur <- list()
    } else {
      cur[[length(cur) + 1L]] <- run
    }
  }
  lines[[length(lines) + 1L]] <- cur
  nl <- length(lines)
  lead <- fontsize * lineheight

  gid <- integer(0)
  gx <- numeric(0)
  gy <- numeric(0)
  gsize <- numeric(0)
  gpath <- character(0)
  gface <- integer(0)
  cols <- character(0)
  # The line each glyph is on, and each line's width, to align the lines.
  gline <- integer(0)
  lw <- numeric(nl)
  # The styled runs as the backend can write them as native text (PowerPoint
  # text runs): text, face, size and baseline shift (points) and glyph
  # count per run; a line break is a run with `ng = -1` whose size is the line
  # pitch. The shift is where the run's baseline really sits above the line's:
  # a run's glyphs are placed from its box bottom, which lies higher in a
  # smaller font, so a superscript's baseline rises less than its `dy`.
  ref_yoff <- NULL
  sp_text <- character(0)
  sp_face <- character(0)
  sp_size <- numeric(0)
  sp_dy <- numeric(0)
  sp_ng <- integer(0)
  wmax <- 0
  top <- 0
  bot <- 0
  for (li in seq_len(nl)) {
    if (li > 1L) {
      sp_text <- c(sp_text, "")
      sp_face <- c(sp_face, "")
      sp_size <- c(sp_size, lead)
      sp_dy <- c(sp_dy, 0)
      sp_ng <- c(sp_ng, -1L)
    }
    loff <- ((nl - 1) / 2 - (li - 1)) * lead # line baseline, centred about 0 (+up)
    adv <- 0
    runs <- Filter(function(r) nzchar(r$text), lines[[li]])
    for (ri in seq_along(runs)) {
      run <- runs[[ri]]
      face <- .rs_face(.md_run_face(fontface, run))
      rsize <- fontsize * run$size
      sh <- .shape_cached(
        run$text,
        family,
        face$italic,
        face$weight,
        rsize,
        features
      )[[1]]
      dyp <- run$dy * fontsize + loff
      sp_text <- c(sp_text, run$text)
      sp_face <- c(sp_face, .md_run_face(fontface, run))
      sp_size <- c(sp_size, rsize)
      rise <- run$dy * fontsize
      if (run$dy != 0 && sh$n > 0L) {
        if (is.null(ref_yoff)) {
          bf <- .rs_face(fontface)
          ref <- .shape_cached(
            "x",
            family,
            bf$italic,
            bf$weight,
            fontsize,
            features
          )[[1]]
          ref_yoff <- if (ref$n > 0L) ref$yoff[1] else 0
        }
        rise <- rise + sh$yoff[1] - ref_yoff
      }
      sp_dy <- c(sp_dy, rise)
      sp_ng <- c(sp_ng, as.integer(sh$n))
      if (sh$n > 0L) {
        gid <- c(gid, sh$index)
        gx <- c(gx, sh$xoff + adv)
        gy <- c(gy, sh$yoff + dyp)
        gsize <- c(gsize, sh$fsize)
        gpath <- c(gpath, sh$fpath)
        gface <- c(gface, sh$findex)
        rc <- if (is.na(run$col)) base_col else run$col
        cols <- c(cols, rep(rc, sh$n))
        gline <- c(gline, rep(li, sh$n))
      }
      adv <- adv + sh$w
      # The shaper's width leaves out trailing white space, so "mass " and
      # "mass" measure the same. Before another run that space is part of the
      # line: add its advance, or "mass *M*" sets as "massM".
      if (ri < length(runs)) {
        adv <- adv + .md_trailing_space(run$text, family, face, rsize, features)
      }
      top <- max(top, dyp + sh$h)
      bot <- min(bot, dyp)
    }
    wmax <- max(wmax, adv)
    lw[li] <- adv
  }
  gx <- gx + .line_align_dx(lw, wmax, align)[gline]
  # Lift the block so its box's bottom is at 0: the lines were stacked about
  # the first line's origin, so a multi-line label (or a subscript) reached
  # below its own box.
  lift <- -bot
  list(
    gid = gid,
    gx = gx,
    gy = gy + lift,
    gsize = gsize,
    gpath = gpath,
    gface = gface,
    cols = cols,
    w = wmax,
    h = top - bot,
    baseline = lift +
      (nl - 1) / 2 * lead +
      .md_strut_depth(family, fontface, fontsize),
    spans = list(
      text = sp_text,
      face = sp_face,
      size = sp_size,
      dy = sp_dy,
      ng = sp_ng
    )
  )
}

# How far `align` moves each line of a block whose lines are `lw` wide within
# its widest line `w`: nothing for "left" (and "justify", whose lines without a
# width are set left), half the slack for "centre", all of it for "right".
.line_align_dx <- function(lw, w, align) {
  switch(
    align,
    centre = ,
    center = (w - lw) / 2,
    right = w - lw,
    numeric(length(lw))
  )
}

# The shaped descent of the label's font: where a line's baseline sits above
# the bottom of its line box.
.md_strut_depth <- function(family, fontface, fontsize) {
  .tex_strut(family, fontface, fontsize)[["depth"]]
}

# Compose an vl_md() label that has inline math. Text runs are shaped exactly as
# in `.md_compose()`; a math run is laid out by the math engine at the run's
# size and set on the run's baseline (the shaped descent of the label's font
# at that size above the run's box bottom, as a text run's glyphs sit). Line
# extents use the formula's TeX box (and its ink, should that reach further),
# so a fraction makes its line taller; lines stack at the usual leading or
# further apart when tall math needs it. The whole label is then lifted so the
# box's bottom is at 0 and holds every glyph and rule (measure == draw).
.md_compose_math <- function(
  label,
  family,
  fontface,
  fontsize,
  base_col,
  features = NULL,
  lineheight = .LINEHEIGHT,
  align = "left"
) {
  lines <- list()
  cur <- list()
  for (run in label@runs) {
    if (isTRUE(run$brk)) {
      lines[[length(lines) + 1L]] <- cur
      cur <- list()
    } else {
      cur[[length(cur) + 1L]] <- run
    }
  }
  lines[[length(lines) + 1L]] <- cur
  nl <- length(lines)
  lead <- fontsize * lineheight
  f <- .math_font()

  # Pass 1: lay out each line at baseline offset 0.
  laid <- vector("list", nl)
  for (li in seq_len(nl)) {
    g <- list(
      gid = integer(0),
      gx = numeric(0),
      gy = numeric(0),
      gsize = numeric(0),
      gpath = character(0),
      gface = integer(0),
      cols = character(0),
      rx = numeric(0),
      ry = numeric(0),
      rw = numeric(0),
      rh = numeric(0),
      rcols = character(0),
      gtext = character(0)
    )
    adv <- 0
    top <- 0
    bot <- 0
    runs <- Filter(function(r) nzchar(r$text), lines[[li]])
    for (ri in seq_along(runs)) {
      run <- runs[[ri]]
      rface <- .md_run_face(fontface, run)
      face <- .rs_face(rface)
      rsize <- fontsize * run$size
      dyp <- run$dy * fontsize
      rc <- if (is.na(run$col)) base_col else run$col
      if (!is.null(run$math)) {
        m <- rs_math_layout(run$math, f$path, f$index, rsize, FALSE)
        if (is.null(m$gid)) {
          cli::cli_abort("Can't typeset {.code {run$math}}: {m$message}.")
        }
        if (nzchar(m$missing)) {
          .tex_missing_warning(m$missing, f$path)
        }
        strut <- .tex_strut(family, rface, rsize)
        base <- dyp + strut[["depth"]]
        n <- length(m$gid)
        g$gid <- c(g$gid, m$gid)
        g$gx <- c(g$gx, m$gx + adv)
        g$gy <- c(g$gy, m$gy + base)
        g$gsize <- c(g$gsize, m$gsize)
        g$gpath <- c(g$gpath, rep(f$path, n))
        g$gface <- c(g$gface, rep(f$index, n))
        g$cols <- c(g$cols, rep(rc, n))
        g$gtext <- c(g$gtext, m$text)
        nr <- length(m$rx)
        g$rx <- c(g$rx, m$rx + adv)
        g$ry <- c(g$ry, m$ry + base)
        g$rw <- c(g$rw, m$rw)
        g$rh <- c(g$rh, m$rh)
        g$rcols <- c(g$rcols, rep(rc, nr))
        adv <- adv + m$width
        above <- max(m$box_height, m$ascent, strut[["height"]])
        below <- max(m$box_depth, m$depth, strut[["depth"]])
        top <- max(top, base + above)
        bot <- min(bot, base - below)
        next
      }
      sh <- .shape_cached(
        run$text,
        family,
        face$italic,
        face$weight,
        rsize,
        features
      )[[1]]
      if (sh$n > 0L) {
        g$gid <- c(g$gid, sh$index)
        g$gx <- c(g$gx, sh$xoff + adv)
        g$gy <- c(g$gy, sh$yoff + dyp)
        g$gsize <- c(g$gsize, sh$fsize)
        g$gpath <- c(g$gpath, sh$fpath)
        g$gface <- c(g$gface, sh$findex)
        g$cols <- c(g$cols, rep(rc, sh$n))
        # One character per glyph for PDF text: exact when the shaper made one
        # glyph per character, else padded so the count still matches.
        chars <- strsplit(run$text, "", fixed = TRUE)[[1]]
        chars <- if (length(chars) >= sh$n) {
          chars[seq_len(sh$n)]
        } else {
          c(chars, rep("\u200b", sh$n - length(chars)))
        }
        g$gtext <- c(g$gtext, paste(chars, collapse = ""))
      }
      adv <- adv + sh$w
      if (ri < length(runs)) {
        adv <- adv + .md_trailing_space(run$text, family, face, rsize, features)
      }
      top <- max(top, dyp + sh$h)
      bot <- min(bot, dyp)
    }
    g$w <- adv
    g$top <- top
    g$bot <- bot
    laid[[li]] <- g
  }

  # Pass 2: stack the lines (baseline-to-baseline at least the leading),
  # centred about 0 as `.md_compose()` centres them.
  off <- numeric(nl)
  if (nl > 1L) {
    for (li in 2:nl) {
      # TeX's rule (plain TeX's \lineskiplimit of 0pt): lines a leading
      # apart, unless their boxes would then overlap, in which case they are
      # set \lineskip (1pt at 10pt, scaled) apart. Boxes that fit within the
      # leading may come closer than \lineskip.
      need <- laid[[li]]$top - laid[[li - 1L]]$bot
      gap <- if (need > lead) need + fontsize * .LINESKIP else lead
      off[li] <- off[li - 1L] - gap
    }
    off <- off - (off[1] + off[nl]) / 2
  }
  top <- max(vapply(seq_len(nl), function(k) off[k] + laid[[k]]$top, 1))
  bot <- min(vapply(seq_len(nl), function(k) off[k] + laid[[k]]$bot, 1))
  lift <- -bot
  cat_field <- function(name, shift = NULL) {
    unlist(lapply(seq_len(nl), function(k) {
      v <- laid[[k]][[name]]
      if (is.null(shift)) v else v + off[k] + shift
    }))
  }
  lw <- vapply(laid, function(g) g$w, 1)
  dx <- .line_align_dx(lw, max(lw), align)
  shift_x <- function(name) {
    unlist(lapply(seq_len(nl), function(k) laid[[k]][[name]] + dx[k]))
  }
  list(
    gid = as.integer(cat_field("gid")),
    gx = as.numeric(shift_x("gx")),
    gy = as.numeric(cat_field("gy", lift)),
    gsize = as.numeric(cat_field("gsize")),
    gpath = as.character(cat_field("gpath")),
    gface = as.integer(cat_field("gface")),
    cols = as.character(cat_field("cols")),
    w = max(vapply(laid, function(g) g$w, 1)),
    h = top - bot,
    rx = as.numeric(shift_x("rx")),
    ry = as.numeric(cat_field("ry", lift)),
    rw = as.numeric(cat_field("rw")),
    rh = as.numeric(cat_field("rh")),
    rcols = as.character(cat_field("rcols")),
    gtext = paste(cat_field("gtext"), collapse = ""),
    baseline = lift + off[1] + .md_strut_depth(family, fontface, fontsize)
  )
}

# The advance of the white space that ends `text` (0 when there is none), in
# the run's face and size: shaped as leading space, which the shaper counts.
.md_trailing_space <- function(text, family, face, size, features = NULL) {
  ws <- regmatches(text, regexpr("[[:space:]]+$", text))
  if (!length(ws)) {
    return(0)
  }
  probe <- .shape_cached(
    c("x", paste0(ws, "x")),
    family,
    face$italic,
    face$weight,
    size,
    features
  )
  probe[[2]]$w - probe[[1]]$w
}

# Draw rich (markdown) labels at the `x`/`y` positions. `label` is either a single
# `vellum_md_label` (composed once and drawn at every position, the legend/title
# case) or a list of them (one per position, recycled — the per-datum mark_text
# case). Distinct labels are composed once (deduped by plain text). Mirrors
# `.draw_text_batch` but calls `texts_rich` with the per-glyph colour stream.
.draw_richtext_batch <- function(
  scene,
  label,
  x,
  y,
  hjust,
  vjust,
  rot,
  family,
  fontface,
  fontsize,
  col,
  alpha,
  halo = NULL,
  features = NULL,
  keys = NULL,
  lineheight = .LINEHEIGHT,
  align = "left"
) {
  base_col <- if (is.null(col) || is.na(col)) "black" else col
  scale <- scene$dpi() / 72
  n <- vctrs::vec_size_common(x, y)
  if (n == 0L) {
    return(invisible())
  }
  cx <- .coord(x, "npc", n)
  cy <- .coord(y, "npc", n)
  rot <- vctrs::vec_recycle(as.numeric(rot), n)
  drawn <- which(!is.na(cx$value) & !is.na(cy$value))
  np <- length(drawn)
  if (np == 0L) {
    return(invisible())
  }
  # One label per drawn position: a single label replicates; a list recycles.
  labs <- if (S7::S7_inherits(label, vellum_label)) {
    rep(list(label), np)
  } else {
    m <- length(label)
    if (m == 0L) {
      return(invisible())
    }
    label[((drawn - 1L) %% m) + 1L]
  }
  keytxt <- vapply(labs, .label_key, character(1))
  uk <- unique(keytxt)
  comp <- lapply(uk, function(t) {
    .label_compose(
      labs[[match(t, keytxt)]],
      family,
      fontface,
      fontsize,
      base_col,
      features,
      lineheight,
      align
    )
  })
  names(comp) <- uk
  # Concatenate the per-position glyph sets into the flat FFI arrays; `gp$alpha`
  # folds into the per-glyph RGBA alpha channel (mirrors hexagon_grob's fill).
  gid <- integer(0)
  gx <- numeric(0)
  gy <- numeric(0)
  gsize <- numeric(0)
  gpath <- character(0)
  gface <- integer(0)
  gcol <- integer(0)
  nper <- integer(np)
  w <- numeric(np)
  h <- numeric(np)
  # Rules (a vl_tex() label's fraction bars and radical overbars): a count per
  # label, then x, y, w, h and an RGBA colour per rule. Labels without rules
  # (every vl_md() label) send empty vectors, which the backend reads as none.
  nrule <- integer(np)
  rules <- numeric(0)
  rcol <- integer(0)
  nodelab <- character(np)
  gtext <- character(np)
  # Styled runs (`.md_compose()`'s `spans`) per label, for backends that write
  # native rich text. A label without them (math, vl_tex()) sends a zero count.
  nspan <- integer(np)
  sp_text <- character(0)
  sp_face <- character(0)
  sp_num <- numeric(0)
  for (j in seq_len(np)) {
    g <- comp[[keytxt[j]]]
    ng <- length(g$gid)
    nper[j] <- ng
    w[j] <- g$w * scale
    h[j] <- g$h * scale
    nodelab[j] <- g$text
    gtext[j] <- g$gtext
    sp <- g$spans
    if (!is.null(sp) && length(sp$text)) {
      nspan[j] <- length(sp$text)
      sp_text <- c(sp_text, sp$text)
      sp_face <- c(sp_face, sp$face)
      sp_num <- c(sp_num, rbind(sp$size, sp$dy, sp$ng))
    }
    nr <- length(g$rx)
    nrule[j] <- nr
    if (nr > 0L) {
      rules <- c(rules, rbind(g$rx, g$ry, g$rw, g$rh) * scale)
      m <- grDevices::col2rgb(g$rcols, alpha = TRUE)
      if (!is.null(alpha) && !is.na(alpha)) {
        m[4L, ] <- round(m[4L, ] * alpha)
      }
      rcol <- c(rcol, as.integer(m))
    }
    if (ng > 0L) {
      gid <- c(gid, g$gid)
      gx <- c(gx, g$gx * scale)
      gy <- c(gy, g$gy * scale)
      gsize <- c(gsize, g$gsize * scale)
      gpath <- c(gpath, g$gpath)
      gface <- c(gface, g$gface)
      m <- grDevices::col2rgb(g$cols, alpha = TRUE)
      if (!is.null(alpha) && !is.na(alpha)) {
        m[4L, ] <- round(m[4L, ] * alpha)
      }
      gcol <- c(gcol, as.integer(m))
    }
  }
  fam <- .shaped_family(family, fontface)
  scene$texts_rich(
    cx$value[drawn],
    cy$value[drawn],
    cx$code[drawn],
    cx$offset[drawn],
    cy$code[drawn],
    cy$offset[drawn],
    rot[drawn],
    hjust,
    vjust,
    w,
    h,
    as.integer(nper),
    gid,
    gx,
    gy,
    gsize,
    gpath,
    gface,
    gcol,
    nodelab,
    fam,
    .primary_family(fam, fontface),
    fontface,
    fontsize,
    .rs_col_inh(base_col),
    .rs_num_inh(alpha),
    .rs_col_inh(halo$col),
    (halo$width %||% 0) * scale,
    if (is.null(keys)) character(0) else keys[drawn],
    if (any(nrule > 0L)) nrule else integer(0),
    rules,
    rcol,
    if (any(nzchar(gtext))) gtext else character(0),
    if (any(nspan > 0L)) nspan else integer(0),
    sp_text,
    sp_face,
    sp_num,
    lineheight
  )
  invisible()
}

# Composed extent of a rich label in points (w, h) — measurement path. Shares
# `.label_compose()` with the draw path so reserved layout space matches drawn
# glyphs (and, for a vl_tex() label, its rules).
.label_extent_pt <- function(
  label,
  family,
  fontface,
  fontsize,
  features = NULL,
  lineheight = .LINEHEIGHT
) {
  g <- .label_compose(
    label,
    family,
    fontface,
    fontsize,
    "black",
    features,
    lineheight
  )
  c(g$w, g$h)
}

# `family`, or the default family ("") when the system has no such family.
#
# The OS font matcher answers a family it does not know with a fallback font
# of its own choosing, which need not be one the shaper can open: on macOS a
# missing family asked for in bold matches a reserved system font
# (PingFangUI.ttc) that FreeType cannot load, and textshaping then crashes the
# R session. The default family matches a loadable face at every weight.
#
# A missing family matches what the default family matches at regular weight,
# so only such a family is looked up in the font lists; any other answer means
# the family is there. The font registry (`systemfonts::register_font()`,
# `register_variant()`) is asked first on every call, as `register_font()`
# and `clear_registry()` can change it at any time; a registered family wins
# over a system family of the same name, as it does in the shaper. A family
# the system has (or one a font added with `add_fonts()` gave a match of its
# own) is then remembered as found. A missing family is asked about again
# each time, so a font registered or added later is used; the system font
# list is read once per missing family.
#
# A family the system has can still match a file the shaper cannot open:
# macOS lists PingFang SC, but its faces live in PingFangUI.ttc, whose glyph
# outlines FreeType cannot read, and shaping text in it crashes the R session.
# So the face asked for (`italic`, `weight`) is matched and its file opened
# with FreeType first (`.face_loads()`); a face that does not open draws in
# the default family, with a warning. A family whose name starts with "."
# (macOS private UI fonts such as .AppleSystemUIFont) is never passed to the
# OS matcher, which crashes on it; it counts as not installed. `matched`,
# an environment, receives the face a system family was matched to (as
# `.font_file()` gives it), so the shaper need not match it again.
.family_known <- new.env(parent = emptyenv())
.family_listed <- new.env(parent = emptyenv())
.font_family <- function(
  family,
  italic = FALSE,
  weight = "normal",
  matched = NULL
) {
  if (!nzchar(family) || tolower(family) %in% .GENERIC_FAMILIES) {
    return(family)
  }
  # The registry comes first, as it does for the shaper: a font registered
  # under the name of a family the system has (in other letter case, say)
  # is the one drawn, even after the system's family was found.
  face <- .registered_face(family, italic, weight)
  if (!is.null(face)) {
    .family_known[[family]] <- "registry"
    if (face$ok) {
      return(family)
    }
    return(.loadable_family(family, italic, weight, face = face))
  }
  if (identical(.family_known[[family]], "system")) {
    return(.loadable_family(family, italic, weight, matched = matched))
  }
  if (startsWith(family, ".")) {
    return(.missing_family(family))
  }
  m <- systemfonts::match_fonts(c(family, ""))
  known <- m$path[1] != m$path[2] || m$index[1] != m$index[2]
  if (!known) {
    listed <- .family_listed[[family]]
    if (is.null(listed)) {
      sf <- systemfonts::system_fonts()
      listed <- tolower(family) %in% tolower(c(sf$family, sf$name))
      .family_listed[[family]] <- listed
    }
    known <- listed
  }
  if (known) {
    .family_known[[family]] <- "system"
    return(.loadable_family(family, italic, weight, matched = matched))
  }
  .missing_family(family)
}

# `family` warned about as not installed, and the default family ("") to draw
# in instead.
.missing_family <- function(family) {
  .family_known[[family]] <- NULL
  .render_warn(
    c(
      "Font family {.val {family}} is not installed.",
      i = "Text in it is drawn in the default font."
    ),
    class = "vellum_font_missing",
    id = paste0("vellum_font_missing:", family)
  )
  ""
}

# `family`, or the default family ("") with a warning when the file its face
# (`italic`, `weight`) matches cannot be opened. `face` is that file
# (`list(path, index)`) when the caller knows it, as for a registered family,
# whose registry rows name their files; otherwise the face is matched on every
# call, as a font added with `systemfonts::add_fonts()` can change the file
# it matches, and handed to `matched` (an environment) when given. Whether a
# file opens is kept per file (`.face_loads()`).
.loadable_family <- function(
  family,
  italic,
  weight,
  face = NULL,
  matched = NULL
) {
  if (is.null(face)) {
    face <- .font_file(family, italic, weight)
    if (!is.null(matched)) {
      matched$face <- face
    }
  }
  ok <- .face_loads(face$path, face$index)
  if (ok) {
    return(family)
  }
  .render_warn(
    c(
      "Font family {.val {family}} cannot be loaded.",
      i = "Its font file {.file {face$path}} does not open.",
      i = "Text in it is drawn in the default font."
    ),
    class = "vellum_font_missing",
    id = paste0("vellum_font_missing:", family)
  )
  ""
}

# The file and face index a registered `family` draws a face from, and
# whether it opens (`ok`, `.face_loads()`), or NULL when the registry has no
# such family. The answers are kept per family and
# face for as long as the registry stays as it is: it is read on every call
# (`register_font()` and `clear_registry()` change it), or given as `reg` by
# a caller that has just read it, and comparing it with the copy the answers
# came from is cheaper than looking the face up again.
.registry_seen <- new.env(parent = emptyenv())
.registered_face <- function(family, italic, weight, reg = NULL) {
  reg <- reg %||% systemfonts::registry_fonts()
  if (!identical(reg, .registry_seen$reg)) {
    .registry_seen$reg <- reg
    .registry_seen$face <- new.env(parent = emptyenv())
  }
  key <- paste(family, italic, weight, sep = "\r")
  hit <- .registry_seen$face[[key]]
  if (is.null(hit)) {
    rows <- which(tolower(.subset2(reg, "family")) == tolower(family))
    hit <- NA
    if (length(rows)) {
      hit <- .registry_face(reg, rows, italic, weight)
      hit$ok <- .face_loads(hit$path, hit$index)
    }
    .registry_seen$face[[key]] <- hit
  }
  if (identical(hit, NA)) NULL else hit
}

# The file and face index of the row of `reg` (`systemfonts::registry_fonts()`)
# among `rows`, one family's, that a face draws from: the row of the requested
# style, bold for a weight of "bold" or 600 and up. Read column by column, as
# subsetting the registry's tibble costs more than the rest of the lookup.
.registry_face <- function(reg, rows, italic, weight) {
  bold <- if (is.numeric(weight)) weight >= 600 else identical(weight, "bold")
  hit <- rows[
    .subset2(reg, "italic")[rows] == italic &
      (as.character(.subset2(reg, "weight")[rows]) == "bold") == bold
  ]
  i <- if (length(hit)) hit[1L] else rows[1L]
  list(path = .subset2(reg, "path")[i], index = .subset2(reg, "index")[i])
}

# Whether FreeType, which the shaper loads fonts with, opens face `index` of
# the font file at `path`. Opening it costs about half a millisecond, so the
# answer is kept per file and face.
.face_loadable <- new.env(parent = emptyenv())
.face_loads <- function(path, index) {
  if (is.na(path) || !nzchar(path)) {
    return(TRUE)
  }
  key <- paste(path, index, sep = "\r")
  ok <- .face_loadable[[key]]
  if (is.null(ok)) {
    ok <- tryCatch(
      {
        systemfonts::font_info(path = path, index = as.integer(index))
        TRUE
      },
      error = function(e) FALSE
    )
    .face_loadable[[key]] <- ok
  }
  ok
}

# The family names systemfonts resolves itself, whatever is installed.
.GENERIC_FAMILIES <- c("sans", "serif", "mono", "symbol")

# A numeric weight snapped to the nearest weight `family` has, so a family
# without the exact weight still draws in its own face. The OS font matcher
# does this for installed fonts, but a font added for the session
# (`systemfonts::add_fonts()`, `require_font()`) only matches its exact
# weights; asking such a family for 300 when it ships 400 silently gave the
# default sans-serif. Names ("bold"/"normal") pass through, and so does a
# weight for a family systemfonts does not list (e.g. the "sans" alias).
#
# Listing the fonts costs ~40 ms, so the answer is memoised per family /
# italic / weight. Each entry also keeps the files systemfonts matches for
# that weight, regular and bold (`.weight_probe()`); when they change -- a
# face was added with `add_fonts()` since -- the entry is recomputed, so
# adding the bold file of a family makes 700 resolve to it. (Adding an
# in-between face, say a 500 while 600 is memoised as 700, is not noticed.)
.weight_cache <- new.env(parent = emptyenv())
.snap_weight <- function(family, italic, weight) {
  if (!is.numeric(weight) || !nzchar(family)) {
    return(weight)
  }
  key <- paste(family, italic, weight, sep = "\r")
  probe <- .weight_probe(family, italic, weight)
  hit <- .weight_cache[[key]]
  if (!is.null(hit) && identical(hit$probe, probe)) {
    return(hit$weight)
  }
  snapped <- .nearest_weight(family, italic, weight)
  .weight_cache[[key]] <- list(weight = snapped, probe = probe)
  snapped
}

# What systemfonts matches for `family` at the requested weight, at regular
# and at bold (three ~25 us lookups). An added face changes at least one of
# them: its own weight, or -- for a family that was missing, where a font
# added for the session matches only exact weights and every other weight
# falls back to the default font -- the regular or bold match.
.weight_probe <- function(family, italic, weight) {
  m <- systemfonts::match_fonts(
    rep(family, 3L),
    italic = italic,
    weight = c(weight, 400L, 700L)
  )
  paste(m$path, m$index, collapse = "\r")
}

.nearest_weight <- function(family, italic, weight) {
  sf <- systemfonts::system_fonts()
  faces <- sf[tolower(sf$family) == tolower(family), , drop = FALSE]
  .pick_weight(faces, italic, weight)
}

# The weight to ask for from `faces` (rows of `systemfonts::system_fonts()`
# for one family: `italic`, `weight` and `width` columns): the nearest weight
# among faces of the requested style, a tie going to the heavier face.
#
# Faces of normal width come first: the OS matcher picks the nearest
# weight whatever its width, so Helvetica Neue at 900 would draw in
# "Condensed Black", narrower than every other weight. Asking for the nearest
# weight a normal-width face has (700 there) gets that face instead. A family
# with no normal-width face uses all of them. The matcher still chooses between
# faces of equal weight itself.
#
# Width tags are unreliable (Sukhumvit Set's Thin is tagged semicondensed but
# is not narrow; every face of Skia is tagged condensed), so a face counts as
# narrow or wide only when its style name says so too.
# A style name that says the face is narrower or wider than normal (also
# matching "SemiCondensed", "Ultra Expanded" and the like).
.WIDTH_STYLE <- "condensed|narrow|compressed|extended|expanded"

.pick_weight <- function(faces, italic, weight) {
  same_style <- faces[faces$italic == italic, , drop = FALSE]
  if (nrow(same_style)) {
    faces <- same_style
  }
  wd <- as.character(faces$width)
  named <- grepl(.WIDTH_STYLE, as.character(faces$style), ignore.case = TRUE)
  normal <- is.na(wd) | wd == "normal" | !named
  if (any(normal) && !all(normal)) {
    faces <- faces[normal, , drop = FALSE]
  }
  have <- 100L * as.integer(faces$weight)
  have <- have[!is.na(have)]
  if (!length(have)) {
    return(weight)
  }
  # nearest weight; a tie goes to the heavier face
  have[order(abs(have - weight), -have)][1]
}

# The family text in `family` and `fontface` was shaped in, one per element
# (recycled): `family` itself, or the default family ("") for one that is not
# installed or whose face does not open (`.font_family()`). Backends that name
# the font (SVG `font-family`) then name the font the text was measured in,
# not a family the viewer is as unlikely to have, whose stand-in would set
# the text at other widths.
.shaped_family <- function(family, fontface) {
  n <- max(length(family), length(fontface))
  family <- rep_len(as.character(family), n)
  fontface <- rep_len(as.character(fontface), n)
  key <- paste(family, fontface, sep = "\r")
  u <- unique(key)
  out <- vapply(
    match(u, key),
    function(i) {
      face <- .rs_face(fontface[i])
      .font_family(family[i], face$italic, face$weight)
    },
    character(1)
  )
  out[match(key, u)]
}

# The family name of the font R's generic `family` ("", "sans", "serif",
# "mono") matches in `fontface`, one per element of `family`/`fontface`
# (recycled); "" for a named family, which SVG writes as given. The SVG
# writer names this font before the CSS generic family: the glyphs cannot
# tell it, as the first one may come from a fallback font (CJK, emoji).
# Memoised per family and face.
.primary_cache <- new.env(parent = emptyenv())
.primary_family <- function(family, fontface) {
  n <- max(length(family), length(fontface))
  family <- rep_len(as.character(family), n)
  fontface <- rep_len(as.character(fontface), n)
  key <- paste(family, fontface, sep = "\r")
  out <- character(n)
  generic <- family %in% c("", "sans", "serif", "mono")
  for (k in unique(key[generic])) {
    hit <- .primary_cache[[k]]
    if (is.null(hit)) {
      i <- match(k, key)
      face <- .rs_face(fontface[i])
      m <- systemfonts::match_fonts(
        family[i],
        italic = face$italic,
        weight = face$weight
      )
      hit <- tryCatch(
        systemfonts::font_info(path = m$path, index = m$index)$family,
        error = function(e) ""
      )
      hit <- if (length(hit) == 1L && !is.na(hit)) hit else ""
      .primary_cache[[k]] <- hit
    }
    out[key == k] <- hit
  }
  out
}

# Map an R fontface to textshaping's italic/weight arguments. Memoised: there are
# only a handful of distinct fontfaces but `.rs_face` is called once per text grob.
# A face carrying a numeric weight (`"italic@300"`, built by `.gp_face()`) passes
# that number to textshaping, which picks the matching face file through
# systemfonts; otherwise the weight is "bold" or "normal" as before.
.face_cache <- new.env(parent = emptyenv())
.rs_face <- function(fontface) {
  f <- tolower(as.character(fontface)[1])
  if (is.na(f) || !nzchar(f)) {
    return(list(italic = FALSE, weight = "normal"))
  }
  v <- .face_cache[[f]]
  if (is.null(v)) {
    at <- regexpr("@", f, fixed = TRUE)
    v <- if (at > 0L) {
      list(
        italic = grepl("italic|oblique", substr(f, 1L, at - 1L)),
        weight = as.integer(substr(f, at + 1L, nchar(f)))
      )
    } else {
      list(
        italic = grepl("italic|oblique", f),
        weight = if (grepl("bold", f)) "bold" else "normal"
      )
    }
    .face_cache[[f]] <- v
  }
  v
}

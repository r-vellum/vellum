#' Size a unit by a grob's extent
#'
#' `vl_grob_width(grob)` and `vl_grob_height(grob)` return a [vl_unit()] equal to the drawn
#' width/height of `grob` — handy for sizing a [vl_viewport()] or [vl_grid_layout()]
#' track to its contents (e.g. a margin to an axis label). The extent is measured
#' **eagerly** to absolute millimetres at construction, so it is exact for text
#' and absolute-unit (`mm`/`in`/`pt`) grobs. A grob sized in `npc`/`native` has no
#' viewport-independent extent and is measured against a fixed reference, so for
#' those prefer `npc`/`native` directly.
#'
#' @param grob A grob (or composite subtree) to measure.
#' @param mult A multiplier on the measured extent (default 1).
#' @return A `unit` (in millimetres).
#' @examples
#' vl_grob_width(vl_text_grob("A wide axis label", gp = vl_gpar(fontsize = 14)))
#' vl_grob_height(vl_rect_grob(height = vl_unit(8, "mm")))
#' @export
vl_grob_width <- function(grob, mult = 1) {
  vl_unit(mult, "grobwidth", data = grob)
}

#' @rdname vl_grob_width
#' @export
vl_grob_height <- function(grob, mult = 1) {
  vl_unit(mult, "grobheight", data = grob)
}

# A grob's drawn extent as c(width_mm, height_mm). Text uses exact (advance)
# metrics; any other grob (incl. a gtree) is rendered into a throwaway scene and
# measured by its non-transparent bounding box. Device-independent for text and
# absolute geometry; npc/native content is measured against REF_IN.
.MEASURE_DPI <- 96
.MEASURE_REF_IN <- 12
.grob_extent <- function(g) {
  if (S7::S7_inherits(g, grob_text)) {
    if (.text_per_font(g)) {
      return(.text_extent_by_font(g))
    }
    fs <- .gp_fontsize(g@gp)
    fam <- g@gp@fontfamily %||% ""
    face <- .gp_face(g@gp)
    feat <- .gp_features(g@gp)
    # Lines stack at the gp's lineheight, as `compile()` draws them.
    lh <- .gp_lineheight(g@gp)
    if (.is_rich_label(g@label)) {
      # Rich label: measure the composed multi-run extent (points -> mm) so axis
      # gutters/tracks reserve the right space (shares `.label_compose()` with
      # drawing, for vl_md() and vl_tex() labels alike). A list (one label per
      # datum) reserves the largest.
      labs <- if (is.list(g@label)) g@label else list(g@label)
      ext <- vapply(
        labs,
        function(l) .label_extent_pt(l, fam, face, fs, feat, lh),
        numeric(2)
      )
      w <- max(ext[1, ]) / 72 * 25.4
      h <- max(ext[2, ]) / 72 * 25.4
    } else if (!is.na(g@width)) {
      # Width-constrained (wrapping / auto-fit) plain text: measure the *wrapped*
      # block, not the natural line, or a `grobheight`-sized track reserves one
      # line for text that draws as several. Mirrors `.text_wrap()` +
      # `.draw_text_batch()` so the reserved extent matches the drawn glyphs: the
      # box is `width` mm wide, and its height is the stacked wrapped-line count
      # (after auto-fit shrinks the font, if `fit` is set).
      labs <- .text_labels(g@label)
      if (length(labs) == 0L) {
        return(c(0, 0))
      }
      rf <- .rs_face(face)
      wpt <- g@width / 25.4 * 72
      hpt <- if (is.na(g@height)) NULL else g@height / 25.4 * 72
      size <- fs
      if (!is.na(g@fit)) {
        size <- min(vapply(
          labs,
          .fit_size,
          double(1),
          width = wpt,
          height = hpt,
          align = g@align,
          family = fam,
          italic = rf$italic,
          weight = rf$weight,
          size = fs,
          min_size = g@fit,
          features = feat,
          lineheight = lh,
          USE.NAMES = FALSE
        ))
      }
      ext <- lapply(
        labs,
        .compose_wrapped,
        width = wpt,
        align = g@align,
        family = fam,
        italic = rf$italic,
        weight = rf$weight,
        size = size,
        features = feat,
        lineheight = lh
      )
      w <- max(vapply(ext, function(e) e$w, double(1))) / 72 * 25.4
      h <- max(vapply(ext, function(e) e$h, double(1))) / 72 * 25.4
    } else {
      labs <- .text_labels(g@label)
      if (length(labs) == 0L) {
        return(c(0, 0))
      }
      # A single-line label takes its shaped metrics. A multi-line one is the
      # block `.draw_text_batch()` composes: lines stacked `lh` font sizes apart.
      # textshaping's own multi-line height spaces lines differently and
      # ignores `lineheight`, so a track sized by it would be too short.
      multi <- grepl("\n", labs, fixed = TRUE)
      single <- labs[!multi]
      # `face` may carry its weight ("plain@300", `.face_weight()`), which
      # the public measuring functions refuse: measure below their checks
      w <- .text_metric(single, fam, face, fs, 1, "mm", "width", feat)
      h <- .text_metric(single, fam, face, fs, 1, "mm", "height", feat)
      if (any(multi)) {
        rf <- .rs_face(face)
        ext <- .compose_plain_batch(
          labs[multi],
          fam,
          rf$italic,
          rf$weight,
          fs,
          feat,
          lh
        )
        w <- c(w, vapply(ext, `[[`, double(1), "w") / 72 * 25.4)
        h <- c(h, vapply(ext, `[[`, double(1), "h") / 72 * 25.4)
      }
      w <- max(w)
      h <- max(h)
    }
    # Rotation grows the axis-aligned bounding box; report the rotated extent so a
    # grobwidth/grobheight-sized region holds slanted/vertical text.
    rot <- (g@rot %||% 0)[1]
    if (!is.null(rot) && rot %% 180 != 0) {
      th <- rot * pi / 180
      c <- abs(cos(th))
      s <- abs(sin(th))
      return(c(w * c + h * s, w * s + h * c))
    }
    return(c(w, h))
  }
  # The measuring scene is a throwaway: suspend any viewport capture
  # (`vl_scene_model()`, a debug render) while compiling into it, so its viewports
  # are not recorded as the page's, as for a pattern tile.
  old_reg <- .debug_state$reg
  .set_debug_reg(NULL)
  on.exit(.set_debug_reg(old_reg), add = TRUE)
  sc <- Scene$new(
    .MEASURE_REF_IN,
    .MEASURE_REF_IN,
    .MEASURE_DPI,
    c(0L, 0L, 0L, 0L)
  )
  compile(g, sc)
  bb <- sc$content_bbox() # c(min_x, min_y, max_x, max_y) px, or empty
  if (length(bb) < 4L) {
    return(c(0, 0))
  }
  c(
    (bb[3] - bb[1] + 1) / .MEASURE_DPI * 25.4,
    (bb[4] - bb[2] + 1) / .MEASURE_DPI * 25.4
  )
}

# Whether a text grob's labels differ in font size, face or family.
.text_per_font <- function(g) {
  !is.null(g@efontsize) || !is.null(g@efontface) || !is.null(g@efontfamily)
}

# The extent of a text grob whose labels differ in font: each font's labels
# are measured as one grob in that font, and the largest extent wins, as it
# does among the labels of one font. A label with a missing size draws
# nothing, so it takes no space.
.text_extent_by_font <- function(g) {
  n <- .batch_n(g)
  if (n == 0L) {
    return(c(0, 0))
  }
  per <- function(v) if (is.null(v)) NULL else rep_len(v, n)
  fs <- per(g@efontsize)
  face <- per(g@efontface)
  fam <- per(g@efontfamily)
  key <- paste(fs %||% "", face %||% "", fam %||% "", sep = "\r")
  keep <- if (is.null(fs)) rep(TRUE, n) else !is.na(fs)
  if (!any(keep)) {
    return(c(0, 0))
  }
  lab <- g@label
  single <- S7::S7_inherits(lab, vellum_label)
  if (!single) {
    lab <- rep_len(lab, n)
  }
  x <- vctrs::vec_recycle(g@x, n)
  y <- vctrs::vec_recycle(g@y, n)
  groups <- split(which(keep), key[keep])
  ext <- vapply(
    groups,
    function(i) {
      gp <- g@gp
      if (!is.null(fs)) {
        gp@fontsize <- fs[i[1L]]
      }
      if (!is.null(face)) {
        gp@fontface <- face[i[1L]]
      }
      if (!is.null(fam)) {
        gp@fontfamily <- fam[i[1L]]
      }
      sub <- S7::set_props(
        g,
        label = if (single) lab else lab[i],
        x = x[i],
        y = y[i],
        gp = gp,
        efontsize = NULL,
        efontface = NULL,
        efontfamily = NULL,
        ecol = NULL,
        ealpha = NULL
      )
      .grob_extent(sub)
    },
    numeric(2)
  )
  apply(ext, 1L, max)
}

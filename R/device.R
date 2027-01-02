# Device shim (interop): render grid-based graphics — ggplot2, lattice, and
# any grid grob/gtable — through the vellum backend.
#
# Rather than implement an R graphics *device* in Rust (raw unsafe FFI to R's C
# graphics engine; a panic there crashes R), we translate: an offscreen grid
# device resolves every coordinate, viewport and unit to absolute device inches
# (via `grid::deviceLoc` / `convertWidth`), and each grid leaf grob is emitted as
# a page-absolute vellum grob. So the grid tree is flattened — vellum need not
# reproduce grid's viewport model. Covers the common grobs and any grob whose
# `makeContent()` method builds them; other grobs are skipped with one warning
# per class. A native base-graphics device is future work.

#' Render grid graphics (ggplot2 / lattice / grid) through vellum
#'
#' `as_vellum()` converts a grid grob tree — or a ggplot2 plot — into a
#' [vl_scene()] by letting an offscreen grid device resolve all coordinates to
#' absolute units, then emitting vellum grobs. `vl_render_grid()` does that and
#' writes the result. This is the interop path (grid-based graphics rendered by
#' vellum's deterministic backend); a native graphics device is future work.
#'
#' grid draws each segment of a `segmentsGrob()` with an arrow line first and
#' then its heads, so a later segment's line crosses an earlier segment's
#' head. vellum draws a batch of segments' lines before their heads, so
#' `as_vellum()` starts a new batch where a line crosses an earlier head that
#' looks different from it (a head with a fill of its own, or lines in several
#' colours). A grob that would need more than 64 such extra batches keeps its
#' batches, and there a later line passes under an earlier head.
#'
#' Every function that takes a scene also takes a ggplot or a grid grob
#' directly: [vl_render()], [vl_scene_svg()], [vl_hit_test()], [vl_display()]
#' and the rest convert it with `as_vellum()` at its default size (7 by 7
#' inches). Call `as_vellum()` yourself, or `vl_render_grid()`, to choose the
#' size. Each call converts the plot again, and for a ggplot that conversion
#' (ggplot2 building and drawing the plot) takes most of the call's time: to
#' ask several questions of one plot, such as [vl_hit_test()] at many
#' points, convert it once with `s <- as_vellum(p)` and pass `s`.
#'
#' @section Data identity:
#' A ggplot whose layer data has a `data_id` or a `tooltip` column (map them
#' in `aes()`, as for ggiraph) keeps them: each point, rectangle and text
#' label drawn from a row carries the row's `data_id` as its data key and its
#' `tooltip` in its metadata, so [vl_scene_model()], [vl_hit_test()],
#' [vl_nearest()] and [vl_brush()] report them and the SVG has `data-key`
#' attributes. Map them in the layer you want keyed, such as
#' `geom_point(aes(data_id = id))`. ggplot2 warns there that it ignores an
#' aesthetic its geom does not know, but it keeps the column; wrap the layer
#' in [suppressWarnings()] to silence it. Mapped in [ggplot2::ggplot()]
#' instead, a discrete `data_id` joins every layer's grouping, so a line or a
#' smoother sees one group per row and draws nothing; set `group = 1` on
#' those layers if you map it there.
#'
#' Only geoms that draw one point, rectangle or label per row carry them:
#' `geom_point()` (under any coordinates), `geom_text()`, and `geom_col()`,
#' `geom_bar()`, `geom_tile()` or `geom_rect()` in Cartesian coordinates
#' (in polar coordinates a rectangle becomes a polygon). Lines, polygons and
#' a stat that summarises rows (a box plot, a density) draw no shape that
#' stands for one row, so their marks have no key. A grid grob has no data,
#' so its marks have none either.
#'
#' @param x A grid grob/gTree/gtable, or a ggplot object.
#' @param width,height Page size in inches.
#' @param dpi,bg As in [vl_scene()].
#' @return `as_vellum()`: a `vellum_scene`. `vl_render_grid()`: `path`, invisibly.
#' @examples
#' \dontrun{
#' library(ggplot2)
#' p <- ggplot(mtcars, aes(wt, mpg)) + geom_point()
#' vl_render_grid(p, "plot.png", width = 6, height = 4)
#' }
#' @export
as_vellum <- function(x, width = 7, height = 7, dpi = 96, bg = "white") {
  # `dev.off()` makes the next open device current, not the one that was, so
  # the user's active device is set back explicitly. The null device opens
  # before a ggplot is built: `ggplotGrob()` measures text on the current
  # device and, with none open, would open the default one (Rplots.pdf).
  old_dev <- grDevices::dev.cur()
  grDevices::pdf(nullfile(), width = width, height = height)
  on.exit(
    {
      grDevices::dev.off()
      if (old_dev > 1L) grDevices::dev.set(old_dev)
    },
    add = TRUE
  )
  grob <- .as_grid_grob(x)
  grid::grid.newpage()
  acc <- new.env(parent = emptyenv())
  acc$grobs <- vector("list", 64L)
  acc$clips <- vector("list", 64L)
  acc$n <- 0L
  acc$dpi <- dpi
  acc$bg <- bg
  .gv_walk(grob, acc, list())
  s <- vl_scene(width = width, height = height, dpi = dpi, bg = bg)
  open <- NULL
  for (i in seq_len(acc$n)) {
    clip <- acc$clips[[i]]
    if (!identical(clip, open)) {
      if (!is.null(open)) {
        s <- vl_pop(s, 2)
      }
      if (!is.null(clip)) {
        s <- .gv_push_clip(s, clip, width, height)
      }
      open <- clip
    }
    s <- vl_draw(s, acc$grobs[[i]])
  }
  s
}

#' @rdname as_vellum
#' @param path Output file (`.png`/`.svg`/`.pdf`).
#' @param text Passed to [vl_render()] (SVG text mode).
#' @export
vl_render_grid <- function(
  x,
  path,
  width = 7,
  height = 7,
  dpi = 96,
  bg = "white",
  text = c("native", "outline")
) {
  vl_render(as_vellum(x, width, height, dpi, bg), path, text = match.arg(text))
}

# Any function that takes a scene converts a ggplot or a grid grob (a gTree
# and a gtable are grobs) at `as_vellum()`'s default size.
S7::method(as_vellum_scene, S7::new_S3_class("ggplot")) <- function(x, ...) {
  as_vellum(x)
}
S7::method(as_vellum_scene, S7::new_S3_class("grob")) <- function(x, ...) {
  as_vellum(x)
}

# Coerce supported inputs to a grid grob.
.as_grid_grob <- function(x) {
  if (inherits(x, "ggplot")) {
    if (!requireNamespace("ggplot2", quietly = TRUE)) {
      cli::cli_abort("{.pkg ggplot2} is needed to render a ggplot.")
    }
    x$layers <- lapply(x$layers, .gv_identity_layer)
    return(ggplot2::ggplotGrob(x))
  }
  if (inherits(x, c("grob", "gTree", "gDesc"))) {
    return(x)
  }
  cli::cli_abort("{.fn as_vellum} needs a grid grob/gTree or a ggplot object.")
}

# The layer data columns a mark's identity comes from: `data_id` becomes its
# data key and `tooltip` its metadata.
.gv_identity_cols <- c("data_id", "tooltip")

# A copy of `layer` whose geom records, on the grob it draws for each panel,
# the identity columns of that panel's rows. ggplot2 keeps a column mapped to
# an aesthetic no geom uses, so the columns reach the geom. The copy inherits
# from `layer` and the geom from its geom, so the plot itself is not changed.
.gv_identity_layer <- function(layer) {
  geom <- layer$geom
  tagged <- ggplot2::ggproto(
    NULL,
    geom,
    draw_layer = function(self, data, params, layout, coord) {
      parent <- ggplot2::ggproto_parent(geom, self)
      grobs <- parent$draw_layer(data, params, layout, coord)
      if (!any(.gv_identity_cols %in% names(data)) || nrow(data) == 0L) {
        return(grobs)
      }
      # `Geom$draw_layer()` draws one grob per panel, splitting the rows the
      # same way.
      panels <- if (nlevels(as.factor(data$PANEL)) > 1L) {
        split(data, data$PANEL)
      } else {
        list(data)
      }
      if (length(panels) != length(grobs)) {
        return(grobs)
      }
      Map(.gv_tag_identity, grobs, panels)
    }
  )
  ggplot2::ggproto(NULL, layer, geom = tagged)
}

# Record on `grob` the identity of the rows of `data` it was drawn from. Only
# a leaf grob gets it: a gTree (a box plot, a polar-coordinate bar) draws
# shapes that do not stand one for each row.
.gv_tag_identity <- function(grob, data) {
  if (!inherits(grob, "grob") || inherits(grob, "gTree")) {
    return(grob)
  }
  grob$vellum_identity <- list(
    key = if (!is.null(data$data_id)) as.character(data$data_id),
    tooltip = if (!is.null(data$tooltip)) as.character(data$tooltip)
  )
  grob
}

# The identity of a leaf's `n` elements, list(key, meta), each NULL when
# absent; both NULL unless the grob was drawn from `n` rows, one for each
# element.
.gv_identity <- function(g, n) {
  id <- g$vellum_identity
  none <- list(key = NULL, meta = NULL)
  if (is.null(id)) {
    return(none)
  }
  ok <- function(v) !is.null(v) && length(v) == n
  list(
    key = if (ok(id$key)) id$key,
    meta = if (ok(id$tooltip)) data.frame(tooltip = id$tooltip)
  )
}

# The identity of the elements `idx`.
.gv_identity_at <- function(id, idx) {
  list(
    key = if (!is.null(id$key)) id$key[idx],
    meta = if (!is.null(id$meta)) id$meta[idx, , drop = FALSE]
  )
}

# --- the walk ---------------------------------------------------------------
# Recurse the grid tree, pushing viewports so grid's converters resolve in the
# right context; accumulate effective gpar; emit vellum grobs for leaves.

.gv_emit <- function(acc, g) {
  if (!is.null(g)) {
    k <- acc$n + 1L
    # Grow by doubling: a dense plot emits thousands of grobs, and growing
    # the lists one slot at a time copies them every time.
    if (k > length(acc$grobs)) {
      length(acc$grobs) <- 2L * length(acc$grobs)
      length(acc$clips) <- length(acc$grobs)
    }
    acc$grobs[[k]] <- g
    # `[[<-` with NULL would drop the slot, so wrap the clip in a list.
    acc$clips[k] <- list(acc$clip)
    acc$n <- k
  }
}

.gv_walk <- function(grob, acc, gp) {
  if (is.null(grob) || inherits(grob, "zeroGrob")) {
    return(invisible())
  }
  # grid's groups composite their content with an operator, and a defined
  # group draws only where it is used; vellum has no counterpart.
  if (inherits(grob, c("GridGroup", "GridDefine", "GridUse"))) {
    return(.gv_skip(grob, acc))
  }
  # Use grid's own grob protocol: makeContext resolves vp/childrenvp/gp, and
  # makeContent generates a gTree's actual children (this is what gtable/ggplot
  # rely on). Defaults are identity, so plain grobs are unaffected.
  grob <- tryCatch(grid::makeContext(grob), error = function(e) grob)
  # grid enters the grob's viewport first, so a gpar the viewport carries
  # applies before the grob's own.
  own_tok <- .gv_enter(grob$vp)
  gp <- if (own_tok < 0L) {
    .gv_navigated_gp(gp, -own_tok, acc)
  } else {
    .gv_merge_vp_gp(gp, own_tok)
  }
  gp <- .gv_merge_gp(gp, grob$gp)

  if (inherits(grob, "gTree")) {
    # grid pushes the children's viewports and goes straight back up: a child
    # without a vp draws in the gTree's viewport, and one whose vp is a vpPath
    # navigates down into them. The viewports stay in grid's tree until their
    # parent is popped.
    if (!is.null(grob$childrenvp)) {
      .gv_push_childrenvp(grob$childrenvp, gp, acc)
    }
    # grid sets the gTree's gpar before makeContent(), so units it converts
    # there take the gTree's font.
    grob <- .gv_with_font(gp, function() {
      tryCatch(grid::makeContent(grob), error = function(e) grob)
    })
    kids <- grob$children
    for (nm in (grob$childrenOrder %||% names(kids))) {
      .gv_walk(kids[[nm]], acc, gp)
    }
  } else {
    acc$clip <- .gv_clip_now()
    .gv_with_font(gp, function() .gv_leaf(grob, acc, gp))
  }
  .gv_leave(own_tok, grob$vp)
  invisible()
}

# Current viewport-stack depth (0 at the page root).
.vp_depth_now <- function() {
  p <- grid::current.vpPath()
  if (is.null(p)) {
    0L
  } else {
    length(strsplit(as.character(p), "::", fixed = TRUE)[[1]])
  }
}

# The names on the current viewport path, outermost first.
.gv_path_names <- function() {
  p <- grid::current.vpPath()
  if (is.null(p)) {
    character()
  } else {
    strsplit(as.character(p), "::", fixed = TRUE)[[1]]
  }
}

# The names of the outermost viewports in `vp`: those a push places directly
# under the current viewport.
.gv_vp_tops <- function(vp) {
  if (inherits(vp, "vpTree")) {
    return(.gv_vp_tops(vp$parent))
  }
  if (inherits(vp, "vpStack")) {
    return(.gv_vp_tops(vp[[1]]))
  }
  if (inherits(vp, "vpList")) {
    return(unlist(lapply(vp, .gv_vp_tops), use.names = FALSE))
  }
  vp$name
}

# Push a gTree's childrenvp and go back up, as grid does. grid stores with
# each pushed viewport the gpar in effect when it was pushed (the gTree's own
# included) and restores it when a vpPath navigates there, so record the
# walk's `gp` under the path of each outermost viewport just pushed.
.gv_push_childrenvp <- function(cvp, gp, acc) {
  base <- .gv_path_names()
  grid::pushViewport(cvp)
  up <- .vp_depth_now() - length(base)
  if (up > 0L) {
    grid::upViewport(up)
  }
  if (is.null(acc$vp_gp)) {
    acc$vp_gp <- new.env(parent = emptyenv())
  }
  for (top in .gv_vp_tops(cvp)) {
    key <- paste(c(base, top), collapse = "::")
    # A push replaces the viewport of that name with its whole subtree, so
    # the records below the old one go with it.
    old <- ls(acc$vp_gp, all.names = TRUE)
    rm(
      list = old[startsWith(old, paste0(key, "::"))],
      envir = acc$vp_gp
    )
    assign(key, gp, envir = acc$vp_gp)
  }
  invisible()
}

# The gpar in effect after a vpPath navigated `k` viewports down: the gpar
# stored when the nearest enclosing childrenvp was pushed, with the gpar of
# each viewport from there down to the current one. A viewport with no record
# gets the gpar of the `k` viewports navigated, merged into `gp`.
.gv_navigated_gp <- function(gp, k, acc) {
  nms <- .gv_path_names()
  n <- length(nms)
  if (!is.null(acc$vp_gp)) {
    for (j in rev(seq_len(n))) {
      key <- paste(nms[seq_len(j)], collapse = "::")
      if (exists(key, envir = acc$vp_gp, inherits = FALSE)) {
        stored <- get(key, envir = acc$vp_gp, inherits = FALSE)
        return(.gv_merge_vp_gp(stored, n - j + 1L))
      }
    }
  }
  .gv_merge_vp_gp(gp, k)
}

# Enter a grob's vp: a viewport/stack/list is pushed; a vpPath is navigated
# from the current viewport, strictly, as grid's own drawing does. Returns a
# signed token (>0 pushed, <0 navigated) measuring the depth change.
.gv_enter <- function(vp) {
  if (is.null(vp)) {
    return(0L)
  }
  before <- .vp_depth_now()
  if (inherits(vp, "vpPath")) {
    grid::downViewport(vp, strict = TRUE)
    return(-(.vp_depth_now() - before))
  }
  grid::pushViewport(vp)
  .vp_depth_now() - before
}

# Merge into `gp` the gpar of the `k` viewports just entered, outermost
# first: grid sets a viewport's gpar on its children as it does a grob's. The
# viewports are read from grid's own stack, which covers stacks, lists, trees
# and paths alike.
.gv_merge_vp_gp <- function(gp, k) {
  if (k == 0L) {
    return(gp)
  }
  nms <- strsplit(as.character(grid::current.vpPath()), "::", fixed = TRUE)[[1]]
  vgp <- vector("list", k)
  for (i in seq_len(k)) {
    vgp[i] <- list(grid::current.viewport()$gp)
    grid::upViewport(1)
  }
  grid::downViewport(
    do.call(grid::vpPath, as.list(utils::tail(nms, k))),
    strict = TRUE
  )
  for (i in rev(seq_len(k))) {
    gp <- .gv_merge_gp(gp, vgp[[i]])
  }
  gp
}
.gv_leave <- function(token, vp) {
  if (is.null(vp) || token == 0L) {
    return(invisible())
  }
  if (token < 0L) grid::upViewport(-token) else grid::popViewport(token)
}

# The clip rectangle grid applies in the current viewport, c(x0, y0, x1, y1) in
# device inches, or NULL when nothing clips. In grid, clip = "on" replaces the
# parent's region rather than intersecting it, "off" clears it and "inherit"
# keeps it, so the nearest ancestor that does not inherit decides. A viewport
# turned by 90 or 270 degrees clips to its turned extent; one at most other
# angles cannot clip (grid warns and inherits, see `.gv_vp_rect()`).
# `current.viewport()$clip` is
# TRUE for "on", NA for "off" and FALSE for "inherit".
.gv_clip_now <- function() {
  path <- grid::current.vpPath()
  if (is.null(path)) {
    return(NULL)
  }
  nms <- strsplit(as.character(path), "::", fixed = TRUE)[[1]]
  up <- 0L
  on.exit(
    if (up > 0L) {
      grid::downViewport(
        do.call(grid::vpPath, as.list(utils::tail(nms, up))),
        strict = TRUE
      )
    }
  )
  for (k in seq_along(nms)) {
    clip <- grid::current.viewport()$clip
    if (is.logical(clip) && length(clip) == 1L) {
      if (is.na(clip)) {
        return(NULL)
      }
      rect <- if (clip) .gv_vp_rect() else NULL
      if (!is.null(rect)) {
        return(rect)
      }
    }
    grid::upViewport(1)
    up <- up + 1L
  }
  NULL
}

# The current viewport's extent, c(x0, y0, x1, y1) in device inches, or NULL
# when grid cannot clip to it. grid clips a turned viewport only when the
# angles pushed so far add up to exactly 0, 90, 270 or 360 degrees (not 180,
# nor -90 or 450); it warns and inherits otherwise.
.gv_vp_rect <- function() {
  if (!grid::current.rotation() %in% c(0, 90, 270, 360)) {
    return(NULL)
  }
  loc <- grid::deviceLoc(
    grid::unit(c(0, 1, 1, 0), "npc"),
    grid::unit(c(0, 0, 1, 1), "npc"),
    valueOnly = TRUE
  )
  c(min(loc$x), min(loc$y), max(loc$x), max(loc$y))
}

# Clip what follows to `rect` (device inches): a clipping viewport over the
# rectangle, and inside it a page-sized one that puts the page origin back, so
# the page-absolute grobs keep their coordinates. `vl_pop(s, 2)` closes both.
.gv_push_clip <- function(s, rect, width, height) {
  w <- rect[3] - rect[1]
  h <- rect[4] - rect[2]
  s <- vl_push(
    s,
    vl_viewport(
      .in(rect[1] + w / 2),
      .in(rect[2] + h / 2),
      .in(w),
      .in(h),
      clip = TRUE
    )
  )
  vl_push(
    s,
    vl_viewport(
      .in(width / 2 - rect[1]),
      .in(height / 2 - rect[2]),
      .in(width),
      .in(height)
    )
  )
}

# --- leaf conversion --------------------------------------------------------

# Run `f` where grid's own gpar holds the font of `gp`. grid converts a grob's
# units under the grob's gpar, so "char", "lines" and string widths follow the
# fontsize a gTree or the grob itself sets; the walk only merges those gpar
# into `gp`, so the offscreen device knows just the viewports' font. Where
# they differ, `f` runs while grid draws a gTree that carries the font, so
# grid sets and restores it. No viewport is pushed, so a `makeContent()`
# method sees the gTree's own viewport, its layout and its children's
# viewports.
.gv_with_font <- function(gp, f) {
  font <- gp[c("fontsize", "cex", "lineheight", "fontfamily")]
  font$font <- gp$font %||% gp$fontface
  font <- lapply(font[!vapply(font, is.null, logical(1))], `[`, 1L)
  now <- grid::get.gpar(c(
    "fontsize",
    "cex",
    "lineheight",
    "fontfamily",
    "font"
  ))
  # A face given by name is matched on grid's number for it.
  if (is.character(font$font)) {
    font$font <- grid::gpar(fontface = font$font)$font
  }
  same <- vapply(
    names(font),
    function(f) identical(unname(font[[f]]), unname(now[[f]][1L])),
    logical(1)
  )
  if (all(same)) {
    return(f())
  }
  # grid multiplies a gpar's cex into the one in effect, and `gp$cex`
  # already holds the viewports' cex, so set the ratio.
  if (!is.null(font$cex) && now$cex > 0) {
    font$cex <- font$cex / now$cex
  }
  # grid sets a gTree's gpar before its makeContent() and pushes no viewport
  # for a gTree without one, so drawing a gTree that carries the font and
  # runs `f` from its makeContent() gives `f` the font in grid's own tree.
  out <- new.env(parent = emptyenv())
  grid::grid.draw(
    grid::gTree(
      gp = do.call(grid::gpar, font),
      f = f,
      out = out,
      cl = "vellum_font_probe"
    ),
    recording = FALSE
  )
  if (!is.null(out$err)) {
    stop(out$err)
  }
  out$value
}

# The gTree `.gv_with_font()` draws: its makeContent() runs `f` under the
# gTree's gpar, keeps the value (or the error, rethrown outside grid's
# drawing), and leaves nothing to draw.
#' @exportS3Method grid::makeContent
makeContent.vellum_font_probe <- function(x) {
  x$out$value <- tryCatch(x$f(), error = function(e) {
    x$out$err <- e
    NULL
  })
  grid::setChildren(x, grid::gList())
}

.gv_leaf <- function(grob, acc, gp) {
  switch(
    class(grob)[1],
    rect = .gv_rect(grob, gp, acc),
    lines = .gv_lines(grob, gp, acc),
    polyline = .gv_polyline(grob, gp, acc),
    segments = .gv_segments(grob, gp, acc),
    polygon = .gv_polygon(grob, gp, acc),
    pathgrob = .gv_path(grob, gp, acc),
    xspline = .gv_xspline(grob, gp, acc),
    circle = .gv_circle(grob, gp, acc),
    points = .gv_points(grob, gp, acc),
    text = .gv_text(grob, gp, acc),
    rastergrob = .gv_raster(grob, gp, acc),
    null = invisible(),
    .gv_other(grob, gp, acc)
  )
}

# Leave out a grob `as_vellum()` cannot draw, warning once per class.
.gv_skip <- function(grob, acc) {
  cls <- class(grob)[1]
  if (!cls %in% acc$skipped) {
    acc$skipped <- c(acc$skipped, cls)
    cli::cli_warn(
      "{.fn as_vellum} cannot draw {.cls {cls}} grobs; they are left out."
    )
  }
  invisible()
}

# Any other leaf: draw what its `makeContent()` method builds (roundrect,
# bezier and custom grobs build polygons, splines or gTrees), else skip it with
# one warning per class. The built grob is walked without the vp and gp it
# shares with `grob`, which are already in effect.
.gv_other <- function(grob, gp, acc) {
  drawn <- tryCatch(grid::makeContent(grob), error = function(e) NULL)
  if (
    is.null(drawn) ||
      !inherits(drawn, "grob") ||
      identical(class(drawn), class(grob))
  ) {
    return(.gv_skip(grob, acc))
  }
  if (identical(drawn$vp, grob$vp)) {
    drawn$vp <- NULL
  }
  if (identical(drawn$gp, grob$gp)) {
    drawn$gp <- NULL
  }
  .gv_walk(drawn, acc, gp)
}

# device-inch positions (y up from the bottom-left, matching vellum's "in").
.gv_xy <- function(x, y) {
  loc <- grid::deviceLoc(x, y, valueOnly = TRUE)
  list(x = loc$x, y = loc$y)
}
.in <- function(v) vl_unit(v, "in")
.cw <- function(u) grid::convertWidth(u, "in", valueOnly = TRUE)
.ch <- function(u) grid::convertHeight(u, "in", valueOnly = TRUE)

# grid allows per-element (vector) gpar, but a vellum grob carries one gpar; so
# split `n` elements into batches that share a style (+ any `extra`
# per-element keys such as pch/size) and return a list of index vectors, one
# per batch, in paint order. grid paints the elements in order, so a batch
# may only gather elements of one style while that does not lift an earlier
# element over a later one it overlaps. `bbox` (an n x 4 matrix of x0, y0,
# x1, y1 in inches) says where each element can paint; without it only runs
# of consecutive elements are batched. The fields named in `per` do not split
# batches: the grob takes them per element (see `.gv_per()`).
.gv_style_fields <- c(
  "col",
  "fill",
  "lwd",
  "lty",
  "alpha",
  "lineend",
  "linejoin",
  "linemitre",
  "lex",
  "font",
  "fontface",
  "fontfamily",
  "fontsize",
  "lineheight"
)
.gv_groups <- function(
  gp,
  n,
  extra = list(),
  bbox = NULL,
  per = character(),
  heads = NULL
) {
  if (n == 0L) {
    return(list())
  }
  # Compare EXACT per-element styles: encode each field's distinct values as
  # integer codes (match against unique) -- `format()` would merge numerically
  # close but distinct values (e.g. continuous alpha/size) into one batch.
  code <- function(v) {
    if (is.object(v)) {
      return(rep(1L, n))
    }
    if (is.list(v)) {
      return(seq_len(n)) # one resolved fill per element
    }
    v <- rep_len(v, n)
    match(v, unique(v))
  }
  cols <- list()
  for (f in setdiff(.gv_style_fields, per)) {
    if (!is.null(gp[[f]])) cols[[f]] <- code(gp[[f]])
  }
  for (nm in names(extra)) {
    cols[[nm]] <- code(extra[[nm]])
  }
  key <- if (length(cols)) {
    code(do.call(paste, c(cols, sep = "\036")))
  } else {
    rep(1L, n)
  }
  if (is.null(bbox) || !all(is.finite(bbox))) {
    runs <- rle(key)$lengths
    ends <- cumsum(runs)
    return(Map(seq.int, ends - runs + 1L, ends))
  }
  batch <- if (max(key) == 1L) rep(1L, n) else .gv_batches(key, bbox)
  if (!is.null(heads)) {
    # Each batch is a node, and thousands of crossing segments would make
    # thousands of them; past `.GV_HEAD_SPLITS` more batches the segments
    # keep their style batches, heads drawn after lines.
    ordered <- .gv_batches(
      key,
      bbox,
      heads = heads,
      max_batches = max(batch) + .GV_HEAD_SPLITS
    )
    if (!is.null(ordered)) batch <- ordered
  }
  unname(split(seq_len(n), batch))
}

# The most batches `.gv_groups()` adds to keep segments' lines and heads in
# grid's paint order.
.GV_HEAD_SPLITS <- 64L

# The colour fields of `gp` that vary per element and that a rect, circle,
# point or segment batch takes per element (`col`/`fill` vectors) rather than
# splitting into one grob per colour. A list of resolved gradient fills does
# not qualify.
.gv_per <- function(gp) {
  Filter(
    function(f) {
      v <- gp[[f]]
      !is.null(v) && !is.object(v) && !is.list(v) && length(v) > 1L
    },
    c("col", "fill")
  )
}

# The `per` colours of elements `idx` (of `n`), as `col`/`fill` arguments: a
# vector where they differ, else NULL, leaving the one value to the batch's
# gpar.
.gv_elem_at <- function(gp, per, idx, n) {
  out <- list()
  for (f in per) {
    v <- rep_len(gp[[f]], n)[idx]
    if (length(unique(v)) > 1L) out[[f]] <- v
  }
  out
}

# Assign elements (in paint order, style codes `key`, extents `bbox`) to
# batches numbered in paint order. An element joins the latest batch of its
# style unless something painted in a later batch overlaps it; then it opens
# a new batch. Overlap is judged on a coarse grid of cells, each remembering
# the latest batch that painted into it: a cell shared is taken as an overlap,
# which can split a batch needlessly but never reorders overlapping elements.
#
# `heads`, for segments with arrowheads, is `.gv_seg_heads()`: a batch draws
# all its lines before all its heads, while grid draws each segment's line
# and then its heads. So a segment also opens a new batch where its line
# crosses a head already in the batch it would join. Past `max_batches`
# batches it gives up and returns NULL.
.gv_batches <- function(
  key,
  bbox,
  cells = 64L,
  heads = NULL,
  max_batches = Inf
) {
  n <- length(key)
  xr <- range(bbox[, c(1L, 3L)])
  yr <- range(bbox[, c(2L, 4L)])
  cell_of <- function(v, r) {
    w <- max(r[2] - r[1], 1e-9) / cells
    pmin.int(pmax.int(as.integer(floor((v - r[1]) / w)) + 1L, 1L), cells)
  }
  cx0 <- cell_of(pmin(bbox[, 1L], bbox[, 3L]), xr)
  cx1 <- cell_of(pmax(bbox[, 1L], bbox[, 3L]), xr)
  cy0 <- cell_of(pmin(bbox[, 2L], bbox[, 4L]), yr)
  cy1 <- cell_of(pmax(bbox[, 2L], bbox[, 4L]), yr)
  latest <- matrix(0L, cells, cells)
  last_of <- integer(max(key))
  batch <- integer(n)
  nb <- 0L
  if (!is.null(heads)) {
    # The cells each segment's line passes through, sampled at half a cell,
    # and the latest batch that drew a head into each cell.
    s <- heads$seg
    step <- max(min(diff(xr), diff(yr)) / cells / 2, 1e-9)
    k <- pmax(
      2L,
      ceiling(sqrt((s[, 3L] - s[, 1L])^2 + (s[, 4L] - s[, 2L])^2) / step) + 1L
    )
    line_cells <- function(i) {
      u <- seq(0, 1, length.out = k[i])
      cx <- cell_of(s[i, 1L] + u * (s[i, 3L] - s[i, 1L]), xr)
      cy <- cell_of(s[i, 2L] + u * (s[i, 4L] - s[i, 2L]), yr)
      unique(cx + (cy - 1L) * cells)
    }
    hb <- heads$box
    hx0 <- cell_of(hb[, 1L], xr)
    hx1 <- cell_of(hb[, 3L], xr)
    hy0 <- cell_of(hb[, 2L], yr)
    hy1 <- cell_of(hb[, 4L], yr)
    head_rows <- split(seq_len(nrow(hb)), factor(heads$owner, seq_len(n)))
    head_in <- matrix(0L, cells, cells)
  }
  for (i in seq_len(n)) {
    cx <- cx0[i]:cx1[i]
    cy <- cy0[i]:cy1[i]
    b <- last_of[key[i]]
    if (
      b == 0L ||
        b < max(latest[cx, cy]) ||
        (!is.null(heads) && b == max(head_in[line_cells(i)]))
    ) {
      nb <- nb + 1L
      if (nb > max_batches) {
        return(NULL)
      }
      b <- nb
      last_of[key[i]] <- b
    }
    batch[i] <- b
    latest[cx, cy] <- b
    if (!is.null(heads)) {
      for (h in head_rows[[i]]) {
        head_in[hx0[h]:hx1[h], hy0[h]:hy1[h]] <- b
      }
    }
  }
  batch
}

# The arrowheads of segments from `a` to `b` (device inches) under grid arrow
# `arrow`, for `.gv_batches()`: `seg`, the segments as columns x0, y0, x1,
# y1; `box`, each head's extent, padded by `pad`; and `owner`, the segment
# each head belongs to. A segment with a missing end draws no head.
.gv_seg_heads <- function(a, b, arrow, pad) {
  n <- max(length(a$x), length(b$x))
  at <- function(v) rep_len(v, n)
  a <- lapply(a, at)
  b <- lapply(b, at)
  ends <- at(arrow$ends %||% 2L)
  len <- at(.cw(arrow$length)) + pad
  ok <- is.finite(a$x) & is.finite(a$y) & is.finite(b$x) & is.finite(b$y)
  first <- which(ok & ends %in% c(1L, 3L))
  last <- which(ok & ends %in% c(2L, 3L))
  owner <- c(first, last)
  x <- c(a$x[first], b$x[last])
  y <- c(a$y[first], b$y[last])
  ord <- order(owner)
  list(
    seg = cbind(a$x, a$y, b$x, b$y),
    box = .gv_bbox(x, y, len[owner])[ord, , drop = FALSE],
    owner = owner[ord]
  )
}

# How far (inches) a stroke can paint beyond the geometry it outlines: half
# the widest line, times the mitre limit for sharp joins, plus the length of
# any arrowhead.
.gv_pad <- function(gp, arrow = NULL) {
  lwd <- max(c(gp$lwd, 1), na.rm = TRUE) / 96
  mitre <- max(c(gp$linemitre, 10), na.rm = TRUE)
  head <- if (is.null(arrow)) 0 else max(.cw(arrow$length), 0, na.rm = TRUE)
  lwd * mitre / 2 + head
}

# The extents of elements centred at `x`, `y` reaching `rx`, `ry` (inches)
# either way, as `.gv_groups()` and `.gv_fill()` take them.
.gv_bbox <- function(x, y, rx, ry = rx) {
  cbind(x - rx, y - ry, x + rx, y + ry)
}

# Scalar gpar for element `i` (each gp field reduced to its i-th value). A
# list field holds one resolved fill per element (`.gv_fill()`); a single
# gradient object applies to every element.
.gv_gpar_at <- function(gp, i) {
  for (f in names(gp)) {
    v <- gp[[f]]
    if (is.object(v)) {
      next
    }
    at <- ((i - 1L) %% max(length(v), 1L)) + 1L
    if (is.list(v)) {
      gp[f] <- list(v[[at]])
    } else if (length(v) > 1L) {
      gp[[f]] <- v[at]
    }
  }
  .gv_to_gpar(gp)
}

# --- gradient fills ---------------------------------------------------------
# grid resolves a gradient against the bounding box of what it fills: the
# whole grob for a pattern with `group = TRUE` (the default), each shape for
# one with `group = FALSE`, as ggplot2 makes them for a per-bar gradient. Here
# the boxes are known in device inches, so each gradient is resolved over its
# box and becomes a vellum gradient in inches. `box` has a row per shape
# (x0, y0, x1, y1), in the frame of the current viewport: in a turned viewport
# grid's box and gradient turn with it, so callers measure the shapes in
# `.gv_frame()` coordinates.
.gv_fill <- function(gp, box, acc) {
  fill <- gp$fill
  if (!.gv_has_pattern(gp)) {
    return(gp)
  }
  angle <- .gv_angle()
  all <- c(
    min(box[, 1L]),
    min(box[, 2L]),
    max(box[, 3L]),
    max(box[, 4L])
  )
  if (inherits(fill, "GridPattern")) {
    if (!isFALSE(fill$group)) {
      gp["fill"] <- list(.gv_gradient(fill, all, acc, angle))
      return(gp)
    }
    fill <- list(fill)
  }
  n <- nrow(box)
  gp["fill"] <- list(lapply(seq_len(n), function(i) {
    pat <- fill[[((i - 1L) %% length(fill)) + 1L]]
    .gv_gradient(pat, if (isFALSE(pat$group)) box[i, ] else all, acc, angle)
  }))
  gp
}

# One grid pattern resolved over `box` (device inches) as a vellum gradient,
# the way grid's `resolvePattern()` does: in a viewport covering the box. A
# tiling pattern has no vellum counterpart; it warns once and fills nothing.
.gv_gradient <- function(pat, box, acc, angle = 0) {
  if (!inherits(pat, c("GridLinearGradient", "GridRadialGradient"))) {
    if (!"pattern" %in% acc$skipped) {
      acc$skipped <- c(acc$skipped, "pattern")
      cli::cli_warn(
        "{.fn as_vellum} cannot draw {.cls {class(pat)[1]}} fills; they are left empty."
      )
    }
    return(NA_character_)
  }
  # grid's "none" leaves the area beyond the ends unpainted; vellum pads.
  extend <- if (pat$extend %in% c("repeat", "reflect")) pat$extend else "pad"
  if (inherits(pat, "GridLinearGradient")) {
    p <- .gv_in_box(box, angle, function() {
      list(
        grid::deviceLoc(pat$x1, pat$y1, valueOnly = TRUE),
        grid::deviceLoc(pat$x2, pat$y2, valueOnly = TRUE)
      )
    })
    return(vl_linear_gradient(
      pat$colours,
      pat$stops,
      x1 = p[[1]]$x,
      y1 = p[[1]]$y,
      x2 = p[[2]]$x,
      y2 = p[[2]]$y,
      units = "in",
      extend = extend
    ))
  }
  # grid takes a radius as the shorter of its width and height readings.
  radius <- function(r) min(.cw(r), .ch(r))
  p <- .gv_in_box(box, angle, function() {
    list(
      grid::deviceLoc(pat$cx1, pat$cy1, valueOnly = TRUE),
      radius(pat$r1),
      grid::deviceLoc(pat$cx2, pat$cy2, valueOnly = TRUE),
      radius(pat$r2)
    )
  })
  vl_radial_gradient(
    pat$colours,
    pat$stops,
    cx = p[[3]]$x,
    cy = p[[3]]$y,
    r = p[[4]],
    fx = p[[1]]$x,
    fy = p[[1]]$y,
    fr = p[[2]],
    units = "in",
    extend = extend
  )
}

# Run `f` in a viewport covering `box`, pushed at the page root and popped
# again, then return to the viewport the walk was in. `box` is in the frame
# turned by `angle` degrees (see `.gv_frame()`), and so is the viewport.
.gv_in_box <- function(box, angle, f) {
  path <- grid::current.vpPath()
  grid::upViewport(0)
  pushed <- FALSE
  on.exit({
    if (pushed) {
      grid::popViewport()
    }
    if (!is.null(path)) grid::downViewport(path, strict = TRUE)
  })
  pushed <- TRUE
  # grid turns a viewport about its (x, y), here the box's lower-left corner.
  corner <- .gv_frame(list(x = box[1], y = box[2]), -angle)
  grid::pushViewport(grid::viewport(
    x = grid::unit(corner$x, "in"),
    y = grid::unit(corner$y, "in"),
    width = grid::unit(box[3] - box[1], "in"),
    height = grid::unit(box[4] - box[2], "in"),
    just = c(0, 0),
    angle = angle
  ))
  f()
}

# Whether `gp` fills with a grid pattern (gradient or tiling).
.gv_has_pattern <- function(gp) {
  inherits(gp$fill, c("GridPattern", "GridPatternList"))
}

# Device-inch points `loc` (a list of x and y) in the frame of a viewport
# turned by `angle` degrees: turned back by `angle` about the page origin.
# With no `angle`, the current viewport's, looked up only when `gp` fills
# with a pattern, the one case that measures shapes in their frame.
.gv_frame <- function(loc, angle = NULL, gp = NULL) {
  if (is.null(angle)) {
    angle <- if (.gv_has_pattern(gp)) .gv_angle() else 0
  }
  if (angle == 0) {
    return(loc)
  }
  t <- -angle * pi / 180
  list(
    x = loc$x * cos(t) - loc$y * sin(t),
    y = loc$x * sin(t) + loc$y * cos(t)
  )
}

# The bounding boxes of point groups `grp` (index vectors into `loc`).
.gv_group_bbox <- function(loc, grp) {
  if (!length(grp)) {
    return(matrix(0, 1L, 4L))
  }
  do.call(
    rbind,
    lapply(grp, function(k) {
      c(min(loc$x[k]), min(loc$y[k]), max(loc$x[k]), max(loc$y[k]))
    })
  )
}


.gv_rect <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  w <- .cw(g$width)
  h <- .ch(g$height)
  n <- max(length(loc$x), length(loc$y), length(w), length(h))
  loc$x <- rep_len(loc$x, n)
  loc$y <- rep_len(loc$y, n)
  w <- rep_len(w, n)
  h <- rep_len(h, n)
  hv <- .gv_just(g$just, g$hjust, g$vjust)
  angle <- .gv_angle()
  if (angle != 0) {
    return(.gv_rect_rotated(loc, w, h, hv, angle, gp, acc))
  }
  cx <- loc$x + (0.5 - hv[1]) * w
  cy <- loc$y + (0.5 - hv[2]) * h
  gp <- .gv_fill(gp, .gv_bbox(cx, cy, abs(w) / 2, abs(h) / 2), acc)
  pad <- .gv_pad(gp)
  box <- .gv_bbox(cx, cy, abs(w) / 2 + pad, abs(h) / 2 + pad)
  per <- .gv_per(gp)
  id <- .gv_identity(g, n)
  for (idx in .gv_groups(gp, n, bbox = box, per = per)) {
    ec <- .gv_elem_at(gp, per, idx, n)
    ei <- .gv_identity_at(id, idx)
    .gv_emit(
      acc,
      vl_rect_grob(
        .in(cx[idx]),
        .in(cy[idx]),
        .in(abs(w[idx])),
        .in(abs(h[idx])),
        gp = .gv_gpar_at(gp, idx[1]),
        col = ec$col,
        fill = ec$fill,
        key = ei$key,
        meta = ei$meta
      )
    )
  }
}

# The rotation (degrees counter-clockwise) of the current viewport on the
# page: grid turns a rotated viewport's rects, text and rasters with it.
.gv_angle <- function() {
  p <- grid::deviceLoc(
    grid::unit(c(0, 1), "in"),
    grid::unit(c(0, 0), "in"),
    valueOnly = TRUE
  )
  a <- atan2(p$y[2] - p$y[1], p$x[2] - p$x[1]) * 180 / pi
  if (abs(a) < 1e-9) 0 else a
}

# Where the centre of a `w` x `h` box with justification `hv` anchored at `x`,
# `y` (device inches) lands when its frame is turned by `angle` degrees.
.gv_turned_centre <- function(x, y, w, h, hv, angle) {
  t <- angle * pi / 180
  dx <- (0.5 - hv[1]) * w
  dy <- (0.5 - hv[2]) * h
  list(x = x + dx * cos(t) - dy * sin(t), y = y + dx * sin(t) + dy * cos(t))
}

# Rects in a rotated viewport: one turned polygon per rect, in order.
.gv_rect_rotated <- function(loc, w, h, hv, angle, gp, acc) {
  t <- angle * pi / 180
  n <- length(loc$x)
  corners <- lapply(seq_len(n), function(i) {
    dx <- (c(0, 1, 1, 0) - hv[1]) * w[i]
    dy <- (c(0, 0, 1, 1) - hv[2]) * h[i]
    list(
      x = loc$x[i] + dx * cos(t) - dy * sin(t),
      y = loc$y[i] + dx * sin(t) + dy * cos(t)
    )
  })
  box <- do.call(
    rbind,
    lapply(corners, function(k) {
      k <- .gv_frame(k, angle)
      c(min(k$x), min(k$y), max(k$x), max(k$y))
    })
  )
  gp <- .gv_fill(gp, box, acc)
  for (i in seq_len(n)) {
    .gv_emit(
      acc,
      vl_polygon_grob(
        .in(corners[[i]]$x),
        .in(corners[[i]]$y),
        gp = .gv_gpar_at(gp, i)
      )
    )
  }
}

.gv_lines <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  if (length(loc$x) >= 2L) {
    .gv_line_set(acc, list(loc), 1L, g$arrow, gp)
  }
}

# grid groups multi-line/polygon points by `id` (per point) or `id.lengths` (run
# lengths); resolve either to a per-point id vector.
.gv_ids <- function(g, n) {
  if (!is.null(g$id)) {
    return(g$id)
  }
  if (!is.null(g$id.lengths)) {
    return(rep(seq_along(g$id.lengths), g$id.lengths))
  }
  rep(1L, n)
}

# Group point indices by `id` in FIRST-APPEARANCE order (grid's convention), so a
# per-group gpar is recycled across groups in the same order grid draws them.
# `split()` would reorder by sorted id, mismatching gpar for non-ascending ids.
.gv_id_groups <- function(id) {
  ug <- unique(id)
  lapply(ug, function(u) which(id == u))
}

.gv_polyline <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  id <- .gv_ids(g, length(loc$x))
  grp <- .gv_id_groups(id)
  at <- which(lengths(grp) >= 2L)
  lines <- lapply(grp[at], function(k) list(x = loc$x[k], y = loc$y[k]))
  .gv_line_set(acc, lines, at, g$arrow, gp)
}

.gv_segments <- function(g, gp, acc) {
  a <- .gv_xy(g$x0, g$y0)
  b <- .gv_xy(g$x1, g$y1)
  # grid recycles the start and end points to the longer of the two.
  n <- max(length(a$x), length(b$x))
  a <- lapply(a, rep_len, n)
  b <- lapply(b, rep_len, n)
  pad <- .gv_pad(gp, g$arrow)
  box <- cbind(
    pmin(a$x, b$x) - pad,
    pmin(a$y, b$y) - pad,
    pmax(a$x, b$x) + pad,
    pmax(a$y, b$y) + pad
  )
  # A segment's fill stays a batch key: grid draws each segment's line and
  # then its head, so a later line crosses over an earlier head. Batches split
  # where a segment of another fill overlaps (`bbox` holds the head), which
  # keeps that order where it shows.
  head_fill <- !.gv_native_arrow(g$arrow, gp, acc$bg)
  per <- intersect(.gv_per(gp), "col")
  # A segment takes its own arrow, and a vellum batch carries one, so
  # segments whose arrows differ go to different batches.
  keys <- .gv_arrow_keys(g$arrow, n)
  # A batch draws its heads after all its lines. Where the heads differ from
  # the lines they cross (a fill of their own, or lines of several colours),
  # that order shows, so the batches split where a line crosses an earlier
  # head, as grid draws it over.
  several_cols <- length(unique(rep_len(gp$col %||% "black", n))) > 1L
  heads <- if (!is.null(g$arrow) && (head_fill || several_cols)) {
    .gv_seg_heads(a, b, g$arrow, .gv_pad(gp))
  }
  for (idx in .gv_groups(
    gp,
    n,
    extra = keys,
    bbox = box,
    per = per,
    heads = heads
  )) {
    .gv_emit(
      acc,
      vl_segments_grob(
        .in(a$x[idx]),
        .in(a$y[idx]),
        .in(b$x[idx]),
        .in(b$y[idx]),
        arrow = .gv_arrow(
          g$arrow,
          idx[1],
          fill = if (head_fill) .gv_head_fill(gp, acc$bg, idx)
        ),
        gp = .gv_gpar_at(gp, idx[1]),
        col = .gv_elem_at(gp, per, idx, n)$col
      )
    )
  }
}

.gv_polygon <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  id <- .gv_ids(g, length(loc$x))
  grp <- .gv_id_groups(id)
  gp <- .gv_fill(gp, .gv_group_bbox(.gv_frame(loc, gp = gp), grp), acc)
  for (j in seq_along(grp)) {
    k <- grp[[j]]
    if (length(k) >= 3L) {
      .gv_emit(
        acc,
        vl_polygon_grob(.in(loc$x[k]), .in(loc$y[k]), gp = .gv_gpar_at(gp, j))
      )
    }
  }
}

# A path: each `pathId` is one path, its `id`s the sub-paths that the fill
# rule combines, so holes stay holes.
.gv_path <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  n <- length(loc$x)
  id <- .gv_ids(g, n)
  pid <- if (!is.null(g$pathId)) {
    g$pathId
  } else if (!is.null(g$pathId.lengths)) {
    rep(seq_along(g$pathId.lengths), g$pathId.lengths)
  } else {
    rep(1L, n)
  }
  grp <- .gv_id_groups(pid)
  gp <- .gv_fill(gp, .gv_group_bbox(.gv_frame(loc, gp = gp), grp), acc)
  for (j in seq_along(grp)) {
    k <- grp[[j]]
    if (length(k) >= 3L) {
      .gv_emit(
        acc,
        vl_path_grob(
          .in(loc$x[k]),
          .in(loc$y[k]),
          path_id = id[k],
          rule = g$rule %||% "winding",
          gp = .gv_gpar_at(gp, j)
        )
      )
    }
  }
}

# An X-spline, as the points grid's own `xsplinePoints()` computes: a line
# per id when open, a polygon when closed.
.gv_xspline <- function(g, gp, acc) {
  # xsplinePoints() pushes the grob's vp itself; the walk already has.
  g$vp <- NULL
  pts <- grid::xsplinePoints(g)
  if (!is.null(pts$x)) {
    pts <- list(pts)
  }
  locs <- lapply(pts, function(p) .gv_xy(p$x, p$y))
  if (!isTRUE(g$open) && length(locs)) {
    box <- do.call(
      rbind,
      lapply(locs, function(l) {
        l <- .gv_frame(l, gp = gp)
        c(min(l$x), min(l$y), max(l$x), max(l$y))
      })
    )
    gp <- .gv_fill(gp, box, acc)
  }
  if (isTRUE(g$open)) {
    at <- which(vapply(locs, function(l) length(l$x) >= 2L, logical(1)))
    return(.gv_line_set(acc, locs[at], at, g$arrow, gp))
  }
  for (j in seq_along(pts)) {
    loc <- locs[[j]]
    if (length(loc$x) >= 3L) {
      .gv_emit(
        acc,
        vl_polygon_grob(.in(loc$x), .in(loc$y), gp = .gv_gpar_at(gp, j))
      )
    }
  }
}

.gv_circle <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  # grid takes a radius as the shorter of its width and height readings, so
  # an npc radius in a non-square viewport fits its shorter side, and a
  # negative radius as its size.
  r <- pmin(abs(.cw(g$r)), abs(.ch(g$r)))
  n <- max(length(loc$x), length(r))
  loc$x <- rep_len(loc$x, n)
  loc$y <- rep_len(loc$y, n)
  r <- rep_len(r, n)
  fl <- .gv_frame(loc, gp = gp)
  gp <- .gv_fill(gp, .gv_bbox(fl$x, fl$y, abs(r)), acc)
  box <- .gv_bbox(loc$x, loc$y, abs(r) + .gv_pad(gp))
  per <- .gv_per(gp)
  for (idx in .gv_groups(gp, n, bbox = box, per = per)) {
    ec <- .gv_elem_at(gp, per, idx, n)
    .gv_emit(
      acc,
      vl_circle_grob(
        .in(loc$x[idx]),
        .in(loc$y[idx]),
        .in(r[idx]),
        gp = .gv_gpar_at(gp, idx[1]),
        col = ec$col,
        fill = ec$fill
      )
    )
  }
}

.gv_points <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  n <- length(loc$x)
  if (n == 0L) {
    return(invisible())
  }
  size <- .gv_font_widths(g$size, gp, n)
  pch <- rep_len(g$pch %||% 1L, n)
  # No symbol reaches past `size` from its centre; a character pch reaches
  # about its font size.
  font <- rep_len((gp$fontsize %||% 12) * (gp$cex %||% 1), n) / 72
  # pch 21-25 fill a symbol of radius about 0.375 * size.
  fl <- .gv_frame(loc, gp = gp)
  gp <- .gv_fill(gp, .gv_bbox(fl$x, fl$y, 0.375 * abs(size)), acc)
  box <- .gv_bbox(loc$x, loc$y, pmax(abs(size), font) + .gv_pad(gp))
  per <- .gv_per(gp)
  extra <- list(.pch = pch, .size = size)
  if ("col" %in% per) {
    # A character symbol is set as text, which takes one colour per grob.
    txt <- if (is.character(pch)) {
      !startsWith(pch, ".")
    } else {
      !is.na(pch) & (pch >= 32 | pch < 0) & pch != 46
    }
    extra$.txtcol <- ifelse(txt, as.character(rep_len(gp$col, n)), "")
  }
  # A character symbol, the dot among them, is sized by its own cex, which
  # its grob takes one of.
  chr <- if (is.character(pch)) {
    !is.na(pch)
  } else {
    !is.na(pch) & (pch >= 32 | pch < 0)
  }
  if (length(gp$cex) > 1L && any(chr)) {
    extra$.cex <- ifelse(chr, rep_len(gp$cex, n), 0)
  }
  groups <- .gv_groups(gp, n, extra, bbox = box, per = per)
  id <- .gv_identity(g, n)
  for (idx in groups) {
    i <- idx[1]
    gpi <- gp
    gpi$fontsize <- (gp$fontsize %||% 12) * (gp$cex %||% 1)
    ec <- .gv_elem_at(gp, per, idx, n)
    ei <- .gv_identity_at(id, idx)
    .gv_marker(
      acc,
      pch[i],
      loc$x[idx],
      loc$y[idx],
      size[i],
      .gv_gpar_at(gpi, i),
      col = ec$col,
      fill = ec$fill,
      cex = rep_len(gp$cex %||% 1, n)[i],
      key = ei$key,
      meta = ei$meta
    )
  }
}

# Widths of `u` (recycled to `n`) in inches, each converted under its own
# element's font size: grid evaluates a grob's units under the grob's gpar,
# and ggplot2 sizes its points as `unit(1, "char")` with a per-point
# fontsize, which the offscreen device knows nothing about.
.gv_font_widths <- function(u, gp, n) {
  u <- u[rep_len(seq_along(u), n)]
  font <- list(
    fontsize = gp$fontsize,
    cex = gp$cex,
    lineheight = gp$lineheight
  )
  font <- lapply(font[!vapply(font, is.null, logical(1))], rep_len, n)
  if (!length(font)) {
    return(.cw(u))
  }
  key <- do.call(paste, c(font, sep = "\036"))
  out <- numeric(n)
  cur <- grid::current.viewport()
  # `gp$cex` already holds the cex of the viewports entered, which grid
  # multiplies in again under the pushed gpar, so divide it out.
  vp_cex <- grid::get.gpar("cex")$cex
  for (k in unique(key)) {
    idx <- which(key == k)
    fp <- lapply(font, `[`, idx[1])
    if (!is.null(fp$cex) && vp_cex > 0) {
      fp$cex <- fp$cex / vp_cex
    }
    grid::pushViewport(grid::viewport(
      xscale = cur$xscale,
      yscale = cur$yscale,
      gp = do.call(grid::gpar, fp)
    ))
    out[idx] <- .cw(u[idx])
    grid::popViewport()
  }
  out
}

# Draw points `x`, `y` (device inches) as R draws symbol `pch` at `size`
# (inches) with gpar `vgp`. A character pch, or a number from 32 up, is that
# character set as text at the font size, and a negative number is the
# Unicode character -pch, as grid draws it; "." is a square dot 0.01 inch
# across times `cex`, and at least one device pixel. `col` and `fill`, when
# given, are per-point colours over `vgp`'s.
.gv_marker <- function(
  acc,
  pch,
  x,
  y,
  size,
  vgp,
  col = NULL,
  fill = NULL,
  cex = 1,
  key = NULL,
  meta = NULL
) {
  if (is.na(pch)) {
    return(invisible())
  }
  col <- col %||% vgp@col %||% "black"
  fill <- fill %||% vgp@fill
  # A control character (U+0001-U+001F, U+007F-U+009F) has no glyph: grid
  # draws the font's missing-glyph box, which vellum's text has no
  # counterpart for, so it is left out with one warning.
  if (
    is.numeric(pch) && pch < 0 && (-pch < 32 || (-pch >= 127 && -pch < 160))
  ) {
    if (!"control pch" %in% acc$skipped) {
      acc$skipped <- c(acc$skipped, "control pch")
      cli::cli_warn(
        "{.fn as_vellum} cannot draw {.code pch = {pch}}, a control character; it is left out."
      )
    }
    return(invisible())
  }
  if (is.numeric(pch) && (pch >= 32 || pch < 0)) {
    pch <- intToUtf8(abs(pch))
  }
  if (is.character(pch)) {
    ch <- substr(pch, 1L, 1L)
    if (ch == ".") {
      .gv_emit(
        acc,
        vl_points_grob(
          .in(x),
          .in(y),
          .in(max(0.005 * cex, 0.5 / (acc$dpi %||% 72))),
          shape = "square",
          gp = vgp,
          col = NA_character_,
          fill = col,
          key = key,
          meta = meta
        )
      )
    } else if (nzchar(ch)) {
      vgp@col <- col[1]
      .gv_emit(
        acc,
        vl_text_grob(ch, .in(x), .in(y), gp = vgp, key = key, meta = meta)
      )
    }
    return(invisible())
  }
  spec <- .gv_pch_specs[[as.character(pch)]]
  if (is.null(spec)) {
    return(invisible())
  }
  paint <- switch(
    spec$style,
    open = list(col = col, fill = NA_character_),
    bare = list(col = NA_character_, fill = col),
    solid = list(col = col, fill = col),
    filled = list(col = col, fill = fill %||% NA_character_)
  )
  r <- spec$r * size
  for (part in spec$parts) {
    tri <- .gv_pch_paths[[part$shape]]
    if (is.null(tri)) {
      .gv_emit(
        acc,
        vl_points_grob(
          .in(x),
          .in(y),
          size = .in(r * part$f),
          shape = part$shape,
          gp = vgp,
          col = paint$col,
          fill = paint$fill,
          key = key,
          meta = meta
        )
      )
      next
    }
    pcol <- rep_len(paint$col, length(x))
    pfill <- rep_len(paint$fill, length(x))
    for (k in seq_along(x)) {
      vgp@col <- pcol[k]
      vgp@fill <- pfill[k]
      .gv_emit(
        acc,
        vl_path_grob(
          .in(x[k] + tri$x * r),
          .in(y[k] + tri$y * r),
          path_id = tri$id,
          gp = vgp,
          key = key[k],
          meta = if (!is.null(meta)) meta[k, , drop = FALSE]
        )
      )
    }
  }
}

# R's graphics engine (`GESymbol()`) draws symbols 0-25 from a radius
# r = 0.375 * size (0.25 * size for the bullet, pch 20). vellum's markers take
# their size as the circle's radius, the square's half side and the triangle's
# circumradius, so each part below is a vellum marker at a factor `f` of r:
# R's triangles (2, 6, 17, 24, 25) have the circle's area, circumradius
# sqrt(4 pi / (3 sqrt(3))) r; the open diamond (5, 9) has half-diagonal
# sqrt(2) r and the bordered one (23) sqrt(pi / 4) sqrt(2) r; the bordered
# square (22) has half side sqrt(pi / 4) r; the plus (3) reaches sqrt(2) r
# along the axes and the cross (4) the square's corners, sqrt(2) times
# vellum's. pch 7-14 overlay two glyphs; pch 11 and 14 have triangles of their
# own (`.gv_pch_paths`). The style sets the paint: "open" outlines with col,
# "bare" fills with col and has no outline (15-18), "solid" does both (19,
# 20), "filled" fills with fill and outlines with col (21-25).
.gv_pch_specs <- local({
  trc0 <- sqrt(4 * pi / (3 * sqrt(3)))
  s2 <- sqrt(2)
  sq <- sqrt(pi / 4)
  m <- function(shape, f = 1) list(shape = shape, f = f)
  pch <- function(style, ..., r = 0.375) {
    list(style = style, r = r, parts = list(...))
  }
  list(
    "0" = pch("open", m("square")),
    "1" = pch("open", m("circle")),
    "2" = pch("open", m("triangle", trc0)),
    "3" = pch("open", m("plus", s2)),
    "4" = pch("open", m("cross", s2)),
    "5" = pch("open", m("diamond", s2)),
    "6" = pch("open", m("triangle_down", trc0)),
    "7" = pch("open", m("square"), m("cross", s2)),
    "8" = pch("open", m("plus", s2), m("cross", s2)),
    "9" = pch("open", m("diamond", s2), m("plus", s2)),
    "10" = pch("open", m("circle"), m("plus")),
    "11" = pch("open", m("tri11")),
    "12" = pch("open", m("square"), m("plus")),
    "13" = pch("open", m("circle"), m("cross", s2)),
    "14" = pch("open", m("square"), m("tri14")),
    "15" = pch("bare", m("square")),
    "16" = pch("bare", m("circle")),
    "17" = pch("bare", m("triangle", trc0)),
    "18" = pch("bare", m("diamond")),
    "19" = pch("solid", m("circle")),
    "20" = pch("solid", m("circle"), r = 0.25),
    "21" = pch("filled", m("circle")),
    "22" = pch("filled", m("square", sq)),
    "23" = pch("filled", m("diamond", sq * s2)),
    "24" = pch("filled", m("triangle", trc0)),
    "25" = pch("filled", m("triangle_down", trc0))
  )
})

# The triangles of pch 11 and 14 as path vertices (multiples of r, y up) and
# sub-path ids: pch 11's two triangles have apexes sqrt(4 pi / (3 sqrt(3))) r
# above and below the centre and bases at 0.75 of that, taller than a regular
# star of David; pch 14's stands on the square's lower corners with its apex
# at the top middle.
.gv_pch_paths <- local({
  trc0 <- sqrt(4 * pi / (3 * sqrt(3)))
  list(
    tri11 = list(
      x = trc0 * sqrt(3) / 2 * c(0, 1, -1, 0, 1, -1),
      y = trc0 * c(-1, 0.75, 0.75, 1, -0.75, -0.75),
      id = rep(1:2, each = 3L)
    ),
    tri14 = list(x = c(-1, 0, 1), y = c(-1, 1, -1), id = rep(1L, 3L))
  )
})

.gv_text <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  lab <- as.character(g$label)
  n <- max(length(loc$x), length(lab))
  if (n == 0L) {
    return(invisible())
  }
  loc$x <- rep_len(loc$x, n)
  loc$y <- rep_len(loc$y, n)
  lab <- rep_len(lab, n)
  fs <- (gp$fontsize %||% 12) * (gp$cex %||% 1)
  gp$fontsize <- fs
  rot <- (g$rot %||% 0) + .gv_angle()
  just <- .gv_just_names(g$just, g$hjust, g$vjust)
  # vl_text_grob() takes a size and a colour per label, so labels that differ
  # only in those (ggplot2's geom_text() with a mapped size or colour) stay
  # one grob, and a size per label is shaped once per 1/64 pt.
  per <- character()
  if (length(unique(rep_len(fs, n))) > 1L) {
    per <- "fontsize"
  }
  col <- gp$col
  if (
    !is.null(col) && !is.object(col) && length(unique(rep_len(col, n))) > 1L
  ) {
    per <- c(per, "col")
  }
  id <- .gv_identity(g, n)
  for (idx in .gv_groups(gp, n, per = per)) {
    ei <- .gv_identity_at(id, idx)
    .gv_emit(
      acc,
      vl_text_grob(
        lab[idx],
        .in(loc$x[idx]),
        .in(loc$y[idx]),
        just = just,
        rot = rep_len(rot, n)[idx],
        gp = .gv_gpar_at(gp, idx[1]),
        fontsize = if ("fontsize" %in% per) rep_len(fs, n)[idx],
        col = if ("col" %in% per) rep_len(col, n)[idx],
        key = ei$key,
        meta = ei$meta
      )
    )
  }
}

.gv_raster <- function(g, gp, acc) {
  loc <- .gv_xy(g$x, g$y)
  w <- .cw(g$width)
  h <- .ch(g$height)
  hv <- .gv_just(g$just, g$hjust, g$vjust)
  angle <- .gv_angle()
  if (angle != 0) {
    # A turned raster fills a viewport turned with it.
    c0 <- .gv_turned_centre(loc$x[1], loc$y[1], w[1], h[1], hv, angle)
    .gv_emit(
      acc,
      vl_raster_grob(
        g$raster,
        interpolate = isTRUE(g$interpolate),
        gp = .gv_to_gpar(gp),
        vp = vl_viewport(
          .in(c0$x),
          .in(c0$y),
          .in(abs(w[1])),
          .in(abs(h[1])),
          angle = angle
        )
      )
    )
    return(invisible())
  }
  .gv_emit(
    acc,
    vl_raster_grob(
      g$raster,
      .in(loc$x[1] + (0.5 - hv[1]) * w[1]),
      .in(loc$y[1] + (0.5 - hv[2]) * h[1]),
      .in(abs(w[1])),
      .in(abs(h[1])),
      interpolate = isTRUE(g$interpolate),
      gp = .gv_to_gpar(gp)
    )
  )
}

# --- gpar / unit helpers ----------------------------------------------------

.gv_merge_gp <- function(parent, child) {
  if (is.null(child)) {
    return(parent)
  }
  # `[.gpar` recycles fields to the index length, so unclass to a plain list
  # before subsetting (otherwise scalars get expanded).
  child <- unclass(child)
  ch <- child[!vapply(child, is.null, logical(1))]
  # grid compounds alpha, cex and lex down the tree: a child's value
  # multiplies its parent's instead of replacing it.
  for (f in intersect(c("alpha", "cex", "lex"), names(ch))) {
    if (!is.null(parent[[f]])) ch[[f]] <- parent[[f]] * ch[[f]]
  }
  utils::modifyList(parent, ch)
}

.gv_to_gpar <- function(gp) {
  # A grid pattern left unresolved belongs to a grob that fills nothing.
  if (inherits(gp$fill, c("GridPattern", "GridPatternList"))) {
    gp$fill <- NULL
  }
  # grid keeps `gpar(fontface = )` as `font`, 1 to 4 (5, the symbol font,
  # has no vellum counterpart and is drawn plain).
  ff <- unname(gp$font %||% gp$fontface)
  if (!is.null(ff) && is.numeric(ff)) {
    ff <- c("plain", "bold", "italic", "bold.italic")[ff]
    ff[is.na(ff)] <- "plain"
  }
  # lex scales the line width (grid's default lwd is 1).
  lwd <- gp$lwd
  if (!is.null(gp$lex)) {
    lwd <- (lwd %||% 1) * gp$lex
  }
  # R cycles integer line types above 6 back through 1:6; `vl_gpar()` takes
  # only 0:6.
  lty <- gp$lty
  if (is.numeric(lty) && length(lty) == 1L && isTRUE(lty > 6)) {
    lty <- (as.integer(lty) - 1L) %% 6L + 1L
  }
  vl_gpar(
    col = gp$col,
    fill = gp$fill,
    lwd = lwd,
    lty = lty,
    alpha = gp$alpha,
    lineend = gp$lineend,
    linejoin = gp$linejoin,
    linemitre = gp$linemitre,
    fontfamily = gp$fontfamily,
    fontface = ff,
    fontsize = gp$fontsize,
    lineheight = gp$lineheight
  )
}

# grid just -> c(hjust, vjust) fractions.
.gv_just <- function(just, hjust, hjust2) {
  hmap <- c(
    left = 0,
    centre = 0.5,
    center = 0.5,
    right = 1,
    bottom = 0,
    top = 1
  )
  h <- 0.5
  v <- 0.5
  if (!is.null(just)) {
    j <- just
    if (is.numeric(j)) {
      h <- j[1]
      v <- if (length(j) > 1) j[2] else 0.5
    } else {
      if (j[1] %in% names(hmap)) {
        h <- hmap[[j[1]]]
      }
      if (length(j) > 1 && j[2] %in% names(hmap)) v <- hmap[[j[2]]]
    }
  }
  if (!is.null(hjust)) {
    h <- hjust[1]
  }
  if (!is.null(hjust2)) {
    v <- hjust2[1]
  }
  c(h, v)
}

# grid just -> vellum text `just` as exact fractions (text_grob parses numeric
# strings), so non-standard justifications survive instead of snapping to thirds.
.gv_just_names <- function(just, hjust, vjust) {
  as.character(.gv_just(just, hjust, vjust))
}

# Whether vellum's default arrowhead fill is grid's for arrow `a` on lines
# styled `gp`. grid fills a closed head with the line's fill and outlines it
# in the line's colour; vellum's default fills it with the colour. A line
# with no fill of its own fills its heads with the device's starting fill,
# the page background `bg`. So the two agree on open heads, and on closed
# ones whose fill is their colour, as ggplot2's are by default. A pattern
# fill is left to vellum's default.
.gv_native_arrow <- function(a, gp, bg) {
  if (is.null(a) || all((a$type %||% 1L) == 1L)) {
    return(TRUE)
  }
  fill <- gp$fill %||% bg
  if (is.object(fill) || is.list(fill)) {
    return(TRUE)
  }
  col <- gp$col %||% "black"
  n <- max(length(fill), length(col))
  rgba <- function(v) grDevices::col2rgb(rep_len(v, n), alpha = TRUE)
  identical(rgba(fill), rgba(col))
}

# The fill grid gives the closed heads of elements `idx` of a grob styled
# `gp`: each element's own fill, recycled, or the page background `bg` for
# a grob with none. One value when they share it.
.gv_head_fill <- function(gp, bg, idx) {
  fill <- gp$fill %||% bg
  fill <- fill[((idx - 1L) %% length(fill)) + 1L]
  if (length(unique(fill)) == 1L) fill[1L] else fill
}

# Lines `lines` (each a list of x, y in device inches), elements `at` of a
# grob styled `gp` with grid arrow `a`: one vellum line each, with its heads.
.gv_line_set <- function(acc, lines, at, a, gp) {
  if (!length(lines)) {
    return(invisible())
  }
  head_fill <- !.gv_native_arrow(a, gp, acc$bg)
  for (j in seq_along(lines)) {
    .gv_emit(
      acc,
      vl_lines_grob(
        .in(lines[[j]]$x),
        .in(lines[[j]]$y),
        arrow = .gv_arrow(
          a,
          at[j],
          fill = if (head_fill) .gv_head_fill(gp, acc$bg, at[j])
        ),
        gp = .gv_gpar_at(gp, at[j])
      )
    )
  }
  invisible()
}

# grid arrow -> vellum vl_arrow(), for element `i` of the grob it is on, its
# closed heads filled with `fill` (NULL: the line colour).
# grid recycles an arrow's angle, length, ends and type over the lines or
# segments it draws, as ggplot2 does when it repeats one arrow per segment.
.gv_arrow <- function(a, i = 1L, fill = NULL) {
  if (is.null(a)) {
    return(NULL)
  }
  at <- function(v) v[((i - 1L) %% length(v)) + 1L]
  ends <- c("first", "last", "both")[at(a$ends %||% 2L)]
  type <- c("open", "closed")[at(a$type %||% 1L)]
  len <- tryCatch(vl_unit(at(.cw(a$length)), "in"), error = function(e) {
    vl_unit(0.1, "in")
  })
  vl_arrow(
    angle = at(a$angle %||% 30),
    length = len,
    ends = ends,
    type = type,
    fill = fill
  )
}

# The fields of grid arrow `a` that vary over `n` elements, recycled to
# `n`, as extra batch keys for `.gv_groups()`.
.gv_arrow_keys <- function(a, n) {
  if (is.null(a)) {
    return(list())
  }
  keys <- list(
    .angle = a$angle,
    .length = .cw(a$length),
    .ends = a$ends,
    .type = a$type
  )
  keys <- keys[lengths(keys) > 1L]
  lapply(keys, rep_len, n)
}

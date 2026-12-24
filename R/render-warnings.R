# Warnings that belong to a render, such as a font family that is not
# installed. Every render shows each of them once, even when a cache spares
# it the work that raised them; outside a render (a measurement, a query) each
# shows once per session, as a measurement repeats them on every call.
#
# A render opens a scope (`vl_render_scope()`); nested scopes join the
# outermost. While any frame is open, a warning site signals its warning
# every time (`.render_warn()`), each frame records it (by id, so a warning
# raised many times in one render is kept once), and the outermost frame
# muffles it and raises what it recorded when it closes. A cache captures the
# warnings of the work it stores in a frame of its own (`.capture_warnings()`)
# and replays them on a hit (`.replay_warnings()`).

.warn_frames <- new.env(parent = emptyenv())
.warn_frames$stack <- list()
# The ids of the render warnings shown this session, in a render or out of
# one: a query after a render that showed one does not show it again.
.warn_shown <- new.env(parent = emptyenv())

# Has the warning `id` been shown this session? rlang's
# `rlib_warning_verbosity = "verbose"` shows every warning every time.
.warn_seen <- function(id) {
  !identical(getOption("rlib_warning_verbosity"), "verbose") &&
    isTRUE(.warn_shown[[id]])
}

# Raise a render warning: cli's `message` (formatted in `.envir`), with
# `class` and an `id` naming what it is about. With no frame open it is shown
# once per session.
.render_warn <- function(message, class, id, .envir = parent.frame()) {
  cls <- c(class, "vellum_render_warning")
  if (length(.warn_frames$stack)) {
    cli::cli_warn(message, class = cls, vellum_id = id, .envir = .envir)
  } else if (!.warn_seen(id)) {
    .warn_shown[[id]] <- TRUE
    cli::cli_warn(
      message,
      class = cls,
      vellum_id = id,
      .envir = .envir,
      .frequency = "once",
      .frequency_id = id
    )
  }
}

# Evaluate `expr` in a new frame. Returns `list(value, warnings)`, the
# warnings the frame recorded, first raised first. The outermost frame muffles
# them and raises them when it closes: each once for a render scope
# (`render = TRUE`), else each once per session.
.with_warn_frame <- function(expr, render = FALSE) {
  frame <- new.env(parent = emptyenv())
  frame$items <- list()
  before <- .warn_frames$stack
  outer <- !length(before)
  .warn_frames$stack <- c(before, list(frame))
  # an error still shows the warnings raised before it
  on.exit({
    .warn_frames$stack <- before
    if (outer) .raise_warnings(frame$items, render)
  })
  value <- withCallingHandlers(
    expr,
    vellum_render_warning = function(w) {
      .frame_record(frame, w)
      if (outer) {
        invokeRestart("muffleWarning")
      }
    }
  )
  list(value = value, warnings = unname(frame$items))
}

.frame_record <- function(frame, w) {
  id <- .warn_id(w)
  if (is.null(frame$items[[id]])) {
    frame$items[[id]] <- w
  }
  invisible()
}

# Raise recorded warnings with no frame open: in a render each once, else
# each once per session (by its id).
.raise_warnings <- function(items, render) {
  for (w in items) {
    if (render) {
      .warn_shown[[.warn_id(w)]] <- TRUE
      warning(w)
    } else {
      .warn_once_per_session(w)
    }
  }
  invisible()
}

.warn_once_per_session <- function(w) {
  id <- .warn_id(w)
  if (.warn_seen(id)) {
    return(invisible())
  }
  .warn_shown[[id]] <- TRUE
  cls <- setdiff(class(w), c("rlang_warning", "warning", "condition"))
  rlang::warn(
    conditionMessage(w),
    class = cls,
    vellum_id = id,
    .frequency = "once",
    .frequency_id = id
  )
}

.warn_id <- function(w) w$vellum_id %||% conditionMessage(w)

# Is a render scope open?
.in_render_scope <- function() {
  isTRUE(.warn_frames$render)
}

# The value of `expr` and the render warnings it raised (`list(value,
# warnings)`), for a cache to keep with what it stores.
.capture_warnings <- function(expr) {
  .with_warn_frame(expr)
}

# Raise warnings a cache kept, as if the work that raised them ran again:
# into the open frames, or with none open, each once per session.
.replay_warnings <- function(warnings) {
  if (!length(warnings)) {
    return(invisible())
  }
  if (!length(.warn_frames$stack)) {
    .raise_warnings(warnings, render = FALSE)
    return(invisible())
  }
  # each frame records it; the outermost muffles it
  for (w in warnings) {
    withRestarts(signalCondition(w), muffleWarning = function() NULL)
  }
  invisible()
}

#' Show render warnings once per render
#'
#' For package authors whose render functions do work of their own before
#' they hand a scene to vellum (a plot package that lays out its plot and then
#' calls [vl_render()]). Warnings vellum raises for a render, such as a font
#' family that is not installed, are shown once per render: once however many
#' times the render runs into them, and again on the next render even when a
#' cache spares it the work that raised them. Outside a render, as when text is
#' measured or a scene is queried, each shows once per session. Wrapping the
#' whole render, layout included, in `vl_render_scope()` makes the warnings
#' the layout raises part of that render too, so they show once with the
#' render's own instead of once per session plus once in the render.
#'
#' Scopes nest: a scope opened inside another joins it, and the warnings show
#' when the outermost one closes. vellum's own render functions ([vl_render()],
#' [vl_scene_svg()], [vl_scene_png()], [vl_scene_pdf()], [vl_scene_raster()],
#' [vl_pdf_pages()], [vl_render_all()], [vl_render_animation()],
#' [vl_render_frame()], [vl_pptx_pages()], [vl_display()]) open one.
#' [vl_render_all()] with `workers` brings the warnings its worker processes
#' raise back into its scope.
#'
#' @param code Code that renders.
#' @return The value of `code`.
#' @examples
#' s <- vl_scene(2, 1) |> vl_draw(vl_text_grob("Hello"))
#' path <- tempfile(fileext = ".png")
#' vl_render_scope({
#'   # layout work that measures text would go here
#'   vl_render(s, path)
#' })
#' @export
vl_render_scope <- function(code) {
  if (.in_render_scope()) {
    res <- withVisible(code)
  } else {
    .warn_frames$render <- TRUE
    on.exit({
      .warn_frames$render <- FALSE
    })
    res <- .with_warn_frame(withVisible(code), render = TRUE)$value
  }
  # `vl_render()` and the others return their value invisibly through it
  if (res$visible) res$value else invisible(res$value)
}

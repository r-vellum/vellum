# Output reach: animated SVG, multi-page PDF, parallel batch render.

#' Write several scenes as the pages of one PDF
#'
#' `vl_render()` writes one page. This writes a document: a report's worth of
#' figures, one facet per page, an animation as a contact sheet.
#'
#' Pages may differ in size — each carries its own page box — so a landscape
#' figure can sit between two portrait ones. As in [vl_render()], a page side
#' over 200 inches (14,400 pt) is valid PDF that Adobe Acrobat and some other
#' viewers shrink or refuse.
#'
#' Tagging follows each page's own metadata, exactly as it does for a
#' single-page render (see the [accessible output
#' article](https://r-vellum.github.io/vellum/articles/accessible-output.html)):
#' the pages are drawn by the same code, so a document cannot drift from a
#' single-page file.
#'
#' @param scenes A list of scenes (each a [vl_scene()] or anything with an
#'   [as_vellum_scene()] method), one page each. A single object instead of a
#'   list becomes the pages [as_vellum_pages()] makes of it: one for a scene,
#'   one per facet for a faceted plot whose package defines a method.
#' @param path Output file. `NULL` returns the bytes instead.
#' @return `path` invisibly, or a raw vector when `path` is `NULL`.
#' @seealso [vl_render()] for a single page.
#' @examples
#' pages <- lapply(c("tomato", "steelblue", "seagreen"), function(col) {
#'   vl_scene(4, 3, dpi = 96, bg = "white") |>
#'     vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = col)))
#' })
#' f <- tempfile(fileext = ".pdf")
#' vl_pdf_pages(pages, f)
#' file.size(f) > 0
#' @export
vl_pdf_pages <- function(scenes, path = NULL) {
  # the warnings of everything this renders show once (`vl_render_scope()`)
  if (!.in_render_scope()) {
    return(vl_render_scope(
      vl_pdf_pages(scenes, path)
    ))
  }
  .check_pages_path(path, "pdf")
  if (is.object(scenes)) {
    scenes <- as_vellum_pages(scenes)
  }
  if (!is.list(scenes) || !length(scenes)) {
    cli::cli_abort("{.arg scenes} must be a non-empty list of scenes.")
  }
  backends <- lapply(scenes, function(s) .scene_to_backend(as_vellum_scene(s)))
  if (is.null(path)) {
    r <- rs_pdf_pages_raw(backends)
    .emit_degrade_warnings(r$warnings)
    return(as.raw(r$bytes))
  }
  .emit_degrade_warnings(rs_pdf_pages(backends, path))
  invisible(path)
}

#' Split an object into pages
#'
#' The seam through which [vl_pdf_pages()], [vl_pptx_pages()] and
#' [vl_render_all()] turn their input into pages. A plain list is already a list of pages and is returned as
#' it is; any other object is one page, unless its package defines a method
#' that splits it, as a grammar package may to put each facet of a plot on a
#' page of its own.
#'
#' A method returns a list whose entries [as_vellum_scene()] accepts. It may
#' return plots rather than scenes: where [vl_render_all()] forks its workers
#' (Linux and other Unix systems), each plot is then compiled on its worker;
#' elsewhere every page is compiled in the calling session. Naming the pages
#' lets [vl_render_all()] write them to a directory, one file per name.
#'
#' @param x A list of pages, a [vl_scene()], or anything with an
#'   [as_vellum_scene()] method.
#' @param ... Passed on to methods.
#' @return A list of pages, each a scene or an object [as_vellum_scene()]
#'   accepts.
#' @seealso [vl_pdf_pages()], [vl_render_all()]
#' @examples
#' sc <- vl_scene(3, 2, dpi = 96)
#' length(as_vellum_pages(sc))
#' length(as_vellum_pages(list(sc, sc)))
#' @export
as_vellum_pages <- function(x, ...) {
  UseMethod("as_vellum_pages")
}

#' @export
as_vellum_pages.default <- function(x, ...) {
  list(as_vellum_scene(x))
}

#' @export
as_vellum_pages.list <- function(x, ...) {
  x
}

#' Render many scenes in parallel
#'
#' Renders a list of independent scenes across cores. This is
#' embarrassingly parallel — one whole scene per worker, nothing shared — which
#' is why it exists while *tiling a single raster* across threads does not:
#' that needs synchronised access to one pixmap, a complexity the narrow
#' speed-up does not justify.
#'
#' The saving is real when the scenes are substantial and there are several of
#' them. For a handful of small figures the process/thread overhead dominates and
#' a plain `lapply(scenes, render)` is as fast; this reports enough to tell.
#'
#' Workers are forked R processes on Linux and other Unix systems. On macOS a
#' forked process can crash in the system font library, so there the scenes
#' render one after another unless `workers` is given. Then each scene is
#' built in the calling session and rendered by a fresh R session that loads
#' the installed vellum and takes the caller's `vellum.*` options; that pays
#' off only for many heavy scenes, since starting the sessions takes about a
#' second and each scene is copied to its worker. A session running a vellum
#' other than the installed one (`devtools::load_all()`) renders in turn, with
#' a message. On Windows the scenes render one after another.
#'
#' @param scenes A named or unnamed list of scenes. A single object instead
#'   of a list becomes the pages [as_vellum_pages()] makes of it.
#' @param paths Output paths, one per scene. The format of each comes from its
#'   extension, exactly as in [vl_render()]. When `scenes` is named and `paths` is a
#'   single directory, files are named after the list. Two paths that name
#'   the same file are an error, and paths that differ only in case count as
#'   the same file, as they do on macOS and Windows.
#' @param workers Number of parallel workers. Defaults to one per available core,
#'   capped at the number of scenes; on macOS, to rendering in turn.
#' @param ... Passed to [vl_render()] for every scene.
#' @return The paths written, invisibly. A failed render raises an error that
#'   names the path; when the scenes render in this session it is of class
#'   `vellum_render_error` plus the classes of the error that stopped the
#'   render, which it keeps as its parent.
#' @seealso [vl_render()], [vl_pdf_pages()]
#' @examples
#' scenes <- list(
#'   a = vl_scene(3, 2, dpi = 96) |> vl_draw(vl_circle_grob(gp = vl_gpar(fill = "tomato"))),
#'   b = vl_scene(3, 2, dpi = 96) |> vl_draw(vl_rect_grob(gp = vl_gpar(fill = "steelblue")))
#' )
#' vl_render_all(scenes, file.path(tempdir(), c("a.png", "b.png")))
#' @export
vl_render_all <- function(scenes, paths, workers = NULL, ...) {
  # the warnings of everything this renders show once (`vl_render_scope()`)
  if (!.in_render_scope()) {
    return(vl_render_scope(
      vl_render_all(scenes, paths, workers, ...)
    ))
  }
  if (is.object(scenes)) {
    scenes <- as_vellum_pages(scenes)
  }
  if (!is.list(scenes) || !length(scenes)) {
    cli::cli_abort("{.arg scenes} must be a non-empty list of scenes.")
  }
  # A single directory plus named scenes is the common case for "a report's
  # worth of figures", and spelling out the paths for it is busywork. The
  # names may come from the list or from the pages a single object splits
  # into, so even one scene can go to a directory once it is named.
  if (length(paths) == 1L && dir.exists(paths)) {
    nm <- names(scenes)
    if (is.null(nm) || !all(nzchar(nm))) {
      cli::cli_abort(c(
        "{.arg paths} is a directory, so {.arg scenes} must be named.",
        i = "Names become file names; otherwise give one path per scene."
      ))
    }
    paths <- file.path(paths, paste0(nm, ".png"))
  }
  if (length(paths) != length(scenes)) {
    cli::cli_abort(
      "{.arg paths} must have one entry per scene ({length(scenes)})."
    )
  }
  .check_distinct_paths(paths)
  n <- length(scenes)
  asked <- !is.null(workers)
  .check_scalar(workers, "workers", "integer", allow_null = TRUE)
  .check_number(workers, "workers", min = 1, allow_null = TRUE)
  workers <- as.integer(workers %||% min(n, .cores()))
  # Below two workers, or with one scene, there is nothing to parallelise, and
  # the setup cost is pure loss -- so do not pay it (nor check whether worker
  # sessions could be used, which may say why they are not).
  if (workers < 2L || n < 2L) {
    .render_in_turn(scenes, paths, ...)
    return(invisible(paths))
  }
  # On macOS the workers are fresh R sessions (see below), which take about
  # half a second to start and receive every scene already built here, so
  # only rendering runs in parallel. Measured on an 8-core Mac, a batch of
  # ordinary plots never beat a plain loop (32 plots: 4.7 s against 4.0 s);
  # heavy ones did from about 16 (5.4 s against 4.4 s). So the default
  # renders in turn there, and an explicit `workers` asks for the sessions.
  if (.render_on_sockets() && (!asked || !.socket_workers_usable(workers))) {
    .render_in_turn(scenes, paths, ...)
    return(invisible(paths))
  }
  if (!requireNamespace("parallel", quietly = TRUE)) {
    .render_in_turn(scenes, paths, ...)
    return(invisible(paths))
  }
  # Fork where it is available (cheap: no re-loading the package, no copying the
  # scenes), otherwise fall back to sequential. A socket cluster would have to
  # serialise every scene to the workers, which for the big scenes that make
  # this worth doing costs more than it saves -- except on macOS, where a
  # forked child that matches a font through CoreText can crash in the
  # Objective-C runtime ("+[NSPlaceholderString initialize] may have been in
  # progress in another thread when fork() was called"). Matching fonts in the
  # parent first does not prevent it, since the child may still need a class
  # the parent never touched, so macOS renders on socket workers.
  if (.render_on_sockets()) {
    res <- .render_all_psock(scenes, paths, workers, ...)
    .stop_on_worker_error(res, paths)
  } else if (.Platform$OS.type == "unix") {
    # The error raised below names the failed path, so mclapply()'s own
    # "cores encountered errors" warning would only repeat it.
    res <- withCallingHandlers(
      parallel::mclapply(
        seq_len(n),
        function(i) {
          .render_collect(as_vellum_scene(scenes[[i]]), paths[[i]], ...)
        },
        mc.cores = workers
      ),
      warning = function(w) {
        if (grepl("encountered errors? in user code", conditionMessage(w))) {
          invokeRestart("muffleWarning")
        }
      }
    )
    res <- .worker_results(res)
    # mclapply() turns a worker's error into a try-error element and at most a
    # warning, so without this check a batch where every render failed would
    # still return its paths as if they had been written.
    .stop_on_worker_error(res, paths)
  } else {
    .render_in_turn(scenes, paths, ...)
  }
  invisible(paths)
}

# Two paths that name one file would make one page silently overwrite
# another. Paths are compared as the file system would resolve them: the
# directory normalised (it usually exists even when the file does not), and
# the whole path in lower case, since macOS and Windows file systems are
# usually case-insensitive.
.check_distinct_paths <- function(paths, call = parent.frame()) {
  dirs <- normalizePath(dirname(paths), winslash = "/", mustWork = FALSE)
  key <- tolower(file.path(dirs, basename(paths)))
  dup <- duplicated(key) | duplicated(key, fromLast = TRUE)
  if (any(dup)) {
    cli::cli_abort(
      c(
        "{.arg paths} must name a different file for each scene.",
        x = "These name the same file: {.file {paths[dup]}}.",
        i = "Paths are compared ignoring case, as on macOS and Windows."
      ),
      call = call
    )
  }
  invisible(paths)
}

# Render each scene in this session, one after another. A failure names the
# path it was writing, as a worker's does (`.stop_on_worker_error()`), so the
# error does not depend on whether the batch ran in parallel. The error keeps
# the classes of the one it wraps, so a handler for that condition still
# catches it.
.render_in_turn <- function(scenes, paths, ..., call = rlang::caller_env()) {
  for (i in seq_along(scenes)) {
    tryCatch(
      vl_render(as_vellum_scene(scenes[[i]]), paths[[i]], ...),
      error = function(e) {
        cli::cli_abort(
          "Rendering {.path {paths[[i]]}} failed.",
          class = c(
            "vellum_render_error",
            setdiff(class(e), c("rlang_error", "error", "condition"))
          ),
          parent = e,
          call = call
        )
      }
    )
  }
  invisible(paths)
}

# A `vellum_render_error` carries the classes of the error it wraps, so a
# handler for that error still catches it, but its message is its own: these
# methods read it as a plain rlang error, so a method the wrapped error's class
# defines (`cnd_header()`, `conditionMessage()`) does not replace "Rendering
# <path> failed.".
.render_error_plain <- function(cnd) {
  class(cnd) <- c("rlang_error", "error", "condition")
  cnd
}

#' @exportS3Method rlang::cnd_header
cnd_header.vellum_render_error <- function(cnd, ...) {
  rlang::cnd_header(.render_error_plain(cnd), ...)
}

#' @exportS3Method rlang::cnd_body
cnd_body.vellum_render_error <- function(cnd, ...) {
  rlang::cnd_body(.render_error_plain(cnd), ...)
}

#' @exportS3Method rlang::cnd_footer
cnd_footer.vellum_render_error <- function(cnd, ...) {
  rlang::cnd_footer(.render_error_plain(cnd), ...)
}

#' @export
conditionMessage.vellum_render_error <- function(c) {
  conditionMessage(.render_error_plain(c))
}

.render_on_sockets <- function() {
  identical(Sys.info()[["sysname"]], "Darwin")
}

# Whether socket workers would render with the vellum this session runs. A
# worker loads vellum from the library paths, so when this session runs
# another copy (`devtools::load_all()` of a source tree, or an installed
# vellum since replaced) the workers would render with different code. Then
# the scenes render here in turn, and asking for workers says so.
.socket_workers_usable <- function(
  workers,
  loaded = getNamespaceInfo("vellum", "path")
) {
  if (workers < 2L) {
    return(TRUE)
  }
  installed <- find.package("vellum", lib.loc = .libPaths(), quiet = TRUE)
  same <- length(installed) == 1L &&
    identical(normalizePath(loaded), normalizePath(installed)) &&
    identical(
      as.character(utils::packageVersion("vellum", lib.loc = .libPaths())),
      getNamespaceVersion("vellum")[[1]]
    )
  if (!same) {
    where <- if (length(installed)) installed else "no library"
    cli::cli_inform(c(
      "Rendering the scenes in turn: worker sessions would load the vellum in
       {.path {where}}, not the one this session runs ({.path {loaded}}).",
      i = "Install this vellum to render on workers."
    ))
  }
  same
}

# Render each scene on a socket cluster of `workers` fresh R processes. The
# workers search the caller's library paths, so they load the same installed
# vellum (and any package a scene's contents come from) as the caller, and
# take its vellum options.
# Each task carries only its own scene and path; an error comes back as a
# try-error for `.stop_on_worker_error()`, as a forked worker's does.
.render_all_psock <- function(scenes, paths, workers, ...) {
  # Scenes are built here: an object such as a plot can hold expressions that
  # refer to the caller's variables, which a worker never sees.
  tasks <- vector("list", length(scenes))
  for (i in seq_along(scenes)) {
    tasks[[i]] <- tryCatch(
      list(scene = as_vellum_scene(scenes[[i]]), path = paths[[i]]),
      error = function(e) {
        structure(conditionMessage(e), class = "try-error", condition = e)
      }
    )
  }
  ok <- !vapply(tasks, inherits, NA, "try-error")
  res <- tasks
  if (any(ok)) {
    cl <- parallel::makePSOCKcluster(min(workers, sum(ok)))
    on.exit(parallel::stopCluster(cl), add = TRUE)
    # (`.libPaths` itself would arrive as a copy whose library list is lost
    # after the call, and a function of this namespace would make the worker
    # load vellum before its library paths are set)
    set_lib <- function(lib) invisible(.libPaths(lib))
    environment(set_lib) <- globalenv()
    parallel::clusterCall(cl, set_lib, .libPaths())
    # vellum's options (`vellum.simplify`, `vellum.math_font`, ...) are read
    # while rendering, so the workers take the caller's.
    opts <- options()
    parallel::clusterCall(cl, options, opts[startsWith(names(opts), "vellum.")])
    # (a worker hands back a condition, not a try-error, which
    # clusterApplyLB() would raise at once for the whole batch)
    out <- parallel::clusterApplyLB(cl, tasks[ok], .render_task, ...)
    res[ok] <- .worker_results(out)
  }
  res
}

.render_task <- function(task, ...) {
  .render_collect(task$scene, task$path, ...)
}

# Render one scene in a worker and hand back what the parent needs:
# `list(error, warnings)`, the error (or NULL) and the render warnings the
# render raised. A worker's own warnings would otherwise be lost (a forked
# child shares the parent's warning frames only as a copy, a socket worker
# prints them to its own console), so they are muffled here and travel back
# with the result. Neither element is a condition at the top level, which
# clusterApplyLB() would raise at once for the whole batch.
.render_collect <- function(scene, path, ...) {
  seen <- new.env(parent = emptyenv())
  seen$items <- list()
  collect <- function(w) {
    id <- .warn_id(w)
    if (is.null(seen$items[[id]])) {
      seen$items[[id]] <- w
    }
    invokeRestart("muffleWarning")
  }
  error <- tryCatch(
    {
      withCallingHandlers(
        vl_render_scope(vl_render(scene, path, ...)),
        vellum_render_warning = collect
      )
      NULL
    },
    error = identity
  )
  list(error = error, warnings = unname(seen$items))
}

# Turn the workers' `.render_collect()` results into TRUE or a try-error per
# render, as `.stop_on_worker_error()` reads them, after raising the warnings
# they carry into this session's render scope. A result that is already a
# try-error (a forked worker that died in setup) or NULL (one killed
# outright) stays as it is.
.worker_results <- function(res) {
  lapply(res, function(r) {
    if (!is.list(r) || inherits(r, "try-error")) {
      return(r)
    }
    .replay_warnings(r$warnings)
    if (is.null(r$error)) {
      TRUE
    } else {
      structure(
        conditionMessage(r$error),
        class = "try-error",
        condition = r$error
      )
    }
  })
}

# Raise the first failed worker's error, naming the path it was writing.
# A worker killed outright (out of memory, a signal) leaves NULL rather than a
# try-error, so that counts as a failure too.
.stop_on_worker_error <- function(res, paths, call = rlang::caller_env()) {
  failed <- vapply(
    seq_along(paths),
    function(i) {
      i > length(res) || is.null(res[[i]]) || inherits(res[[i]], "try-error")
    },
    logical(1)
  )
  if (!any(failed)) {
    return(invisible())
  }
  i <- which(failed)[[1L]]
  r <- if (i <= length(res)) res[[i]]
  msg <- if (inherits(r, "try-error")) {
    conditionMessage(attr(r, "condition") %||% simpleError(as.character(r)))
  } else {
    "The worker exited without a result."
  }
  cli::cli_abort(
    c(
      "Rendering {.path {paths[[i]]}} failed.",
      x = "{msg}",
      i = if (sum(failed) > 1L) {
        "{sum(failed)} of {length(paths)} renders failed."
      }
    ),
    call = call
  )
}

# Available cores, conservatively.
#
# Three things to respect, in order:
#
#  * `_R_CHECK_LIMIT_CORES_`, which `R CMD check` sets. `parallel::mclapply()`
#    *errors* if more than two processes are spawned under it, so a package that
#    ignores this makes `R CMD check` fail for anyone using it -- and on CRAN.
#  * `options(mc.cores)`, the user's explicit answer to this question.
#  * `detectCores(logical = FALSE)` otherwise, since hyperthreads do not help a
#    render and over-subscribing is a slowdown.
.cores <- function() {
  chk <- Sys.getenv("_R_CHECK_LIMIT_CORES_", "")
  if (nzchar(chk) && !identical(tolower(chk), "false")) {
    return(2L)
  }
  opt <- getOption("mc.cores")
  if (!is.null(opt) && is.finite(opt) && opt >= 1) {
    return(as.integer(opt))
  }
  n <- tryCatch(parallel::detectCores(logical = FALSE), error = function(e) 1L)
  if (!is.finite(n) || n < 1L) 1L else as.integer(n)
}

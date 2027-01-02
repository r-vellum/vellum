#' @include scene-build.R
NULL

#' @rdname vl_scene
#' @param path Output file path; the format is taken from the extension (`.png`,
#'   `.tif`/`.tiff`, `.jpg`/`.jpeg`, `.svg`, `.pdf`, or `.pptx`). A `.pptx` is
#'   a one-slide PowerPoint file of editable shapes at the scene's size (see
#'   [vl_as_dml()] for what that means, and [vl_pptx_pages()] for several
#'   slides); it needs no other package. A TIFF is the same raster as the PNG,
#'   Deflate-compressed and declaring the scene's resolution, in RGB when the
#'   background is opaque (the form journals ask for) and RGBA otherwise. A
#'   JPEG is the same raster again, compressed lossily at `quality`; it has no
#'   transparency, so a transparent or translucent background is flattened on
#'   white, and its header declares the scene's resolution rounded to whole
#'   dots per inch. Prefer PNG or TIFF where you can: a plot's flat colours and
#'   sharp edges are what JPEG compresses worst. The JPEG encoder is based in
#'   part on the work of the Independent JPEG Group.
#'
#'   A PDF page has the scene's physical size. A page side over 200 inches
#'   (14,400 pt) is valid PDF, but Adobe Acrobat and some other viewers shrink
#'   or refuse such a page, as vellum writes no `UserUnit` entry to scale it.
#' @param text For SVG and PowerPoint output, how text is written: `"native"`
#'   (default) emits selectable, editable text referencing system fonts,
#'   `"outline"` emits glyph outlines (pixel-faithful, identical to the
#'   raster/PDF backends, but not selectable). Ignored for PNG, TIFF and PDF.
#' @param debug If `TRUE`, overlay a layout-debug skeleton on the output: each
#'   viewport region (outlined and labelled by name), its layout track boundaries,
#'   and its clip region. Built from the resolved scene with [vl_why_size()]; useful
#'   for understanding why elements land where they do. Default `FALSE`.
#' @param scale Resolution multiplier (default `1`). `scale = 2` renders at twice
#'   the device pixels while keeping the **same physical size** — the retina /
#'   `ggsave(scaling=)` idiom. It multiplies `dpi`, so absolute units (`mm`,
#'   `pt`, `in`) cover proportionally more pixels and nothing about the layout
#'   changes; text does not get relatively bigger or smaller. A raster gains
#'   pixels, and an SVG's `width` and `height` attributes, which are pixels,
#'   grow with it (its `viewBox` grows too, so the drawing is the same); a
#'   PDF's page size in points is unchanged.
#' @param cvd Simulate a colour-vision deficiency: `"none"` (default),
#'   `"protanopia"` (red-blind), `"deuteranopia"` (green-blind, the common one
#'   that breaks red/green encodings), `"tritanopia"` (blue-blind), or
#'   `"achromatopsia"` (total, and a fair proxy for greyscale printing). The
#'   simulation is a post-pass over the finished raster using the Machado et al.
#'   (2009) matrices applied in linear light, so it turns an accessibility check
#'   into a one-line change instead of an export-and-upload round trip. **Raster
#'   output only** — a vector format has no pixels to transform, and `vl_render()`
#'   warns if you ask for one.
#' @param quality JPEG quality, a whole number from 1 (smallest file) to 100
#'   (best picture). The default, 90, is higher than the 75 of
#'   [grDevices::jpeg()] and ragg: at 90 and above the colour is not
#'   subsampled, so thin coloured lines and small text keep their colour and
#'   edges. Ignored for other formats, and not checked for them either.
#' @return `vl_render()`: `path`, invisibly.
#' @export
vl_render <- function(
  scene,
  path,
  text = c("native", "outline"),
  debug = FALSE,
  scale = 1,
  cvd = "none",
  dpi = NULL,
  quality = 90
) {
  # the warnings of everything this renders show once (`vl_render_scope()`)
  if (!.in_render_scope()) {
    return(vl_render_scope(
      vl_render(scene, path, text, debug, scale, cvd, dpi, quality)
    ))
  }
  text <- match.arg(text)
  .check_string(path, "path", allow_null = FALSE)
  ext <- tolower(tools::file_ext(path))
  # The format comes first, so a wrong path fails before the other arguments
  # warn and before the scene compiles.
  if (!ext %in% .render_exts) {
    cli::cli_abort(
      c(
        if (nzchar(ext)) {
          "Unsupported output format {.val {ext}}."
        } else {
          "{.arg path} has no file extension to take the format from."
        },
        i = "Use {.or {.file {paste0('.', .render_exts)}}}."
      )
    )
  }
  if (ext %in% c("jpg", "jpeg")) {
    .check_quality(quality)
  }
  .check_dpi_arg(dpi)
  scene <- .apply_scale(.apply_dpi(as_vellum_scene(scene), dpi), scale)
  cvd <- .check_cvd(cvd, format = ext)
  s <- .scene_to_backend(scene, debug = debug, cvd = cvd)
  warns <- switch(
    ext,
    png = s$render_png(path),
    tif = ,
    tiff = s$render_tiff(path),
    jpg = ,
    jpeg = s$render_jpeg(path, as.integer(quality)),
    svg = s$render_svg(path, identical(text, "outline")),
    pdf = s$render_pdf(path),
    pptx = .write_pptx(list(s), path, text, scene@title)
  )
  .emit_degrade_warnings(warns)
  invisible(path)
}

# The file extensions `vl_render()` writes.
.render_exts <- c("png", "tif", "tiff", "jpg", "jpeg", "svg", "pdf", "pptx")

# A multi-page writer's `path` is NULL (return the bytes) or a file with the
# one extension it writes, checked before any page compiles.
.check_pages_path <- function(path, ext, call = parent.frame()) {
  if (is.null(path)) {
    return(invisible(NULL))
  }
  .check_string(path, "path", call = call)
  got <- tolower(tools::file_ext(path))
  if (!identical(got, ext)) {
    cli::cli_abort(
      c(
        "{.arg path} must end in {.file .{ext}}, not {.val {basename(path)}}.",
        i = "This writes only {toupper(ext)}; use {.fn vl_render} for other formats."
      ),
      call = call
    )
  }
  invisible(path)
}

#' Render a scene to an SVG string
#'
#' Like [vl_render()] with an `.svg` path, but returns the SVG document as a
#' character string instead of writing a file. This is the in-memory entry point
#' for hosting a scene interactively (an htmlwidget embeds the markup directly)
#' and for tests that assert on emitted attributes such as `data-key`.
#'
#' @section Split render:
#' `layer` renders part of the scene on the same page, with the same transforms
#' and clips, so the parts overlay pixel-exactly. `"keyed"` draws only the marks
#' that carry an interactivity key (`data_id`/`key`: the elements with a non-`NA`
#' `key` in [vl_scene_model()]) on a transparent page; `"unkeyed"` draws everything
#' else (background, gridlines, axes, legends, unkeyed annotations). Groups,
#' clips and masks around a mark stay with it. A batch of elements counts as
#' keyed when any element carries a key.
#'
#' `panels` narrows the mark layer to keyed marks whose innermost named panel
#' (the `panel` column of `vl_scene_model()$elements`) is listed, so keyed marks
#' elsewhere stay with the furniture. The two layers remain exact complements.
#' vellumwidget uses this to keep a vellumplot legend's interactive swatches in
#' the furniture: it leaves out every panel whose name has a `legend` segment
#' (`legend` separated by `-` or at either end), which covers `"legend"`, a
#' guide placed off the theme position (`"legend-bottom"`), a per-panel legend
#' (`"legend-panel-1-2"`) and the scoped names a composed plot gives them
#' (`"cell-2-legend"`). vellum itself treats no panel name specially: list the
#' panels you want in the mark layer.
#'
#' Compositing the `"keyed"` layer over the `"unkeyed"` one reproduces the full
#' render, except where an unkeyed node is painted *above* a keyed mark (it ends
#' up underneath), or where a keyed mark's blend mode would mix with the
#' unkeyed backdrop (it blends against transparency instead). This is the
#' raster mode of vellumwidget: SVG furniture plus a PNG of the heavy mark layer.
#'
#' `"unkeyed_below"` and `"unkeyed_above"` split `"unkeyed"` by paint order, so
#' stacking `"unkeyed_below"`, `"keyed"`, `"unkeyed_above"` (bottom to top) also
#' gets an annotation or reference line drawn after the marks right. An unkeyed
#' element is *above* when a mark (an element of the `"keyed"` layer, so
#' `panels` applies) was painted before it inside its innermost named panel; a
#' mark in a nested panel counts for every panel around it, and an element
#' outside every named panel is above when any mark precedes it. Unkeyed
#' elements interleaved between two keyed batches are therefore above, and a
#' later facet's gridlines stay below that facet's own marks. With no marks at
#' all, everything is below. `"unkeyed_above"`, like `"keyed"`, has a
#' transparent page. The two halves together are exactly `"unkeyed"`.
#'
#' `"keyed_flagged"` draws only the marks of the `"keyed"` layer that
#' [vl_scene_display_list()] (`version = 2`, same `panels`) flags as not drawable
#' from the list: marks under a mask, a blend mode or an effect, patterned or
#' repeating-gradient fills, gradient strokes and text. A hatched fill, on
#' a point marker too, is listed as exact geometry, so it is not drawn here
#' unless something else flags it (see
#' [vl_scene_display_list()]). Whole
#' nodes are drawn (every record of a node with one flagged record), and an
#' opacity group holding a flagged mark goes in whole. The flagged marks fall
#' into *runs*: maximal stretches in paint order not interrupted by a mark the
#' list draws exactly, numbered from 1 in the list's `record$run` (its `runs`
#' field counts them). `run = k` draws only run `k`; `NULL` draws every run. A
#' host that draws the exact marks itself can composite run `k` at its place
#' in paint order and keep the overlap order right. The page is transparent.
#' A mark under a blend mode (display-list flag `32`) is drawn too, but blends
#' against transparency here rather than against the marks beneath it.
#'
#' @inheritParams vl_render
#' @param layer Which part of the scene to draw: `"all"` (the default), only the
#'   `"keyed"` marks, everything `"unkeyed"`, the unkeyed elements painted
#'   before (`"unkeyed_below"`) or after (`"unkeyed_above"`) the marks, or only
#'   the keyed marks the display list flags (`"keyed_flagged"`). See the
#'   *Split render* section.
#' @param panels `NULL` (the default: every keyed mark is in the mark layer), or
#'   a character vector of panel names restricting the mark layer to keyed marks
#'   inside those panels. Ignored when `layer = "all"`.
#' @param run For `layer = "keyed_flagged"`: `NULL` (the default) for every
#'   flagged mark, or a positive integer, the one run of flagged marks to draw
#'   (see the *Split render* section). Ignored for the other layers.
#' @return A length-1 character vector: the SVG document.
#' @seealso [vl_render()], [vl_scene_png()], [vl_scene_model()]
#' @export
vl_scene_svg <- function(
  scene,
  text = c("native", "outline"),
  layer = c(
    "all",
    "unkeyed",
    "keyed",
    "unkeyed_below",
    "unkeyed_above",
    "keyed_flagged"
  ),
  panels = NULL,
  run = NULL,
  dpi = NULL
) {
  # the warnings of everything this renders show once (`vl_render_scope()`)
  if (!.in_render_scope()) {
    return(vl_render_scope(
      vl_scene_svg(scene, text, layer, panels, run, dpi)
    ))
  }
  text <- match.arg(text)
  layer <- match.arg(layer)
  panels <- .check_panels(panels)
  run <- .check_run(run)
  .check_dpi_arg(dpi)
  scene <- .apply_dpi(as_vellum_scene(scene), dpi)
  s <- .scene_to_backend(scene)
  s$render_svg_string(
    identical(text, "outline"),
    .layer_code(layer),
    panels,
    run
  )
}

# `run` as the backend's code: 0 for every run (`NULL`), else the run number.
.check_run <- function(run, call = parent.frame()) {
  if (is.null(run)) {
    return(0L)
  }
  if (
    !is.numeric(run) ||
      length(run) != 1L ||
      is.na(run) ||
      run < 1 ||
      run != round(run)
  ) {
    cli::cli_abort(
      "{.arg run} must be {.code NULL} or a single positive whole number.",
      call = call
    )
  }
  as.integer(run)
}

.check_panels <- function(panels, call = parent.frame()) {
  if (is.null(panels)) {
    return(NULL)
  }
  if (!is.character(panels) || anyNA(panels)) {
    cli::cli_abort(
      "{.arg panels} must be {.code NULL} or a character vector of panel names.",
      call = call
    )
  }
  panels
}

# R<->Rust ABI for the split render (`Layer::from_code`).
.layer_code <- function(layer) {
  match(
    layer,
    c(
      "all",
      "unkeyed",
      "keyed",
      "unkeyed_below",
      "unkeyed_above",
      "keyed_flagged"
    )
  ) -
    1L
}

#' Render a scene to PNG or PDF bytes
#'
#' Like [vl_render()] with a `.png` / `.pdf` path, but returns the encoded document
#' as a raw vector instead of writing a file. These are the in-memory entry
#' points for a host that needs the bytes rather than a path — embedding a
#' base64 data URI in an HTML widget, serving a plot from a web API, or writing
#' to a connection — without a temp-file round-trip.
#'
#' Together with [vl_scene_svg()] (a string) and [vl_scene_raster()] (pixels), every
#' output format vellum supports can be produced without touching disk.
#'
#' Backend degradation warnings (see [vl_render()]) are surfaced here too, so a PDF
#' that could not honour a pattern or mask reports it exactly as writing a file
#' would.
#'
#' @param scene A [vl_scene()], or anything with an [as_vellum_scene()] method.
#' @return A raw vector: the encoded PNG or PDF document.
#' @seealso [vl_render()], [vl_scene_svg()], [vl_scene_raster()]
#' @examples
#' s <- vl_scene(2, 2) |> vl_draw(vl_circle_grob(gp = vl_gpar(fill = "steelblue")))
#' png_bytes <- vl_scene_png(s)
#' length(png_bytes)
#' rawToChar(png_bytes[2:4]) # "PNG"
#' @inheritParams vl_render
#' @inheritParams vl_scene_svg
#' @param layer,panels,run For `vl_scene_png()`: which part of the scene to draw,
#'   as for [vl_scene_svg()] (see its *Split render* section). The `"keyed"` layer
#'   has a transparent background, ready to composite over the `"unkeyed"` one.
#' @export
vl_scene_png <- function(
  scene,
  scale = 1,
  cvd = "none",
  layer = c(
    "all",
    "unkeyed",
    "keyed",
    "unkeyed_below",
    "unkeyed_above",
    "keyed_flagged"
  ),
  panels = NULL,
  run = NULL,
  dpi = NULL
) {
  layer <- match.arg(layer)
  panels <- .check_panels(panels)
  run <- .check_run(run)
  .check_dpi_arg(dpi)
  .scene_bytes(
    scene,
    "png",
    scale,
    cvd,
    layer = layer,
    panels = panels,
    run = run,
    dpi = dpi
  )
}

#' @rdname vl_scene_png
#' @export
vl_scene_pdf <- function(scene, dpi = NULL) {
  .check_dpi_arg(dpi)
  .scene_bytes(scene, "pdf", dpi = dpi)
}

# Shared body for `vl_scene_png()`/`vl_scene_pdf()`: render to bytes and surface the
# backend's degradation warnings the same way `vl_render()` does.
.scene_bytes <- function(
  scene,
  kind,
  scale = 1,
  cvd = "none",
  layer = "all",
  panels = NULL,
  run = 0L,
  dpi = NULL
) {
  # the warnings of everything this renders show once (`vl_render_scope()`)
  if (!.in_render_scope()) {
    return(vl_render_scope(
      .scene_bytes(scene, kind, scale, cvd, layer, panels, run, dpi)
    ))
  }
  scene <- .apply_scale(.apply_dpi(as_vellum_scene(scene), dpi), scale)
  cvd <- .check_cvd(cvd, format = kind)
  s <- .scene_to_backend(scene, cvd = cvd)
  res <- if (identical(kind, "png")) {
    s$render_png_raw(.layer_code(layer), panels, run)
  } else {
    s$render_pdf_raw()
  }
  .emit_degrade_warnings(res$warnings)
  res$bytes
}

# Apply a resolution multiplier by scaling `dpi` only. Physical size (width and
# height, held as absolute units) is untouched, so the layout solves identically
# and every unit keeps its meaning -- the render simply lands on a finer pixel
# grid. `dpi` is part of the render-cache key, so each scale caches separately.
# Valid `cvd` values; "none" disables. Kept here so `vl_render()`, `vl_scene_png()` and
# the error message can't drift apart.
.CVD_KINDS <- c(
  "none",
  "protanopia",
  "deuteranopia",
  "tritanopia",
  "achromatopsia"
)

# Validate `cvd` for the coming render and return the simulation to apply, which
# the caller hands to `.scene_to_backend()`. Warns rather than errors for a
# vector target (and returns "none"): asking for a simulation and silently
# getting an unsimulated file is the bad outcome, but so is refusing to render
# at all.
.check_cvd <- function(cvd, format = NULL) {
  if (length(cvd) != 1L || is.na(cvd) || !is.character(cvd)) {
    cli::cli_abort("{.arg cvd} must be one of {.or {.val {.CVD_KINDS}}}.")
  }
  cvd <- match.arg(cvd, .CVD_KINDS)
  if (
    !identical(cvd, "none") &&
      !is.null(format) &&
      !format %in% c("png", "tif", "tiff", "jpg", "jpeg")
  ) {
    cli::cli_warn(c(
      "{.arg cvd} simulation applies to raster output only; {.val {format}} is unchanged.",
      i = "Render to {.file .png} (or use {.fn vl_scene_raster}) to see the simulation."
    ))
    cvd <- "none"
  }
  cvd
}

# `dpi` (`NULL` or a positive number) for a render, checked as `vl_render()`
# checks it.
.check_dpi_arg <- function(dpi, call = parent.frame()) {
  .check_number(
    dpi,
    "dpi",
    min = 0,
    inclusive = FALSE,
    allow_null = TRUE,
    call = call
  )
}

# The scene at resolution `dpi` for one render, or as it is for `NULL`. The
# layout is unchanged: absolute units cover more pixels.
.apply_dpi <- function(scene, dpi) {
  if (is.null(dpi)) {
    return(scene)
  }
  S7::set_props(scene, dpi = as.double(dpi))
}

# A JPEG quality: one whole number from 1 to 100. Every value outside that
# (a fraction, 0, 101, NA, a string, a vector) gets the same message.
.check_quality <- function(quality, call = parent.frame()) {
  ok <- is.numeric(quality) &&
    length(quality) == 1L &&
    is.finite(quality) &&
    quality >= 1 &&
    quality <= 100 &&
    quality == round(quality)
  if (!ok) {
    shown <- if (is.atomic(quality) && length(quality) == 1L) {
      "{.val {quality}}"
    } else {
      "{.obj_type_friendly {quality}}"
    }
    cli::cli_abort(
      paste0(
        "{.arg quality} must be a whole number from 1 to 100, not ",
        shown,
        "."
      ),
      call = call
    )
  }
  invisible(quality)
}

.apply_scale <- function(scene, scale) {
  if (length(scale) != 1L || is.na(scale) || !is.numeric(scale) || scale <= 0) {
    cli::cli_abort("{.arg scale} must be a single positive number.")
  }
  if (scale == 1) {
    return(scene)
  }
  S7::set_props(scene, dpi = scene@dpi * scale)
}

# Surface backend degradation warnings (e.g. a PDF pattern/mask that couldn't be
# honoured) as one R warning, unless the user has opted out. The successor-note
# principle: an unsupported feature should fail *visibly*, not silently degrade.
.emit_degrade_warnings <- function(warns) {
  warns <- as.character(warns)
  # The render walk's own warnings (a dashed variable-width line drawn solid)
  # lead with "\001": no backend draws those as asked, so they are not a
  # backend's degradation and the option that silences those leaves them be.
  walk <- startsWith(warns, "\001")
  # Raised through the render warnings, so a render scope or a batch of
  # renders (`vl_render_all()`, its workers too) shows each once.
  for (w in substring(warns[walk], 2L)) {
    .render_warn(
      "{w}",
      class = "vellum_walk_warning",
      id = paste0("vellum_walk_warning:", w)
    )
  }
  warns <- warns[!walk]
  if (length(warns) && isTRUE(getOption("vellum.warn_on_degrade", TRUE))) {
    msgs <- warns
    names(msgs) <- rep("*", length(msgs))
    cli::cli_warn(c(
      "This render could not be fully reproduced on the target backend:",
      msgs,
      i = "Silence with {.code options(vellum.warn_on_degrade = FALSE)}."
    ))
  }
  invisible()
}

#' Read a rendered scene back as pixels
#'
#' `vl_scene_raster()` renders `scene` and returns its pixels as an integer array
#' with dimensions `c(channel, x, y)` — RGBA channels in `0:255`, top-left origin,
#' `y` increasing downward. This is the form most convenient for probing or
#' testing (e.g. `vl_scene_raster(s)[1, x, y]` is the red value at pixel `(x, y)`).
#'
#' An [grDevices::as.raster()] method returns the same image as a `raster` object
#' (a character matrix of hex colours), drawable with [graphics::plot()] or
#' [grid::rasterGrob()].
#'
#' @param scene A [vl_scene()] (or anything with an [as_vellum_scene()] method).
#' @inheritParams vl_render
#' @return `vl_scene_raster()`: an integer array of dimension `c(4, width, height)`.
#'   The `as.raster()` method: a `raster` (character matrix, `c(height, width)`).
#' @examples
#' s <- vl_scene(2, 1, bg = "white") |>
#'   vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "red", col = NA)))
#' dim(vl_scene_raster(s)) # c(4, width_px, height_px)
#' @importFrom grDevices as.raster
#' @export
vl_scene_raster <- function(scene, cvd = "none", dpi = NULL, scale = 1) {
  # the warnings of everything this renders show once (`vl_render_scope()`)
  if (!.in_render_scope()) {
    return(vl_render_scope(
      vl_scene_raster(scene, cvd, dpi, scale)
    ))
  }
  cvd <- .check_cvd(cvd)
  .check_dpi_arg(dpi)
  scene <- .apply_scale(.apply_dpi(as_vellum_scene(scene), dpi), scale)
  s <- .scene_to_backend(scene, cvd = cvd)
  d <- s$dim()
  array(s$rgba(), dim = c(4L, d[1], d[2]))
}

# as.raster() method for vellum_scene (documented in vl_scene_raster() above).
# Registered at load via S7::methods_register(); no roxygen export needed (and a
# bare \usage would trip R CMD check, since `as.raster` is an existing generic).
#
# Build the raster via base as.raster() on a numeric [h, w, 4] array rather than
# hand-rolling a character matrix: a hand-built matrix is column-major, but a
# `raster` object's storage is what grid::grid.raster() reads (effectively
# row-major), so a hand-rolled one renders sheared. Let base as.raster() lay it
# out correctly. (Probe pixels with vl_scene_raster(), not by indexing this object.)
S7::method(as.raster, vellum_scene) <- function(x, ...) {
  arr <- vl_scene_raster(x) # [channel, x, y], 0:255
  grDevices::as.raster(aperm(arr, c(3, 2, 1)) / 255) # -> [y, x, channel] in 0..1
}

# The scene's pixels as a `nativeRaster`: one packed RGBA integer per pixel,
# row by row. A `raster` from `as.raster()` holds a hex string per pixel and
# goes through a double array on the way, several times the memory.
.native_raster <- function(scene) {
  if (!.in_render_scope()) {
    return(vl_render_scope(.native_raster(scene)))
  }
  s <- .scene_to_backend(as_vellum_scene(scene))
  d <- s$dim()
  structure(
    s$rgba_packed(),
    dim = c(d[2L], d[1L]),
    class = "nativeRaster",
    channels = 4L
  )
}

#' Display a scene in the active graphics device
#'
#' `vl_display()` re-renders `scene` to fill the current graphics device and draws it
#' there. Interactively this is the RStudio / Positron **Plots** pane; inside a
#' knitr / Quarto chunk it becomes the chunk's figure (it draws to the chunk's
#' device). This is the seam any package built on vellum can call to *show* output
#' instead of writing a file: `scene` is coerced via [as_vellum_scene()], so it
#' also accepts e.g. a grammar's plot spec.
#'
#' To fill the window (no letterbox margins, like ggplot2) the scene is re-rendered
#' at the device's size and pixel density, so its relative (`npc`/`native`/layout)
#' content reflows to the window and absolute (`mm`/`in`/`pt`) content keeps its
#' physical size. It draws through a grid grob that re-rasterizes on every draw, so
#' **resizing the Plots pane re-renders the scene crisply** at the new size (round
#' markers stay round) rather than stretching one bitmap. Use `vl_render()` to write
#' the scene at its *authored* width/height. Auto-printing a scene at the console
#' (or calling `plot()` on it) displays it.
#'
#' A grammar whose layout depends on the page size (text that wraps, axis
#' labels that thin, legends that change columns) can pass `compile` instead
#' of a fixed scene: a function of the drawing region's `width` and `height`
#' in inches that returns the scene laid out for that size. It is called when
#' the scene is first drawn and again whenever the region takes a new size
#' (a resized Plots pane), so the layout is solved for the size it is shown
#' at. It is first called for the device's size before the page is cleared,
#' so an error leaves the previous plot in place. The current and the previous
#' size are kept (rounded to 0.01 in), so redrawing at either does not compile
#' again. Warnings from a compile are shown on the first
#' draw only, not again on every resize.
#'
#' Inside a knitr / Quarto chunk the chunk's `dpi` option wins, so
#' `knitr::opts_chunk$set(dpi = 200)` yields a genuine 200-dpi figure even on
#' knitr's default `dev = "png"` device (which misreports its pixel density);
#' outside knitting the scene's authored [vl_scene()] `dpi` is honored unless the
#' live device reports a trustworthy higher density (e.g. a resized Plots pane).
#'
#' On a vector device (`pdf()`, `cairo_pdf()`, `svg()`, `postscript()`,
#' svglite, or a knitr chunk with `dev = "pdf"`) the scene is still embedded as
#' one raster image, drawn at 300 dpi (or the higher dpi it would otherwise
#' use) so it stays sharp in print. A page too large for 25 million pixels at
#' 300 dpi gets the highest dpi that fits. Cairo's `Cairo()` device and
#' `quartz(type = "pdf")` cannot be told apart from screen devices, so they
#' keep the authored dpi. For true vector output write the scene with
#' [vl_render()] to a `.pdf` or `.svg` path instead.
#'
#' @param scene A [vl_scene()] or anything with an [as_vellum_scene()] method.
#'   May be omitted when `compile` is given.
#' @param ... Unused.
#' @param compile `NULL`, or a function `function(width, height)` that returns
#'   the scene (or anything with an [as_vellum_scene()] method) laid out for a
#'   drawing region of `width` x `height` inches. When given, it is drawn
#'   instead of `scene`.
#' @return The (coerced) scene, invisibly; `NULL` when only `compile` is
#'   given.
#' @examples
#' \dontrun{
#' vl_scene(4, 3) |>
#'   vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "tomato", col = NA))) |>
#'   vl_display()
#'
#' # lay the scene out for the size it is drawn at
#' vl_display(compile = function(width, height) {
#'   vl_scene(width, height) |>
#'     vl_draw(vl_text_grob(sprintf("%.1f x %.1f in", width, height)))
#' })
#' }
#' @export
vl_display <- function(scene, ..., compile = NULL) {
  if (!is.null(compile) && !is.function(compile)) {
    cli::cli_abort(
      "{.arg compile} must be a function or {.code NULL}, not {.obj_type_friendly {compile}}."
    )
  }
  if (missing(scene)) {
    if (is.null(compile)) {
      cli::cli_abort("Supply {.arg scene} or {.arg compile}.")
    }
    scene <- NULL
  }
  # the warnings of the first draw show once (`vl_render_scope()`); a redraw
  # on a resize shows none again
  invisible(vl_render_scope(.display_scene(scene, compile)))
}

.display_scene <- function(scene, compile) {
  if (!is.null(scene)) {
    scene <- as_vellum_scene(scene)
  }
  # Draw into the active device interactively (the pane auto-opens on first plot)
  # or whenever a device is already open (an explicit png()/pdf(), or a knitr
  # chunk). Otherwise no-op, so sourced scripts / R CMD check don't spawn a stray
  # `Rplots.pdf`.
  if (!interactive() && grDevices::dev.cur() == 1L) {
    return(scene)
  }
  cache <- NULL
  if (!is.null(compile)) {
    # Compile for the device's size before clearing the page: an error then
    # leaves the previous plot in place, and the first draw finds the scene
    # ready.
    cache <- new.env(parent = emptyenv())
    size <- grDevices::dev.size("in")
    .scene_for_size(compile, cache, size[[1]], size[[2]])
  }
  grid::grid.newpage()
  grid::grid.draw(.scene_grob(scene, compile, cache))
  scene
}

# A grid grob that re-rasterizes the scene to the drawing region's *current* size
# on every draw. grid calls makeContent() on each draw — including Plots-pane
# resize, which replays the display list — so the scene is re-rendered crisply at
# the new size and aspect, instead of the engine stretching one fixed bitmap
# (which distorts circles and blurs on resize). This is the mechanism ggplot2 /
# gtable use to stay sharp on resize.
.scene_grob <- function(
  scene,
  compile = NULL,
  cache = if (!is.null(compile)) new.env(parent = emptyenv())
) {
  # The compiled scenes live in an environment so that the grob the display
  # list replays on a resize shares them with the grob first drawn.
  grid::gTree(
    scene = scene,
    compile = compile,
    cache = cache,
    cl = "vellum_scene_grob"
  )
}

# The scene a `compile` callback lays out for a `w_in` x `h_in` region. Sizes
# are rounded to 0.01 in, so a redraw at the same size (a replay, or a resize
# back to the size before) reuses the scene instead of compiling it again.
# Only the current and the previous size are kept, as a large scene costs
# memory for every size held. The first compile's warnings reach the user;
# later ones repeat them for each size the pane passes through, so they are
# muffled.
.scene_for_size <- function(compile, cache, w_in, h_in) {
  # a pane dragged almost shut still gets a positive size
  w <- max(round(w_in, 2), 0.01)
  h <- max(round(h_in, 2), 0.01)
  key <- sprintf("%.2fx%.2f", w, h)
  hit <- cache$scenes[[key]]
  if (!is.null(hit)) {
    cache$order <- c(setdiff(cache$order, key), key)
    return(hit)
  }
  run <- function() as_vellum_scene(compile(w, h))
  scene <- if (isTRUE(cache$compiled)) {
    withCallingHandlers(run(), warning = function(cnd) {
      invokeRestart("muffleWarning")
    })
  } else {
    run()
  }
  cache$compiled <- TRUE
  if (is.null(cache$scenes)) {
    cache$scenes <- list()
  }
  cache$scenes[[key]] <- scene
  cache$order <- c(setdiff(cache$order, key), key)
  if (length(cache$order) > .scene_size_cap) {
    drop <- cache$order[[1L]]
    cache$scenes[[drop]] <- NULL
    cache$order <- cache$order[-1L]
  }
  scene
}
.scene_size_cap <- 2L

# Pick the dpi to re-render a displayed scene at. Priority: (1) the
# knitr/Quarto chunk dpi the user set and expects to win; (2) the live device's
# pixel density, but only when it's trustworthy; (3) the scene's authored dpi.
# grDevices::png (knitr's default device) hard-wires dev.size("px") to
# size_in * 72 and ignores its own res=, so the ratio pins at 72 there
# regardless of the real resolution -- treat a ratio of 72 as "device
# misreports" and fall through to the authored dpi rather than clamping the
# render to 72 and upscaling a soft bitmap. A vector device (pdf, svg,
# postscript, ...) also reports 72 px per inch, yet keeps the embedded raster
# for print, so there the dpi is raised to 300, but only as far as the image
# stays within `.display_max_px` pixels: a large page at 300 dpi would take
# gigabytes. The raise never lowers the dpi the display would otherwise use.
.display_dpi <- function(scene_dpi, w_in = 7, h_in = 7) {
  knit_dpi <- if (isTRUE(getOption("knitr.in.progress"))) {
    knitr::opts_current$get("dpi")
  } else {
    NULL
  }
  dev_dpi <- tryCatch(
    {
      d <- grDevices::dev.size("in")
      p <- grDevices::dev.size("px")
      r <- round(p[1] / d[1])
      if (r <= 72) NA_real_ else min(r, 300)
    },
    error = function(e) NA_real_
  )
  dpi <- knit_dpi %||% (if (is.na(dev_dpi)) scene_dpi else max(72, dev_dpi))
  if (.on_vector_device()) {
    cap <- sqrt(.display_max_px / (w_in * h_in))
    dpi <- max(dpi, min(300, floor(cap)))
  }
  dpi
}

# The largest image, in pixels, a vector device's dpi raise may produce.
.display_max_px <- 25e6

# Devices that keep an embedded raster as it is, for print. Cairo's
# `Cairo()` and `quartz(type = "pdf")` report the same names whatever file
# type they write, so they cannot be told apart from screen devices and keep
# the authored dpi.
.vector_devices <- c(
  "pdf",
  "cairo_pdf",
  "svg",
  "cairo_ps",
  "postscript",
  "xfig",
  "pictex",
  "devSVG",
  "svglite",
  "tikz output",
  "devEMF",
  "win.metafile"
)

.on_vector_device <- function() {
  names(grDevices::dev.cur()) %in% .vector_devices
}

#' @exportS3Method grid::makeContent
makeContent.vellum_scene_grob <- function(x) {
  w_in <- grid::convertWidth(grid::unit(1, "npc"), "inches", valueOnly = TRUE)
  h_in <- grid::convertHeight(grid::unit(1, "npc"), "inches", valueOnly = TRUE)
  if (!is.finite(w_in) || w_in <= 0) {
    w_in <- if (is.null(x$scene)) 7 else .to_inches(x$scene@width)
  }
  if (!is.finite(h_in) || h_in <= 0) {
    h_in <- if (is.null(x$scene)) 7 else .to_inches(x$scene@height, "height")
  }
  scene <- if (is.null(x$compile)) {
    x$scene
  } else {
    .scene_for_size(x$compile, x$cache, w_in, h_in)
  }
  dpi <- .display_dpi(scene@dpi, w_in, h_in)
  # A YAML `dpi: 150` chunk option arrives as an integer; @dpi is <double>.
  dpi <- as.double(dpi)
  s2 <- S7::set_props(
    scene,
    width = vl_unit(w_in, "in"),
    height = vl_unit(h_in, "in"),
    dpi = dpi
  )
  grid::setChildren(
    x,
    grid::gList(
      grid::rasterGrob(
        .native_raster(s2),
        width = grid::unit(1, "npc"),
        height = grid::unit(1, "npc"),
        interpolate = TRUE
      )
    )
  )
}

# Auto-print (type a scene at the console) and plot() both display it, like
# ggplot2's print method. Registered at load via S7::methods_register().
S7::method(print, vellum_scene) <- function(x, ...) {
  vl_display(x)
  invisible(x)
}
S7::method(plot, vellum_scene) <- function(x, y, ...) {
  vl_display(x)
  invisible(x)
}
# `method(print, cls) <- fn` is a *replacement call*, so R also binds the symbol
# on the left — `print` (and `plot`) — in this namespace, holding `base::print`
# unchanged. Harmless to call, but fatal to registration: `registerS3methods()`
# treats a generic whose name is a local object as a **local generic** and files
# every matching `S3method()` directive into vellum's own `.__S3MethodsTable__.`
# instead of base's, where dispatch never looks. That silently disabled all four
# `print.vellum_*` S3 methods (gradient/mask/pattern/why_size printed as raw
# lists). Dropping the accidental bindings restores the normal path; the S7
# methods above are registered by `S7::methods_register()` in `.onLoad()` and are
# unaffected. Guarded by `test-print-methods.R` — if a future
# `method(print, ...) <-` reintroduces the binding, that test fails.
rm(print, plot)

# --- object-identity render cache -------------------------------------------
# Keyed on the content-identity token (`.new_scene_id`), so a repeat render of an
# unchanged scene (multi-format export, `vl_display()` redraw / resize-return-to-a-
# prior-size, animation replay) reuses the compiled backend `Scene` — while a
# single render pays only an O(1) key lookup, not an O(grobs) content hash on
# every call. Two memos:
#   * `.render_cache`  key = (cid, size, dpi, bg, a11y, render options; see
#                      `.render_key()`)  -> compiled Scene and the render
#                      warnings its compile raised (LRU)
#   * `.mtl_cache`     key = cid                          -> materialised gtree
# The materialise memo is device-independent, so a genuine resize (new size ->
# compiled-Scene miss) still skips the build->gtree walk. Both are transparent (a
# hit is byte-identical to a miss) and disabled by `options(vellum.cache=FALSE)`.
.render_cache <- new.env(parent = emptyenv())
.render_cache$.order <- character(0) # LRU access order, oldest first
.render_cache$.hits <- 0L
.render_cache$.misses <- 0L
.mtl_cache <- new.env(parent = emptyenv())
.mtl_cache$.order <- character(0) # LRU access order, oldest first
.mtl_count <- new.env(parent = emptyenv()) # `.materialize` call counter (tests)
.mtl_count$n <- 0L

.render_cache_cap <- function() {
  cap <- suppressWarnings(as.integer(getOption("vellum.cache_size", 8L)))
  if (is.na(cap) || cap < 1L) 8L else cap
}

# Everything besides the content (`cid`) that changes what a compiled `Scene`
# draws: the device size, dpi and background, the accessibility metadata the
# vector backends emit, and the render options (`.render_opts()`).
# The free-text parts are length-prefixed, so a "|" inside a title cannot make
# two different (title, desc) pairs produce one key.
.render_key <- function(cid, scene, opts) {
  text <- function(x) {
    x <- x %||% ""
    paste0(nchar(x, type = "bytes"), ":", x)
  }
  paste0(
    cid,
    "|",
    .to_inches(scene@width),
    "x",
    .to_inches(scene@height, "height"),
    "@",
    scene@dpi,
    "|",
    paste(.rs_col(scene@bg) %||% c(255L, 255L, 255L, 0L), collapse = ","),
    "|a11y:",
    text(scene@title),
    "|",
    text(scene@desc),
    "|",
    text(scene@a11y_prefix),
    "|opts:",
    opts$simplify,
    ",",
    opts$glyph_bitmap
  )
}

# A least-recently-used cache in an environment `env`, whose `.order` holds the
# keys oldest first. `.lru_get()` returns the value under `key` (NULL on a
# miss) and makes it the most recent; `.lru_put()` stores one as the most
# recent, first evicting the oldest until fewer than `cap` remain.
.lru_get <- function(env, key) {
  hit <- env[[key]]
  if (!is.null(hit)) {
    env$.order <- c(setdiff(env$.order, key), key)
  }
  hit
}

.lru_put <- function(env, key, value, cap) {
  ord <- setdiff(env$.order, key)
  while (length(ord) >= cap) {
    old <- ord[[1L]]
    ord <- ord[-1L]
    if (exists(old, envir = env, inherits = FALSE)) {
      rm(list = old, envir = env)
    }
  }
  assign(key, value, envir = env)
  env$.order <- c(ord, key)
  invisible()
}

# The render cache's LRU, counting its hits and misses.
.render_cache_get <- function(key) {
  hit <- .lru_get(.render_cache, key)
  if (!is.null(hit)) {
    .render_cache$.hits <- .render_cache$.hits + 1L
  }
  hit
}

.render_cache_put <- function(key, value) {
  .lru_put(.render_cache, key, value, .render_cache_cap())
  .render_cache$.misses <- .render_cache$.misses + 1L
  invisible()
}

# Materialise the scene's tree, memoised on its content id (device-independent).
# Materialising stamps every subtree with a fresh `nid`, and scenes derived by
# `vl_edit_node()` share the `nid`s of the subtrees they leave unchanged, so the
# memo is what keeps a repeat render of the original scene on the same `nid`s
# (and its repaint boundaries in the sub-raster cache). Each entry is a weak
# reference keyed on the scene's build tree: it lives as long as some scene
# holding that tree does, and holds none of them alive, so
# `vl_clear_render_cache()` keeps it.
.materialize_cached <- function(scene, cid) {
  if (!is.null(scene@root)) {
    return(scene@root)
  }
  build <- scene@bstate$build
  if (is.null(cid) || is.null(build)) {
    return(.materialize(scene))
  }
  k <- as.character(cid)
  hit <- .lru_get(.mtl_cache, k)
  if (!is.null(hit)) {
    root <- rlang::wref_value(hit)
    if (!is.null(root)) {
      return(root)
    }
  }
  root <- .materialize(scene)
  .mtl_put(k, rlang::new_weakref(build, root))
  root
}

# Store a materialised tree, bounded at twice the render cache's size. Entries
# whose scenes are gone are dropped first; only then is the least recently
# used live entry evicted, so the trees of scenes still in use (and the
# repaint boundaries `vl_edit_node()` shares with them) outlast a burst of other
# renders rather than being cleared all at once.
.mtl_put <- function(k, ref) {
  cap <- .render_cache_cap() * 2L
  if (length(setdiff(.mtl_cache$.order, k)) >= cap) {
    .mtl_prune()
  }
  .lru_put(.mtl_cache, k, ref, cap)
}

# Drop the materialised trees whose scenes have been garbage collected.
.mtl_prune <- function() {
  ord <- .mtl_cache$.order
  dead <- ord[vapply(
    ord,
    function(k) is.null(rlang::wref_key(.mtl_cache[[k]])),
    logical(1)
  )]
  if (length(dead)) {
    rm(list = dead, envir = .mtl_cache)
    .mtl_cache$.order <- setdiff(ord, dead)
  }
  invisible()
}

# Empty the compiled-scene memo and reset its counters/LRU order, plus the Rust
# repaint-boundary sub-raster cache and the colour memo. The materialised trees
# stay (see `.materialize_cached()`), less those whose scenes are gone.
.render_cache_reset <- function() {
  rm(list = ls(.render_cache, all.names = TRUE), envir = .render_cache)
  .mtl_prune()
  .render_cache$.order <- character(0)
  .render_cache$.hits <- 0L
  .render_cache$.misses <- 0L
  rs_clear_subraster_cache()
  .col_cache_reset()
  invisible()
}

#' Clear the render cache
#'
#' vellum memoises compiled scenes keyed on an object-identity token so repeat
#' renders of an unchanged scene (multi-format export, a `vl_display()` resize back
#' to a prior size, or animation replaying a fixed set of frames) are cheap. The
#' cache is transparent — a cached render is byte-identical to an uncached one —
#' and bounded (`options(vellum.cache_size=)`, default 8), so you rarely need
#' this; it is provided to reclaim memory or to force a cold render in
#' benchmarks. It also empties the memo of parsed colours. A scene and the
#' scenes [vl_edit_node()] derived from it still share their unchanged subtrees
#' after a clear, so their repaint boundaries (`vl_viewport(cache = TRUE)`) are
#' drawn once and reused again. Disable caching entirely with
#' `options(vellum.cache = FALSE)`; [vellum-options] lists this and vellum's
#' other options.
#'
#' @return `NULL`, invisibly.
#' @examples
#' vl_clear_render_cache()
#' @export
vl_clear_render_cache <- function() {
  .render_cache_reset()
  invisible(NULL)
}

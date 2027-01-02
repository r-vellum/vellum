#' @keywords internal
"_PACKAGE"

#' @importFrom vctrs vec_arith vec_arith.numeric vec_ptype_abbr
NULL

#' Options that change how vellum renders
#'
#' vellum reads these with [getOption()] when it renders, so set them with
#' [options()] before the render they should change. [vl_render_all()] passes them on to its worker sessions, and an
#' animation's frames, rasterised on other threads, draw with them too.
#'
#' * `vellum.simplify` (default `0.1`): the tolerance, in device pixels, to
#'   which dense polylines and polygons are simplified before they are drawn.
#'   The default is well below one pixel, so a dropped vertex cannot change
#'   what is rasterised; `0` turns simplification off. Any value other than a
#'   single non-negative number is an error.
#' * `vellum.glyph_bitmap` (default `"auto"`): how raster output draws text.
#'   `"off"` fills every glyph outline exactly; `"on"` draws glyphs from a
#'   cache of small bitmaps, which is faster for dense text; `"auto"` does so
#'   once a render draws at least 2,000 glyphs. Large, rotated or masked text
#'   is always filled exactly. Vector output is not affected.
#' * `vellum.warn_on_degrade` (default `TRUE`): warn, once per render, when a
#'   backend cannot draw everything the scene asks for (a PDF that drops a
#'   mask, say). `FALSE` silences those warnings.
#' * `vellum.cache` (default `TRUE`): memoise compiled scenes, so a repeat
#'   render of an unchanged scene is cheap. A cached render is byte-identical
#'   to an uncached one; `FALSE` compiles every render afresh. See
#'   [vl_clear_render_cache()].
#' * `vellum.cache_size` (default `8`): how many compiled scenes the render
#'   cache keeps, least recently used first out. A value that is not a
#'   positive whole number means 8.
#' * `vellum.threads` (default unset): the number of threads that rasterise
#'   an animation's frames, capped at the machine's cores. Unset, it follows
#'   [vl_render_all()]'s rule: 2 under `R CMD check`, else `options(mc.cores)`,
#'   else the physical cores. See [vl_render_animation()].
#' * `vellum.math_font` (default unset): the font [vl_tex()] sets formulas in,
#'   a family name known to \pkg{systemfonts} or a path to a font file with a
#'   `MATH` table. Unset, it is the bundled STIX Two Math.
#'
#' @name vellum-options
#' @seealso [vl_render()], [vl_clear_render_cache()]
#' @examples
#' s <- vl_scene(2, 1) |> vl_draw(vl_text_grob("exact glyph outlines"))
#' old <- options(vellum.glyph_bitmap = "off")
#' png <- vl_scene_png(s)
#' options(old)
NULL

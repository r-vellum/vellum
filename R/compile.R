#' @include grob-class.R scene-build.R
NULL

# Compile an immutable scene onto a fresh backend `Scene`, memoised on the
# scene's object-identity token. A single render costs one O(1) key lookup + one
# compile; a repeat of the same content at the same device size reuses the
# compiled Scene (and, via the Scene's own lazy pixmap memo, its rasterisation).
# The scene's content-identity token, or NULL if it is not cacheable. Requires
# the "exactly one of bstate/root" invariant to hold — a scene with both set (or
# neither) has been mutated outside the builder API (a raw `set_props(root=)`), so
# it is untrustworthy: NULL, render it fresh rather than risk a stale hit.
.scene_cid <- function(scene) {
  if (!is.null(scene@bstate) && is.null(scene@root)) {
    scene@bstate$cid
  } else if (is.null(scene@bstate) && !is.null(scene@root)) {
    scene@cid
  } else {
    NULL
  }
}

# Resolve `options(vellum.simplify)` to a tolerance in device px.
.simplify_tol <- function() {
  v <- getOption("vellum.simplify", 0.1)
  if (is.null(v) || length(v) != 1L || is.na(v) || !is.numeric(v) || v < 0) {
    cli::cli_abort(
      '{.code options(vellum.simplify)} must be a single non-negative number (device px); 0 disables.'
    )
  }
  as.numeric(v)
}

# Map `options(vellum.glyph_bitmap)` to the Rust mode code (0 off / 1 auto / 2 on).
.glyph_bitmap_code <- function() {
  switch(
    as.character(getOption("vellum.glyph_bitmap", "auto")),
    off = 0L,
    on = 2L,
    auto = 1L,
    1L
  )
}

# The options that change what a render draws, read once per render. They
# travel with the compiled `Scene` (`set_render_opts`), not as global state on
# the Rust side, so animation frames rasterised on worker threads draw with
# them too, and they are part of the render-cache key.
#  * `simplify`: path simplification tolerance (device px). Sub-pixel by
#    default, so it can only drop vertices that could not have changed a
#    pixel; 0 disables it.
#  * `glyph_bitmap`: the glyph-bitmap mode code (see `.glyph_bitmap_code()`).
.render_opts <- function() {
  list(simplify = .simplify_tol(), glyph_bitmap = .glyph_bitmap_code())
}

# A fresh backend `Scene` carrying the render options in effect.
.new_backend <- function(w_in, h_in, dpi, bg, opts = .render_opts()) {
  s <- Scene$new(w_in, h_in, dpi, bg)
  s$set_render_opts(opts$simplify, opts$glyph_bitmap, "")
  s
}

# `cvd` is a validated simulation name (see `.check_cvd()`), or "none". It is set
# on the backend for every call, cache hit or not: the simulation is applied
# to the finished raster and is not part of the cache key.
.scene_to_backend <- function(scene, debug = FALSE, cvd = "none") {
  opts <- .render_opts()
  s <- .scene_backend(scene, debug, opts)
  s$set_render_opts(
    opts$simplify,
    opts$glyph_bitmap,
    if (identical(cvd, "none")) "" else cvd
  )
  s
}

.scene_backend <- function(scene, debug, opts) {
  cid <- .scene_cid(scene)
  # Bypass for debug overlays, when disabled, or when the scene carries no id
  # (foreign-built / raw `set_props`) — compute fresh rather than risk a stale
  # hit. Absent id => never cached (fail-safe), so it can only under-hit.
  if (debug || is.null(cid) || !isTRUE(getOption("vellum.cache", TRUE))) {
    return(.compile_backend(scene, debug = debug, cid = NULL, opts = opts))
  }
  key <- .render_key(cid, scene, opts)
  hit <- .render_cache_get(key)
  if (!is.null(hit)) {
    return(hit)
  }
  s <- .compile_backend(scene, cid = cid, opts = opts)
  .render_cache_put(key, s)
  s
}

.compile_backend <- function(
  scene,
  debug = FALSE,
  cid = NULL,
  opts = .render_opts()
) {
  s <- .new_backend(
    .to_inches(scene@width),
    .to_inches(scene@height, "height"),
    scene@dpi,
    .rs_col(scene@bg) %||% c(255L, 255L, 255L, 0L),
    opts
  )
  # Scene-level accessibility (name/description), emitted by the SVG/PDF
  # backends, and an explicit SVG id prefix if the scene carries one (otherwise
  # the SVG backend derives the prefix from the document's content).
  if (
    !is.null(scene@title) || !is.null(scene@desc) || !is.null(scene@a11y_prefix)
  ) {
    s$set_a11y(
      scene@title %||% "",
      scene@desc %||% "",
      scene@a11y_prefix %||% ""
    )
  }
  # Compile the root as a gtree so the root viewport's gp / scales / clip / layout
  # / mask all apply (it is pushed like any viewport), not just its layout.
  root <- .materialize_cached(scene, cid)
  if (debug) {
    # Capture the id<->name map for each pushed viewport (via `.push_vp`), then
    # draw the layout-debug overlay on top of the compiled content.
    reg <- new.env(parent = emptyenv())
    reg$items <- list()
    old <- .debug_state$reg
    .set_debug_reg(reg)
    on.exit(.set_debug_reg(old), add = TRUE)
    compile(root, s)
    .debug_state$reg <- old
    .draw_debug_overlay(s, reg$items)
  } else {
    compile(root, s)
  }
  s
}

# --- compile (tree -> imperative Scene calls) -------------------------------

compile <- S7::new_generic("compile", "node", function(node, scene) {
  S7::S7_dispatch()
})

S7::method(compile, grob_rect) <- function(node, scene) {
  .with_vp(node, scene, {
    n <- .batch_n(node)
    ex <- .coord(node@x, "npc", n)
    ey <- .coord(node@y, "npc", n)
    ew <- .coord(node@width, "npc", n)
    eh <- .coord(node@height, "npc", n)
    g <- .gp4(node@gp, scene)
    sk <- .encode_sketch(node@sketch)
    # One batched call (one shared gpar) instead of a per-element FFI loop.
    scene$rects(
      ex$value,
      ey$value,
      ew$value,
      eh$value,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      ew$code,
      ew$offset,
      eh$code,
      eh$offset,
      g$fill,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      sk$roughness,
      sk$bowing,
      sk$fill_style,
      sk$fill_weight,
      sk$hachure_angle,
      sk$hachure_gap,
      sk$curve_tightness,
      sk$disable_multi,
      sk$preserve,
      sk$seed,
      .elem_style_enc(node, n),
      .keys_vec(node, n)
    )
  })
}

S7::method(compile, grob_roundrect) <- function(node, scene) {
  .with_vp(node, scene, {
    n <- .batch_n(node)
    ex <- .coord(node@x, "npc", n)
    ey <- .coord(node@y, "npc", n)
    ew <- .coord(node@width, "npc", n)
    eh <- .coord(node@height, "npc", n)
    er <- .coord(node@r, "npc", n)
    g <- .gp4(node@gp, scene)
    sk <- .encode_sketch(node@sketch)
    # `.keys_vec()` is empty when the grob has no key at all; the loop below
    # indexes it per element, so widen it to n empty strings.
    kv <- .keys_vec(node, n)
    if (!length(kv)) {
      kv <- rep("", n)
    }
    # Rounded rects are typically few (keys/labels); one FFI call each, sharing
    # one gpar unless the grob carries a per-element style.
    es <- .elem_style_enc(node, n)
    for (i in seq_len(n)) {
      if (!is.null(es)) {
        g <- .gp4(.elem_gp_at(node, i), scene)
      }
      scene$roundrect(
        ex$value[i],
        ey$value[i],
        ew$value[i],
        eh$value[i],
        er$value[i],
        ex$code[i],
        ex$offset[i],
        ey$code[i],
        ey$offset[i],
        ew$code[i],
        ew$offset[i],
        eh$code[i],
        eh$offset[i],
        er$code[i],
        er$offset[i],
        g$fill,
        g$col,
        g$lwd,
        g$alpha,
        g$stroke,
        sk$roughness,
        sk$bowing,
        sk$fill_style,
        sk$fill_weight,
        sk$hachure_angle,
        sk$hachure_gap,
        sk$curve_tightness,
        sk$disable_multi,
        sk$preserve,
        sk$seed,
        kv[i]
      )
    }
  })
}

S7::method(compile, grob_lines) <- function(node, scene) {
  .with_vp(node, scene, {
    ex <- .coord(node@x)
    ey <- .coord(node@y)
    g <- .gp4(node@gp, scene)
    a <- .encode_arrow(node@arrow)
    sc <- .encode_cap(node@start_cap)
    ec <- .encode_cap(node@end_cap)
    of <- .encode_cap(node@offset)
    sk <- .encode_sketch(node@sketch)
    scene$lines(
      ex$value,
      ey$value,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      sc$value,
      ec$value,
      sc$code,
      ec$code,
      of$value,
      of$code,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      a$angle,
      a$len,
      a$ends,
      a$closed,
      sk$roughness,
      sk$bowing,
      sk$fill_style,
      sk$fill_weight,
      sk$hachure_angle,
      sk$hachure_gap,
      sk$curve_tightness,
      sk$disable_multi,
      sk$preserve,
      sk$seed,
      # Per-vertex width multipliers, or numeric(0) -- the "no profile" sentinel
      # that keeps an ordinary polyline byte-for-byte unchanged.
      as.numeric(node@lwd_profile %||% numeric(0)),
      .key1(node)
    )
  })
}

S7::method(compile, grob_polygon) <- function(node, scene) {
  .with_vp(node, scene, {
    ex <- .coord(node@x)
    ey <- .coord(node@y)
    g <- .gp4(node@gp, scene)
    sk <- .encode_sketch(node@sketch)
    scene$polygon(
      ex$value,
      ey$value,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      g$fill,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      sk$roughness,
      sk$bowing,
      sk$fill_style,
      sk$fill_weight,
      sk$hachure_angle,
      sk$hachure_gap,
      sk$curve_tightness,
      sk$disable_multi,
      sk$preserve,
      sk$seed,
      .key1(node)
    )
  })
}

# circles and points compile identically (a batched circle draw); they differ
# only in where the radius comes from and its default unit (npc vs mm).
.compile_circles <- function(node, scene, radius, rdefault, sketch = NULL) {
  .with_vp(node, scene, {
    n <- .batch_n(node)
    ex <- .coord(node@x, "npc", n)
    ey <- .coord(node@y, "npc", n)
    er <- .coord(radius, rdefault, n)
    g <- .gp4(node@gp, scene)
    sk <- .encode_sketch(sketch)
    scene$circles(
      ex$value,
      ey$value,
      er$value,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      er$code,
      er$offset,
      g$fill,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      sk$roughness,
      sk$bowing,
      sk$fill_style,
      sk$fill_weight,
      sk$hachure_angle,
      sk$hachure_gap,
      sk$curve_tightness,
      sk$disable_multi,
      sk$preserve,
      sk$seed,
      .elem_style_enc(node, n),
      .keys_vec(node, n)
    )
  })
}

S7::method(compile, grob_circle) <- function(node, scene) {
  .compile_circles(node, scene, node@r, "npc", node@sketch)
}

S7::method(compile, grob_points) <- function(node, scene) {
  codes <- unname(.marker_codes[node@shape])
  if (all(codes == 0L)) {
    # All circles: the batched circle path (radius carries marker size, sprite
    # fast-path for dense clouds).
    .compile_circles(node, scene, node@size, "mm", node@sketch)
  } else {
    .with_vp(node, scene, {
      n <- .batch_n(node)
      ex <- .coord(node@x, "npc", n)
      ey <- .coord(node@y, "npc", n)
      es <- .coord(node@size, "mm", n)
      g <- .gp4(node@gp, scene)
      sk <- .encode_sketch(node@sketch)
      scene$markers(
        ex$value,
        ey$value,
        es$value,
        ex$code,
        ex$offset,
        ey$code,
        ey$offset,
        es$code,
        es$offset,
        vctrs::vec_recycle(as.integer(codes), n),
        g$fill,
        g$col,
        g$lwd,
        g$alpha,
        g$stroke,
        sk$roughness,
        sk$bowing,
        sk$fill_style,
        sk$fill_weight,
        sk$hachure_angle,
        sk$hachure_gap,
        sk$curve_tightness,
        sk$disable_multi,
        sk$preserve,
        sk$seed,
        .elem_style_enc(node, n),
        .keys_vec(node, n)
      )
    })
  }
}

# The gpar of a hexagon or sector batch: without a fill of its own, shared or
# per element, it fills nothing rather than inherit one. The fill is a
# transparent colour rather than none, so the SVG keeps a fill a pointer can
# land on.
.gp_fill_none <- function(node) {
  gp <- node@gp
  if (is.null(gp@fill) && is.null(node@efill)) {
    gp@fill <- "transparent"
  }
  gp
}

# Element `i`'s gpar for a grob drawn one element per backend call
# (roundrects): the shared `gp` with the element's own style set over it.
.elem_gp_at <- function(node, i) {
  gp <- node@gp
  for (f in .elem_fields) {
    v <- S7::prop(node, paste0("e", f))
    if (is.null(v)) {
      next
    }
    v <- v[[(i - 1L) %% length(v) + 1L]]
    if (identical(f, "lwd") && is.na(v)) {
      v <- 0
    }
    if (!(identical(f, "alpha") && is.na(v))) {
      S7::prop(gp, f) <- v
    }
  }
  gp
}

S7::method(compile, grob_hexagon) <- function(node, scene) {
  .with_vp(node, scene, {
    n <- .batch_n(node)
    ex <- .coord(node@x, "npc", n)
    ey <- .coord(node@y, "npc", n)
    es <- .coord(node@size, "mm", n)
    # Non-regular geometry: per-axis full width/height (override `size`). Empty
    # streams signal the regular size-driven path to the Rust side.
    if (!is.null(node@width)) {
      ew <- .coord(node@width, "native", n)
      eh <- .coord(node@height, "native", n)
    } else {
      ew <- list(value = numeric(0), code = integer(0), offset = numeric(0))
      eh <- list(value = numeric(0), code = integer(0), offset = numeric(0))
    }
    g <- .gp4(.gp_fill_none(node), scene)
    scene$hexagons(
      ex$value,
      ey$value,
      es$value,
      ew$value,
      eh$value,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      es$code,
      es$offset,
      ew$code,
      ew$offset,
      eh$code,
      eh$offset,
      identical(node@orientation, "flat"),
      g$fill,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      .elem_style_enc(node, n),
      .keys_vec(node, n)
    )
  })
}

S7::method(compile, grob_sector) <- function(node, scene) {
  .with_vp(node, scene, {
    n <- .batch_n(node)
    ex <- .coord(node@x, "npc", n)
    ey <- .coord(node@y, "npc", n)
    er0 <- .coord(node@r0, "native", n)
    er1 <- .coord(node@r1, "native", n)
    th0 <- vctrs::vec_recycle(as.numeric(node@theta0), n)
    th1 <- vctrs::vec_recycle(as.numeric(node@theta1), n)
    g <- .gp4(.gp_fill_none(node), scene)
    a <- .encode_arrow(node@arrow)
    sk <- .encode_sketch(node@sketch)
    scene$sectors(
      ex$value,
      ey$value,
      er0$value,
      er1$value,
      th0,
      th1,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      er0$code,
      er0$offset,
      er1$code,
      er1$offset,
      g$fill,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      a$angle,
      a$len,
      a$ends,
      a$closed,
      sk$roughness,
      sk$bowing,
      sk$fill_style,
      sk$fill_weight,
      sk$hachure_angle,
      sk$hachure_gap,
      sk$curve_tightness,
      sk$disable_multi,
      sk$preserve,
      sk$seed,
      .elem_style_enc(node, n),
      .keys_vec(node, n)
    )
  })
}

S7::method(compile, grob_loop) <- function(node, scene) {
  .with_vp(node, scene, {
    n <- .batch_n(node)
    ex <- .coord(node@x, "npc", n)
    ey <- .coord(node@y, "npc", n)
    es <- .coord(node@size, "mm", n)
    ef <- .coord(node@foot, "mm", n)
    ang <- vctrs::vec_recycle(as.numeric(node@angle), n)
    wid <- vctrs::vec_recycle(as.numeric(node@width), n)
    g <- .gp4(node@gp, scene)
    a <- .encode_arrow(node@arrow)
    scene$add_loop(
      ex$value,
      ey$value,
      es$value,
      ef$value,
      ang,
      wid,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      es$code,
      es$offset,
      ef$code,
      ef$offset,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      a$angle,
      a$len,
      a$ends,
      a$closed,
      .elem_style_enc(node, n),
      .keys_vec(node, n)
    )
  })
}

S7::method(compile, grob_segments) <- function(node, scene) {
  .with_vp(node, scene, {
    n <- .batch_n(node)
    e0x <- .coord(node@x0, "native", n)
    e0y <- .coord(node@y0, "native", n)
    e1x <- .coord(node@x1, "native", n)
    e1y <- .coord(node@y1, "native", n)
    g <- .gp4(node@gp, scene)
    a <- .encode_arrow(node@arrow)
    sc <- .encode_cap(node@start_cap)
    ec <- .encode_cap(node@end_cap)
    of <- .encode_cap(node@offset)
    sk <- .encode_sketch(node@sketch)
    scene$segments(
      e0x$value,
      e0y$value,
      e1x$value,
      e1y$value,
      e0x$code,
      e0x$offset,
      e0y$code,
      e0y$offset,
      e1x$code,
      e1x$offset,
      e1y$code,
      e1y$offset,
      sc$value,
      ec$value,
      sc$code,
      ec$code,
      of$value,
      of$code,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      a$angle,
      a$len,
      a$ends,
      a$closed,
      sk$roughness,
      sk$bowing,
      sk$fill_style,
      sk$fill_weight,
      sk$hachure_angle,
      sk$hachure_gap,
      sk$curve_tightness,
      sk$disable_multi,
      sk$preserve,
      sk$seed,
      .elem_style_enc(node, n),
      .keys_vec(node, n)
    )
  })
}

S7::method(compile, grob_path) <- function(node, scene) {
  .with_vp(node, scene, {
    n <- vctrs::vec_size_common(node@x, node@y)
    ex <- .coord(node@x, "native", n)
    ey <- .coord(node@y, "native", n)
    g <- .gp4(node@gp, scene)
    sk <- .encode_sketch(node@sketch)
    scene$path(
      ex$value,
      ey$value,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      as.integer(node@nper),
      identical(node@rule, "evenodd"),
      g$fill,
      g$col,
      g$lwd,
      g$alpha,
      g$stroke,
      sk$roughness,
      sk$bowing,
      sk$fill_style,
      sk$fill_weight,
      sk$hachure_angle,
      sk$hachure_gap,
      sk$curve_tightness,
      sk$disable_multi,
      sk$preserve,
      sk$seed,
      .key1(node)
    )
  })
}

S7::method(compile, grob_raster) <- function(node, scene) {
  .with_vp(node, scene, {
    ex <- .coord(node@x, "npc", 1)
    ey <- .coord(node@y, "npc", 1)
    ew <- .coord(node@width, "npc", 1)
    eh <- .coord(node@height, "npc", 1)
    scene$image(
      node@rgba,
      node@iw,
      node@ih,
      ex$value,
      ey$value,
      ew$value,
      eh$value,
      ex$code,
      ex$offset,
      ey$code,
      ey$offset,
      ew$code,
      ew$offset,
      eh$code,
      eh$offset,
      isTRUE(node@interpolate),
      .key1(node)
    )
  })
}

S7::method(compile, grob_text) <- function(node, scene) {
  .with_vp(node, scene, {
    hv <- .just_to_hv(node@just)
    n <- .batch_n(node)
    if (n == 0L) {
      return(invisible())
    }
    st <- .text_style(node, n)
    keys <- .keys_or_null(node, n)
    # Rich labels take the multi-run path: a single `vellum_label` (composed
    # once, drawn at every position) or a list of them (one per datum). Their
    # colour is baked into each glyph, so labels of different styles are drawn
    # in runs of consecutive equal style, which keeps the paint order.
    if (.is_rich_label(node@label)) {
      x <- vctrs::vec_recycle(node@x, n)
      y <- vctrs::vec_recycle(node@y, n)
      rot <- vctrs::vec_recycle(node@rot, n)
      lab <- node@label
      for (i in .style_runs(st, n)) {
        one <- function(v) if (length(v) > 1L) v[i[1L]] else v
        size <- one(st$fontsize)
        # A missing size or colour draws nothing, as in the plain path.
        if (is.na(size) || (!is.null(st$col) && is.na(st$col[i[1L]]))) {
          next
        }
        .draw_richtext_batch(
          scene,
          if (S7::S7_inherits(lab, vellum_label)) lab else lab[i],
          x[i],
          y[i],
          hv[1],
          hv[2],
          rot[i],
          one(st$family),
          one(st$face),
          size,
          if (is.null(st$col)) node@gp@col else st$col[i[1L]],
          .text_alpha(node@gp@alpha, st$alpha, i[1L]),
          .gp_halo(node@gp),
          .gp_features(node@gp),
          keys = keys[i],
          lineheight = .gp_lineheight(node@gp)
        )
      }
      return(invisible())
    }
    labels <- .text_labels(node@label) # seam: rich labels -> strings (plain = identity)
    lab <- vctrs::vec_recycle(labels, n)
    x <- vctrs::vec_recycle(node@x, n)
    y <- vctrs::vec_recycle(node@y, n)
    rot <- vctrs::vec_recycle(node@rot, n)
    # One shaping pass per font for all labels (repeats shaped once); see
    # .draw_text_batch. `col` is passed through as-is (NULL = inherit the
    # viewport's gp$col, like every other primitive; the root default is
    # black, so plain text stays black).
    .draw_text_batch(
      scene,
      lab,
      x,
      y,
      hv[1],
      hv[2],
      rot,
      st$family,
      st$face,
      st$fontsize,
      node@gp@col,
      node@gp@alpha,
      .gp_halo(node@gp),
      .gp_features(node@gp),
      .text_wrap(node),
      keys = keys,
      lineheight = .gp_lineheight(node@gp),
      ecol = st$col,
      ealpha = st$alpha
    )
  })
}

# A text grob's font and per-label style, each recycled to its `n` labels or
# one shared value: `family`, `face` (with the gp's weight) and `fontsize`
# (scaled by the gp's `cex`), and the per-label `col` and `alpha`, NULL when
# the labels share the gp's.
.text_style <- function(node, n) {
  gp <- node@gp
  per <- function(v) if (is.null(v)) NULL else rep_len(v, n)
  family <- per(node@efontfamily) %||% (gp@fontfamily %||% "")
  family[is.na(family)] <- ""
  face <- if (is.null(node@efontface)) {
    .gp_face(gp)
  } else {
    f <- rep_len(node@efontface, n)
    if (is.null(gp@fontweight)) f else paste0(f, "@", gp@fontweight)
  }
  size <- if (is.null(node@efontsize)) {
    .gp_fontsize(gp)
  } else {
    rep_len(as.numeric(node@efontsize), n) * (gp@cex %||% 1)
  }
  list(
    family = family,
    face = face,
    fontsize = size,
    col = per(node@ecol),
    alpha = per(node@ealpha)
  )
}

# The runs of consecutive labels that share every style value in `st` (as
# from `.text_style()`), as a list of index vectors in label order.
.style_runs <- function(st, n) {
  vary <- Filter(function(v) length(v) > 1L, st)
  if (!length(vary)) {
    return(list(seq_len(n)))
  }
  key <- do.call(paste, c(lapply(vary, as.character), sep = "\r"))
  r <- cumsum(c(TRUE, key[-1L] != key[-n]))
  unname(split(seq_len(n), r))
}

# Label `i`'s opacity: its own alpha over the shared one, which a missing
# per-label alpha keeps.
.text_alpha <- function(shared, ealpha, i) {
  if (is.null(ealpha) || is.na(ealpha[i])) {
    return(shared)
  }
  ealpha[i] * (shared %||% 1)
}

S7::method(compile, grob_textpath) <- function(node, scene) {
  .with_vp(node, scene, {
    hv <- .just_to_hv(node@just)
    n <- vctrs::vec_size_common(node@x, node@y)
    if (n < 2L) {
      return(invisible()) # a baseline needs at least one segment
    }
    .draw_text_path(
      scene,
      node@label,
      vctrs::vec_recycle(node@x, n),
      vctrs::vec_recycle(node@y, n),
      hv[1],
      hv[2],
      node@offset,
      node@gp@fontfamily %||% "",
      .gp_face(node@gp),
      .gp_fontsize(node@gp),
      node@gp@col,
      node@gp@alpha,
      .gp_halo(node@gp),
      .gp_features(node@gp),
      key = .key1(node)
    )
  })
}

# The width-constraint spec for a text grob, or NULL when it has none (which is
# the path every ordinary label takes). Millimetres become points, the unit
# shaping works in.
.text_wrap <- function(node) {
  if (is.na(node@width)) {
    return(NULL)
  }
  list(
    width = node@width / 25.4 * 72,
    height = if (is.na(node@height)) NULL else node@height / 25.4 * 72,
    align = node@align,
    fit = if (is.na(node@fit)) NULL else node@fit
  )
}

S7::method(compile, gtree) <- function(node, scene) {
  # The cleanup (end the sub-raster, end the panel, pop the viewport) runs from
  # `on.exit()` in reverse order of setup, so the scene's viewport stack stays
  # balanced when a child errors, as `.with_vp()` does for a leaf.
  # Every scene is discarded on error, so this is hardening.
  .push_vp(scene, node@vp)
  on.exit(scene$pop_viewport(1L), add = TRUE, after = FALSE)
  # A named viewport becomes an addressable `<g data-vellum-panel>` in the SVG
  # (a host targets it for pan/zoom); costs nothing on other backends or when
  # unnamed. Bracket the whole subtree, outside any mask/opacity group.
  panel <- .panel_name(node@vp)
  if (!is.null(panel)) {
    scene$begin_panel(panel, isTRUE(node@vp@pannable))
    on.exit(scene$end_panel(), add = TRUE, after = FALSE)
  }
  mask <- if (!is.null(node@vp)) node@vp@mask else NULL
  alpha <- if (!is.null(node@vp)) node@vp@alpha else NULL
  blend <- if (!is.null(node@vp)) node@vp@blend else NULL
  blend_code <- if (is.null(blend)) 0L else .blend_codes[[blend]]
  # Repaint boundary: bracket the subtree so the raster backend can cache
  # its sub-raster, keyed on the subtree `nid`. Requires a normal blend (a blend
  # composites against the live backdrop, which a captured transparent layer
  # lacks), no blend inside it that reaches that backdrop either (see
  # `.blend_reaches_out()`), and a known nid (a cacheable scene). Ignored by
  # SVG/PDF (they render the subtree as vector). The bracket is outermost, so it
  # captures whatever the subtree draws, including its own mask/opacity group
  # compositing below.
  cached <- !is.null(node@vp) &&
    isTRUE(node@vp@cache) &&
    blend_code == 0L &&
    !is.null(node@nid) &&
    !.blend_reaches_out(node@children)
  if (cached) {
    scene$subraster_start(node@nid)
    on.exit(scene$subraster_end(), add = TRUE, after = FALSE)
  }
  # A group (isolated layer) is needed for a mask, a sub-1 group opacity, and/or a
  # non-normal blend mode.
  # Blur / drop shadow are group effects: they act on the composited layer, so
  # overlapping shapes inside the viewport blur (or cast one shadow) together.
  # Points -> device px, like every other absolute length.
  fx_scale <- scene$dpi() / 72
  blur_px <- if (is.null(node@vp)) 0 else (node@vp@blur %||% 0) * fx_scale
  shadow_v <- if (is.null(node@vp)) {
    numeric(0)
  } else {
    .encode_shadow(node@vp@shadow, fx_scale)
  }
  has_fx <- blur_px > 0 || length(shadow_v) > 0
  if (
    !is.null(mask) ||
      (!is.null(alpha) && alpha < 1) ||
      blend_code != 0L ||
      has_fx
  ) {
    idx <- if (is.null(mask)) -1L else .compile_mask(mask, scene)
    # mask + opacity + blend installed up front; content drawn into an isolated layer
    scene$group_start(idx, alpha %||% 1, blend_code, blur_px, shadow_v)
    on.exit(scene$group_end(), add = TRUE, after = FALSE)
  }
  for (child in node@children) {
    compile(child, scene)
  }
  invisible()
}

# Draw a viewport's mask into the scene's mask layer and return its index for
# `group_start()`. The mask layer is closed, and the debug capture's in-mask
# count restored, from `on.exit()`, so both also happen on error.
.compile_mask <- function(mask, scene) {
  m <- .normalize_mask(mask)
  idx <- scene$mask_begin(m$code) # route mask grobs into the mask
  on.exit(scene$mask_end(), add = TRUE, after = FALSE)
  # Debug capture: viewports pushed while drawing a mask are flagged, since a
  # mask emits no `data-vellum-panel` group (see `scene_model()`).
  reg <- .debug_state$reg
  if (!is.null(reg)) {
    reg$in_mask <- (reg$in_mask %||% 0L) + 1L
    on.exit(
      {
        reg$in_mask <- reg$in_mask - 1L
      },
      add = TRUE,
      after = FALSE
    )
  }
  for (g in m$grobs) {
    compile(g, scene)
  }
  idx
}

# Whether a non-normal blend among `children` composites against the backdrop
# below their parent: a blend viewport reached through viewports that open no
# group of their own. A mask, a sub-1 opacity, a blend or a blur/shadow puts
# what it holds in an isolated layer, so a blend inside one of those blends
# against that layer and is not looked into. A cached viewport's sub-raster is
# such a layer too, so it must not cache a subtree with a blend that reaches out
# (it would blend against transparency in PNG while SVG and PDF blend against
# the page). A leaf's own blend viewport counts too, since it composites
# as a one-child group.
.blend_reaches_out <- function(children) {
  for (ch in children) {
    if (!S7::S7_inherits(ch, gtree)) {
      lvp <- if (S7::S7_inherits(ch, grob)) ch@vp else NULL
      if (
        !is.null(lvp) && !is.null(lvp@blend) && .blend_codes[[lvp@blend]] != 0L
      ) {
        return(TRUE)
      }
      next
    }
    vp <- ch@vp
    if (!is.null(vp)) {
      if (!is.null(vp@blend) && .blend_codes[[vp@blend]] != 0L) {
        return(TRUE)
      }
      if (
        !is.null(vp@mask) ||
          (!is.null(vp@alpha) && vp@alpha < 1) ||
          (vp@blur %||% 0) > 0 ||
          !is.null(vp@shadow)
      ) {
        next
      }
    }
    if (.blend_reaches_out(ch@children)) {
      return(TRUE)
    }
  }
  FALSE
}

# The panel name of a viewport for `data-vellum-panel` emission: its non-empty
# `name`, else NULL (no panel group). NULL vp / unnamed vp -> NULL (no-op). The
# reserved auto-name "root" (the scene's implicit top viewport) is excluded, so a
# plain scene emits no panel group and stays byte-for-byte unchanged; only
# explicitly named viewports (e.g. a grammar's "panel-1-1") become panels.
.panel_name <- function(vp) {
  if (is.null(vp)) {
    return(NULL)
  }
  nm <- vp@name
  if (is.null(nm) || length(nm) == 0L || is.na(nm[[1]]) || !nzchar(nm[[1]])) {
    return(NULL)
  }
  nm <- as.character(nm[[1]])
  if (identical(nm, "root")) {
    return(NULL)
  }
  nm
}

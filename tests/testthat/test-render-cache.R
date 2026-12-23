# Object-identity render cache. A compiled backend Scene is
# memoised on a per-content-version identity token (`.new_scene_id`), so a repeat
# render of an unchanged scene at the same device size reuses the compiled Scene
# (and, via the Scene's lazy pixmap memo, its rasterisation). The cache is
# transparent: a hit is byte-identical to a miss. These tests instrument the
# hit/miss counters and the `.materialize` walk counter directly (the house
# pattern; see the shape-cache tests) rather than timing.

reset_cache <- function() {
  vl_clear_render_cache()
  .mtl_count$n <- 0L
}
hits <- function() .render_cache$.hits
misses <- function() .render_cache$.misses

demo_scene <- function(w = 2, h = 1, dpi = 100, col = "red") {
  vl_scene(w, h, dpi = dpi, bg = "white") |>
    vl_draw(vl_circle_grob(
      x = 0.5,
      y = 0.5,
      r = 0.3,
      gp = vl_gpar(fill = col, col = NA),
      name = "dot"
    ))
}

test_that("a cached render is byte-identical to an uncached one", {
  reset_cache()
  s <- demo_scene()
  cold <- vl_scene_raster(s) # miss, stores + fills the pixmap memo
  warm <- vl_scene_raster(s) # hit
  expect_identical(cold, warm)
  uncached <- withr::with_options(
    list(vellum.cache = FALSE),
    vl_scene_raster(s)
  )
  expect_identical(cold, uncached)
})

test_that("rendering the same scene twice is one miss then one hit", {
  reset_cache()
  s <- demo_scene()
  vl_scene_raster(s)
  expect_equal(c(misses(), hits()), c(1L, 0L))
  vl_scene_raster(s)
  expect_equal(c(misses(), hits()), c(1L, 1L))
})

test_that("multi-format export of one scene compiles once", {
  reset_cache()
  s <- demo_scene()
  png <- withr::local_tempfile(fileext = ".png")
  svg <- withr::local_tempfile(fileext = ".svg")
  pdf <- withr::local_tempfile(fileext = ".pdf")
  vl_render(s, png) # miss (compile)
  vl_render(s, svg) # hit (reuse compiled Scene, different backend)
  vl_render(s, pdf) # hit
  expect_equal(misses(), 1L)
  expect_equal(hits(), 2L)
})

test_that("editing content produces a new key (miss), not a stale hit", {
  reset_cache()
  s <- demo_scene(col = "red")
  r_red <- vl_scene_raster(s) # miss
  s2 <- vl_edit_node(s, "dot", gp = vl_gpar(fill = "blue", col = NA))
  r_again <- vl_scene_raster(s) # hit: original unchanged
  r_blue <- vl_scene_raster(s2) # miss: edited -> fresh id
  expect_identical(r_red, r_again)
  expect_false(identical(r_red, r_blue))
  expect_equal(r_blue[3, 100, 50], 255L) # blue channel lit at the dot centre (200x100 px)
  expect_equal(misses(), 2L)
  expect_equal(hits(), 1L)
})

test_that("device size participates in the key: resize misses, return-to-size hits", {
  reset_cache()
  s <- demo_scene()
  a <- S7::set_props(s, width = vl_unit(2, "in"), height = vl_unit(1, "in"))
  b <- S7::set_props(s, width = vl_unit(3, "in"), height = vl_unit(1, "in"))
  vl_scene_raster(a) # miss (size A)
  vl_scene_raster(b) # miss (size B)
  vl_scene_raster(a) # hit (back to size A)
  expect_equal(misses(), 2L)
  expect_equal(hits(), 1L)
})

test_that("a device-only set_props preserves the content identity token", {
  s <- demo_scene()
  s2 <- S7::set_props(
    s,
    width = vl_unit(4, "in"),
    height = vl_unit(3, "in"),
    dpi = 150
  )
  expect_identical(s2@bstate$cid, s@bstate$cid) # resize keeps identity
})

test_that("keying does not walk the tree: one render = one materialise, a repeat = none", {
  reset_cache()
  s <- demo_scene()
  vl_scene_raster(s)
  expect_equal(.mtl_count$n, 1L) # exactly one build->gtree walk for the compile
  vl_scene_raster(s) # cache hit
  expect_equal(.mtl_count$n, 1L) # no extra walk => no O(grobs) key hashing
})

test_that("a resize reuses the materialised tree (device-independent memo)", {
  reset_cache()
  s <- demo_scene()
  vl_scene_raster(s) # 1 walk
  vl_scene_raster(S7::set_props(s, width = vl_unit(3, "in"))) # new size: compiled miss, materialise hit
  expect_equal(.mtl_count$n, 1L) # still one walk
})

test_that("options(vellum.cache = FALSE) bypasses the cache", {
  reset_cache()
  s <- demo_scene()
  a <- withr::with_options(list(vellum.cache = FALSE), vl_scene_raster(s))
  b <- withr::with_options(list(vellum.cache = FALSE), vl_scene_raster(s))
  expect_identical(a, b)
  expect_equal(c(misses(), hits()), c(0L, 0L)) # neither stored nor served
})

test_that("debug renders bypass the cache", {
  reset_cache()
  s <- demo_scene()
  f <- withr::local_tempfile(fileext = ".png")
  vl_render(s, f, debug = TRUE)
  expect_equal(c(misses(), hits()), c(0L, 0L))
})

test_that("a scene with no identity token bypasses the cache (fail-safe)", {
  reset_cache()
  base <- demo_scene()
  root <- .materialize(base)
  foreign <- vellum_scene(
    width = vl_unit(2, "in"),
    height = vl_unit(1, "in"),
    dpi = 100,
    bg = "white",
    root = root,
    bstate = NULL # hand-built: no cid stamped
  )
  expect_null(foreign@cid)
  r <- vl_scene_raster(foreign) # renders fine, uncached
  expect_equal(c(misses(), hits()), c(0L, 0L))
  expect_identical(r, vl_scene_raster(base)) # byte-identical to the built original
})

test_that("a carrier-invariant violation (both root and bstate set) fails safe, no stale hit", {
  reset_cache()
  s <- demo_scene(col = "red")
  vl_scene_raster(s) # cache the red scene under its bstate cid
  blue_tree <- .materialize(vl_edit_node(
    s,
    "dot",
    gp = vl_gpar(fill = "blue", col = NA)
  ))
  # Unsupported: graft a new tree onto a still-building scene (both carriers set).
  bad <- S7::set_props(s, root = blue_tree)
  r <- vl_scene_raster(bad)
  expect_equal(r[3, 100, 50], 255L) # blue drawn, NOT the cached red Scene
  expect_equal(hits(), 0L) # the corrupted scene was not served from cache
})

test_that("the LRU cap bounds resident entries", {
  reset_cache()
  withr::with_options(list(vellum.cache_size = 2L), {
    for (i in 1:4) {
      vl_scene_raster(demo_scene(w = 1 + i * 0.1))
    } # 4 distinct sizes
    # order tracks at most `cap` live entries (plus the .order/.hits/.misses fields)
    entries <- setdiff(
      ls(.render_cache, all.names = TRUE),
      c(".order", ".hits", ".misses")
    )
    expect_lte(length(entries), 2L)
    expect_lte(length(.render_cache$.order), 2L)
  })
})

test_that("vl_clear_render_cache empties the cache", {
  reset_cache()
  vl_scene_raster(demo_scene())
  expect_gt(
    length(setdiff(
      ls(.render_cache, all.names = TRUE),
      c(".order", ".hits", ".misses")
    )),
    0L
  )
  vl_clear_render_cache()
  expect_equal(
    length(setdiff(
      ls(.render_cache, all.names = TRUE),
      c(".order", ".hits", ".misses")
    )),
    0L
  )
  expect_equal(c(misses(), hits()), c(0L, 0L))
})

# Repaint boundaries / subtree sub-rasters. A `vl_viewport(cache = TRUE)`
# subtree is rasterised once to a page-sized layer, memoised on a per-subtree
# identity token (`nid`), and composited from cache on later renders when the
# subtree is unchanged (highlight/animation partial redraw). Raster-only; SVG/PDF
# render the subtree inline. `rs_subraster_stats()` is c(hits, misses, resident).

# A scene with two boundaries overlapping in the middle, so the transparency test
# also exercises source-over associativity (capture-then-composite == inline).
two_boundaries <- function(cache, fg = "blue") {
  white_scene(2, 1) |>
    vl_push(vl_viewport(cache = cache, name = "bg")) |>
    vl_draw(vl_circle_grob(
      x = 0.45,
      y = 0.5,
      r = 0.25,
      gp = vl_gpar(fill = "red", col = NA)
    )) |>
    vl_pop() |>
    vl_push(vl_viewport(cache = cache, name = "fg")) |>
    vl_draw(vl_circle_grob(
      x = 0.55,
      y = 0.5,
      r = 0.25,
      gp = vl_gpar(fill = fg, col = NA),
      name = "dot"
    )) |>
    vl_pop()
}

test_that("a cached repaint boundary renders byte-identical to an uncached subtree", {
  vl_clear_render_cache()
  cached <- vl_scene_raster(two_boundaries(TRUE))
  uncached <- vl_scene_raster(two_boundaries(FALSE))
  expect_identical(cached, uncached)
})

# A boundary's subtree is drawn into a transparent 8-bit layer that is then
# composited onto the page, while inline drawing composites each shape onto the
# page directly. The layer stores premultiplied colour rounded to 8 bits, so
# the two paths round differently wherever the layer is partly transparent:
# at anti-aliased edges on an opaque page, and on a translucent page also
# inside shapes, where demultiplying magnifies the difference (up to about four
# steps on a 25% opaque page). Matching exactly would need a higher-precision
# layer. Each shape drawn into the layer and the final composite can round once,
# so a stack of shapes drifts by more than one step: this one (fill, stroke,
# text) reaches two, and the bound leaves one step of headroom.
test_that("a cached boundary on an opaque page matches inline drawing to within a few channel steps at edges", {
  layered <- function(cache) {
    white_scene(2, 1) |>
      vl_draw(vl_rect_grob(
        x = 0.3,
        width = 0.4,
        gp = vl_gpar(fill = "orange", col = NA)
      )) |>
      vl_push(vl_viewport(cache = cache)) |>
      vl_draw(vl_circle_grob(
        r = 0.3,
        gp = vl_gpar(fill = "grey50", col = "black")
      )) |>
      vl_draw(vl_text_grob(
        "Hello",
        gp = vl_gpar(fontsize = 20, col = "darkgreen")
      )) |>
      vl_pop()
  }
  vl_clear_render_cache()
  cached <- vl_scene_raster(layered(TRUE))
  inline <- vl_scene_raster(layered(FALSE))
  diff <- abs(as.integer(cached) - as.integer(inline))
  expect_lte(max(diff), 3L)
  # Only edge pixels differ: the centre of the circle and the open page match.
  expect_identical(cached[, 100, 30], inline[, 100, 30])
  expect_identical(cached[, 5, 5], inline[, 5, 5])
  expect_lt(mean(diff > 0), 0.01)
})

test_that("editing one boundary reuses the other's cached sub-raster", {
  vl_clear_render_cache()
  s <- two_boundaries(TRUE)
  vl_scene_raster(s) # cold: both boundaries miss
  st1 <- rs_subraster_stats()
  expect_equal(st1[1:2], c(0L, 2L)) # 0 hits, 2 misses

  s2 <- vl_edit_node(s, "dot", gp = vl_gpar(fill = "green", col = NA))
  r <- vl_scene_raster(s2) # bg unchanged -> hit; fg edited -> miss
  st2 <- rs_subraster_stats()
  expect_equal(st2[1] - st1[1], 1L) # +1 hit (bg reused)
  expect_equal(st2[2] - st1[2], 1L) # +1 miss (fg re-rendered)
  expect_equal(r[2, 110, 50], 255L) # green foreground drawn at the fg centre
})

test_that("a scene and its edit still share repaint boundaries after the cache is cleared", {
  vl_clear_render_cache()
  s <- two_boundaries(TRUE)
  s2 <- vl_edit_node(s, "dot", gp = vl_gpar(fill = "green", col = NA))
  vl_clear_render_cache()
  vl_scene_raster(s) # both boundaries miss
  st1 <- rs_subraster_stats()
  expect_equal(st1[1:2], c(0L, 2L))
  r <- vl_scene_raster(s2) # bg shared with `s` -> hit; fg edited -> miss
  st2 <- rs_subraster_stats()
  expect_equal(st2[1:2] - st1[1:2], c(1L, 1L))
  expect_equal(r[2, 110, 50], 255L)
})

test_that("clearing the render cache drops the trees of scenes that are gone", {
  vl_clear_render_cache()
  local(vl_scene_raster(demo_scene(col = "purple")))
  n <- length(ls(.mtl_cache))
  expect_gte(n, 1L)
  gc()
  vl_clear_render_cache()
  expect_lt(length(ls(.mtl_cache)), n)
})

test_that("a full materialised-tree memo drops the trees of gone scenes before live ones", {
  withr::local_options(vellum.cache_size = 1L) # room for 2 trees
  vl_clear_render_cache()
  keep <- demo_scene(col = "navy")
  vl_scene_raster(keep)
  for (col in c("red", "green", "blue", "orange")) {
    local(vl_scene_raster(demo_scene(col = col)))
    gc()
  }
  .mtl_count$n <- 0L
  vl_scene_raster(S7::set_props(keep, width = vl_unit(3, "in"))) # new size: compiles again, tree is memoised
  expect_equal(.mtl_count$n, 0L)
})

test_that("a full materialised-tree memo of live scenes evicts the least recently used", {
  withr::local_options(vellum.cache_size = 1L) # room for 2 trees
  vl_clear_render_cache()
  a <- demo_scene(col = "red")
  b <- demo_scene(col = "green")
  c <- demo_scene(col = "blue")
  vl_scene_raster(a)
  vl_scene_raster(b)
  vl_scene_raster(S7::set_props(a, width = vl_unit(3, "in"))) # `a` is now more recent than `b`
  vl_scene_raster(c) # evicts `b` only
  .mtl_count$n <- 0L
  vl_scene_raster(S7::set_props(a, width = vl_unit(4, "in")))
  expect_equal(.mtl_count$n, 0L)
  vl_scene_raster(S7::set_props(b, width = vl_unit(4, "in")))
  expect_equal(.mtl_count$n, 1L)
})

test_that("reused output is correct: cached partial redraw == a fresh uncached render", {
  vl_clear_render_cache()
  s <- two_boundaries(TRUE)
  vl_scene_raster(s) # warm the cache
  s2 <- vl_edit_node(s, "dot", gp = vl_gpar(fill = "green", col = NA))
  got <- vl_scene_raster(s2) # bg from cache, fg fresh
  ref <- withr::with_options(
    list(vellum.cache = FALSE),
    vl_scene_raster(two_boundaries(FALSE, fg = "green"))
  )
  expect_identical(got, ref)
})

test_that("a boundary with a non-normal blend is not cached (rendered inline)", {
  vl_clear_render_cache()
  s <- white_scene(2, 1) |>
    vl_push(vl_viewport(cache = TRUE, blend = "multiply")) |>
    vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "red", col = NA))) |>
    vl_pop()
  vl_scene_raster(s)
  expect_equal(rs_subraster_stats()[1:2], c(0L, 0L)) # never bracketed
})

# A boundary over a grey page holding a multiply group of a yellow square,
# optionally inside a `mid` viewport.
nested_blend <- function(cache, mid = NULL) {
  s <- white_scene(1, 1, dpi = 72) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey50", col = NA))) |>
    vl_push(vl_viewport(cache = cache))
  if (!is.null(mid)) {
    s <- vl_push(s, mid)
  }
  s <- s |>
    vl_push(vl_viewport(blend = "multiply")) |>
    vl_draw(vl_rect_grob(
      0.5,
      0.5,
      0.6,
      0.6,
      gp = vl_gpar(fill = "yellow", col = NA)
    )) |>
    vl_pop()
  if (!is.null(mid)) {
    s <- vl_pop(s)
  }
  vl_pop(s)
}

test_that("a boundary holding a blend that reaches the page is not cached", {
  # The blend composites against the page, which a captured sub-raster lacks:
  # cached, the yellow would multiply with transparency and stay yellow.
  vl_clear_render_cache()
  plain <- nested_blend(cache = TRUE)
  got <- vl_scene_raster(plain)
  expect_equal(rs_subraster_stats()[1:2], c(0L, 0L)) # never bracketed
  expect_identical(got, vl_scene_raster(nested_blend(cache = FALSE)))
  # yellow x grey50 is olive, not yellow
  expect_lt(got[1, 36, 36], 160L)
  # also through a plain viewport in between (it isolates nothing)
  vl_clear_render_cache()
  deep <- nested_blend(TRUE, vl_viewport(name = "mid"))
  vl_scene_raster(deep)
  expect_equal(rs_subraster_stats()[1:2], c(0L, 0L))
})

test_that("a boundary whose blend sits inside its own isolated group still caches", {
  # An opacity group isolates the blend: it composites against that group's
  # layer, which the sub-raster holds, so caching is exact.
  vl_clear_render_cache()
  iso <- vl_viewport(alpha = 0.8)
  got <- vl_scene_raster(nested_blend(TRUE, iso))
  expect_equal(rs_subraster_stats()[2], 1L) # bracketed (one miss)
  expect_identical(got, vl_scene_raster(nested_blend(FALSE, iso)))
})

test_that("vector backends ignore the boundary and record no sub-raster activity", {
  vl_clear_render_cache()
  s <- white_scene(2, 1) |>
    vl_push(vl_viewport(cache = TRUE)) |>
    vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "red", col = NA))) |>
    vl_pop()
  svg <- render_file(s, "svg")
  expect_equal(rs_subraster_stats()[1:2], c(0L, 0L))
  expect_true(file.exists(svg))
})

test_that("vl_clear_render_cache empties the sub-raster cache", {
  vl_clear_render_cache()
  s <- white_scene(2, 1) |>
    vl_push(vl_viewport(cache = TRUE)) |>
    vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "red", col = NA))) |>
    vl_pop()
  vl_scene_raster(s)
  expect_gt(rs_subraster_stats()[3], 0L)
  vl_clear_render_cache()
  expect_equal(rs_subraster_stats(), c(0L, 0L, 0L))
})

test_that("vl_viewport(cache=) is validated", {
  expect_error(vl_viewport(cache = NA), "cache")
  expect_error(vl_viewport(cache = "yes"), "cache")
  expect_error(vl_viewport(cache = c(TRUE, FALSE)), "cache")
})

test_that("the sub-raster cache retains multiple generations (no full wipe at cap)", {
  # Eviction keeps generations: a full clear() at capacity would collapse the
  # hit rate the moment the boundary count exceeded the cap. Two-generation
  # ("retain-half") eviction keeps up to ~2x the cap resident. With 50 distinct
  # cached boundaries and a per-generation cap of 32, all 50 stay resident; the
  # old clear()-at-32 policy would leave only ~18.
  vl_clear_render_cache()
  s <- white_scene(4, 4, dpi = 50)
  n <- 50L
  for (i in seq_len(n)) {
    s <- s |>
      vl_push(vl_viewport(
        x = (i %% 8) / 8 + 0.06,
        y = (i %/% 8) / 8 + 0.06,
        width = 0.1,
        height = 0.1,
        cache = TRUE,
        name = paste0("b", i)
      )) |>
      vl_draw(vl_circle_grob(r = 0.4, gp = vl_gpar(fill = "red", col = NA))) |>
      vl_pop()
  }
  vl_scene_raster(s)
  st <- rs_subraster_stats()
  expect_equal(st[2], n) # all 50 distinct boundaries miss on the cold pass
  expect_equal(st[3], n) # ...and all 50 stay resident (retain-half, not wiped)
})

test_that("a cached boundary that inherits gpar renders byte-identical to uncached", {
  # The sub-raster key includes the gpar fingerprint: a boundary
  # whose descendants inherit an ancestor's fill must still be pixel-correct.
  mk <- function(cache) {
    white_scene(2, 1) |>
      vl_push(vl_viewport(name = "outer", gp = vl_gpar(fill = "darkorange"))) |>
      vl_push(vl_viewport(cache = cache, name = "inner")) |>
      vl_draw(vl_rect_grob(
        width = 0.5,
        height = 0.8,
        gp = vl_gpar(col = NA)
      )) |>
      vl_pop() |>
      vl_pop()
  }
  vl_clear_render_cache()
  expect_identical(vl_scene_raster(mk(TRUE)), vl_scene_raster(mk(FALSE)))
})

# --- render options ------------------------------------------------------------
# `options(vellum.simplify)` and `options(vellum.glyph_bitmap)` change the drawn
# pixels, so a render after either changes must not reuse a compiled Scene, its
# raster memo or a sub-raster drawn under the old value.

dense_wave <- function(cache = FALSE) {
  t <- seq(0, 1, length.out = 3000)
  vl_scene(4, 3, dpi = 100, bg = "white") |>
    vl_push(vl_viewport(cache = cache)) |>
    vl_draw(vl_lines_grob(t, 0.5 + 0.3 * sin(300 * t))) |>
    vl_pop()
}

test_that("a cached render follows a change of options(vellum.simplify)", {
  reset_cache()
  s <- dense_wave()
  exact <- withr::with_options(list(vellum.simplify = 0), vl_scene_png(s))
  coarse <- withr::with_options(list(vellum.simplify = 20), vl_scene_png(s))
  expect_false(identical(exact, coarse))
  fresh <- withr::with_options(
    list(vellum.simplify = 20, vellum.cache = FALSE),
    vl_scene_png(s)
  )
  expect_identical(coarse, fresh)
  # Back to the first value: the first entry is still a valid hit.
  expect_identical(
    withr::with_options(list(vellum.simplify = 0), vl_scene_png(s)),
    exact
  )
})

test_that("a cached repaint boundary follows a change of options(vellum.simplify)", {
  reset_cache()
  s <- dense_wave(cache = TRUE)
  withr::with_options(list(vellum.simplify = 0), vl_scene_png(s))
  coarse <- withr::with_options(list(vellum.simplify = 20), vl_scene_png(s))
  fresh <- withr::with_options(
    list(vellum.simplify = 20),
    vl_scene_png(dense_wave(cache = FALSE))
  )
  expect_identical(coarse, fresh)
})

test_that("a cached render follows a change of options(vellum.glyph_bitmap)", {
  reset_cache()
  set.seed(1)
  s <- vl_scene(4, 4, dpi = 100, bg = "white") |>
    vl_draw(vl_text_grob(
      format(1:600),
      x = runif(600),
      y = runif(600),
      gp = vl_gpar(fontsize = 9)
    ))
  on <- withr::with_options(list(vellum.glyph_bitmap = "on"), vl_scene_png(s))
  off <- withr::with_options(list(vellum.glyph_bitmap = "off"), vl_scene_png(s))
  fresh_off <- withr::with_options(
    list(vellum.glyph_bitmap = "off", vellum.cache = FALSE),
    vl_scene_png(s)
  )
  expect_identical(off, fresh_off)
  expect_false(identical(on, off))
})

test_that("a cached SVG follows a new a11y_prefix", {
  reset_cache()
  s <- demo_scene() |> vl_describe(title = "A dot")
  expect_match(vl_scene_svg(s), 'aria-labelledby="', fixed = TRUE)
  s@a11y_prefix <- "zz"
  expect_match(vl_scene_svg(s), 'aria-labelledby="zz-t"', fixed = TRUE)
})

test_that("a cvd render does not leak into the next plain render", {
  reset_cache()
  s <- demo_scene()
  plain <- vl_scene_raster(s)
  sim <- vl_scene_raster(s, cvd = "deuteranopia")
  expect_false(identical(plain, sim))
  expect_identical(vl_scene_raster(s), plain)
})

test_that("a title or desc containing the key separator cannot collide", {
  s <- demo_scene()
  a <- S7::set_props(s, title = "a|b", desc = "c")
  b <- S7::set_props(s, title = "a", desc = "b|c")
  opts <- .render_opts()
  expect_false(identical(.render_key("x", a, opts), .render_key("x", b, opts)))
})

test_that("the LRU keeps the most recently used entries up to its cap", {
  env <- new.env(parent = emptyenv())
  env$.order <- character(0)
  for (k in c("a", "b", "c")) {
    .lru_put(env, k, toupper(k), cap = 2L)
  }
  expect_null(.lru_get(env, "a")) # evicted
  expect_equal(.lru_get(env, "b"), "B") # now the most recent
  .lru_put(env, "d", "D", cap = 2L)
  expect_null(.lru_get(env, "c"))
  expect_equal(env$.order, c("b", "d"))
})

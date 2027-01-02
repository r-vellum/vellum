# Placement as an engine service -- repulsion, empty regions, hulls,
# buffers.

# Padded label boxes, in device px, read back from a rendered scene.
label_boxes <- function(scene, pad = 0) {
  nd <- .resolved_nodes(scene)
  L <- nd[nd$kind == "text", , drop = FALSE]
  p <- pad / 25.4 * scene@dpi
  data.frame(x0 = L$x0 - p, y0 = L$y0 - p, x1 = L$x1 + p, y1 = L$y1 + p)
}
# Number of overlapping label pairs. `tol` keeps exactly-touching boxes -- which
# is what a solver aims for -- from counting as a collision.
overlap_pairs <- function(scene, pad = 0, tol = 1e-6) {
  b <- label_boxes(scene, pad)
  n <- nrow(b)
  if (n < 2L) {
    return(0L)
  }
  k <- 0L
  for (i in seq_len(n - 1L)) {
    for (j in seq.int(i + 1L, n)) {
      if (
        b$x0[i] < b$x1[j] - tol &&
          b$x1[i] > b$x0[j] + tol &&
          b$y0[i] < b$y1[j] - tol &&
          b$y1[i] > b$y0[j] + tol
      ) {
        k <- k + 1L
      }
    }
  }
  k
}
# The canonical case repel exists for: labels sitting on their own points.
anchored <- function(n, seed = 1) {
  set.seed(seed)
  x <- runif(n)
  y <- runif(n)
  white_scene(5, 3, dpi = 96) |>
    vl_draw(vl_points_grob(
      x,
      y,
      gp = vl_gpar(fill = "steelblue", col = NA),
      name = "pts"
    )) |>
    vl_draw(vl_text_grob(
      paste0("item ", seq_len(n)),
      x = x,
      y = y,
      gp = vl_gpar(fontsize = 9),
      name = "lab"
    ))
}

test_that("repel separates overlapping labels", {
  # Label widths are font-dependent, so both the starting crowding and how much
  # of it can be resolved vary by machine. Assert the claim -- it clears the
  # page -- at a density where that is achievable whatever the font, and assert
  # the *improvement* rather than a fixed count at higher densities below.
  s <- anchored(25)
  expect_gt(overlap_pairs(s), 0L) # the problem is real before we start
  expect_equal(overlap_pairs(vl_repel(s)), 0L)
})

test_that("repel keeps improving as the page gets crowded", {
  # A large reduction, not a fixed target: how far it gets depends on how wide
  # the labels are in the font this machine happens to have.
  for (n in c(15, 30, 50)) {
    s <- anchored(n)
    before <- overlap_pairs(s)
    after <- overlap_pairs(vl_repel(s))
    expect_lte(
      after,
      before / 2,
      label = sprintf("n = %d: %d overlaps -> %d", n, before, after)
    )
  }
})

test_that("two labels stacked exactly on each other come apart", {
  # The degenerate case: identical anchors, so there is no separating direction
  # to read off the geometry and the solver has to pick one.
  s <- white_scene(4, 2, dpi = 96) |>
    vl_draw(vl_text_grob(
      c("alpha", "beta"),
      x = c(0.5, 0.5),
      y = c(0.5, 0.5),
      gp = vl_gpar(fontsize = 12),
      name = "lab"
    ))
  expect_equal(overlap_pairs(s), 1L)
  r <- vl_repel(s)
  expect_equal(overlap_pairs(r), 0L)
  expect_true(all(vl_place(s)$resolved))
})

test_that("labels stay near their anchors", {
  s <- anchored(30)
  sol <- vl_place(s, max_shift = 6)
  # labels that fit on the page where they are travel at most `max_shift`;
  # one reaching past the page's edge comes in as far as it has to
  d <- .scene_to_backend(s)$dim()
  pad <- 1 / 25.4 * 96
  fits <- sol$x0 >= pad &
    sol$y0 >= pad &
    sol$x1 <= d[1] - pad &
    sol$y1 <= d[2] - pad
  expect_gt(sum(fits), 20L)
  expect_true(all(sqrt(sol$dx^2 + sol$dy^2)[fits] <= 6 + 1e-6))
  # And the shift really is bounded in the rendered output, not just on paper.
  moved <- label_boxes(vl_repel(s, max_shift = 6))
  orig <- label_boxes(s)
  px <- 6 / 25.4 * 96
  expect_true(all(abs(moved$x0 - orig$x0)[fits] <= px + 1))
  expect_true(all(abs(moved$y0 - orig$y0)[fits] <= px + 1))
})

test_that("node boxes are device coordinates, not viewport-local ones", {
  # `lint_table()` must resolve boxes through the viewport's scales *and* its
  # own *placement*. Without the placement it would report viewport-LOCAL pixels
  # while `element_table()` reports device ones, and for any viewport not at the
  # page origin the two would disagree by the offset.
  #
  # Everything downstream inherited it -- `vl_repel()` solved labels against
  # obstacles it thought were elsewhere, and `vl_lint()`'s offscreen and
  # low-contrast rules looked at the wrong part of the page. It was invisible
  # because tests draw into the default full-page viewport, where the transform
  # is the identity and local == device.
  s <- white_scene(7.5, 5, dpi = 150) |>
    vl_push(vl_viewport(
      name = "panel",
      x = 0.53,
      y = 0.42,
      width = 0.86,
      height = 0.62,
      xscale = c(0, 10),
      yscale = c(0, 100)
    )) |>
    vl_draw(vl_points_grob(
      vl_unit(5, "native"),
      vl_unit(50, "native"),
      size = vl_unit(4, "mm"),
      gp = vl_gpar(fill = "red"),
      name = "pt"
    )) |>
    vl_draw(vl_text_grob(
      "X",
      x = vl_unit(5, "native"),
      y = vl_unit(50, "native"),
      gp = vl_gpar(fontsize = 20),
      name = "tx"
    )) |>
    vl_pop()
  b <- .scene_to_backend(s)
  lt <- as.data.frame(b$lint_table(), stringsAsFactors = FALSE)
  et <- as.data.frame(b$element_table(), stringsAsFactors = FALSE)
  mid <- function(d) c((d$x0 + d$x1) / 2, (d$y0 + d$y1) / 2)

  # The panel is centred at 0.53 x 1125 = 596.25 across, and 0.42 up the page,
  # which in device space (y down) is 0.58 x 750 = 435.
  expect_equal(mid(lt[lt$kind == "circle", ]), c(596.25, 435), tolerance = 1e-6)
  # Both marks sit on the same anchor, so both tables must agree on it.
  expect_equal(
    mid(lt[lt$kind == "text", ]),
    mid(lt[lt$kind == "circle", ]),
    tolerance = 0.5
  )
  expect_equal(
    mid(et[et$kind == "circle", ]),
    mid(lt[lt$kind == "circle", ]),
    tolerance = 1e-6
  )
})

test_that("repel clears markers inside an offset panel", {
  # The case above as every real plot meets it: labels
  # start centred on their markers inside a panel that is not at the page
  # origin. With local-vs-device boxes mixed, the solver thought the markers
  # were 112px away and left labels sitting on top of them.
  set.seed(7)
  k <- 22
  px <- runif(k) * 10
  py <- 30 + cumsum(rnorm(k, 1.5, 6))
  s <- white_scene(7.5, 5, dpi = 150) |>
    vl_push(vl_viewport(
      name = "panel",
      x = 0.53,
      y = 0.42,
      width = 0.86,
      height = 0.62,
      xscale = c(0, 10),
      yscale = range(py) + c(-12, 12)
    )) |>
    vl_draw(vl_points_grob(
      vl_unit(px, "native"),
      vl_unit(py, "native"),
      size = vl_unit(2.4, "mm"),
      gp = vl_gpar(fill = "steelblue"),
      name = "sites"
    )) |>
    vl_draw(vl_text_grob(
      paste0("site ", seq_len(k)),
      x = vl_unit(px, "native"),
      y = vl_unit(py, "native"),
      gp = vl_gpar(fontsize = 7.5),
      name = "labels"
    )) |>
    vl_pop()
  touching <- function(sc) {
    nd <- .resolved_nodes(sc)
    L <- nd[nd$kind == "text", , drop = FALSE]
    M <- .obstacle_boxes(sc)
    M <- M[M$name == "sites", , drop = FALSE]
    sum(vapply(
      seq_len(nrow(L)),
      function(i) {
        any(L$x0[i] < M$x1 & L$x1[i] > M$x0 & L$y0[i] < M$y1 & L$y1[i] > M$y0)
      },
      logical(1)
    ))
  }
  expect_equal(touching(s), k) # every label starts on its own marker
  expect_equal(touching(vl_repel(s, labels = "labels", padding = 0.4)), 0L)
})

test_that("repel works in a scaled viewport, and in more than one at once", {
  # The point of solving in device space and applying an absolute offset: the
  # coordinate system the label was anchored in does not matter.
  mk <- function() {
    set.seed(2)
    x <- runif(14) * 100
    y <- runif(14) * 0.01
    white_scene(6, 3, dpi = 96) |>
      vl_push(vl_viewport(
        name = "left",
        x = 0.25,
        width = 0.45,
        xscale = c(0, 100),
        yscale = c(0, 0.01)
      )) |>
      vl_draw(vl_text_grob(
        paste0("n", seq_len(14)),
        x = vl_unit(x, "native"),
        y = vl_unit(y, "native"),
        gp = vl_gpar(fontsize = 8),
        name = "L"
      )) |>
      vl_pop() |>
      vl_push(vl_viewport(
        name = "right",
        x = 0.75,
        width = 0.45,
        xscale = c(0, 100),
        yscale = c(0, 0.01)
      )) |>
      vl_draw(vl_text_grob(
        paste0("m", seq_len(14)),
        x = vl_unit(rev(x), "native"),
        y = vl_unit(y, "native"),
        gp = vl_gpar(fontsize = 8),
        name = "R"
      )) |>
      vl_pop()
  }
  s <- mk()
  expect_gt(overlap_pairs(s), 0L)
  # Both panels are solved in one call, with wildly different native scales on
  # the two axes, and the labels still separate.
  expect_lt(overlap_pairs(vl_repel(s)), overlap_pairs(s) / 2)
})

test_that("repel never pushes a label off the page", {
  # Without a bound the solver would resolve collisions by shoving labels
  # off the canvas, which is strictly worse than the collision -- an overlapping
  # label is hard to read, an off-canvas one is gone. Measured 3 -> 9 off-page.
  s <- anchored(40)
  d <- .scene_to_backend(s)$dim()
  off <- function(sc) {
    b <- label_boxes(sc)
    sum(b$x0 < 0 | b$y0 < 0 | b$x1 > d[1] | b$y1 > d[2])
  }
  expect_lte(off(vl_repel(s)), off(s))
})

test_that("a label reaching past the page's edge is moved onto it", {
  # A label on a point near the border, with nothing to collide with, still
  # comes in until it fits, padding included.
  s <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_text_grob(
      c("a label near the right edge", "and one at the bottom"),
      x = c(0.97, 0.3),
      y = c(0.6, 0.01),
      gp = vl_gpar(fontsize = 9),
      name = "lab"
    ))
  d <- .scene_to_backend(s)$dim()
  b <- label_boxes(s)
  expect_true(b$x1[1] > d[1] && b$y1[2] > d[2])
  sol <- vl_place(s)
  expect_lt(sol$dx[1], 0)
  expect_gt(sol$dy[2], 0)
  moved <- label_boxes(vl_repel(s), pad = 1)
  expect_true(all(moved$x0 >= -0.5 & moved$x1 <= d[1] + 0.5))
  expect_true(all(moved$y0 >= -0.5 & moved$y1 <= d[2] + 0.5))
  # a label set off the page on purpose (its centre outside) stays there
  off <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_text_grob("away", x = 1.2, y = 0.5, name = "lab"))
  expect_equal(vl_place(off)$dx, 0)
})

test_that("crowded labels at a border clear each other where they can", {
  # Two long labels on points close together in a corner: the solver has no
  # room to push them apart sideways, but one fits above the other.
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(
      c(0.9, 0.95),
      c(0.03, 0.03),
      gp = vl_gpar(fill = "black", col = NA),
      name = "pts"
    )) |>
    vl_draw(vl_text_grob(
      c("Cadillac Fleetwood", "Lincoln Continental"),
      x = c(0.9, 0.95),
      y = c(0.03, 0.03),
      gp = vl_gpar(fontsize = 9),
      name = "lab"
    ))
  expect_gt(overlap_pairs(s), 0L)
  out <- vl_repel(s)
  expect_identical(overlap_pairs(out), 0L)
  d <- .scene_to_backend(s)$dim()
  b <- label_boxes(out)
  expect_true(all(b$x0 >= 0 & b$x1 <= d[1] & b$y0 >= 0 & b$y1 <= d[2]))
})

test_that("a panel background does not defeat the solver", {
  # The case that matters most: the default obstacle set is
  # "everything that is not a label", which on a real plot includes the panel
  # background rect. A label inside it collides with it wherever it goes, so it
  # was permanently unresolvable -- 29 of 32 labels on a two-panel scene.
  set.seed(3)
  x <- runif(24)
  y <- runif(24)
  withbg <- white_scene(5, 3, dpi = 96) |>
    vl_push(vl_viewport(name = "panel", width = 0.9, height = 0.9)) |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = "grey96", col = "grey80"),
      name = "panelbg"
    )) |>
    vl_draw(vl_points_grob(
      x,
      y,
      gp = vl_gpar(fill = "steelblue", col = NA),
      name = "pts"
    )) |>
    vl_draw(vl_text_grob(
      paste0("item ", seq_along(x)),
      x = x,
      y = y,
      gp = vl_gpar(fontsize = 9),
      name = "lab"
    )) |>
    vl_pop()
  expect_gt(overlap_pairs(withbg), 0L)
  expect_equal(overlap_pairs(vl_repel(withbg)), 0L)
  # And the background is genuinely in the obstacle set -- it is ignored per
  # label because it *contains* the label, not because it was filtered out.
  expect_true("panelbg" %in% .obstacle_boxes(withbg)$name)
})

test_that("an obstacle containing a label is not treated as an obstacle", {
  # A label deliberately annotating the inside of a bar must not be pushed out
  # of it -- the same rule that ignores the panel background.
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.6,
      height = 0.6,
      gp = vl_gpar(fill = "steelblue"),
      name = "bar"
    )) |>
    vl_draw(vl_text_grob(
      "42",
      x = 0.5,
      y = 0.5,
      gp = vl_gpar(fontsize = 10),
      name = "lab"
    ))
  sol <- vl_place(s)
  expect_equal(sol$dx, 0)
  expect_equal(sol$dy, 0)
  expect_true(sol$resolved)
})

test_that("a title set in a wide box is an obstacle only where its words are", {
  # The title's box spans the page; its words take the left quarter of it.
  s <- function(x) {
    white_scene(4, 2, dpi = 100) |>
      vl_draw(vl_text_grob(
        "Short title",
        x = 0,
        y = 0.95,
        just = c("left", "top"),
        width = vl_unit(4, "in"),
        gp = vl_gpar(fontsize = 16),
        name = "title"
      )) |>
      vl_draw(vl_text_grob(
        "label here",
        x = x,
        y = 0.93,
        just = c("left", "top"),
        gp = vl_gpar(fontsize = 24),
        name = "lab"
      ))
  }
  # under the empty part of the title's box: left where it is
  beside <- vl_place(s(0.55), labels = "lab", avoid = "title")
  expect_equal(c(beside$dx, beside$dy), c(0, 0))
  expect_true(beside$resolved)
  # over the title's words: moved off them
  over <- vl_place(s(0.05), labels = "lab", avoid = "title")
  expect_gt(abs(over$dx) + abs(over$dy), 0)
  expect_true(over$resolved)
})

test_that("labels and obstacles can be chosen by name", {
  s <- anchored(20)
  # Ignoring the points entirely gives the solver more room, so it can never do
  # worse on label-label overlaps than when it must also dodge them.
  free <- overlap_pairs(vl_repel(s, avoid = character(0)))
  expect_equal(free, 0L)
  # `labels` selects by name, not by kind: any grob can be the thing that moves.
  # A batched mark is one movable box, because that is what it resolves to.
  expect_equal(nrow(vl_place(s, labels = "pts")), 1L)
  # Naming nothing that exists leaves the scene alone.
  expect_equal(nrow(vl_place(s, labels = "nope")), 0L)
  expect_identical(vl_scene_png(vl_repel(s, labels = "nope")), vl_scene_png(s))
})

test_that("a solve stays valid only for the scene it was solved on", {
  # The documented leader-line pattern depends on this, and the vignette and
  # example both had it backwards: they drew leaders from `vl_place(scene)` and
  # then called `vl_repel()` on the scene *with the leaders in it*. The leaders
  # are obstacles to that second solve, and since each one lies exactly along
  # the path its label wanted to take, the labels were pushed back the way they
  # came -- the median leader ended up 146 degrees from the real displacement.
  s <- anchored(26)
  sol <- vl_place(s, padding = 0.6)
  moved <- which(abs(sol$dx) + abs(sol$dy) > 1)
  skip_if(
    length(moved) < 5,
    "not enough movement on this font to be meaningful"
  )

  add_leaders <- function(sc) {
    d <- .scene_to_backend(sc)$dim()
    nd <- .resolved_nodes(sc)
    L <- nd[nd$kind == "text", , drop = FALSE]
    # Device px -> npc (npc y is up).
    nx <- function(v) v / d[1]
    ny <- function(v) 1 - v / d[2]
    vl_draw(
      sc,
      vl_segments_grob(
        x0 = nx(L$x0[moved]),
        y0 = ny(L$y0[moved]),
        x1 = nx(L$x1[moved]),
        y1 = ny(L$y1[moved]),
        gp = vl_gpar(col = "grey70", lwd = 0.6)
      )
    )
  }
  # Annotating BEFORE the solve changes it; annotating after cannot.
  before <- vl_place(add_leaders(s), labels = "lab", padding = 0.6)
  expect_gt(max(sqrt((before$dx - sol$dx)^2 + (before$dy - sol$dy)^2)), 1)

  # And the property the docs rely on: `vl_repel()` applies exactly the solve
  # `vl_place()` reports, so leaders drawn from `sol` onto the repelled scene
  # land on the labels.
  placed <- vl_repel(s, padding = 0.6)
  a <- .resolved_nodes(s)
  a <- a[a$kind == "text", , drop = FALSE]
  f <- .resolved_nodes(placed)
  f <- f[f$kind == "text", , drop = FALSE]
  dpi <- 96
  end_x <- (a$x0 + a$x1) / 2 + sol$dx / 25.4 * dpi
  end_y <- (a$y0 + a$y1) / 2 - sol$dy / 25.4 * dpi
  expect_equal(end_x, (f$x0 + f$x1) / 2, tolerance = 1e-6)
  expect_equal(end_y, (f$y0 + f$y1) / 2, tolerance = 1e-6)
})

test_that("a scene with nothing to place is returned untouched", {
  s <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_points_grob(c(0.3, 0.7), c(0.5, 0.5)))
  expect_equal(nrow(vl_place(s)), 0L)
  expect_identical(vl_scene_png(vl_repel(s)), vl_scene_png(s))
})

test_that("a single label never moves", {
  s <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_text_grob("only", name = "lab"))
  sol <- vl_place(s)
  expect_equal(sol$dx, 0)
  expect_equal(sol$dy, 0)
  expect_true(sol$resolved)
  expect_identical(vl_scene_png(vl_repel(s)), vl_scene_png(s))
})

# The solve of `vl_place()` twice: as it runs, and with every label meeting
# every obstacle that does not contain it, as a loop over all pairs would.
# Returns both as lists of centres and clear flags.
solve_reach_and_all <- function(scene, padding = 1, max_shift = 10) {
  b <- .scene_to_backend(scene)
  nodes <- .resolved_nodes(scene, b)
  lab <- nodes[nodes$kind == "text", , drop = FALSE]
  all_obs <- .obstacle_boxes(scene, b)
  obs <- all_obs[!(all_obs$node %in% lab$node), , drop = FALSE]
  st <- .place_setup(
    lab,
    obs,
    dim = b$dim(),
    pad = padding / 25.4 * scene@dpi,
    cap = max_shift / 25.4 * scene@dpi
  )
  solve <- function(st) {
    pos <- .place_relax(st, 200, 0.1)
    pos <- .place_repair(st, pos$cx, pos$cy)
    c(pos, list(clear = .place_clear(st, pos$cx, pos$cy)))
  }
  every <- st
  every$live <- lapply(seq_len(nrow(lab)), function(i) {
    which(
      !(obs$x0 <= lab$x0[i] &
        obs$x1 >= lab$x1[i] &
        obs$y0 <= lab$y0[i] &
        obs$y1 >= lab$y1[i])
    )
  })
  list(reach = solve(st), every = solve(every), kept = lengths(st$live))
}

test_that("an obstacle out of a label's reach is left out without changing the result", {
  # Two labels on top of each other, so both passes move them, and a square
  # walked out from beside them until no position within `max_shift` can
  # touch it.
  kept <- integer(0)
  for (x in seq(0.52, 0.9, by = 0.02)) {
    s <- white_scene(4, 3, dpi = 96) |>
      vl_draw(vl_rect_grob(x, 0.5, 0.03, 0.05, name = "box")) |>
      vl_draw(vl_text_grob(
        c("first label", "second"),
        x = 0.45,
        y = 0.5,
        gp = vl_gpar(fontsize = 9),
        name = "lab"
      ))
    got <- solve_reach_and_all(s, max_shift = 5)
    expect_identical(got$reach, got$every)
    kept <- c(kept, got$kept[1])
  }
  # the walk crosses the edge of the reach: the square starts in it and ends
  # out of it
  expect_equal(kept[1], 1L)
  expect_equal(kept[length(kept)], 0L)
})

test_that("a negative padding solves as it does against every obstacle", {
  # With padding below zero the first ring radius is negative, and its
  # candidates sit on the far side of the anchor, further out than a tiny
  # `max_shift`.
  set.seed(12)
  s <- white_scene(3, 2, dpi = 96) |>
    vl_draw(vl_points_grob(
      runif(25),
      runif(25),
      size = vl_unit(runif(25, 2, 10), "mm"),
      name = "pts"
    )) |>
    vl_draw(vl_rect_grob(
      runif(6),
      runif(6),
      width = runif(6, .02, .2),
      height = runif(6, .02, .2),
      name = "rc"
    )) |>
    vl_draw(vl_text_grob(
      rep(c("x", "i", "wide label"), 4),
      x = runif(12),
      y = runif(12),
      gp = vl_gpar(fontsize = 5),
      name = "a"
    )) |>
    vl_draw(vl_text_grob(
      rep(c("BIG", "o"), 3),
      x = runif(6),
      y = runif(6),
      gp = vl_gpar(fontsize = 22),
      name = "b"
    ))
  got <- solve_reach_and_all(s, padding = -1.5, max_shift = 0.1)
  expect_identical(got$reach, got$every)
})

test_that("max_shift must be a single non-negative number", {
  s <- anchored(3)
  expect_error(vl_place(s, max_shift = -1), "max_shift")
  expect_error(vl_place(s, max_shift = NA_real_), "max_shift")
  expect_error(vl_place(s, max_shift = c(1, 2)), "max_shift")
  expect_no_error(vl_place(s, max_shift = 0))
  expect_no_error(vl_place(s, padding = -0.5))
})

test_that("label pushes add up in the order a plain loop adds them", {
  # 1e16 + 1 rounds back to 1e16, so adding the ones one at a time after it
  # leaves 1e16, while adding them together first would give 1e16 + 2.
  who <- c(1L, 1L, 1L, 2L, 3L, 3L)
  val <- c(1e16, 1, 1, 5, 1, 1e16)
  loop <- c(0, 0, 0)
  for (k in seq_along(who)) {
    loop[who[k]] <- loop[who[k]] + val[k]
  }
  expect_identical(.place_fold(c(0, 0, 0), who, val), loop)
  expect_identical(.place_fold(c(1, 2), integer(0), numeric(0)), c(1, 2))
})

test_that("obstacles are per element, not per batch", {
  # A batched mark is one node whose box is the union of every element. If the
  # solver used that, a scatter would read as one panel-sized obstacle and no
  # label could ever be placed.
  set.seed(4)
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(
      runif(50),
      runif(50),
      gp = vl_gpar(fill = "grey40", col = NA),
      name = "pts"
    )) |>
    vl_draw(vl_text_grob("here", x = 0.5, y = 0.5, name = "lab"))
  obs <- .obstacle_boxes(s)
  pts <- obs[obs$name == "pts", , drop = FALSE]
  expect_equal(nrow(pts), 50L)
  expect_true(all((pts$x1 - pts$x0) < 20)) # marker-sized, not panel-sized
})

# --- empty regions -----------------------------------------------------------

test_that("the empty region finds the free half of a page", {
  set.seed(1)
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(
      runif(60) * 0.45,
      runif(60),
      gp = vl_gpar(fill = "steelblue", col = NA)
    ))
  r <- vl_empty_region(s)
  expect_gt(r[["x0"]], 0.4) # it is on the empty side
  expect_gt(r[["x1"]] - r[["x0"]], 0.4) # and it is most of that side
  expect_gt(r[["y1"]] - r[["y0"]], 0.8)
})

test_that("the empty region never claims occupied space", {
  # Boxes are rounded outward, so the answer is conservative by construction.
  set.seed(5)
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(
      runif(30),
      runif(30),
      size = vl_unit(3, "mm"),
      gp = vl_gpar(fill = "grey30", col = NA)
    ))
  r <- vl_empty_region(s, grid = 300)
  b <- .obstacle_boxes(s)
  d <- .scene_to_backend(s)$dim()
  # Back to device px to compare with the element boxes.
  px <- c(
    r[["x0"]] * d[1],
    (1 - r[["y1"]]) * d[2],
    r[["x1"]] * d[1],
    (1 - r[["y0"]]) * d[2]
  )
  hit <- b$x0 < px[3] & b$x1 > px[1] & b$y0 < px[4] & b$y1 > px[2]
  expect_false(any(hit))
})

test_that("the empty region finds the room between a scatter's points", {
  # Points in the four corners: their batch's box is the whole page, but the
  # middle is empty.
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(
      c(0.05, 0.95, 0.05, 0.95),
      c(0.05, 0.05, 0.95, 0.95),
      gp = vl_gpar(fill = "grey30", col = NA)
    ))
  r <- vl_empty_region(s)
  expect_gt(r[["x1"]] - r[["x0"]], 0.8)
  expect_gt(r[["y1"]] - r[["y0"]], 0.5)
})

test_that("the empty region finds the room beside a diagonal line or segment", {
  # A line across the page's diagonal (y = x in npc) leaves a triangle free on
  # either side; the region found lies wholly in one of them.
  for (g in list(
    vl_lines_grob(c(0, 0.5, 1), c(0, 0.5, 1)),
    vl_segments_grob(0, 0, 1, 1)
  )) {
    s <- white_scene(4, 3, dpi = 96) |> vl_draw(g)
    r <- vl_empty_region(s)
    expect_gt((r[["x1"]] - r[["x0"]]) * (r[["y1"]] - r[["y0"]]), 0.15)
    expect_true(r[["y0"]] >= r[["x1"]] || r[["y1"]] <= r[["x0"]])
  }
})

test_that("the empty region leaves out the strokes of points", {
  set.seed(3)
  x <- runif(25)
  y <- runif(25)
  for (shape in c("circle", "square", "triangle", "plus", "cross", "star")) {
    for (join in c("round", "mitre")) {
      s <- vl_scene(4, 3, dpi = 96) |>
        vl_draw(vl_points_grob(
          x,
          y,
          shape = shape,
          gp = vl_gpar(col = "black", fill = "grey", lwd = 10, linejoin = join)
        ))
      r <- vl_empty_region(s, grid = 300)
      expect_identical(ink_inside(s, r), 0L, label = paste(shape, join))
    }
  }
  # a batch of circles counts its stroke too
  s <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_circle_grob(
      x,
      y,
      r = vl_unit(1, "mm"),
      gp = vl_gpar(col = "black", lwd = 8)
    ))
  expect_identical(ink_inside(s, vl_empty_region(s, grid = 300)), 0L)
})

test_that("the empty region leaves out a mitred join's spike", {
  # a sharp hairpin: its mitre reaches far past the stroke's own width
  s <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_lines_grob(
      c(0.1, 0.5, 0.12),
      c(0.5, 0.52, 0.54),
      gp = vl_gpar(col = "black", lwd = 20, linejoin = "mitre", linemitre = 50)
    ))
  expect_identical(ink_inside(s, vl_empty_region(s, grid = 300)), 0L)
})

test_that("the empty region leaves out the corners of square caps", {
  # on a diagonal, a square cap's corner reaches sqrt(2) half-widths from
  # the end
  gp <- vl_gpar(col = "black", lwd = 20, lineend = "square")
  for (g in list(
    vl_segments_grob(0.3, 0.3, 0.6, 0.7, gp = gp),
    vl_lines_grob(c(0.3, 0.6), c(0.3, 0.7), gp = gp)
  )) {
    s <- vl_scene(4, 3, dpi = 96) |> vl_draw(g)
    expect_identical(ink_inside(s, vl_empty_region(s, grid = 300)), 0L)
  }
})

test_that("the empty region cuts a far-reaching line only where it searches", {
  s <- vl_scene(4, 3, dpi = 96) |>
    vl_draw(vl_lines_grob(c(-2e4, 2e4), c(-2e4, 2e4)))
  b <- .scene_to_backend(s)
  d <- b$dim()
  occ <- as.data.frame(b$occupancy_table(c(0, 0, d[1], d[2]), 1))
  expect_lt(nrow(occ), 2 * sum(d))
  r <- vl_empty_region(s)
  expect_true(r[["y0"]] >= r[["x1"]] - 0.02 || r[["y1"]] <= r[["x0"]] + 0.02)
})

test_that("the empty region keeps a polygon's whole box occupied", {
  diamond <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_polygon_grob(
      c(0.5, 1, 0.5, 0),
      c(0, 0.5, 1, 0.5),
      gp = vl_gpar(fill = "grey")
    ))
  expect_equal(unname(vl_empty_region(diamond)), c(0, 0, 0, 0))
})

test_that("an empty page gives the whole page, a full one gives nothing", {
  blank <- white_scene(4, 3, dpi = 96)
  r <- vl_empty_region(blank)
  expect_equal(unname(r), c(0, 0, 1, 1), tolerance = 0.02)

  full <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey")))
  expect_equal(unname(vl_empty_region(full)), c(0, 0, 0, 0))
})

test_that("the empty region honours `within` and `avoid`", {
  set.seed(1)
  s <- white_scene(4, 3, dpi = 96) |>
    vl_draw(vl_points_grob(
      runif(40),
      runif(40),
      gp = vl_gpar(fill = "grey40", col = NA),
      name = "pts"
    ))
  inside <- vl_empty_region(s, within = c(0, 0, 0.5, 0.5))
  expect_lte(inside[["x1"]], 0.5 + 0.02)
  expect_lte(inside[["y1"]], 0.5 + 0.02)
  # Ignoring the only marks in the scene frees the whole page.
  expect_equal(
    unname(vl_empty_region(s, avoid = character(0))),
    c(0, 0, 1, 1),
    tolerance = 0.02
  )
})

test_that("empty region can report millimetres", {
  s <- white_scene(4, 3, dpi = 96)
  mm <- vl_empty_region(s, units = "mm")
  expect_equal(unname(mm[3]), 4 * 25.4, tolerance = 1)
  expect_equal(unname(mm[4]), 3 * 25.4, tolerance = 1)
})

# --- hulls and buffers -------------------------------------------------------

test_that("the convex hull excludes interior points and keeps corners", {
  h <- vl_hull(c(0, 1, 1, 0, 0.5), c(0, 0, 1, 1, 0.5))
  expect_equal(nrow(h), 4L)
  expect_false(any(h$x == 0.5 & h$y == 0.5))
})

test_that("every point lies inside its convex hull", {
  set.seed(7)
  x <- runif(200)
  y <- runif(200)
  h <- vl_hull(x, y)
  # Signed area of the hull ring, and of each point against every edge: for a
  # counter-clockwise ring every point must be on the same side of all edges.
  n <- nrow(h)
  side <- vapply(
    seq_len(n),
    function(k) {
      a <- k
      b <- if (k == n) 1L else k + 1L
      cr <- (h$x[b] - h$x[a]) * (y - h$y[a]) - (h$y[b] - h$y[a]) * (x - h$x[a])
      min(cr)
    },
    numeric(1)
  )
  expect_true(all(side >= -1e-9) || all(side <= 1e-9))
})

test_that("a concave hull follows the points more closely than a convex one", {
  # A ring of points with one arc pushed inward. The dented points sit near the
  # chord the convex hull throws across them, so there is something to dig with
  # -- a ring with the arc simply *deleted* would leave the chord bare, and no
  # concave method could (or should) follow a boundary that has no points on it.
  th <- seq(0, 2 * pi, length.out = 60)[-60]
  r <- ifelse(th > pi * 0.7 & th < pi * 1.3, 0.45, 1)
  x <- r * cos(th)
  y <- r * sin(th)
  cv <- vl_hull(x, y)
  cc <- vl_hull(x, y, concavity = 1.2)
  expect_gte(nrow(cc), nrow(cv))
  # Following the bite means a smaller enclosed area.
  area <- function(h) {
    abs(sum(h$x * c(h$y[-1], h$y[1]) - c(h$x[-1], h$x[1]) * h$y)) / 2
  }
  expect_lt(area(cc), area(cv))
})

test_that("infinite concavity is exactly the convex hull", {
  set.seed(8)
  x <- runif(50)
  y <- runif(50)
  expect_identical(vl_hull(x, y, Inf), vl_hull(x, y))
})

test_that("degenerate point sets do not error", {
  expect_equal(nrow(vl_hull(numeric(0), numeric(0))), 0L)
  expect_equal(nrow(vl_hull(1, 2)), 1L)
  expect_equal(nrow(vl_hull(c(0, 1), c(0, 1))), 2L)
})

test_that("a buffer grows a ring by the requested distance", {
  # A square buffered by w reaches exactly w beyond each edge, and its rounded
  # corners stay within w*sqrt(2) of the original corner.
  sq <- list(x = c(0, 1, 1, 0), y = c(0, 0, 1, 1))
  w <- 0.1
  b <- vl_buffer(sq$x, sq$y, w)
  expect_equal(min(b$x), -w, tolerance = 1e-9)
  expect_equal(max(b$x), 1 + w, tolerance = 1e-9)
  expect_equal(min(b$y), -w, tolerance = 1e-9)
  expect_equal(max(b$y), 1 + w, tolerance = 1e-9)
  # Every buffered point is exactly w from the ring it came from.
  d <- pmin(
    abs(b$x - 0),
    abs(b$x - 1),
    abs(b$y - 0),
    abs(b$y - 1)
  )
  expect_true(all(d <= w + 1e-9))
})

test_that("a buffer grows outward whichever way the ring is wound", {
  sq <- list(x = c(0, 1, 1, 0), y = c(0, 0, 1, 1))
  ccw <- vl_buffer(sq$x, sq$y, 0.1)
  cw <- vl_buffer(rev(sq$x), rev(sq$y), 0.1)
  area <- function(b) {
    abs(sum(b$x * c(b$y[-1], b$y[1]) - c(b$x[-1], b$x[1]) * b$y)) / 2
  }
  # Both are bigger than the unit square, i.e. neither was shrunk.
  expect_gt(area(ccw), 1)
  expect_gt(area(cw), 1)
  expect_equal(area(ccw), area(cw), tolerance = 0.01)
})

test_that("buffer edge cases are inert rather than fatal", {
  expect_equal(nrow(vl_buffer(c(0, 1), c(0, 1), 0.1)), 2L) # not a ring
  expect_equal(nrow(vl_buffer(c(0, 1, 1), c(0, 0, 1), 0)), 3L) # zero width
})

test_that("vl_empty_region() takes units, and unit is deprecated", {
  withr::local_options(lifecycle_verbosity = "warning")
  s <- vl_scene(2, 2, dpi = 50) |> vl_draw(vl_rect_grob(0.25, 0.5, 0.5, 1))
  lifecycle::expect_deprecated(a <- vl_empty_region(s, grid = 20, unit = "mm"))
  expect_identical(a, vl_empty_region(s, grid = 20, units = "mm"))
  expect_false(identical(a, vl_empty_region(s, grid = 20)))
})

# Label placement as an engine service.
#
# Everything here is geometry over *resolved* boxes: no data semantics, no
# grammar. That is what makes it belong below a plotting layer rather than
# inside one, and it is why the solver is viewport-agnostic -- it never asks
# which panel a box came from, or whether that panel is cartesian.

# The resolved per-node table, in device pixels: kind, name, box, clip box,
# element count, label. One row per node, in draw order, so the k-th row named
# X is the k-th element of the grob named X.
.resolved_nodes <- function(scene, backend = NULL) {
  b <- backend %||% .scene_to_backend(scene)
  as.data.frame(b$lint_table(), stringsAsFactors = FALSE)
}

# Obstacle boxes at the finest granularity the scene can report.
#
# A batched mark is ONE node whose box is the union of every element, so a
# 2000-point scatter's node box is the whole panel -- useless to collide
# against. `element_table()` breaks those out per element, but it only covers
# the batched and keyed marks, so anything it does not emit (text, images,
# unkeyed paths) still has to come from the per-node table.
#
# The two are joined on the node index rather than on a hardcoded list of which
# kinds `element_table()` covers, so this stays correct if that set changes.
.obstacle_boxes <- function(scene, backend = NULL) {
  b <- backend %||% .scene_to_backend(scene)
  nodes <- .resolved_nodes(scene, b)
  el <- as.data.frame(b$element_table(), stringsAsFactors = FALSE)
  cols <- c("name", "kind", "node", "x0", "y0", "x1", "y1")
  rest <- nodes[!(nodes$node %in% el$node), cols, drop = FALSE]
  rbind(if (nrow(el)) el[, cols, drop = FALSE], rest)
}

# The boxes `vl_empty_region()` counts as occupied, in device px.
#
# A node's box is the union of everything it draws, so a scatter's points
# node covers its whole cloud and a line covers the box of its whole run, and
# no room would ever be found between points or beside a line. Points
# therefore count one box per point, grown by its stroke, and lines and
# segments one box per run of at most `step` px along each straight piece
# inside the search rectangle `rect` (one box per piece would still cover the
# rectangle a diagonal crosses), grown by half the stroke width, with a box
# round each mitred join's spike. Every other kind keeps its node box: a
# bar's or a label's box is already close to its ink.
.occupancy_boxes <- function(nodes, backend, rect, step) {
  cols <- c("x0", "y0", "x1", "y1")
  # A points grob compiles to a batch of circles or of markers, by shape.
  fine <- nodes$kind %in% c("points", "circle", "lines", "segments")
  out <- nodes[!fine, cols, drop = FALSE]
  if (any(fine)) {
    occ <- as.data.frame(
      backend$occupancy_table(as.double(rect), as.double(step)),
      stringsAsFactors = FALSE
    )
    out <- rbind(out, occ[occ$node %in% nodes$node[fine], cols, drop = FALSE])
  }
  out[rowSums(!is.finite(as.matrix(out))) == 0, , drop = FALSE]
}

# Rows whose `name` is in `which`; NULL falls back to `default`.
.pick_nodes <- function(nodes, which, default) {
  if (is.null(which)) {
    return(default)
  }
  nodes$name %in% which
}

#' Move labels so they stop overlapping
#'
#' `vl_place()` solves label collisions over a scene's **resolved** geometry and
#' reports the displacement each label needs. `vl_repel()` applies that solution
#' and returns a new scene.
#'
#' @section Why this is an engine service:
#' Repulsion is a geometry problem over boxes: where things ended up, how big
#' they are, and what they must not touch. It carries no data semantics, so
#' every layer above vellum would otherwise reimplement it — and reimplement it
#' against numbers it can only get by rendering first.
#'
#' Because the solve happens in **device pixels** and the answer is applied as an
#' absolute millimetre offset on top of each label's existing coordinate, it does
#' not care what produced the position. A label anchored in `native` units inside
#' a polar viewport, a facet panel, or a warped coordinate system moves by the
#' same mechanism as one in `npc` on the page, and panels are all solved together
#' rather than one at a time.
#'
#' @section What it does not do:
#' It moves labels; it does not choose which to drop, shrink or abbreviate —
#' those are editorial decisions belonging to the layer that knows what the
#' labels mean. Labels that cannot be separated within `max_shift` are reported
#' with `resolved = FALSE` rather than silently piled up or quietly deleted.
#'
#' @param scene A [vl_scene()] (or anything with an [as_vellum_scene()] method).
#' @param labels Names of the grobs to move. `NULL` (default) takes every text
#'   node in the scene.
#' @param avoid Names of the grobs to treat as obstacles. `NULL` (default) takes
#'   every node that is not a label.
#' @param padding Clear space to keep around each label, in millimetres.
#' @param max_shift The furthest a label may travel from its anchor to clear
#'   a collision, in millimetres. Labels needing more are left at their best
#'   position and reported as unresolved. A label reaching past the edge of
#'   its clip region (a clipped panel) or of the page is moved in as far as
#'   it needs, further than `max_shift` if it has to; one centred outside
#'   that region is left where it is.
#' @param max_iter Iteration cap for the relaxation.
#' @param pull Strength of the spring back to the anchor, in `[0, 1]`. Higher
#'   keeps labels closer to what they label; lower resolves crowding more
#'   readily.
#' @return `vl_place()`: a data frame with one row per label — `name`, `index`
#'   (which element of that grob), the original device box `x0`/`y0`/`x1`/`y1`,
#'   the shift `dx`/`dy` in millimetres, and `resolved` (did it end up clear).
#'   `vl_repel()`: a new scene.
#' @seealso [vl_empty_region()] for placing one thing in the gap rather than
#'   moving many things apart.
#' @examples
#' set.seed(1)
#' n <- 12
#' s <- vl_scene(5, 3, dpi = 96, bg = "white") |>
#'   vl_draw(vl_points_grob(runif(n), runif(n), gp = vl_gpar(fill = "steelblue", col = NA),
#'                    name = "pts")) |>
#'   vl_draw(vl_text_grob(paste0("item ", seq_len(n)), x = runif(n), y = runif(n),
#'                  gp = vl_gpar(fontsize = 9), name = "lab"))
#' head(vl_place(s))
#' @export
vl_place <- function(
  scene,
  labels = NULL,
  avoid = NULL,
  padding = 1,
  max_shift = 10,
  max_iter = 200,
  pull = 0.1
) {
  scene <- as_vellum_scene(scene)
  if (
    !is.numeric(max_shift) ||
      length(max_shift) != 1L ||
      is.na(max_shift) ||
      max_shift < 0
  ) {
    cli::cli_abort("{.arg max_shift} must be a single non-negative number.")
  }
  b <- .scene_to_backend(scene)
  nodes <- .resolved_nodes(scene, b)
  dpi <- scene@dpi

  # Labels come from the per-NODE table: a vectorised text grob compiles to one
  # node per label, so its node box is already the label's box -- and the node
  # table is the only place a text box appears at all.
  is_lab <- .pick_nodes(nodes, labels, nodes$kind == "text")
  lab <- nodes[is_lab, , drop = FALSE]
  # Obstacles come from the per-ELEMENT view, minus whatever the labels are.
  all_obs <- .obstacle_boxes(scene, b)
  is_obs <- .pick_nodes(all_obs, avoid, !(all_obs$node %in% lab$node))
  obs <- all_obs[is_obs, , drop = FALSE]
  if (!nrow(lab)) {
    return(data.frame(
      name = character(0),
      index = integer(0),
      x0 = numeric(0),
      y0 = numeric(0),
      x1 = numeric(0),
      y1 = numeric(0),
      dx = numeric(0),
      dy = numeric(0),
      resolved = logical(0)
    ))
  }

  st <- .place_setup(
    lab,
    obs,
    dim = b$dim(),
    pad = padding / 25.4 * dpi,
    cap = max_shift / 25.4 * dpi
  )
  pos <- .place_relax(st, max_iter, pull)
  pos <- .place_repair(st, pos$cx, pos$cy)
  clear <- .place_clear(st, pos$cx, pos$cy)

  data.frame(
    name = lab$name,
    index = unlist(lapply(rle(lab$name)$lengths, seq_len), use.names = FALSE),
    x0 = lab$x0,
    y0 = lab$y0,
    x1 = lab$x1,
    y1 = lab$y1,
    # Device y grows downward; a unit offset is in user space, where it grows up.
    dx = (pos$cx - st$ax) / dpi * 25.4,
    dy = -(pos$cy - st$ay) / dpi * 25.4,
    resolved = clear,
    row.names = NULL,
    stringsAsFactors = FALSE
  )
}

# The fixed geometry of a placement problem, in device px: each label's
# padded half-extents, anchor, the bound it must stay inside and the
# obstacles it can meet, plus each obstacle's centre and half-extents. `pad`
# and `cap` (the travel budget) are in px too.
.place_setup <- function(lab, obs, dim, pad, cap) {
  # Half-extents, padded. The solver works on centres; boxes are reconstructed
  # from centre +- half-extent throughout.
  hw <- (lab$x1 - lab$x0) / 2 + pad
  hh <- (lab$y1 - lab$y0) / 2 + pad
  ax <- (lab$x0 + lab$x1) / 2
  ay <- (lab$y0 + lab$y1) / 2

  # Keep labels on the page.
  #
  # Without this the solver will happily push a label off the canvas to resolve
  # a collision, which is strictly worse than the collision: an overlapping
  # label is hard to read, an off-canvas one is gone. Measured on a two-panel
  # scene it turned 3 off-page labels into 9.
  #
  # The bound is the label's own clip region intersected with the page, so a
  # label inside a clipped panel is kept inside that panel, and one centred
  # in that region but reaching past its edge (a label on a point near the
  # border of the panel or page) is moved in until it fits, collision or
  # not. A label centred outside the region was put there on purpose: its
  # bound is widened to include its anchor, so it is left where the author
  # put it.
  clip_lo_x <- pmax(0, lab$clip_x0)
  clip_lo_y <- pmax(0, lab$clip_y0)
  clip_hi_x <- pmin(dim[1], lab$clip_x1)
  clip_hi_y <- pmin(dim[2], lab$clip_y1)
  inside <- ax >= clip_lo_x &
    ax <= clip_hi_x &
    ay >= clip_lo_y &
    ay <= clip_hi_y
  inside[is.na(inside)] <- FALSE
  lo_x <- ifelse(inside, clip_lo_x + hw, pmin(clip_lo_x + hw, ax))
  hi_x <- ifelse(inside, clip_hi_x - hw, pmax(clip_hi_x - hw, ax))
  lo_y <- ifelse(inside, clip_lo_y + hh, pmin(clip_lo_y + hh, ay))
  hi_y <- ifelse(inside, clip_hi_y - hh, pmax(clip_hi_y - hh, ay))
  # A region narrower than the label leaves nothing to choose; pin to the anchor.
  bad <- !is.finite(lo_x) | !is.finite(hi_x) | lo_x > hi_x
  lo_x[bad] <- ax[bad]
  hi_x[bad] <- ax[bad]
  bad <- !is.finite(lo_y) | !is.finite(hi_y) | lo_y > hi_y
  lo_y[bad] <- ay[bad]
  hi_y[bad] <- ay[bad]
  # The anchor brought inside the bound. Relaxation starts here, so a label
  # with nothing to collide with still comes in from the edge, and the repair
  # rings centre here, as a label at the border has to come in from it anyway.
  hx <- pmin(pmax(ax, lo_x), hi_x)
  hy <- pmin(pmax(ay, lo_y), hi_y)

  ohw <- (obs$x1 - obs$x0) / 2
  ohh <- (obs$y1 - obs$y0) / 2
  ox <- (obs$x0 + obs$x1) / 2
  oy <- (obs$y0 + obs$y1) / 2

  # An obstacle a label cannot escape is not an obstacle -- it is background.
  #
  # This matters because the default obstacle set is "everything that is not a
  # label", which on any real plot includes the **panel background rectangle**.
  # A label inside it collides with it no matter where it goes, so it is
  # permanently unresolvable and its collision force is a constant nudge in an
  # arbitrary direction that drowns out the real ones. Measured on a two-panel
  # scene: 29 of 32 labels unresolved with the panel rect in the set, 0 without.
  #
  # An obstacle is background *for a given label* when it wholly contains that
  # label where it sits. Two cases, and the rule is right for both:
  #
  #   * a panel background, gridline block or facet strip -- the label cannot
  #     leave it, so treating it as an obstacle only injects a constant nudge in
  #     an arbitrary direction;
  #   * a bar or region the label deliberately annotates from the inside, where
  #     pushing the label *out* would be exactly wrong.
  #
  # It is judged on the label's anchor, not its current position, so the set is
  # fixed for the whole solve. Tying it to `max_shift` instead was tried and is
  # worse in a way that is easy to miss: a larger budget makes more obstacles
  # "escapable", so raising `max_shift` re-admitted the panel background and made
  # the result worse (12 unresolved at 10 mm, 22 at 25 mm).
  #
  # Naming an obstacle explicitly via `avoid` does not bypass this. An obstacle
  # that contains the label cannot be avoided by moving the label, whoever asked.
  #
  # Each label also keeps only the obstacles it can reach. Relaxation holds a
  # label within `cap` of its anchor and then clamps it into its bound; the
  # repair rings reach at most the larger of `cap` and the size of the first
  # radius (negative when the padding is) from the clamped anchor. An
  # obstacle that overlaps no box centred in that span never meets the
  # label, so dropping it changes no result, and it takes the solve from
  # labels x obstacles to labels x nearby obstacles. The 1 px slack absorbs
  # rounding in the radial clamp.
  ring_reach <- pmax(cap, abs(pmin(hw, hh)))
  reach_x0 <- pmin(pmin(pmax(ax - cap, lo_x), hi_x), hx - ring_reach) - hw - 1
  reach_x1 <- pmax(pmin(pmax(ax + cap, lo_x), hi_x), hx + ring_reach) + hw + 1
  reach_y0 <- pmin(pmin(pmax(ay - cap, lo_y), hi_y), hy - ring_reach) - hh - 1
  reach_y1 <- pmax(pmin(pmax(ay + cap, lo_y), hi_y), hy + ring_reach) + hh + 1
  live <- lapply(seq_len(nrow(lab)), function(i) {
    if (!nrow(obs)) {
      return(integer(0))
    }
    inside <- obs$x0 <= lab$x0[i] &
      obs$x1 >= lab$x1[i] &
      obs$y0 <= lab$y0[i] &
      obs$y1 >= lab$y1[i]
    reach <- c(reach_x0[i], reach_x1[i], reach_y0[i], reach_y1[i])
    if (!all(is.finite(reach))) {
      return(which(!inside))
    }
    which(
      !inside &
        ox + ohw > reach[1] &
        ox - ohw < reach[2] &
        oy + ohh > reach[3] &
        oy - ohh < reach[4]
    )
  })

  list(
    n = nrow(lab),
    cap = cap,
    hw = hw,
    hh = hh,
    ax = ax,
    ay = ay,
    hx = hx,
    hy = hy,
    lo_x = lo_x,
    hi_x = hi_x,
    lo_y = lo_y,
    hi_y = hi_y,
    ox = ox,
    oy = oy,
    ohw = ohw,
    ohh = ohh,
    live = live
  )
}

# Force relaxation over the problem `st` from `.place_setup()`. Returns the
# best label centres seen, as `list(cx, cy)`.
#
# Overlaps are resolved along the axis of *least* separation (the
# minimum-translation direction), which moves a label out of a collision the
# short way instead of drifting it diagonally.
#
# The best configuration seen is remembered and returned. Relaxation on a
# crowded page does not converge monotonically -- a label that has just come
# clear gets eased back toward its anchor and can re-collide -- so without
# this the answer depends on which point of the oscillation `max_iter` happens
# to land on, and can be worse than an earlier state.
.place_relax <- function(st, max_iter, pull) {
  n <- st$n
  hw <- st$hw
  hh <- st$hh
  ax <- st$ax
  ay <- st$ay
  ox <- st$ox
  oy <- st$oy
  ohw <- st$ohw
  ohh <- st$ohh
  live <- st$live
  cap <- st$cap
  # Resolve collisions to just BEYOND contact. Pushing to exactly zero overlap
  # leaves every separation on a floating-point knife edge, where "do these
  # boxes touch" is decided by the last bit of the arithmetic -- so labels the
  # solver had in fact separated still reported as colliding.
  eps <- 0.5
  pl <- rep(seq_len(n), lengths(live))
  pj <- unlist(live, use.names = FALSE)
  lim_x <- hw[pl] + ohw[pj]
  lim_y <- hh[pl] + ohh[pj]
  cx <- st$hx
  cy <- st$hy
  best_cx <- cx
  best_cy <- cy
  best_pen <- Inf
  for (iter in seq_len(max_iter)) {
    fx <- numeric(n)
    fy <- numeric(n)
    hit_any <- logical(n)
    pen <- 0
    moved <- FALSE
    # Label vs label.
    if (n > 1L) {
      for (i in seq_len(n - 1L)) {
        j <- seq.int(i + 1L, n)
        dx <- cx[j] - cx[i]
        dy <- cy[j] - cy[i]
        ox_ <- (hw[i] + hw[j]) - abs(dx)
        oy_ <- (hh[i] + hh[j]) - abs(dy)
        hit <- which(ox_ > 0 & oy_ > 0)
        for (k in hit) {
          jj <- j[k]
          if (ox_[k] < oy_[k]) {
            push <- sign(dx[k] %||% 0)
            if (push == 0) {
              push <- if ((i + jj) %% 2 == 0) 1 else -1
            }
            fx[i] <- fx[i] - push * (ox_[k] + eps) / 2
            fx[jj] <- fx[jj] + push * (ox_[k] + eps) / 2
          } else {
            push <- sign(dy[k])
            if (push == 0) {
              push <- if ((i + jj) %% 2 == 0) 1 else -1
            }
            fy[i] <- fy[i] - push * (oy_[k] + eps) / 2
            fy[jj] <- fy[jj] + push * (oy_[k] + eps) / 2
          }
          hit_any[i] <- TRUE
          hit_any[jj] <- TRUE
          pen <- pen + min(ox_[k], oy_[k])
          moved <- TRUE
        }
      }
    }
    # Label vs obstacle: only the label yields. Every (label, obstacle) pair
    # is tested at once; the pushes are then added in pair order, one label's
    # after another's, the order a loop over labels would add them in.
    if (length(pl)) {
      dx <- cx[pl] - ox[pj]
      dy <- cy[pl] - oy[pj]
      ox_ <- lim_x - abs(dx)
      oy_ <- lim_y - abs(dy)
      hit <- which(ox_ > 0 & oy_ > 0)
      if (length(hit)) {
        ox_ <- ox_[hit]
        oy_ <- oy_[hit]
        on_x <- ox_ < oy_
        push <- ifelse(on_x, sign(dx[hit]), sign(dy[hit]))
        push[push == 0] <- 1
        step <- push * (ifelse(on_x, ox_, oy_) + eps)
        who <- pl[hit]
        fx <- .place_fold(fx, who[on_x], step[on_x])
        fy <- .place_fold(fy, who[!on_x], step[!on_x])
        hit_any[who] <- TRUE
        for (v in pmin(ox_, oy_)) {
          pen <- pen + v
        }
        moved <- TRUE
      }
    }
    # Score by total overlap DEPTH, not by a count of collisions. A count
    # plateaus -- a label half-buried in an obstacle it cannot escape keeps the
    # tally flat while everything else improves, so the "best" configuration
    # stays pinned to the starting one. Depth falls smoothly and rewards partial
    # progress.
    if (pen < best_pen) {
      best_pen <- pen
      best_cx <- cx
      best_cy <- cy
    }
    if (!moved) {
      break
    }
    # Cool down: big moves early to escape a bad start, small ones late so the
    # configuration settles instead of ringing.
    cool <- 1 - 0.7 * (iter - 1) / max(max_iter - 1, 1)
    # Damped step, plus a spring home applied ONLY to labels that are currently
    # clear.
    #
    # Springing a colliding label as well looks natural and is wrong: the two
    # forces reach equilibrium while the overlap is still positive (push is
    # proportional to the overlap, pull to the displacement), so labels settle
    # permanently touching. Letting the push win outright while a label is in
    # collision, and only easing it home once it is free, converges to actually
    # separated labels.
    home <- ifelse(hit_any, 0, pull * cool)
    cx <- cx + 0.6 * cool * fx - home * (cx - ax)
    cy <- cy + 0.6 * cool * fy - home * (cy - ay)
    # Clamp to the travel budget, radially, so the direction found is kept.
    d <- sqrt((cx - ax)^2 + (cy - ay)^2)
    over <- d > cap
    if (any(over)) {
      f <- cap / d[over]
      cx[over] <- ax[over] + (cx[over] - ax[over]) * f
      cy[over] <- ay[over] + (cy[over] - ay[over]) * f
    }
    # ...and to the page/clip region, so a collision is never resolved by
    # pushing a label out of sight.
    cx <- pmin(pmax(cx, st$lo_x), st$hi_x)
    cy <- pmin(pmax(cy, st$lo_y), st$hi_y)
  }
  list(cx = best_cx, cy = best_cy)
}

# `acc` with each `val` added to `acc[who]`, one at a time in the order
# given, as a loop would add them; `who` runs in non-decreasing order. The
# k-th value of every label is added in one vector step, so the loop runs
# once per value of the busiest label rather than once per value, and each
# label's sum is rounded exactly as the plain loop rounds it.
.place_fold <- function(acc, who, val) {
  if (!length(who)) {
    return(acc)
  }
  rank <- sequence(rle(who)$lengths)
  for (k in split(seq_along(who), rank)) {
    acc[who[k]] <- acc[who[k]] + val[k]
  }
  acc
}

# Whether label `i`, centred at each of the candidate points `px`, `py`,
# would overlap one of the labels `o` (at centres `cx`, `cy`) or one of the
# obstacles `j`. One logical per candidate.
.place_hits <- function(
  st,
  cx,
  cy,
  i,
  px,
  py,
  o = seq_len(st$n)[-i],
  j = st$live[[i]]
) {
  lab_hit <- if (length(o)) {
    colSums(
      abs(outer(cx[o], px, "-")) < (st$hw[o] + st$hw[i]) - 1e-9 &
        abs(outer(cy[o], py, "-")) < (st$hh[o] + st$hh[i]) - 1e-9
    ) >
      0
  } else {
    logical(length(px))
  }
  obs_hit <- if (length(j)) {
    colSums(
      abs(outer(st$ox[j], px, "-")) < (st$ohw[j] + st$hw[i]) - 1e-9 &
        abs(outer(st$oy[j], py, "-")) < (st$ohh[j] + st$hh[i]) - 1e-9
    ) >
      0
  } else {
    logical(length(px))
  }
  lab_hit | obs_hit
}

# Greedy repair. Relaxation is a local method: it slides a label out of the
# collision it is in, and cannot consider that the far side of its anchor was
# free all along. For each label still colliding, try candidate positions on a
# ring of directions and radii around the anchor and take the nearest one that
# is clear -- which is how dedicated label placers work, and what local
# relaxation on its own reliably misses. Returns the centres as
# `list(cx, cy)`.
.place_repair <- function(st, cx, cy) {
  ang <- seq(0, 2 * pi, length.out = 17)[-17]
  # The nearest candidate on the rings around label `i`'s anchor that is
  # clear (of other labels and, with `obstacles`, of the marks too), or NULL.
  ring <- function(i, obstacles) {
    others <- seq_len(st$n)[-i]
    near <- if (obstacles) st$live[[i]] else integer(0)
    # Radii from just-clear to the travel budget. Nearest-first, so a label
    # never moves further than it has to. A wide label clears a neighbour
    # above or below it at about its height, so the rings start there.
    for (rad in seq(min(st$hw[i], st$hh[i]), st$cap, length.out = 12)) {
      px <- st$hx[i] + rad * cos(ang)
      py <- st$hy[i] + rad * sin(ang)
      ok <- which(
        px >= st$lo_x[i] &
          px <= st$hi_x[i] &
          py >= st$lo_y[i] &
          py <= st$hi_y[i]
      )
      if (length(ok)) {
        # Only the labels and obstacles within this ring's reach can meet a
        # candidate on it; the 1 px slack absorbs rounding in the candidate
        # positions. A negative padding can make the first radius negative,
        # which puts its candidates on the far side of the anchor, so the
        # reach is its size.
        o <- others[which(
          abs(cx[others] - st$hx[i]) < abs(rad) + st$hw[others] + st$hw[i] + 1 &
            abs(cy[others] - st$hy[i]) < abs(rad) + st$hh[others] + st$hh[i] + 1
        )]
        j <- near[which(
          abs(st$ox[near] - st$hx[i]) < abs(rad) + st$ohw[near] + st$hw[i] + 1 &
            abs(st$oy[near] - st$hy[i]) < abs(rad) + st$ohh[near] + st$hh[i] + 1
        )]
        ok <- ok[!.place_hits(st, cx, cy, i, px[ok], py[ok], o, j)]
        ok <- ok[!is.na(ok)]
      }
      if (length(ok)) {
        # Among the clear candidates at this radius, the one closest to where
        # relaxation had already pushed the label -- so the two passes agree
        # rather than fight.
        d <- (px[ok] - cx[i])^2 + (py[ok] - cy[i])^2
        return(c(px[ok][which.min(d)], py[ok][which.min(d)]))
      }
    }
    NULL
  }
  for (i in seq_len(st$n)) {
    if (!.place_hits(st, cx, cy, i, cx[i], cy[i])) {
      next
    }
    # Where no spot is clear of everything, one clear of the other labels
    # still beats overprinting them: a label over a mark stays legible.
    at <- ring(i, TRUE)
    if (
      is.null(at) && .place_hits(st, cx, cy, i, cx[i], cy[i], j = integer(0))
    ) {
      at <- ring(i, FALSE)
    }
    if (!is.null(at)) {
      cx[i] <- at[1]
      cy[i] <- at[2]
    }
  }
  list(cx = cx, cy = cy)
}

# Whether each label at centres `cx`, `cy` ends up clear of every other label
# and of every obstacle it can meet.
.place_clear <- function(st, cx, cy) {
  vapply(
    seq_len(st$n),
    function(i) {
      o <- seq_len(st$n)[-i]
      lab_hit <- any(
        abs(cx[o] - cx[i]) < (st$hw[o] + st$hw[i]) &
          abs(cy[o] - cy[i]) < (st$hh[o] + st$hh[i])
      )
      j <- st$live[[i]]
      obs_hit <- length(j) > 0 &&
        any(
          abs(st$ox[j] - cx[i]) < (st$ohw[j] + st$hw[i]) &
            abs(st$oy[j] - cy[i]) < (st$ohh[j] + st$hh[i])
        )
      !(lab_hit || obs_hit)
    },
    logical(1)
  )
}

#' @rdname vl_place
#' @export
vl_repel <- function(
  scene,
  labels = NULL,
  avoid = NULL,
  padding = 1,
  max_shift = 10,
  max_iter = 200,
  pull = 0.1
) {
  scene <- as_vellum_scene(scene)
  sol <- vl_place(scene, labels, avoid, padding, max_shift, max_iter, pull)
  if (!nrow(sol)) {
    return(scene)
  }
  for (nm in unique(sol$name)) {
    if (!nzchar(nm)) {
      next # an unnamed node cannot be addressed, so it cannot be moved
    }
    node <- vl_get_node(scene, nm)
    if (is.null(node)) {
      next
    }
    s <- sol[sol$name == nm, , drop = FALSE]
    s <- s[order(s$index), , drop = FALSE]
    # The shift is applied as a compound `<original> + <mm>` unit. That is the
    # whole reason this works in any coordinate system: an absolute offset is
    # added at render, after the base unit has resolved, so the label keeps its
    # data anchor and moves by exactly the distance the solver asked for.
    nx <- vctrs::vec_recycle(node@x, nrow(s))
    ny <- vctrs::vec_recycle(node@y, nrow(s))
    scene <- vl_edit_node(
      scene,
      nm,
      x = nx + vl_unit(s$dx, "mm"),
      y = ny + vl_unit(s$dy, "mm")
    )
  }
  scene
}

#' Find the largest empty rectangle in a scene
#'
#' Answers "where is there room?" — for a legend, an annotation, a watermark, or
#' anything else that has to go somewhere the marks are not.
#'
#' Occupancy is rasterised onto a grid and the answer is exact *on that grid*.
#' The approximation is deliberate: the exact maximal empty rectangle over n
#' boxes is superquadratic, and nothing is placed to sub-pixel tolerance. Raise
#' `grid` to trade time for precision. Boxes are rounded outward, so the result
#' is conservative — it will never claim space that is in fact occupied.
#'
#' Points count one box per point, their stroke included, so a scatter
#' leaves room between its points; lines and segments count short runs along
#' each piece, about one grid cell long and as wide as the stroke (a mitred
#' join's spike included), so the room beside a diagonal line is free. Every
#' other grob counts its whole box: a polygon, a path or a raster occupies
#' its bounding box, a text label its box.
#'
#' @inheritParams vl_place
#' @param within Region to search, as `c(x0, y0, x1, y1)` in `npc` of the page.
#'   Defaults to the whole page.
#' @param grid Grid resolution (cells across the longer side).
#' @param units Unit of the returned rectangle: `"npc"` (default) or `"mm"`.
#' @param unit `r lifecycle::badge("deprecated")` Use `units`.
#' @return A named numeric `c(x0, y0, x1, y1)`, in `units`, using the usual
#'   y-grows-up convention. All zeros if there is no free space.
#' @examples
#' set.seed(1)
#' s <- vl_scene(4, 3, dpi = 96, bg = "white") |>
#'   vl_draw(vl_points_grob(runif(40) * 0.5, runif(40),
#'                    gp = vl_gpar(fill = "steelblue", col = NA)))
#' vl_empty_region(s)
#' @export
vl_empty_region <- function(
  scene,
  avoid = NULL,
  within = NULL,
  grid = 200,
  units = c("npc", "mm"),
  unit = lifecycle::deprecated()
) {
  units <- .renamed_arg(
    unit,
    units,
    !missing(units),
    "vl_empty_region",
    "unit",
    "units"
  )
  units <- match.arg(units, c("npc", "mm"))
  scene <- as_vellum_scene(scene)
  nodes <- .resolved_nodes(scene)
  b <- .scene_to_backend(scene)
  d <- b$dim()
  w <- d[1]
  h <- d[2]
  keep <- .pick_nodes(nodes, avoid, rep(TRUE, nrow(nodes)))
  nodes <- nodes[keep, , drop = FALSE]

  reg <- within %||% c(0, 1, 0, 1)[c(1, 3, 2, 4)]
  if (length(reg) != 4L) {
    cli::cli_abort("{.arg within} must be {.code c(x0, y0, x1, y1)}.")
  }
  # npc (y up) -> device px (y down).
  dev <- c(reg[1] * w, (1 - reg[4]) * h, reg[3] * w, (1 - reg[2]) * h)
  ar <- (dev[3] - dev[1]) / max(dev[4] - dev[2], 1e-9)
  nx <- max(1L, as.integer(if (ar >= 1) grid else grid * ar))
  ny <- max(1L, as.integer(if (ar >= 1) grid / ar else grid))
  # Runs along a line one grid cell long resolve it as finely as the grid can;
  # never under a pixel, so a tiny `within` does not cut a long line into
  # millions of runs.
  cell <- max(1, min((dev[3] - dev[1]) / nx, (dev[4] - dev[2]) / ny))
  occ <- .occupancy_boxes(nodes, b, dev, cell)
  boxes <- if (nrow(occ)) {
    as.numeric(t(as.matrix(occ)))
  } else {
    numeric(0)
  }
  r <- rs_largest_empty_rect(boxes, dev, nx, ny)
  if (all(r == 0)) {
    return(c(x0 = 0, y0 = 0, x1 = 0, y1 = 0))
  }
  out <- c(x0 = r[1] / w, y0 = 1 - r[4] / h, x1 = r[3] / w, y1 = 1 - r[2] / h)
  if (units == "mm") {
    out <- out * c(w, h, w, h) / scene@dpi * 25.4
  }
  out
}

#' Hull of a point set
#'
#' `vl_hull()` returns the convex hull, or a concave one that follows the point
#' set more closely — useful for outlining a cluster, or for building an
#' exclusion zone that annotations should avoid.
#'
#' The concave hull digs into the convex hull, replacing an edge with two edges
#' through the nearest unused point whenever the edge is long relative to the
#' detour. `concavity` is that threshold, and **larger means more convex**:
#'
#' * `Inf` (the default) is exactly the convex hull.
#' * `8` follows the points loosely.
#' * `4` is a good tight outline for a scattered cluster.
#' * Below about `3` the boundary starts to self-intersect.
#'
#' Self-intersection is inherent to the method, not a defect to be fixed here —
#' a boundary that threads between interior points has to cross itself
#' eventually. Inspect the result if you push it hard.
#'
#' @param x,y Point coordinates (plain numerics, in whatever space you are
#'   working in — the hull is scale-free).
#' @param concavity Threshold as above; larger is more convex, and `Inf` (the
#'   default) is the convex hull.
#' @return A data frame of the hull ring's `x`/`y`, in order, ready for
#'   [vl_polygon_grob()]. The ring is not closed (the last point does not repeat
#'   the first).
#' @examples
#' set.seed(1)
#' pts <- data.frame(x = runif(40), y = runif(40))
#' h <- vl_hull(pts$x, pts$y)
#' vl_scene(3, 3, dpi = 96, bg = "white") |>
#'   vl_draw(vl_polygon_grob(h$x, h$y, gp = vl_gpar(fill = "#DCE7F5", col = "steelblue"))) |>
#'   vl_draw(vl_points_grob(pts$x, pts$y, gp = vl_gpar(fill = "grey25", col = NA)))
#' @export
vl_hull <- function(x, y, concavity = Inf) {
  x <- as.numeric(x)
  y <- as.numeric(y)
  n <- min(length(x), length(y))
  if (n == 0L) {
    return(data.frame(x = numeric(0), y = numeric(0)))
  }
  i <- rs_hull(x[seq_len(n)], y[seq_len(n)], as.numeric(concavity))
  data.frame(x = x[i], y = y[i])
}

#' Buffer a polygon outward
#'
#' Grows a ring by `width` in every direction — the exclusion zone around a
#' region, the halo around a cluster outline, the standoff a leader line should
#' keep.
#'
#' Corners are rounded, which is what a standoff usually wants and what keeps the
#' result well-defined at sharp angles (a mitred corner runs away to infinity as
#' the angle closes).
#'
#' **On concave rings:** the offset boundary of a concave polygon can cross
#' itself where the buffer is wider than a local feature. This function offsets
#' the ring and does not repair that, because repairing it is a boolean union —
#' see [vl_path_op()]. Buffering a convex ring, or buffering by less than the
#' narrowest feature, is always well-behaved. Passing the result through
#' [vl_hull()] is a crude but effective fix when it is not.
#'
#' @param x,y The ring's coordinates, in order and not closed.
#' @param width Distance to grow by, in the same units as `x`/`y`.
#' @param arc Points per quarter-turn on rounded corners. More is smoother.
#' @return A data frame of the buffered ring's `x`/`y`.
#' @examples
#' tri <- data.frame(x = c(0.3, 0.7, 0.5), y = c(0.3, 0.35, 0.7))
#' buf <- vl_buffer(tri$x, tri$y, 0.08)
#' vl_scene(3, 3, dpi = 96, bg = "white") |>
#'   vl_draw(vl_polygon_grob(buf$x, buf$y, gp = vl_gpar(fill = "#F3E0DA", col = NA))) |>
#'   vl_draw(vl_polygon_grob(tri$x, tri$y, gp = vl_gpar(fill = "tomato", col = NA)))
#' @export
vl_buffer <- function(x, y, width, arc = 6) {
  x <- as.numeric(x)
  y <- as.numeric(y)
  n <- min(length(x), length(y))
  if (n < 3L || !is.finite(width) || width == 0) {
    return(data.frame(x = x[seq_len(n)], y = y[seq_len(n)]))
  }
  x <- x[seq_len(n)]
  y <- y[seq_len(n)]
  # Orientation decides which side is "out": offset along the outward normal, so
  # a clockwise ring is not silently shrunk.
  area2 <- sum(x * c(y[-1], y[1]) - c(x[-1], x[1]) * y)
  sgn <- if (area2 < 0) -1 else 1
  ox <- numeric(0)
  oy <- numeric(0)
  arc <- max(1L, as.integer(arc))
  for (i in seq_len(n)) {
    p <- if (i == 1L) n else i - 1L
    nx_ <- if (i == n) 1L else i + 1L
    # Outward normals of the two edges meeting at vertex i.
    e1 <- .unit_normal(x[i] - x[p], y[i] - y[p], sgn)
    e2 <- .unit_normal(x[nx_] - x[i], y[nx_] - y[i], sgn)
    a1 <- atan2(e1[2], e1[1])
    a2 <- atan2(e2[2], e2[1])
    # Sweep the shorter way round from one normal to the other; a straight
    # vertex sweeps nothing and contributes a single point.
    d <- ((a2 - a1 + pi) %% (2 * pi)) - pi
    steps <- max(1L, as.integer(ceiling(abs(d) / (pi / 2) * arc)))
    t <- seq(0, d, length.out = steps + 1L)
    ox <- c(ox, x[i] + width * cos(a1 + t))
    oy <- c(oy, y[i] + width * sin(a1 + t))
  }
  data.frame(x = ox, y = oy)
}

# Outward unit normal of the edge (dx, dy) for a ring of orientation `sgn`.
.unit_normal <- function(dx, dy, sgn) {
  len <- sqrt(dx * dx + dy * dy)
  if (len <= 0) {
    return(c(0, 0))
  }
  c(sgn * dy / len, -sgn * dx / len)
}

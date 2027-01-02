# --- editing ----------------------------------------------------------------

#' Inspect and edit a scene by node name
#'
#' `vl_node_names()` lists the names in a scene. `vl_get_node()` returns the first node
#' with a given name. `vl_edit_node()` returns a new scene with that node's
#' properties updated (copy-on-modify).
#'
#' `vl_edit_node()` takes values the way the grob constructors do: a bare number
#' for a position or size is read in `default_units` (millimetres for a point,
#' hexagon or loop `size`, a loop `foot`, and a line's caps and offset, as in
#' the constructors), and an extent must not be negative. The edited grob must
#' still describe a consistent set of elements, so changing how many points a
#' grob draws means giving every per-element property (`x`, `y`, `size`, ...)
#' the new length; a mismatch is an error at the edit, not later at render.
#'
#' A batched grob (rect, roundrect, circle, point, hexagon, sector, segment or
#' loop) takes its style as its constructor does: `col =`, `fill =`, `lwd =`,
#' `lty =` and `alpha =` set one value or one per element, and a value in a new
#' `gp` replaces the per-element ones for its field (a per-element vector in
#' `gp` becomes them). A text grob takes `col =`, `alpha =`, `fontsize =`,
#' `fontface =` and `fontfamily =` per label the same way.
#'
#' @param scene A [vl_scene()] (or anything with an [as_vellum_scene()] method).
#' @param name A node name, one string (set via the `name` argument of a grob/viewport).
#' @param ... Properties to set, e.g. `gp = vl_gpar(col = "red")`.
#' @param all `FALSE` (the default) edits the first node named `name`; `TRUE`
#'   edits every node with that name, as grid's `editGrob(global = TRUE)` does.
#' @param default_units The unit a bare number is read in, as in the grob
#'   constructors.
#' @return `vl_node_names()`: character. `vl_get_node()`: a node. `vl_edit_node()`: a
#'   `vellum_scene`.
#' @export
vl_node_names <- function(scene) {
  root <- .materialize(as_vellum_scene(scene))
  # Recurse returning each subtree's names, concatenated — avoids growing a
  # vector one element at a time via `<<-` (that is O(n^2) over the tree).
  walk <- function(node) {
    nm <- .node_name(node)
    c(
      if (!is.null(nm)) nm else character(0),
      unlist(lapply(.node_children(node), walk), use.names = FALSE)
    )
  }
  unlist(lapply(root@children, walk), use.names = FALSE) %||% character(0)
}

#' @rdname vl_node_names
#' @export
vl_get_node <- function(scene, name) {
  .check_node_name(name)
  root <- .materialize(as_vellum_scene(scene))
  p <- .find_path(root, name)
  if (is.null(p)) {
    cli::cli_abort("No node named {.val {name}}.")
  }
  .get_at(root, p)
}

#' @rdname vl_node_names
#' @export
vl_edit_node <- function(scene, name, ..., all = FALSE, default_units = "npc") {
  .check_node_name(name)
  scene <- as_vellum_scene(scene)
  du <- .check_default_units(default_units)
  if (!rlang::is_bool(all)) {
    cli::cli_abort("{.arg all} must be {.code TRUE} or {.code FALSE}.")
  }
  props <- list(...)
  if (length(props) && (is.null(names(props)) || !all(nzchar(names(props))))) {
    cli::cli_abort("Every property in {.arg ...} must be named.")
  }
  # Reuse the memoised materialised tree (same gtree objects, so unchanged
  # subtrees keep their `nid` across the edit -> repaint-boundary cache hits).
  root <- .materialize_cached(scene, .scene_cid(scene))
  paths <- if (all) .find_paths(root, name) else list(.find_path(root, name))
  if (!length(paths) || is.null(paths[[1L]])) {
    cli::cli_abort("No node named {.val {name}}.")
  }
  call <- rlang::current_env()
  edit <- function(nd) .edit_props(nd, props, du, call = call)
  # An edit replaces one node and rebuilds only its ancestors, so the paths of
  # the other matches stay valid from one edit to the next.
  for (p in paths) {
    root <- .modify_at(root, p, edit)
  }
  # Return an immutable (materialised) scene; the builder env is untouched.
  .scene_with_root(scene, root)
}

# Unit properties whose bare numbers the constructors read in millimetres,
# whatever `default_units` says (see the *Units* section of `?grob`).
.edit_mm_props <- c("size", "foot")

# Properties typed `class_any` that the constructors nevertheless store as a
# unit, per grob class: the unit a bare number is read in, `NA` for
# `default_units`. Other `class_any` and plain numeric properties (a text
# path's `offset` is a number of points) keep whatever they are given.
.edit_free_units <- list(
  grob_lines = c(start_cap = "mm", end_cap = "mm", offset = "mm"),
  grob_segments = c(start_cap = "mm", end_cap = "mm", offset = "mm"),
  grob_hexagon = c(width = NA, height = NA)
)

# Lengths that the constructors require to be non-negative.
.edit_extent_props <- c("width", "height", "r", "r0", "r1", "size", "foot")

# Set `props` on `node` with the checks the grob constructors make: a bare
# number becomes a unit, an extent must not be negative, and the per-element
# vectors must still agree on the element count. Without this, `S7::set_props()`
# rejects a number the constructor accepts and lets an element-count mismatch
# through to the render.
.edit_props <- function(node, props, du, call) {
  cls <- S7::S7_class(node)
  # a batched grob also takes its per-element style (`col =` for `ecol`)
  own <- names(cls@properties)
  styles <- sub("^e", "", intersect(paste0("e", .all_elem_fields), own))
  unknown <- setdiff(names(props), c(own, styles))
  if (length(unknown)) {
    # A viewport property given to a node that carries a viewport is one to
    # set on that node's `vp`: a pushed viewport's name finds the gtree that
    # holds it, and a grob drawn with `vp =` keeps its viewport in `vp`.
    vp_hint <- if (
      "vp" %in%
        own &&
        S7::S7_inherits(node@vp, class_viewport) &&
        any(unknown %in% names(class_viewport@properties))
    ) {
      node_name <- .node_name(node)
      if (S7::S7_inherits(node, gtree)) {
        c(
          i = "{.val {node_name}} names a viewport: edit it with {.code vp = vl_viewport(...)}."
        )
      } else {
        c(
          i = "{.val {node_name}} has its own viewport: edit it with {.code vp = vl_viewport(...)}."
        )
      }
    }
    cli::cli_abort(
      c(
        "{.arg {unknown}} {?is/are} not {?a property/properties} of {.cls {attr(cls, 'name')}}.",
        vp_hint
      ),
      call = call
    )
  }
  if (!S7::S7_inherits(node, grob)) {
    return(do.call(S7::set_props, c(list(node), props)))
  }
  for (nm in names(props)) {
    def <- cls@properties[[nm]]
    v <- props[[nm]]
    if (is.null(def) || is.null(v) || vl_is_unit(v)) {
      next
    }
    is_unit_prop <- inherits(def$class, "S7_S3_class") &&
      identical(def$class$class, "vellum_unit")
    free <- .edit_free_units[[attr(cls, "name")]]
    # A unit property gets the constructor's error for a non-number; a free
    # one (a line's caps) converts only a number, as its constructor does.
    if (is_unit_prop) {
      units <- if (nm %in% .edit_mm_props) "mm" else du
    } else if (nm %in% names(free) && is.numeric(v)) {
      units <- free[[nm]]
      if (is.na(units)) units <- du
    } else {
      next
    }
    props[[nm]] <- .as_unit_arg(v, nm, units, call = call)
  }
  for (nm in intersect(names(props), .edit_extent_props)) {
    if (vl_is_unit(props[[nm]])) .check_extent(props[[nm]], nm, call = call)
  }
  # A rounded rect's turn is checked as its constructor checks it, and an
  # upright one records none, as the constructor leaves it.
  if (S7::S7_inherits(node, grob_roundrect) && "rot" %in% names(props)) {
    props["rot"] <- list(.check_rot(props$rot, call = call))
  }
  props <- .edit_elem_style(node, props, call)
  node <- do.call(S7::set_props, c(list(node), props))
  node <- .check_edited_lengths(node, names(props), call)
  # An arrow's fill is one colour or one per element, as in the constructors.
  if ("arrow" %in% S7::prop_names(node) && !is.null(node@arrow$fill)) {
    n <- if (S7::S7_inherits(node, grob_lines)) 1L else .batch_n(node)
    .check_arrow_fill(node@arrow, n, call = call)
  }
  node
}

# The style a batched grob takes per element (`efill`, `ecol`, `elwd`,
# `elty`, `ealpha`, and a text grob's `efontsize`, `efontface`,
# `efontfamily`). It is edited as the constructors take it: `col =`,
# `fill =`, `lwd =`, `lty =` and `alpha =` (one value, or one per element),
# or a new `gp`, whose value for a field replaces the per-element ones; a
# per-element vector in it becomes them. The element count is the edit's own
# when it changes the geometry too.
.edit_elem_style <- function(node, props, call) {
  own <- intersect(paste0("e", .all_elem_fields), S7::prop_names(node))
  if (!length(own)) {
    return(props)
  }
  fields <- sub("^e", "", own)
  given <- props[intersect(fields, names(props))]
  props[names(given)] <- NULL
  for (e in intersect(own, names(props))) {
    v <- props[[e]]
    f <- sub("^e", "", e)
    if (!is.null(v)) {
      if (identical(f, "lty") && !is.list(v)) {
        v <- as.list(v)
        props[[e]] <- v
      }
      .check_elem_field(v, f, f, call = call)
    }
  }
  if (is.null(props$gp) && !length(Filter(Negate(is.null), given))) {
    return(props)
  }
  new_gp <- !is.null(props$gp)
  gp <- props$gp %||% node@gp
  stroke_only <- S7::S7_inherits(node, grob_segments)
  st <- .elem_style(
    gp,
    .edit_target_n(node, props, call),
    col = given$col,
    fill = given$fill,
    lwd = given$lwd,
    lty = given$lty,
    alpha = given$alpha,
    fontsize = given$fontsize,
    fontface = given$fontface,
    fontfamily = given$fontfamily,
    fields = fields,
    # a segment's explicit style strokes each segment on its own, as in
    # `vl_segments_grob()`
    own = if (stroke_only) fields else character(),
    call = call
  )
  props$gp <- st$gp
  for (f in fields) {
    e <- paste0("e", f)
    if (e %in% names(props)) {
      next
    }
    if (!is.null(st[[f]])) {
      props[[e]] <- st[[f]]
    } else if (
      !is.null(given[[f]]) ||
        (new_gp && !is.null(S7::prop(gp, f)))
    ) {
      # A value given, or one in a new gp, replaces the per-element ones; the
      # grob's own gp may hold a base size (a text grob's) alongside them.
      props[e] <- list(NULL)
    }
  }
  props
}

# The element count an edit leaves a batched grob with: the length its edited
# per-element properties agree on, else the grob's own.
.edit_target_n <- function(node, props, call) {
  elems <- if (S7::S7_inherits(node, grob_text)) {
    c("x", "y")
  } else {
    .batch_props[[attr(S7::S7_class(node), "name")]]
  }
  sizes <- vapply(
    props[intersect(names(props), elems)],
    function(v) if (is.null(v)) 1L else .vsize(v),
    1L
  )
  sizes <- unique(sizes[sizes != 1L])
  if (length(sizes) == 1L) sizes else .batch_n(node, call = call)
}

# Recheck a grob's element count after an edit, the way the constructor counts
# it. A per-element property the edit leaves alone and that holds one value for
# every element (a scalar the constructor recycled, such as a default `shape`)
# follows the new count; one that varies must be edited along with the others.
# `keys` and `meta` must match the new count unless they are length 1.
.check_edited_lengths <- function(node, edited, call) {
  cls_name <- attr(S7::S7_class(node), "name")
  elems <- if (S7::S7_inherits(node, grob_text)) {
    c("x", "y")
  } else if (!is.null(.batch_props[[cls_name]])) {
    .batch_props[[cls_name]]
  } else if (all(c("x", "y") %in% S7::prop_names(node))) {
    c("x", "y")
  }
  if (is.null(elems) || !length(intersect(edited, c(elems, "label")))) {
    return(node)
  }
  vals <- lapply(elems, function(nm) S7::prop(node, nm))
  names(vals) <- elems
  sizes <- vapply(vals, function(v) if (is.null(v)) 1L else .vsize(v), 1L)
  target <- sizes[intersect(edited, elems)]
  target <- unique(target[target != 1L])
  if (length(target) == 1L) {
    for (nm in setdiff(elems, edited)) {
      v <- vals[[nm]]
      if (
        !is.null(v) &&
          !sizes[[nm]] %in% c(1L, target) &&
          vctrs::vec_unique_count(v) == 1L
      ) {
        vals[[nm]] <- vctrs::vec_slice(v, 1L)
      }
    }
  }
  n <- if (S7::S7_inherits(node, grob_text)) {
    .text_n(node@label, vals$x, vals$y, call = call)
  } else {
    .elem_n(vals, call = call)
  }
  upd <- list()
  for (nm in elems) {
    v <- vals[[nm]]
    if (!is.null(v) && .vsize(v) != n) {
      upd[[nm]] <- vctrs::vec_recycle(v, n)
    }
  }
  # The per-element style comes one value per element; a set that holds one
  # value follows the new count.
  for (nm in intersect(paste0("e", .all_elem_fields), S7::prop_names(node))) {
    v <- S7::prop(node, nm)
    if (is.null(v) || length(v) == n) {
      next
    }
    if (length(unique(v)) == 1L) {
      upd[[nm]] <- rep_len(v, n)
    } else {
      .check_elem_len(v, n, sub("^e", "", nm), call)
    }
  }
  if (!is.null(node@keys)) {
    .check_elem_len(node@keys, n, "keys", call)
    if (length(node@keys) != n) upd$keys <- rep_len(node@keys, n)
  }
  if (!is.null(node@meta)) {
    m <- node@meta
    len <- if (is.data.frame(m)) nrow(m) else length(m)
    .check_elem_len(seq_len(len), n, "meta", call)
    if (len != n) upd$meta <- .recycle_meta(m, n, call = call)
  }
  if (length(upd)) do.call(S7::set_props, c(list(node), upd)) else node
}

# Derive a scene value carrying a new tree, by *rebuilding* it rather than
# writing into it. Same reason as `.modify_at()`: `S7::set_props(scene, root =)`
# has to duplicate the old scene first, and duplicating it deep-copies the tree
# hanging off its `root` attribute — O(nodes), ~130ms on a 20k-grob scene, where
# constructing a fresh scene just stores the pointer. The id lives in `@cid`.
.scene_with_root <- function(scene, root) {
  vellum_scene(
    width = attr(scene, "width", exact = TRUE),
    height = attr(scene, "height", exact = TRUE),
    dpi = attr(scene, "dpi", exact = TRUE),
    bg = attr(scene, "bg", exact = TRUE),
    root = root,
    bstate = NULL,
    cid = .new_scene_id(),
    title = attr(scene, "title", exact = TRUE),
    desc = attr(scene, "desc", exact = TRUE),
    a11y_prefix = attr(scene, "a11y_prefix", exact = TRUE)
  )
}

# Tree navigation over the immutable gtree. S7 stores properties as attributes,
# so these read them directly: `S7_inherits()` + `prop_names()` + `@` costs ~5us
# per node, which is the whole cost of a `.find_path()` walk over a large tree
# (~120ms at 20k nodes vs ~12ms here). Only a gtree carries `children`, and only
# a grob carries `name`, so the attribute read is the type test.
.node_children <- function(node) {
  attr(node, "children", exact = TRUE) %||% list()
}
.node_name <- function(node) attr(node, "name", exact = TRUE)

.get_at <- function(node, path) {
  if (length(path) == 0L) {
    return(node)
  }
  .get_at(node@children[[path[[1]]]], path[-1])
}
# Rebuild the gtrees on `path` around an edited node. Each is built *fresh* from
# its own properties rather than written into with `node@children[[i]] <- ...`:
# assigning a new list into an existing S7 object makes R duplicate that object,
# and duplicating it deep-copies the whole children list (every sibling grob).
# That made an edit O(siblings) — ~125ms on a 20k-grob parent — where
# constructing a new node just stores the pointer (~0.3ms, O(depth)). Every gtree
# property must be carried over here; `test-edit.R` fails if one is dropped.
# The re-stamped `nid` marks the subtree content as changed, so a cached repaint
# boundary on/above the edit invalidates while unchanged off-path siblings keep
# their `nid` (structural sharing) and stay cached.
.modify_at <- function(node, path, f) {
  if (length(path) == 0L) {
    return(.restamp_nid(f(node)))
  }
  i <- path[[1]]
  kids <- attr(node, "children", exact = TRUE)
  kids[[i]] <- .modify_at(kids[[i]], path[-1], f)
  gtree(
    name = attr(node, "name", exact = TRUE),
    gp = attr(node, "gp", exact = TRUE),
    vp = attr(node, "vp", exact = TRUE),
    id = attr(node, "id", exact = TRUE),
    role = attr(node, "role", exact = TRUE),
    keys = attr(node, "keys", exact = TRUE),
    meta = attr(node, "meta", exact = TRUE),
    children = kids,
    nid = .new_scene_id()
  )
}
.restamp_nid <- function(node) {
  if (S7::S7_inherits(node, gtree)) {
    node@nid <- .new_scene_id()
  }
  node
}
# A node name to look up: one non-missing string. An unnamed node's name is
# NULL, so a NULL `name` would match every unnamed node.
.check_node_name <- function(name, call = rlang::caller_env()) {
  if (!rlang::is_string(name)) {
    cli::cli_abort(
      "{.arg name} must be a single string, not {.obj_type_friendly {name}}.",
      call = call
    )
  }
}

# Every path to a node named `name`, in drawing order. A match's own subtree
# is searched too, as grid's `editGrob(global = TRUE)` reaches nested grobs.
.find_paths <- function(node, name) {
  here <- if (identical(.node_name(node), name)) list(integer(0))
  ch <- .node_children(node)
  below <- lapply(seq_along(ch), function(i) {
    lapply(.find_paths(ch[[i]], name), function(p) c(i, p))
  })
  c(here, unlist(below, recursive = FALSE))
}
.find_path <- function(node, name) {
  if (identical(.node_name(node), name)) {
    return(integer(0))
  }
  ch <- .node_children(node)
  for (i in seq_along(ch)) {
    p <- .find_path(ch[[i]], name)
    if (!is.null(p)) return(c(i, p))
  }
  NULL
}

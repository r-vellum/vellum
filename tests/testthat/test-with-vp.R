# A leaf grob's own viewport: pushed and popped around the grob, a named one
# opening a panel (VL-24), and the cleanup surviving early returns and errors
# (VL-25).

test_that("a leaf grob with a named viewport compiles (VL-24)", {
  vp <- vl_viewport(name = "p", x = 0.75, width = 0.5)
  s <- vl_scene(4, 2) |> draw(points_grob(0.5, 0.5, key = "a", vp = vp))
  svg <- scene_svg(s)
  expect_match(svg, 'data-vellum-panel="p"', fixed = TRUE)
  expect_identical(scene_model(s)$elements$panel, "p")
  # pannable is passed through, as for a gtree's viewport
  vp2 <- vl_viewport(name = "p", x = 0.75, width = 0.5, pannable = TRUE)
  s2 <- vl_scene(4, 2) |> draw(points_grob(0.5, 0.5, key = "a", vp = vp2))
  s3 <- vl_scene(4, 2) |>
    push(vp2) |>
    draw(points_grob(0.5, 0.5, key = "a")) |>
    pop()
  g <- function(svg) regmatches(svg, regexpr("<g[^>]*data-vellum-panel[^>]*>", svg))
  expect_identical(g(scene_svg(s2)), g(scene_svg(s3)))
})

# Draw `g`, then a keyed sibling rect at the root; the sibling must land where it
# does on its own, carry no metadata of `g`, and sit in no panel group.
expect_sibling_clean <- function(g) {
  after <- rect_grob(0.5, 0.5, width = 0.2, height = 0.2, key = "after")
  s <- vl_scene(4, 2, dpi = 100) |> draw(g) |> draw(after)
  ref <- vl_scene(4, 2, dpi = 100) |> draw(after)
  m <- scene_model(s)$elements
  r <- scene_model(ref)$elements
  expect_equal(m$x0[m$key == "after"], r$x0)
  expect_true(is.na(m$panel[m$key == "after"]))
  svg <- scene_svg(s)
  tag <- regmatches(svg, regexpr('<[^>]*data-key="after"[^>]*>', svg))
  expect_no_match(tag, "data-id", fixed = TRUE)
  doc <- xml2::read_xml(svg)
  node <- xml2::xml_find_first(doc, '//*[@data-key="after"]')
  expect_length(xml2::xml_find_all(node, "ancestor::*[@data-vellum-panel]"), 0L)
}

test_that("every early return in a text grob still pops its viewport (VL-25)", {
  vp <- vl_viewport(name = "p", x = 0.75, width = 0.5, height = 0.5)
  # text path with fewer than two points
  expect_sibling_clean(text_path_grob("hi", x = 0.5, y = 0.5, vp = vp, id = "TP"))
  # rich (md) label: its normal path returns from inside the body
  expect_sibling_clean(text_grob(md("**hi**"), vp = vp, id = "MD"))
  # rich label with no positions
  expect_sibling_clean(text_grob(md("hi"), x = numeric(0), y = numeric(0), vp = vp, id = "MD0"))
  # plain label with no positions
  expect_sibling_clean(text_grob(character(0), vp = vp, id = "T0"))
  # no viewport: only the metadata must not leak
  expect_sibling_clean(text_grob(character(0), id = "EMPTY"))
  expect_sibling_clean(text_grob(md("hi"), id = "MDNOVP"))
  # the plain path, for comparison
  expect_sibling_clean(text_grob("hi", vp = vp, id = "T"))
})

test_that(".with_vp() cleans up in order on return and on error (VL-25)", {
  log <- character()
  sc <- new.env()
  sc$set_meta <- function(...) log <<- c(log, paste0("meta:", paste(c(...), collapse = "|")))
  sc$push_viewport <- function(...) {
    log <<- c(log, "push")
    1L
  }
  sc$begin_panel <- function(name, pannable) log <<- c(log, paste0("begin:", name))
  sc$end_panel <- function() log <<- c(log, "end")
  sc$pop_viewport <- function(n) log <<- c(log, "pop")
  node <- rect_grob(vp = vl_viewport(name = "p"), id = "R")
  f <- function() {
    vellum:::.with_vp(node, sc, {
      log <<- c(log, "body")
      return("early")
      log <<- c(log, "unreached")
    })
    "late"
  }
  expect_identical(f(), "early")
  expect_identical(
    log,
    c("meta:R||", "push", "begin:p", "body", "end", "pop", "meta:||")
  )
  log <- character()
  expect_error(vellum:::.with_vp(node, sc, stop("boom")), "boom")
  expect_identical(
    log,
    c("meta:R||", "push", "begin:p", "end", "pop", "meta:||")
  )
})

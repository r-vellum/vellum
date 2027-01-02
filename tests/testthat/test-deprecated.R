# The old export names and the vl_ functions that replace them.
deprecated_names <- c(
  as_dml = "vl_as_dml",
  as_mask = "vl_as_mask",
  as_scene_spec = "vl_as_scene_spec",
  bezier_grob = "vl_bezier_grob",
  circle_grob = "vl_circle_grob",
  contour_grob = "vl_contour_grob",
  datashade = "vl_datashade",
  datashade_lines = "vl_datashade_lines",
  datashade_segments = "vl_datashade_segments",
  describe = "vl_describe",
  display = "vl_display",
  draw = "vl_draw",
  dynspread = "vl_dynspread",
  edit_node = "vl_edit_node",
  element_geometry = "vl_element_geometry",
  font_check = "vl_font_check",
  font_pin = "vl_font_pin",
  from_scene_spec = "vl_from_scene_spec",
  get_node = "vl_get_node",
  grid_layout = "vl_grid_layout",
  grobheight = "vl_grob_height",
  grobwidth = "vl_grob_width",
  hexagon_grob = "vl_hexagon_grob",
  hit_test = "vl_hit_test",
  is_unit = "vl_is_unit",
  linear_gradient = "vl_linear_gradient",
  lines_grob = "vl_lines_grob",
  loop_grob = "vl_loop_grob",
  md = "vl_md",
  new_text_grob = "new_vl_text_grob",
  node_names = "vl_node_names",
  path_grob = "vl_path_grob",
  pdf_pages = "vl_pdf_pages",
  plotmath = "vl_plotmath",
  points_grob = "vl_points_grob",
  polygon_grob = "vl_polygon_grob",
  pop = "vl_pop",
  pptx_pages = "vl_pptx_pages",
  profile_render = "vl_profile_render",
  push = "vl_push",
  radial_gradient = "vl_radial_gradient",
  raster_grob = "vl_raster_grob",
  rect_grob = "vl_rect_grob",
  render = "vl_render",
  render_all = "vl_render_all",
  render_grid = "vl_render_grid",
  roundrect_grob = "vl_roundrect_grob",
  scene_diff = "vl_scene_diff",
  scene_display_list = "vl_scene_display_list",
  scene_fonts = "vl_scene_fonts",
  scene_hash = "vl_scene_hash",
  scene_inset = "vl_scene_inset",
  scene_model = "vl_scene_model",
  scene_pdf = "vl_scene_pdf",
  scene_png = "vl_scene_png",
  scene_raster = "vl_scene_raster",
  scene_read = "vl_scene_read",
  scene_stats = "vl_scene_stats",
  scene_svg = "vl_scene_svg",
  scene_write = "vl_scene_write",
  sector_grob = "vl_sector_grob",
  segments_grob = "vl_segments_grob",
  sketch = "vl_sketch",
  spline_grob = "vl_spline_grob",
  spread = "vl_spread",
  stroke_to_path = "vl_stroke_to_path",
  style = "vl_style",
  svg_grob = "vl_svg_grob",
  tex = "vl_tex",
  text_grob = "vl_text_grob",
  text_path_grob = "vl_text_path_grob",
  why_size = "vl_why_size"
)

test_that("every export starts with vl_ or is a deprecated alias of one", {
  ns <- getNamespaceExports("vellum")
  kept <- c("as_vellum", "as_vellum_pages", "as_vellum_scene")
  plain <- setdiff(ns, c(grep("^(new_)?vl_", ns, value = TRUE), kept))
  expect_setequal(plain, names(deprecated_names))
  expect_true(all(deprecated_names %in% ns))
})

test_that("every deprecated alias takes the arguments of its replacement", {
  for (old in names(deprecated_names)) {
    new <- deprecated_names[[old]]
    expect_identical(
      formals(getExportedValue("vellum", old)),
      formals(getExportedValue("vellum", new)),
      label = old
    )
  }
})

test_that("every deprecated alias warns and forwards its call unchanged", {
  withr::local_options(lifecycle_verbosity = "warning")
  forwarded <- function(...) list(...)
  local_mocked_bindings(
    !!!rlang::rep_named(unname(deprecated_names), list(forwarded))
  )
  for (old in names(deprecated_names)) {
    alias <- getExportedValue("vellum", old)
    args <- if (length(formals(alias))) list("sentinel") else list()
    lifecycle::expect_deprecated(do.call(alias, args))
    out <- suppressWarnings(do.call(alias, args))
    expect_identical(out, args, label = old)
  }
})

test_that("a deprecated alias evaluates its arguments once, in the caller", {
  withr::local_options(lifecycle_verbosity = "quiet")
  n <- 0
  grob <- function() {
    n <<- n + 1
    vl_rect_grob()
  }
  s <- vl_scene(1, 1, dpi = 20) |> draw(grob())
  expect_identical(n, 1)
  expect_identical(
    vl_scene_svg(s),
    vl_scene_svg(vl_scene(1, 1, dpi = 20) |> vl_draw(vl_rect_grob()))
  )
})

test_that("a deprecated alias keeps a missing argument missing", {
  withr::local_options(lifecycle_verbosity = "quiet")
  s <- vl_scene(1, 1) |> vl_describe(title = "T", desc = "D")
  # vl_describe() keeps the description when `desc` is missing.
  expect_identical(describe(s, title = "U")@desc, "D")
})

test_that("a deprecated alias warns when called from a script", {
  # lifecycle's default shows a soft deprecation once per session, so an
  # earlier call (here, or in another test) would hide it; force every one.
  withr::local_options(lifecycle_verbosity = "warning")
  expect_warning(
    evalq(vellum::is_unit(1), new.env(parent = globalenv())),
    class = "lifecycle_warning_deprecated"
  )
})

test_that("a deprecated alias is silent when another package calls it", {
  withr::local_options(lifecycle_verbosity = "warning")
  withr::local_envvar(TESTTHAT_PKG = "vellum")
  in_package <- new.env(parent = asNamespace("stats"))
  expect_no_warning(evalq(vellum::is_unit(1), in_package))
  expect_identical(evalq(vellum::is_unit(1), in_package), vl_is_unit(1))
})

test_that("a deprecated alias warns in the tests of the package that calls it", {
  withr::local_options(lifecycle_verbosity = "warning")
  withr::local_envvar(TESTTHAT_PKG = "stats")
  in_package <- new.env(parent = asNamespace("stats"))
  expect_warning(
    evalq(vellum::is_unit(1), in_package),
    class = "lifecycle_warning_deprecated"
  )
})

test_that("new_text_grob() points to the public vl_text_grob()", {
  withr::local_options(lifecycle_verbosity = "warning")
  expect_warning(
    g <- evalq(
      vellum::new_text_grob("a"),
      new.env(parent = globalenv())
    ),
    "vl_text_grob\\(\\)"
  )
  expect_identical(g, vl_text_grob("a"))
})

test_that("no deprecated alias warns when another package calls it", {
  withr::local_options(lifecycle_verbosity = "warning")
  local_mocked_bindings(
    !!!rlang::rep_named(unname(deprecated_names), list(function(...) NULL))
  )
  # vellum's tests are running, not that package's, whose own tests do warn.
  withr::local_envvar(TESTTHAT_PKG = "vellum")
  in_package <- new.env(parent = asNamespace("stats"))
  for (old in names(deprecated_names)) {
    alias <- getExportedValue("vellum", old)
    in_package$alias <- alias
    in_package$args <- if (length(formals(alias))) list("sentinel") else list()
    warned <- tryCatch(
      {
        evalq(do.call(alias, args), in_package)
        NULL
      },
      warning = conditionMessage
    )
    expect_null(warned, label = paste0(old, "()"))
  }
})

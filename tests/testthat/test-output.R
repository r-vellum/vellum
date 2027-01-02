# --- multi-page PDF -----------------------------------------------------------

pages3 <- function() {
  lapply(c("tomato", "steelblue", "seagreen"), function(col) {
    white_scene(4, 3, dpi = 96) |>
      vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = col)))
  })
}

test_that("pdf_pages writes one document with all the pages", {
  f <- withr::local_tempfile(fileext = ".pdf")
  vl_pdf_pages(pages3(), f)
  pdf <- readBin(f, "raw", file.size(f))
  # /Count in the page tree is the page count.
  hit <- grepRaw("/Count 3", pdf, fixed = TRUE, all = FALSE)
  expect_gt(length(hit), 0L)
  # And it is bigger than any single page.
  expect_gt(file.size(f), length(vl_scene_pdf(pages3()[[1]])))
})

test_that("pdf_pages returns bytes when given no path", {
  b <- vl_pdf_pages(pages3())
  expect_true(is.raw(b))
  expect_equal(rawToChar(b[1:4]), "%PDF")
})

test_that("a one-page document matches a single-page render", {
  # The two go through the same page-drawing code, so a document cannot drift
  # from a plain `vl_render()`.
  s <- pages3()[[1]]
  expect_identical(vl_pdf_pages(list(s)), vl_scene_pdf(s))
})

test_that("pages may differ in size", {
  mixed <- list(
    white_scene(4, 3, dpi = 96) |> vl_draw(vl_circle_grob(r = 0.3)),
    white_scene(3, 5, dpi = 96) |>
      vl_draw(vl_rect_grob(width = 0.5, height = 0.5))
  )
  f <- withr::local_tempfile(fileext = ".pdf")
  expect_no_error(vl_pdf_pages(mixed, f))
  expect_gt(file.size(f), 100)
})

test_that("per-page tagging survives into a document", {
  marked <- lapply(1:2, function(i) {
    vl_describe(
      white_scene(3, 2, dpi = 96) |>
        vl_draw(vl_points_grob(
          0.5,
          0.5,
          name = paste0("page ", i, " mark"),
          role = "img"
        )),
      title = paste("Page", i),
      desc = paste("Page", i, "description.")
    )
  })
  f <- withr::local_tempfile(fileext = ".pdf")
  vl_pdf_pages(marked, f)
  pdf <- readBin(f, "raw", file.size(f))
  expect_gt(
    length(grepRaw("StructTreeRoot", pdf, fixed = TRUE, all = FALSE)),
    0L
  )
  expect_gt(length(grepRaw("page 1 mark", pdf, fixed = TRUE, all = FALSE)), 0L)
  expect_gt(length(grepRaw("page 2 mark", pdf, fixed = TRUE, all = FALSE)), 0L)
})

test_that("pdf_pages refuses an empty page list", {
  expect_error(vl_pdf_pages(list()), "non-empty")
  expect_error(vl_pdf_pages("not a list"), "non-empty")
})

test_that("as_vellum_pages keeps a list and makes one page of a scene", {
  pages <- pages3()
  expect_identical(as_vellum_pages(pages), pages)
  expect_identical(as_vellum_pages(pages[[1]]), pages[1])
})

test_that("pdf_pages writes a single scene as a one-page document", {
  b <- vl_pdf_pages(pages3()[[1]])
  expect_identical(b, vl_pdf_pages(pages3()[1]))
})

test_that("pdf_pages and render_all expand an object through as_vellum_pages", {
  # An object whose class splits it into several pages, as a faceted plot is.
  local_mocked_s3_method(
    "as_vellum_pages",
    "vellum_test_book",
    function(x, ...) x$pages
  )
  book <- structure(list(pages = pages3()), class = "vellum_test_book")
  pdf <- vl_pdf_pages(book)
  expect_gt(length(grepRaw("/Count 3", pdf, fixed = TRUE, all = FALSE)), 0L)
  dir <- withr::local_tempdir()
  paths <- file.path(dir, paste0("p", 1:3, ".png"))
  vl_render_all(book, paths, workers = 1)
  expect_true(all(file.exists(paths)))
})

# --- parallel batch rendering -------------------------------------------------

batch <- function(n) {
  stats::setNames(
    lapply(seq_len(n), function(i) {
      white_scene(3, 2, dpi = 96) |>
        vl_draw(vl_circle_grob(
          r = 0.1 + i / (n * 4),
          gp = vl_gpar(fill = "steelblue")
        ))
    }),
    paste0("fig", seq_len(n))
  )
}

test_that("render_all writes every file", {
  dir <- withr::local_tempdir()
  s <- batch(4)
  paths <- file.path(dir, paste0(names(s), ".png"))
  vl_render_all(s, paths)
  expect_true(all(file.exists(paths)))
  expect_true(all(file.size(paths) > 100))
})

test_that("render_all output matches rendering one at a time", {
  # Parallelism must not change a pixel.
  dir <- withr::local_tempdir()
  s <- batch(3)
  par_paths <- file.path(dir, paste0("p", seq_along(s), ".png"))
  seq_paths <- file.path(dir, paste0("s", seq_along(s), ".png"))
  vl_render_all(s, par_paths)
  vl_render_all(s, seq_paths, workers = 1)
  for (i in seq_along(s)) {
    expect_identical(
      readBin(par_paths[i], "raw", file.size(par_paths[i])),
      readBin(seq_paths[i], "raw", file.size(seq_paths[i]))
    )
  }
})

test_that("a directory plus named scenes names the files", {
  dir <- withr::local_tempdir()
  vl_render_all(batch(3), dir)
  expect_true(all(file.exists(file.path(dir, paste0("fig", 1:3, ".png")))))
})

test_that("a directory needs names", {
  dir <- withr::local_tempdir()
  expect_error(vl_render_all(unname(batch(3)), dir), "must be named")
})

test_that("a directory takes the names of the pages an object splits into", {
  local_mocked_s3_method(
    "as_vellum_pages",
    "vellum_test_book",
    function(x, ...) x$pages
  )
  book <- structure(list(pages = batch(2)), class = "vellum_test_book")
  dir <- withr::local_tempdir()
  vl_render_all(book, dir, workers = 1)
  expect_true(all(file.exists(file.path(dir, c("fig1.png", "fig2.png")))))
  one <- withr::local_tempdir()
  vl_render_all(batch(1), one)
  expect_true(file.exists(file.path(one, "fig1.png")))
})

test_that("a single unnamed scene and a directory ask for names", {
  dir <- withr::local_tempdir()
  expect_error(vl_render_all(batch(1)[[1]], dir), "must be named")
})

test_that("render_all validates its arguments", {
  expect_error(vl_render_all(list(), "x.png"), "non-empty")
  expect_error(
    vl_render_all(batch(3), c("a.png", "b.png")),
    "one entry per scene"
  )
  paths <- c("a.png", "b.png")
  expect_error(vl_render_all(batch(2), paths, workers = NA), "`workers`")
  expect_error(vl_render_all(batch(2), paths, workers = "a"), "`workers`")
  expect_error(vl_render_all(batch(2), paths, workers = 1.5), "`workers`")
  expect_error(vl_render_all(batch(2), paths, workers = 0), "`workers`")
})

test_that("render_all refuses two paths that name one file, ignoring case", {
  dir <- withr::local_tempdir()
  same <- list(
    file.path(dir, c("a.png", "b.png", "a.png")),
    file.path(dir, c("fig.png", "b.png", "FIG.png")),
    c(
      file.path(dir, "a.png"),
      file.path(dir, ".", "b.png"),
      file.path(dir, "sub", "..", "A.png")
    )
  )
  dir.create(file.path(dir, "sub"))
  for (paths in same) {
    expect_error(
      vl_render_all(batch(3), paths, workers = 1),
      "different\\s+file\\s+for\\s+each\\s+scene",
      class = "rlang_error"
    )
  }
  expect_length(list.files(dir, pattern = "[.]png$"), 0L)
  # named scenes that differ only in case, written to a directory
  s <- batch(2)
  names(s) <- c("plot", "Plot")
  expect_error(vl_render_all(s, dir, workers = 1), "plot\\.png.*Plot\\.png")
  expect_length(list.files(dir, pattern = "[.]png$"), 0L)
})

test_that("render_all errors when parallel renders fail", {
  skip_on_os("windows")
  bad <- file.path(withr::local_tempdir(), "missing", c("a.png", "b.png"))
  expect_error(
    suppressMessages(vl_render_all(batch(2), bad, workers = 2)),
    "a\\.png"
  )
  expect_false(any(file.exists(bad)))
})

test_that("render_all names the failing path when only one render fails", {
  skip_on_os("windows")
  dir <- withr::local_tempdir()
  paths <- c(file.path(dir, "ok.png"), file.path(dir, "missing", "b.png"))
  expect_error(
    suppressMessages(vl_render_all(batch(2), paths, workers = 2)),
    "b\\.png"
  )
  expect_true(file.exists(paths[[1]]))
})

test_that("render_all renders on socket workers where forking is unsafe", {
  skip_on_cran()
  # workers load the installed vellum, so this only tests this code when it is
  # the installed one (R CMD check), not under devtools::load_all()
  skip_if_not(
    suppressMessages(.socket_workers_usable(2L)),
    "the vellum loaded here is not the installed one"
  )
  socket_render <- .render_all_psock
  used <- 0L
  local_mocked_bindings(
    .render_on_sockets = function() TRUE,
    .render_all_psock = function(...) {
      used <<- used + 1L
      socket_render(...)
    }
  )
  dir <- withr::local_tempdir()
  s <- batch(3)
  sock <- file.path(dir, paste0("k", seq_along(s), ".png"))
  one <- file.path(dir, paste0("s", seq_along(s), ".png"))
  vl_render_all(s, sock, workers = 2)
  vl_render_all(s, one, workers = 1)
  expect_equal(used, 1L)
  for (i in seq_along(s)) {
    expect_identical(
      readBin(sock[i], "raw", file.size(sock[i])),
      readBin(one[i], "raw", file.size(one[i]))
    )
  }
  # a scene that cannot be built, or a path that cannot be written, is named
  bad <- c(file.path(dir, "ok.png"), file.path(dir, "missing", "b.png"))
  expect_error(vl_render_all(batch(2), bad, workers = 2), "b\\.png")
  expect_true(file.exists(bad[[1]]))
  expect_error(
    vl_render_all(
      list(batch(1)[[1]], "not a scene"),
      file.path(dir, c("c.png", "d.png")),
      workers = 2
    ),
    "d\\.png"
  )
})

# Two scenes whose text is set in a font family that is not installed.
missing_font_batch <- function(family) {
  lapply(1:2, function(i) {
    white_scene(3, 1, dpi = 96) |>
      vl_draw(vl_text_grob(as.character(i), gp = vl_gpar(fontfamily = family)))
  })
}

test_that("render_all with workers shows the warnings its workers raise", {
  skip_on_cran()
  skip_on_os("windows")
  # socket workers load the installed vellum (see above)
  if (.render_on_sockets()) {
    skip_if_not(
      suppressMessages(.socket_workers_usable(2L)),
      "the vellum loaded here is not the installed one"
    )
  }
  paths <- file.path(withr::local_tempdir(), c("a.png", "b.png"))
  shown <- character()
  withCallingHandlers(
    vl_render_all(
      missing_font_batch("VellumNoSuchFamilyWorkers"),
      paths,
      workers = 2
    ),
    vellum_font_missing = function(w) {
      shown <<- c(shown, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  expect_true(all(file.exists(paths)))
  expect_length(shown, 1L)
  expect_match(shown, "VellumNoSuchFamilyWorkers")
})

test_that("a worker's render warnings travel back with its result", {
  s <- missing_font_batch("VellumNoSuchFamilyWorkerResult")[[1]]
  dir <- withr::local_tempdir()
  expect_no_warning(r <- .render_collect(s, file.path(dir, "a.png")))
  expect_null(r$error)
  expect_length(r$warnings, 1L)
  expect_warning(
    res <- vl_render_scope(.worker_results(list(r, r))),
    "VellumNoSuchFamilyWorkerResult",
    class = "vellum_font_missing"
  )
  expect_identical(res, list(TRUE, TRUE))
  # a render that fails still hands back the warnings raised before it failed
  expect_no_warning(
    bad <- .render_collect(s, file.path(dir, "missing", "b.png"))
  )
  expect_s3_class(bad$error, "error")
  expect_length(bad$warnings, 1L)
  expect_warning(
    res <- vl_render_scope(.worker_results(list(bad))),
    class = "vellum_font_missing"
  )
  expect_s3_class(res[[1]], "try-error")
})

test_that("render_all renders in turn where forking is unsafe unless workers are asked for", {
  local_mocked_bindings(
    .render_on_sockets = function() TRUE,
    .render_all_psock = function(...) stop("no worker sessions by default")
  )
  dir <- withr::local_tempdir()
  paths <- file.path(dir, paste0("d", 1:3, ".png"))
  vl_render_all(batch(3), paths)
  expect_true(all(file.exists(paths)))
})

test_that("socket workers are refused when this session runs another vellum", {
  expect_true(.socket_workers_usable(1L, loaded = tempdir()))
  expect_message(
    expect_false(.socket_workers_usable(2L, loaded = tempdir())),
    "Rendering the scenes in turn"
  )
})

test_that("render_all passes arguments through to render", {
  dir <- withr::local_tempdir()
  s <- batch(2)
  big <- file.path(dir, paste0("b", 1:2, ".png"))
  small <- file.path(dir, paste0("s", 1:2, ".png"))
  vl_render_all(s, big, scale = 2)
  vl_render_all(s, small)
  expect_gt(file.size(big[1]), file.size(small[1]))
})

test_that("a single scene short-circuits the parallel machinery", {
  dir <- withr::local_tempdir()
  p <- file.path(dir, "one.png")
  vl_render_all(batch(1), p)
  expect_true(file.exists(p))
})

test_that("a single scene with workers renders without asking about worker sessions", {
  local_mocked_bindings(
    .render_on_sockets = function() TRUE,
    .socket_workers_usable = function(...) {
      message("Rendering the scenes in turn")
      FALSE
    }
  )
  p <- file.path(withr::local_tempdir(), "one.png")
  expect_no_message(vl_render_all(batch(1), p, workers = 2))
  expect_true(file.exists(p))
})

test_that("a render that fails in turn keeps the classes of its error", {
  local_mocked_bindings(
    vl_render = function(...) rlang::abort("boom", class = "my_render_failure")
  )
  paths <- file.path(withr::local_tempdir(), c("a.png", "b.png"))
  err <- expect_error(
    vl_render_all(batch(2), paths, workers = 1),
    class = "my_render_failure"
  )
  expect_s3_class(err, "vellum_render_error")
  expect_match(conditionMessage(err), "a\\.png")
  expect_identical(conditionMessage(err$parent), "boom")
})

test_that("a render error keeps its own message when the error it wraps formats its own", {
  local_mocked_bindings(
    vl_render = function(...) rlang::abort("boom", class = "my_fancy_failure")
  )
  # the wrapped error's class formats its own message (the class is unique
  # to this test, so its methods affect nothing else)
  registerS3method(
    "cnd_header",
    "my_fancy_failure",
    function(cnd, ...) "FANCY:",
    envir = asNamespace("rlang")
  )
  registerS3method(
    "conditionMessage",
    "my_fancy_failure",
    function(c) "FANCY:",
    envir = baseenv()
  )
  paths <- file.path(withr::local_tempdir(), c("a.png", "b.png"))
  err <- expect_error(
    vl_render_all(batch(2), paths, workers = 1),
    class = "my_fancy_failure"
  )
  expect_match(conditionMessage(err), "Rendering .*a\\.png.* failed")
  expect_match(rlang::cnd_header(err), "Rendering .*a\\.png.* failed")
})

test_that("pdf_pages refuses a path that does not end in .pdf before compiling", {
  bad <- structure(list(), class = "not_a_scene")
  f <- withr::local_tempfile(fileext = ".png")
  expect_error(vl_pdf_pages(list(bad), f), "`path`\\s+must\\s+end\\s+in")
  expect_false(file.exists(f))
  # the extension is matched without regard to case
  g <- withr::local_tempfile(fileext = ".PDF")
  vl_pdf_pages(list(vl_scene(1, 1)), g)
  expect_true(file.exists(g))
})

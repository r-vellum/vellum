# Masks (isolated compositing groups). Raster probes compile to a backend Scene
# and read pixels in-memory; SVG asserts the <mask> structure; PDF renders the
# documented unmasked fallback.

test_that("as_mask validates its type", {
  expect_s3_class(as_mask(circle_grob()), "vellum_mask")
  expect_equal(as_mask(circle_grob())$type, "alpha")
  expect_error(as_mask(circle_grob(), type = "sparkle"))
})

test_that("an alpha mask shows content only where the mask is opaque", {
  m <- as_mask(
    circle_grob(r = 0.3, gp = vl_gpar(fill = "white", col = NA)),
    type = "alpha"
  )
  s <- white_scene(2, 2) |>
    push(vl_viewport(mask = m)) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  expect_equal(px(s, 100, 100)[1:3], c(0L, 0L, 255L)) # inside disc: blue
  expect_equal(px(s, 3, 3)[1:3], c(255L, 255L, 255L)) # corner: masked -> page
})

test_that("alpha vs luminance read coverage differently", {
  # A solid BLACK mask grob: opaque (alpha 255) but luminance 0.
  black <- rect_grob(gp = vl_gpar(fill = "black", col = NA))
  content <- function(type) {
    white_scene() |>
      push(vl_viewport(mask = as_mask(black, type = type))) |>
      draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
      pop()
  }
  # alpha: fully opaque mask -> content shown.
  expect_equal(px(content("alpha"), 50, 50)[1:3], c(0L, 0L, 255L))
  # luminance: black -> 0 coverage -> content hidden, page shows.
  expect_equal(px(content("luminance"), 50, 50)[1:3], c(255L, 255L, 255L))
})

test_that("a soft (gradient) mask gives partial coverage", {
  # Luminance mask: black (left) -> white (right). Right shows, left hidden,
  # middle partially blends blue with the white page.
  grad <- rect_grob(
    gp = vl_gpar(
      col = NA,
      fill = linear_gradient(
        c("black", "white"),
        x1 = 0,
        y1 = 0.5,
        x2 = 1,
        y2 = 0.5
      )
    )
  )
  s <- white_scene(2, 1) |>
    push(vl_viewport(mask = as_mask(grad, type = "luminance"))) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  left <- px(s, 3, 50)
  right <- px(s, 197, 50)
  mid <- px(s, 100, 50)
  expect_true(all(left[1:3] > 240L)) # masked out -> white page
  expect_true(right[3] > 240L && right[1] < 20L) # shown -> blue
  expect_true(mid[3] > 120L && mid[1] > 60L) # partial: blue blended over white
})

test_that("SVG emits a <mask> referenced by the group", {
  s <- white_scene() |>
    push(vl_viewport(
      mask = as_mask(circle_grob(
        r = 0.4,
        gp = vl_gpar(fill = "white", col = NA)
      ))
    )) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  svg <- svg_text(s, "\n")
  expect_match(svg, "<mask ")
  expect_match(svg, 'mask="url\\(#')
  # The mask is the circle itself, not a picture of it, filtered to white at
  # its own alpha so that any viewer's luminance mask reads the alpha.
  expect_match(svg, "<mask [^>]*><g filter=\"url\\(#[^)]*\\)\"><circle ")
  expect_match(svg, "<feColorMatrix type=\"matrix\" values=\"0 0 0 0 1 ")
  expect_no_match(svg, "mask-type")
  expect_no_match(svg, "data:image/png;base64,")
})

test_that("an SVG luminance mask uses SVG's default mask type", {
  s <- white_scene() |>
    push(vl_viewport(
      mask = as_mask(
        circle_grob(r = 0.4, gp = vl_gpar(fill = "white", col = NA)),
        type = "luminance"
      )
    )) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  svg <- svg_text(s, "\n")
  expect_match(svg, "<mask [^>]*><circle ")
  expect_no_match(svg, "feColorMatrix")
})

test_that("a vector mask does not grow with the page's pixel size", {
  # A large page at print dpi: a rasterised mask would be a 2400 x 1800 image.
  masked <- function(dpi) {
    vl_scene(8, 6, dpi = dpi) |>
      push(vl_viewport(
        mask = as_mask(circle_grob(
          r = 0.05,
          gp = vl_gpar(fill = "white", col = NA)
        ))
      )) |>
      draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
      pop()
  }
  for (ext in c(".svg", ".pdf")) {
    lo <- withr::local_tempfile(fileext = ext)
    hi <- withr::local_tempfile(fileext = ext)
    render(masked(30), lo)
    render(masked(300), hi)
    expect_lt(file.size(hi), 4 * file.size(lo))
    expect_lt(file.size(hi), 8000)
  }
})

test_that("a masked page beyond the raster limit still renders as SVG and PDF", {
  # 30000 x 30000 px is over the raster area limit; vector output allocates no
  # page, and neither does its mask.
  s <- vl_scene(100, 100, dpi = 300) |>
    push(vl_viewport(
      mask = as_mask(circle_grob(gp = vl_gpar(fill = "white", col = NA)))
    )) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  for (ext in c(".svg", ".pdf")) {
    f <- withr::local_tempfile(fileext = ext)
    expect_no_error(render(s, f))
  }
  expect_error(render(s, withr::local_tempfile(fileext = ".png")), "too large")
})

test_that("PDF renders a masked group without error", {
  s <- vl_scene(2, 1, dpi = 100) |>
    push(vl_viewport(
      mask = as_mask(circle_grob(
        r = 0.4,
        gp = vl_gpar(fill = "white", col = NA)
      ))
    )) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  expect_pdf_renders(s)
})

test_that("a mask accepts a list of grobs", {
  m <- as_mask(list(
    circle_grob(x = 0.3, r = 0.2, gp = vl_gpar(fill = "white", col = NA)),
    circle_grob(x = 0.7, r = 0.2, gp = vl_gpar(fill = "white", col = NA))
  ))
  s <- white_scene(2, 1) |>
    push(vl_viewport(mask = m)) |>
    draw(rect_grob(gp = vl_gpar(fill = "blue", col = NA))) |>
    pop()
  # Between the two discs (centre) is masked out; over a disc is blue.
  expect_equal(px(s, 100, 50)[1:3], c(255L, 255L, 255L))
})

# Per-element `col` and `fill` on the batched marks: rect_grob(),
# circle_grob(), points_grob() and segments_grob().

test_that("per-element fills paint overlapping circles in row order", {
  g <- circle_grob(
    c(0.3, 0.6, 0.6),
    0.5,
    r = c(0.2, 0.2, 0.1),
    fill = c("red", "blue", "red"),
    gp = vl_gpar(col = NA)
  )
  s <- draw(white_scene(2, 1, dpi = 50), g)
  expect_length(.node_children(.materialize(s)), 1L)
  # the third (red) circle lies on the second (blue) one
  expect_equal(px(s, 60, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 66, 25)[1:3], c(0L, 0L, 255L))
  expect_equal(px(s, 30, 25)[1:3], c(255L, 0L, 0L))
})

test_that("rects and points take per-element fill and col", {
  r <- rect_grob(
    c(0.25, 0.75),
    0.5,
    0.4,
    0.8,
    fill = c("red", "blue"),
    gp = vl_gpar(col = NA)
  )
  s <- draw(white_scene(2, 1, dpi = 50), r)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 25)[1:3], c(0L, 0L, 255L))
  p <- points_grob(
    c(0.25, 0.75),
    0.5,
    size = 8,
    shape = "square",
    col = c("red", "blue"),
    fill = c("blue", "red"),
    gp = vl_gpar(lwd = 8)
  )
  s <- draw(white_scene(2, 1, dpi = 50), p)
  # each square's centre has its fill, its edge its col
  expect_equal(px(s, 25, 25)[1:3], c(0L, 0L, 255L))
  expect_equal(px(s, 75, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 25, 10)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 10)[1:3], c(0L, 0L, 255L))
})

test_that("a colour vector in gp is taken per element", {
  g <- points_grob(
    c(0.25, 0.75),
    0.5,
    size = 6,
    gp = vl_gpar(fill = c("red", "blue"), col = NA)
  )
  expect_equal(g@efill, c("red", "blue"))
  expect_null(g@gp@fill)
  s <- draw(white_scene(2, 1, dpi = 50), g)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 25)[1:3], c(0L, 0L, 255L))
  # segments take a gp col vector the same way
  g <- segments_grob(
    0.1,
    c(0.3, 0.7),
    0.9,
    c(0.3, 0.7),
    gp = vl_gpar(col = c("red", "blue"), lwd = 6)
  )
  expect_equal(g@ecol, c("red", "blue"))
  s <- draw(white_scene(1, 1, dpi = 50), g)
  expect_equal(px(s, 25, 35)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 25, 15)[1:3], c(0L, 0L, 255L))
})

test_that("one colour is stored in gp and draws as it always has", {
  a <- circle_grob(c(0.3, 0.7), 0.5, 0.2, fill = "red", col = "black")
  b <- circle_grob(
    c(0.3, 0.7),
    0.5,
    0.2,
    gp = vl_gpar(fill = "red", col = "black")
  )
  expect_null(a@efill)
  expect_null(a@ecol)
  expect_identical(a@gp, b@gp)
  expect_identical(
    scene_svg(draw(white_scene(), a)),
    scene_svg(draw(white_scene(), b))
  )
  # a gradient goes to gp too
  grad <- linear_gradient(c("red", "blue"))
  r <- rect_grob(fill = grad)
  expect_null(r@efill)
  expect_true(.is_paint(r@gp@fill))
})

test_that("gp alpha and a viewport's alpha fade per-element colours", {
  g <- rect_grob(
    c(0.25, 0.75),
    0.5,
    0.4,
    0.8,
    fill = c("black", "black"),
    gp = vl_gpar(col = NA, alpha = 0.5)
  )
  s <- draw(white_scene(2, 1, dpi = 50), g)
  expect_lte(abs(px(s, 25, 25)[1] - 128L), 2L)
  s <- white_scene(2, 1, dpi = 50) |>
    push(vl_viewport(gp = vl_gpar(alpha = 0.5))) |>
    draw(g)
  expect_lte(abs(px(s, 25, 25)[1] - 191L), 2L)
})

test_that("an NA colour paints nothing for that element", {
  g <- circle_grob(
    c(0.25, 0.75),
    0.5,
    0.2,
    fill = c("red", NA),
    gp = vl_gpar(col = NA)
  )
  s <- draw(white_scene(2, 1, dpi = 50), g)
  expect_equal(px(s, 25, 25)[1:3], c(255L, 0L, 0L))
  expect_equal(px(s, 75, 25)[1:3], c(255L, 255L, 255L))
})

test_that("per-element colours must have length 1 or one per element", {
  expect_snapshot(error = TRUE, {
    rect_grob(c(0.2, 0.5, 0.8), 0.5, 0.1, 0.1, fill = c("red", "blue"))
    points_grob(0.5, 0.5, col = "notacolour")
  })
})

test_that("a styled batch keeps each element's key and geometry", {
  g <- points_grob(
    c(0.2, 0.5, 0.8),
    0.5,
    size = 3,
    fill = c("red", "blue", "red"),
    key = c("a", "b", "c")
  )
  s <- draw(white_scene(3, 1, dpi = 50), g)
  # each recorded element is at its own place, under its own key
  geo <- element_geometry(s)
  expect_equal(geo$key, c("a", "b", "c"))
  expect_equal(geo$x, c(30, 75, 120))
  svg <- scene_svg(s)
  expect_match(svg, '<circle data-key="b"[^>]*fill="#0000ff"')
})

test_that("per-element colours draw alike on every backend", {
  set.seed(1)
  n <- 60
  g <- points_grob(
    runif(n),
    runif(n),
    size = 3,
    shape = rep(c("circle", "square", "triangle"), length.out = n),
    fill = sample(c("red", "blue", "darkgreen"), n, TRUE),
    col = sample(c("black", "orange"), n, TRUE)
  )
  r <- rect_grob(
    runif(10),
    runif(10),
    0.1,
    0.1,
    fill = sample(c("purple", "gold"), 10, TRUE),
    col = "black"
  )
  s <- draw(draw(white_scene(2, 2, dpi = 72), r), g)
  expect_backend_parity(s, dpi = 72, label = "per-element colours")
})

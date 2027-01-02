test_that("vl_render() writes an SVG with the expected shape elements", {
  s <- white_scene() |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = "red", col = "blue", lwd = 2)
    ))
  svg <- svg_text(s, "\n")
  expect_match(svg, "^<\\?xml")
  expect_match(svg, 'viewBox="0 0 100 100"')
  expect_match(svg, "<path")
  expect_match(svg, 'fill="#ff0000"') # red fill
  expect_match(svg, 'stroke="#0000ff"') # blue stroke
})

test_that("vl_scene_svg() returns the SVG as a string, matching vl_render()", {
  s <- white_scene() |>
    vl_draw(vl_rect_grob(
      x = 0.5,
      y = 0.5,
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = "red")
    ))
  svg <- vl_scene_svg(s)
  expect_type(svg, "character")
  expect_length(svg, 1L)
  expect_match(svg, "^<\\?xml")
  expect_match(svg, "<path")
  expect_match(svg, 'fill="#ff0000"')
  # same document as writing to a file (modulo a trailing newline, which
  # readLines()/paste() in svg_text() drops)
  expect_identical(sub("\n$", "", svg), svg_text(s, "\n"))
})

test_that("per-element keys emit a data-key on each batched primitive", {
  # points (circle fast path)
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.6, 0.9),
      0.5,
      size = vl_unit(4, "mm"),
      gp = vl_gpar(fill = "red"),
      key = c("a", "b", "c")
    ))
  svg <- vl_scene_svg(s)
  expect_match(svg, 'data-key="a"')
  expect_match(svg, 'data-key="b"')
  expect_match(svg, 'data-key="c"')

  # rects
  s2 <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_rect_grob(
      x = c(0.3, 0.7),
      y = 0.5,
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "blue"),
      key = c("r1", "r2")
    ))
  expect_match(vl_scene_svg(s2), 'data-key="r1"')
  expect_match(vl_scene_svg(s2), 'data-key="r2"')

  # segments (combined path is split per-element when keyed)
  s3 <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_segments_grob(
      c(0.1, 0.5),
      c(0.1, 0.5),
      c(0.4, 0.9),
      c(0.4, 0.9),
      gp = vl_gpar(col = "black", lwd = 2),
      key = c("s1", "s2")
    ))
  expect_match(vl_scene_svg(s3), 'data-key="s1"')
  expect_match(vl_scene_svg(s3), 'data-key="s2"')

  # markers (non-circle shapes)
  s4 <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.7),
      0.5,
      shape = c("square", "triangle"),
      size = vl_unit(4, "mm"),
      gp = vl_gpar(fill = "green"),
      key = c("m1", "m2")
    ))
  expect_match(vl_scene_svg(s4), 'data-key="m1"')
  expect_match(vl_scene_svg(s4), 'data-key="m2"')
})

test_that("keys are gated: no keys => no data-key attribute (unchanged output)", {
  keyed <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_points_grob(
      c(0.3, 0.6),
      0.5,
      gp = vl_gpar(fill = "red"),
      key = c("a", "b")
    ))
  keyless <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_points_grob(c(0.3, 0.6), 0.5, gp = vl_gpar(fill = "red")))
  expect_match(vl_scene_svg(keyed), "data-key")
  expect_no_match(vl_scene_svg(keyless), "data-key")
})

test_that("a data-key never leaks from a keyed grob onto a later keyless grob", {
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_points_grob(0.3, 0.5, gp = vl_gpar(fill = "red"), key = "a")) |>
    vl_draw(vl_rect_grob(
      x = 0.7,
      y = 0.5,
      width = 0.2,
      height = 0.2,
      gp = vl_gpar(fill = "blue")
    ))
  svg <- vl_scene_svg(s)
  # the point carries the key; the rect (drawn after) must not inherit it —
  # i.e. every data-key in the document is ="a" (none leaked onto the rect).
  all_keys <- regmatches(svg, gregexpr('data-key="[^"]*"', svg))[[1]]
  expect_match(svg, 'data-key="a"')
  expect_true(all(all_keys == 'data-key="a"'))
})

test_that("single-shape grobs (path/lines/polygon) carry a data-key when keyed", {
  mk <- function(g) {
    g@keys <- "feat1"
    vl_scene_svg(vl_scene(1, 1, dpi = 100) |> vl_draw(g))
  }
  expect_match(
    mk(vl_path_grob(
      c(0.2, 0.8, 0.8),
      c(0.2, 0.2, 0.8),
      gp = vl_gpar(fill = "red")
    )),
    'data-key="feat1"'
  )
  expect_match(
    mk(vl_polygon_grob(
      c(0.2, 0.8, 0.8),
      c(0.2, 0.2, 0.8),
      gp = vl_gpar(fill = "red")
    )),
    'data-key="feat1"'
  )
  expect_match(
    mk(vl_lines_grob(
      c(0.2, 0.8),
      c(0.2, 0.8),
      gp = vl_gpar(col = "black", lwd = 2)
    )),
    'data-key="feat1"'
  )
  # unkeyed single-shape grobs emit no data-key (unchanged output)
  expect_no_match(
    vl_scene_svg(
      vl_scene(1, 1, dpi = 100) |>
        vl_draw(vl_path_grob(
          c(0.2, 0.8, 0.8),
          c(0.2, 0.2, 0.8),
          gp = vl_gpar(fill = "red")
        ))
    ),
    "data-key"
  )
})

test_that("a named viewport becomes a <g data-vellum-panel> group", {
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_push(vl_viewport(width = 0.8, height = 0.8, name = "panel-1-1")) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red")))
  svg <- vl_scene_svg(s)
  expect_match(svg, '<g data-vellum-panel="panel-1-1">')
})

test_that("unnamed and root viewports emit no panel group (unchanged output)", {
  # unnamed pushed viewport
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_push(vl_viewport(width = 0.8, height = 0.8)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red")))
  expect_no_match(vl_scene_svg(s), "data-vellum-panel")
  # a plain scene (only the implicit "root" viewport) — never a panel group
  s2 <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red")))
  expect_no_match(vl_scene_svg(s2), "data-vellum-panel")
})

test_that("clipped viewports emit a clipPath and reference it", {
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_push(vl_viewport(width = 0.5, height = 0.5, clip = TRUE)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  svg <- svg_text(s, "\n")
  expect_match(svg, "<clipPath")
  expect_match(svg, 'clip-path="url\\(#')
})

test_that("a nested viewport's transform places solid geometry in device px", {
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_push(vl_viewport(x = 0.7, y = 0.3, width = 0.4, height = 0.4)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  # A solid fill is transform-invariant, so the viewport offset is baked into
  # the coordinates rather than carried as a per-element matrix.
  svg <- svg_text(s, "\n")
  expect_match(svg, 'd="M50 50 L90 50 L90 90 L50 90 Z"', fixed = TRUE)
  expect_no_match(svg, "matrix(", fixed = TRUE)
})

test_that("a gradient fill keeps local geometry and the element's matrix", {
  # The gradient is laid out in local px (userSpaceOnUse), so baking the
  # transform into the path would move the shape off its ramp.
  g <- vl_linear_gradient(c("red", "blue"), x1 = 0, x2 = 1)
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_push(vl_viewport(x = 0.7, y = 0.3, width = 0.4, height = 0.4)) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = g, col = NA)))
  svg <- svg_text(s, "\n")
  expect_match(svg, 'fill="url(#', fixed = TRUE)
  expect_match(svg, "transform=\"matrix(", fixed = TRUE)
})

test_that("a filled + stroked point is one keyed <circle> carrying both paints", {
  # vellumwidget's DOM contract: every drawn element of a keyed datum carries
  # its own data-key. A solid fill with an undashed solid stroke is one element
  # (SVG paints fill, then stroke: what the fill + fill="none" twin drew).
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_points_grob(
      x = c(0.25, 0.5, 0.75),
      y = c(0.25, 0.5, 0.75),
      key = c("a", "b", "c"),
      gp = vl_gpar(fill = "#336699", col = "#112233", lwd = 1)
    ))
  svg <- vl_scene_svg(s)
  circles <- regmatches(svg, gregexpr("<circle[^>]*>", svg))[[1]]
  expect_length(circles, 3L)
  keys <- sub('.*data-key="([^"]*)".*', "\\1", circles)
  expect_identical(keys, c("a", "b", "c"))
  expect_true(all(grepl(
    'fill="#336699" stroke="#112233" stroke-width="',
    circles,
    fixed = TRUE
  )))
  expect_no_match(svg, 'fill="none"', fixed = TRUE)
  # a circle has no ends or corners: no cap/join/miter attributes
  expect_no_match(svg, "stroke-line|stroke-miter")
  expect_no_match(svg, "<circle[^>]*transform=")
  # coordinates are rounded to 2 decimals; opaque paint omits its opacity
  geom <- sub('.*(cx="[^"]*" cy="[^"]*" r="[^"]*").*', "\\1", circles)
  nums <- regmatches(geom, gregexpr("[0-9.]+", geom))
  expect_false(any(grepl("\\.[0-9]{3}", unlist(nums))))
  expect_no_match(paste(circles, collapse = ""), "fill-opacity|stroke-opacity")
})

test_that("a dashed or gradient-stroked point keeps the fill + stroke twin", {
  pts <- function(gp) {
    vl_scene(2, 2, dpi = 100) |>
      vl_draw(vl_points_grob(
        x = c(0.25, 0.75),
        y = c(0.25, 0.75),
        key = c("a", "b"),
        gp = gp
      )) |>
      vl_scene_svg()
  }
  twin <- function(svg) {
    els <- regmatches(svg, gregexpr("<(circle|path)[^>]*data-key[^>]*>", svg))[[
      1
    ]]
    keys <- sub('.*data-key="([^"]*)".*', "\\1", els)
    expect_identical(keys, rep(c("a", "b"), each = 2L))
    expect_true(all(grepl('fill="none"', els[c(2L, 4L)], fixed = TRUE)))
    expect_false(any(grepl("stroke=", els[c(1L, 3L)], fixed = TRUE)))
  }
  twin(pts(vl_gpar(fill = "#336699", col = "black", lwd = 2, lty = "dashed")))
  twin(pts(vl_gpar(
    fill = "#336699",
    col = vl_linear_gradient(c("red", "blue")),
    lwd = 2
  )))
  twin(pts(vl_gpar(
    fill = vl_linear_gradient(c("red", "blue")),
    col = "black",
    lwd = 2
  )))
})

test_that("a filled + stroked rect is one element too", {
  svg <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_rect_grob(
      width = 0.5,
      height = 0.5,
      gp = vl_gpar(fill = "red", col = "blue", lwd = 2)
    )) |>
    vl_scene_svg()
  els <- regmatches(svg, gregexpr("<path[^>]*>", svg))[[1]]
  expect_length(els, 1L)
  expect_match(els, 'fill="#ff0000" stroke="#0000ff"', fixed = TRUE)
  # a path keeps its cap and join
  expect_match(els, "stroke-linejoin=", fixed = TRUE)
})

test_that("an unkeyed point batch is drawn as circles too", {
  s <- vl_scene(2, 2, dpi = 100) |>
    vl_draw(vl_points_grob(
      x = c(0.25, 0.75),
      y = c(0.25, 0.75),
      gp = vl_gpar(fill = "black", col = "black", lwd = 1)
    ))
  svg <- vl_scene_svg(s)
  expect_length(regmatches(svg, gregexpr("<circle", svg))[[1]], 2L)
  expect_no_match(svg, "<path", fixed = TRUE)
})

test_that("translucent paint still writes its opacity", {
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = "#FF000080", col = "#0000FF80", lwd = 2)
    ))
  svg <- vl_scene_svg(s)
  expect_match(svg, 'fill-opacity="0.5', fixed = TRUE)
  expect_match(svg, 'stroke-opacity="0.5', fixed = TRUE)
})

test_that("clip on an offset viewport wraps a <g> (clip space stays in device coords)", {
  # Putting clip-path on the transformed element would double-transform
  # the clip region; an off-origin clipped viewport must clip via a wrapping <g>.
  s <- vl_scene(1, 1, dpi = 100) |>
    vl_push(vl_viewport(
      x = 0.7,
      y = 0.3,
      width = 0.4,
      height = 0.4,
      clip = TRUE
    )) |>
    vl_draw(vl_rect_grob(gp = vl_gpar(fill = "red", col = NA)))
  expect_match(svg_text(s, "\n"), '<g clip-path="url\\(#[^)]+\\)"><path')
})

test_that("text becomes a <text> element carrying the label and font", {
  s <- vl_scene(2, 1, dpi = 100) |>
    vl_draw(vl_text_grob(
      "hello",
      gp = vl_gpar(fontsize = 20, fontface = "bold")
    ))
  svg <- svg_text(s, "\n")
  expect_match(svg, "<text")
  expect_match(svg, ">hello</text>")
  expect_match(svg, 'font-size="')
  expect_match(svg, 'font-weight="bold"')
})

test_that("R's generic font families become CSS generic families after the measured face", {
  fam <- function(family) {
    s <- vl_scene(2, 1, dpi = 100) |>
      vl_draw(vl_text_grob("hello", gp = vl_gpar(fontfamily = family)))
    svg <- svg_text(s, "")
    m <- regmatches(svg, regexpr('font-family="[^"]*"', svg))
    sub('^font-family="(.*)"$', "\\1", m)
  }
  # the face's own name first (quoted), then the generic family
  expect_match(fam("sans"), "^'[^']+', sans-serif$")
  expect_match(fam("serif"), "^'[^']+', serif$")
  expect_match(fam("mono"), "^'[^']+', monospace$")
  # the default family is the sans one
  expect_identical(fam(""), fam("sans"))
})

test_that("a named family in SVG text is followed by the generic family of its font", {
  # A viewer without the family gets a font of the same kind, not the
  # browser's default (a serif).
  fam <- function(family) {
    s <- vl_scene(2, 1, dpi = 100) |>
      vl_draw(vl_text_grob("hello", gp = vl_gpar(fontfamily = family)))
    svg <- svg_text(s, "")
    m <- regmatches(svg, regexpr('font-family="[^"]*"', svg))
    sub('^font-family="(.*)"$', "\\1", m)
  }
  name_of <- function(generic) {
    m <- systemfonts::match_fonts(generic)
    systemfonts::font_info(path = m$path, index = m$index)$family
  }
  mono <- name_of("mono")
  sans <- name_of("sans")
  skip_if(identical(mono, sans), "the mono and sans fonts are one family")
  expect_identical(fam(mono), paste0("'", mono, "', monospace"))
  expect_match(fam(sans), paste0("^'", sans, "', (sans-serif|serif)$"))
  skip_on_os(c("windows", "linux", "solaris"))
  # macOS: Georgia and Arial say what kind of font they are
  expect_identical(fam("Georgia"), "'Georgia', serif")
  expect_identical(fam("Arial"), "'Arial', sans-serif")
})

test_that("a named family whose font file is unclassified takes its generic family from its name", {
  # Palatino (a serif) carries no classification; its name is a known serif
  # one, so a viewer without it gets a serif rather than a sans-serif guess.
  skip_if_not(
    "Palatino" %in% systemfonts::system_fonts()$family,
    "Palatino is not installed"
  )
  s <- vl_scene(2, 1, dpi = 100) |>
    vl_draw(vl_text_grob("hello", gp = vl_gpar(fontfamily = "Palatino")))
  expect_match(
    svg_text(s, ""),
    "font-family=\"'Palatino', serif\"",
    fixed = TRUE
  )
})

test_that("SVG text in a generic family names the font the family matched, not a fallback glyph's", {
  fam <- function(label, family = "sans") {
    s <- vl_scene(2, 1, dpi = 100) |>
      vl_draw(vl_text_grob(label, gp = vl_gpar(fontfamily = family)))
    svg <- svg_text(s, "")
    m <- regmatches(svg, regexpr('font-family="[^"]*"', svg))
    sub('^font-family="(.*)"$', "\\1", m)
  }
  m <- systemfonts::match_fonts("sans")
  matched <- systemfonts::font_info(path = m$path, index = m$index)$family
  expect_identical(fam("hello"), paste0("'", matched, "', sans-serif"))
  # a label that starts in a script the font lacks (its first glyph comes from
  # a fallback font) still names the matched font
  expect_identical(fam("\u65e5\u672c hello"), fam("hello"))
})

test_that("only R's generic families become CSS generic families", {
  fam <- function(family) {
    s <- vl_scene(2, 1, dpi = 100) |>
      vl_draw(vl_text_grob("hello", gp = vl_gpar(fontfamily = family)))
    svg <- suppressWarnings(svg_text(s, ""))
    m <- regmatches(svg, regexpr('font-family="[^"]*"', svg))
    sub('^font-family="(.*)"$', "\\1", m)
  }
  # quoted, then the kind of font they were measured in (the default); a
  # name the system has no family for was drawn in the default font, which
  # is named instead
  for (f in c("monospace", "sans-serif")) {
    installed <- identical(suppressWarnings(.font_family(f)), f)
    expect_identical(
      fam(f),
      if (installed) paste0("'", f, "', sans-serif") else fam("")
    )
  }
  # a family installed under such a name (here, registered) is quoted
  skip_if(nrow(systemfonts::registry_fonts()) > 0, "fonts already registered")
  withr::defer(systemfonts::clear_registry())
  systemfonts::register_font(
    "sans-serif",
    plain = systemfonts::match_fonts("")$path
  )
  expect_identical(fam("sans-serif"), "'sans-serif', sans-serif")
})

test_that("text = 'outline' emits glyph outlines instead of <text>", {
  s <- vl_scene(2, 1, dpi = 100) |>
    vl_draw(vl_text_grob("Ag", x = 0.5, y = 0.5, gp = vl_gpar(fontsize = 40)))
  svg <- svg_text(s, "\n", text = "outline")
  expect_no_match(svg, "<text")
  expect_match(svg, "<path id=\"[^\"]+\" d=\"M") # glyph outlines in <defs>
  expect_match(svg, "<use href=\"#")
})

test_that("outline text writes each distinct glyph once and places it by <use>", {
  skip_if_not_installed("xml2")
  labs <- rep(c("ab", "ba", "aab"), 20)
  s <- vl_scene(3, 2, dpi = 100) |>
    vl_draw(vl_text_grob(labs, x = seq(0.1, 0.9, length.out = 60), y = 0.5))
  x <- xml2::read_xml(vl_scene_svg(s, text = "outline"))
  defs <- xml2::xml_find_all(
    x,
    "//*[local-name()='defs']/*[local-name()='path']"
  )
  uses <- xml2::xml_find_all(x, "//*[local-name()='use']")
  # two distinct glyphs, one <use> per glyph drawn
  expect_length(defs, 2L)
  expect_length(uses, sum(nchar(labs)))
  ids <- xml2::xml_attr(defs, "id")
  expect_setequal(sub("^#", "", xml2::xml_attr(uses, "href")), ids)
  # the outlines carry no paint, so a <use> inherits the label's fill
  expect_true(all(is.na(xml2::xml_attr(defs, "fill"))))
})

test_that("outline glyph ids differ between two scenes inlined in one page", {
  svg_ids <- function(label) {
    s <- vl_scene(2, 1) |> vl_draw(vl_text_grob(label))
    txt <- vl_scene_svg(s, text = "outline")
    regmatches(txt, gregexpr('(?<= id=")[^"]+', txt, perl = TRUE))[[1]]
  }
  a <- svg_ids("abc")
  b <- svg_ids("xyz")
  expect_gt(length(a), 0)
  expect_length(intersect(a, b), 0L)
})

test_that("special characters in labels are XML-escaped", {
  s <- vl_scene() |> vl_draw(vl_text_grob("a<b&c"))
  expect_match(svg_text(s, "\n"), "a&lt;b&amp;c")
})


test_that("SVG image colour survives under fully-transparent texels", {
  # A transparent-but-red texel must keep its RGB in the embedded PNG (straight,
  # not premultiplied) so scaled/interpolated edges don't fringe to black.
  skip_if_not_installed("png")
  skip_if_not_installed("base64enc")
  img <- matrix("#FF000000", 2, 2) # red, alpha 0
  svg <- svg_text(white_scene(1, 1, dpi = 50) |> vl_draw(vl_raster_grob(img)))
  b64 <- sub(
    "^base64,",
    "",
    regmatches(svg, regexpr("base64,[A-Za-z0-9+/=]+", svg))
  )
  tmp <- withr::local_tempfile(fileext = ".png")
  writeBin(base64enc::base64decode(b64), tmp)
  arr <- png::readPNG(tmp) # h x w x 4, 0..1
  expect_equal(round(arr[1, 1, ], 3), c(1, 0, 0, 0)) # red preserved, alpha 0
})

test_that("a compositing group inside a named panel wraps its own content in SVG", {
  # The group's buffer must not lose to the panel's, or its marks are written
  # before an empty `<g style="mix-blend-mode:…">` (or opacity / mask group).
  for (pan in c(FALSE, TRUE)) {
    vps <- list(
      blend = vl_viewport(blend = "screen"),
      alpha = vl_viewport(alpha = 0.5),
      mask = vl_viewport(
        mask = vl_as_mask(vl_rect_grob(
          width = 0.5,
          gp = vl_gpar(fill = "black")
        ))
      )
    )
    pattern <- c(
      blend = '<g style="mix-blend-mode:screen"><g data-vellum-id="lay1">(<g clip-path="[^"]*">)?<path data-key="m"',
      alpha = '<g opacity="0.5"><g data-vellum-id="lay1">(<g clip-path="[^"]*">)?<path data-key="m"',
      mask = '<g mask="url\\(#[^"]+\\)"><g data-vellum-id="lay1">(<g clip-path="[^"]*">)?<path data-key="m"'
    )
    for (nm in names(vps)) {
      s <- vl_scene(2, 2, dpi = 72) |>
        vl_push(vl_viewport(name = "panel-1", pannable = pan, clip = TRUE)) |>
        vl_draw(vl_rect_grob(gp = vl_gpar(fill = "grey"))) |>
        vl_push(vps[[nm]]) |>
        vl_draw(vl_circle_grob(
          0.5,
          0.5,
          r = 0.2,
          gp = vl_gpar(fill = "orange"),
          key = "m",
          id = "lay1"
        )) |>
        vl_pop() |>
        vl_pop()
      svg <- gsub("\n", "", vl_scene_svg(s))
      expect_match(svg, pattern[[nm]], info = paste(nm, "pannable =", pan))
      expect_false(
        grepl("<g (style|opacity|mask)=\"[^\"]*\"></g>", svg),
        info = paste(nm, "pannable =", pan)
      )
    }
  }
  # the group's own clip-path and the panel's hoisted clip still nest
  s <- vl_scene(2, 2, dpi = 72) |>
    vl_push(vl_viewport(name = "panel-1", pannable = TRUE, clip = TRUE)) |>
    vl_push(vl_viewport(blend = "multiply")) |>
    vl_draw(vl_circle_grob(0.5, 0.5, r = 0.2, key = "m", id = "lay1")) |>
    vl_pop() |>
    vl_pop()
  svg <- gsub("\n", "", vl_scene_svg(s))
  expect_match(
    svg,
    '<g data-vellum-panel="panel-1"[^>]*><g data-vellum-pan="panel-1"><g style="mix-blend-mode:multiply">'
  )
})

# SVG ids are deterministic: the same scene gives byte-identical SVG on
# every render, while different scenes on one HTML page get distinct ids.

ids_scene <- function(fill = "red", title = "Clipped") {
  vl_scene(2, 2, bg = "white", title = title, desc = "A clipped gradient.") |>
    vl_push(vl_viewport(width = 0.5, height = 0.5, clip = TRUE)) |>
    vl_draw(vl_rect_grob(
      gp = vl_gpar(fill = vl_linear_gradient(c(fill, "blue")))
    )) |>
    vl_draw(vl_points_grob(c(0.2, 0.8), 0.5, gp = vl_gpar(fill = fill))) |>
    vl_pop()
}

svg_ids <- function(svg) {
  regmatches(svg, gregexpr(' id="[^"]*"', svg))[[1]]
}

test_that("two renders of the same scene give identical SVG", {
  s <- ids_scene()
  expect_identical(vl_scene_svg(s), vl_scene_svg(s))
  # also with the render cache off (a fresh compile each time)
  withr::local_options(vellum.cache = FALSE)
  expect_identical(vl_scene_svg(s), vl_scene_svg(s))
})

test_that("building the same scene twice gives identical SVG", {
  # ids do not come from a session counter stamped at construction
  # (vl2-d vs vl208-d), which would render identical scenes differently
  a <- vl_scene_svg(ids_scene())
  invisible(lapply(1:5, function(i) vl_scene(1, 1)))
  b <- vl_scene_svg(ids_scene())
  expect_identical(a, b)
  expect_identical(svg_lines(ids_scene()), svg_lines(ids_scene()))
})

test_that("every id shares one per-document prefix, distinct across scenes", {
  a <- vl_scene_svg(ids_scene())
  b <- vl_scene_svg(ids_scene(fill = "green"))
  ia <- svg_ids(a)
  ib <- svg_ids(b)
  # title, desc, clipPath and gradient ids all carry the document prefix
  pa <- unique(sub(' id="(vl[0-9a-f]{8})-.*', "\\1", ia))
  pb <- unique(sub(' id="(vl[0-9a-f]{8})-.*', "\\1", ib))
  expect_length(pa, 1L)
  expect_length(pb, 1L)
  expect_match(pa, "^vl[0-9a-f]{8}$")
  expect_true(pa != pb)
  expect_true(any(grepl("-c0\"", ia, fixed = TRUE)))
  expect_true(any(grepl("-t\"", ia, fixed = TRUE)))
  # no id is shared by the two documents, so both can sit on one page
  expect_length(intersect(ia, ib), 0L)
  # every reference resolves to an id in its own document
  refs <- regmatches(a, gregexpr("url\\(#[^)]*\\)", a))[[1]]
  refs <- unique(sub("^url\\(#(.*)\\)$", "\\1", refs))
  expect_gt(length(refs), 0L)
  expect_true(all(paste0(' id="', refs, '"') %in% ia))
  lab <- strsplit(sub('.*aria-labelledby="([^"]*)".*', "\\1", a), " ")[[1]]
  expect_true(all(paste0(' id="', lab, '"') %in% ia))
  # no stray placeholder survives
  expect_false(grepl("\001|\\\\0", a))
})

test_that("an explicit a11y_prefix names every id", {
  s <- S7::set_props(ids_scene(), a11y_prefix = "fig1")
  svg <- vl_scene_svg(s)
  ids <- svg_ids(svg)
  expect_true(all(startsWith(ids, ' id="fig1-')))
  expect_match(svg, 'aria-labelledby="fig1-t fig1-d"', fixed = TRUE)
})

test_that("a grob's id/role are emitted as SVG data-* / role attributes", {
  s <- vl_scene(2, 2) |>
    vl_draw(vl_circle_grob(
      r = 0.3,
      id = "pt1",
      role = "img",
      gp = vl_gpar(fill = "red", col = NA)
    ))
  txt <- svg_text(s)
  expect_match(txt, 'data-vellum-id="pt1"')
  expect_match(txt, 'role="img"')
})

test_that("grobs without metadata add no wrapping group/attributes", {
  s <- vl_scene(2, 2) |>
    vl_draw(vl_circle_grob(r = 0.3, gp = vl_gpar(fill = "red", col = NA)))
  txt <- svg_text(s)
  expect_no_match(txt, "data-vellum-")
})

test_that("attribute values are XML-escaped", {
  s <- vl_scene(2, 2) |>
    vl_draw(vl_circle_grob(
      r = 0.3,
      id = 'a&b"c',
      gp = vl_gpar(fill = "red", col = NA)
    ))
  txt <- svg_text(s)
  expect_match(txt, "data-vellum-id=\"a&amp;b&quot;c\"")
})

test_that("a named colourless text grob keeps following SVG output well-nested", {
  # A *named* (metadata) text grob with col = NA is a non-rich
  # label with no shared colour, so the scene walk skipped it -- but it had
  # already opened a metadata <g>. Failing to close that node left the SVG
  # backend's node buffer dangling and mis-nested every following element.
  s <- vl_scene(2, 2) |>
    vl_draw(vl_text_grob("hi", id = "t1", gp = vl_gpar(col = NA))) |>
    vl_draw(vl_rect_grob(
      width = 0.5,
      height = 0.5,
      name = "after",
      gp = vl_gpar(fill = "blue")
    ))
  txt <- svg_text(s)
  # The following grob's metadata still lands in the document...
  expect_match(txt, 'data-vellum-name="after"')
  # ...and the whole document parses as balanced XML (unbalanced <g> throws).
  expect_no_error(xml2::read_xml(txt))
})

test_that("control characters in labels, keys, names and titles are dropped from SVG", {
  skip_if_not_installed("xml2")
  s <- vl_scene(2, 2, title = "t\002itle") |>
    vl_draw(vl_text_grob(
      paste0("a\001b\033c", "\uFFFE", "d"),
      key = "k\003ey",
      name = "n\004m"
    ))
  txt <- svg_text(s)
  expect_false(grepl("[\001-\010\013\014\016-\037]", txt))
  doc <- xml2::read_xml(txt)
  expect_match(xml2::xml_text(doc), "abcd")
  expect_match(txt, 'data-key="key"')
})

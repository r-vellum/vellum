# Render a keyframe animation to `path`.

- `keyframes` — a list of compiled `Scene` external pointers (the `K`
  states).

- `seg` — per frame, the 0-based index of the frame's **left** keyframe
  (the right one is `seg + 1`).

- `frac` — per frame, the eased interpolation fraction in `[0, 1]`,
  applied to **positional** geometry (and to every discrete `t >= 0.5`
  snap).

- `frac_col`, `frac_size`, `frac_alpha` — the same schedule for the
  colour, size and opacity classes, each the same length as `frac`. Pass
  `frac` for all three to ease everything on one curve (the default, and
  byte-identical to a single-fraction tween); pass a differently-eased
  vector to have, say, position arrive on a cubic curve while colour
  crossfades linearly. The alpha schedule also drives the enter/exit
  fade of keyed elements.

- `format` — `"frames"` (a PNG per frame into directory `path`),
  `"apng"` (a single animated PNG at `path`), or `"gif"` (a looping
  animated GIF).

- `delay_num`/`delay_den` — per-frame delay as a fraction of a second
  (e.g. `1`/`25` for 25 fps); rounded to centiseconds for GIF.

- `gif_speed` — GIF only: NeuQuant palette sample factor, 1 (best) to 30
  (fastest). Ignored by the other formats.

- `gif_dither` — GIF only: apply Floyd–Steinberg dithering.

## Usage

``` r
render_animation(
  keyframes,
  seg,
  frac,
  format,
  path,
  delay_num,
  delay_den,
  gif_speed,
  gif_dither,
  frac_col,
  frac_size,
  frac_alpha,
  text_variants,
  text_frame,
  threads = 1L
)
```

## Details

- `text_variants`, `text_frame` — per-frame text: a list of compiled
  scenes holding keyed text nodes, and per frame the 1-based variant
  whose text replaces the frame's same-keyed text nodes (0 = none). An
  empty `text_frame` means no per-frame text.

- `threads` — how many threads rasterise frames, at least 1 (default 1).
  [`vl_render_animation()`](https://r-vellum.github.io/vellum/reference/vl_render_animation.md)
  passes `options(vellum.threads)` or `.cores()`.

Returns any renderer degradation warnings (currently none for the raster
path).

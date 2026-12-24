# Clear the render cache

vellum memoises compiled scenes keyed on an object-identity token so
repeat renders of an unchanged scene (multi-format export, a
[`vl_display()`](https://r-vellum.github.io/vellum/reference/vl_display.md)
resize back to a prior size, or animation replaying a fixed set of
frames) are cheap. The cache is transparent — a cached render is
byte-identical to an uncached one — and bounded
(`options(vellum.cache_size=)`, default 8), so you rarely need this; it
is provided to reclaim memory or to force a cold render in benchmarks.
It also empties the memo of parsed colours. A scene and the scenes
[`vl_edit_node()`](https://r-vellum.github.io/vellum/reference/vl_node_names.md)
derived from it still share their unchanged subtrees after a clear, so
their repaint boundaries (`vl_viewport(cache = TRUE)`) are drawn once
and reused again. Disable caching entirely with
`options(vellum.cache = FALSE)`.

## Usage

``` r
vl_clear_render_cache()
```

## Value

`NULL`, invisibly.

## Examples

``` r
vl_clear_render_cache()
```

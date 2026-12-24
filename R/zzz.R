.onLoad <- function(libname, pkgname) {
  # Register the vctrs double-dispatch coercion methods. A static NAMESPACE
  # `S3method()` directive can't name the intermediate generic
  # (`vec_ptype2.vellum_unit`), so use vctrs's registrar. It warns that it
  # "can't find generic `vec_ptype2.vellum_unit` in package vctrs" because that
  # intermediate generic is created on demand, not exported by vctrs; the method
  # still registers (covered by the unit coercion tests). The warning is a known
  # false positive, so silence it to keep load and `R CMD check` clean.
  suppressWarnings(suppressMessages({
    vctrs::s3_register("vctrs::vec_ptype2.vellum_unit", "vellum_unit")
    vctrs::s3_register("vctrs::vec_cast.vellum_unit", "vellum_unit")
  }))
  # Register S7 methods (compile generic etc.) so dispatch works once installed.
  S7::methods_register()
  # Populate the lint registry. Done here, not at build time, so the rules
  # survive a `load_all()` and so a downstream package can add its own with
  # `vl_lint_rule()` from its own `.onLoad`.
  .register_builtin_lint_rules()
  # Default options. `vellum.warn_on_degrade`: warn (once per render) when a
  # backend cannot fully honour the scene (e.g. a PDF pattern/mask it dropped).
  op <- options()
  # `vellum.simplify`: Douglas-Peucker tolerance in device px for polylines and
  # polygons. 0.1 px is well below one pixel, so a dropped vertex cannot change
  # what is rasterised; 0 disables the pass entirely.
  defaults <- list(vellum.warn_on_degrade = TRUE, vellum.simplify = 0.1)
  toset <- !(names(defaults) %in% names(op))
  if (any(toset)) {
    options(defaults[toset])
  }
  invisible()
}

# Raise an error a Rust function handed back as a value. On webR an expected
# error does not rely on unwinding, so a Rust function that fails there
# returns a condition of class `vellum_rust_error` instead (`Fallible` in
# src/rust/src/lib.rs); the generated wrappers in R/extendr-wrappers.R pass
# every such call through here.
# Elsewhere the error is raised by extendr itself and this returns `x`.
.vl_raise <- function(x) {
  if (inherits(x, "vellum_rust_error")) {
    # Name the wrapper's call, as an error raised natively from `.Call()` does.
    x$call <- sys.call(-1L)
    stop(x)
  }
  x
}

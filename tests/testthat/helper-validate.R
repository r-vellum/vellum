# Input validation at the public entry points: every error must name the
# offending argument *and* the user-facing function.

# Expect a cli error from `expr` whose message mentions `arg` in backticks (and
# matches `regexp`, if given) and whose call is `fn()`.
expect_entry_error <- function(expr, fn, arg, regexp = NULL) {
  cnd <- tryCatch(
    {
      force(expr)
      NULL
    },
    error = identity
  )
  expect_s3_class(cnd, "rlang_error")
  if (is.null(cnd)) {
    return(invisible())
  }
  msg <- conditionMessage(cnd)
  expect_match(msg, paste0("`", arg, "`"), fixed = TRUE)
  if (!is.null(regexp)) {
    expect_match(msg, regexp)
  }
  expect_identical(as.character(cnd$call[[1]]), fn)
  invisible(cnd)
}

# `expect_entry_error()` over several calls to `fn`, each given as
# `arg ~ call`, where `arg` is the argument its error must name:
# `expect_entry_errors("f", x ~ f(NA), x ~ f("a"))`. `.match`, if given, holds
# one message regexp per call (NA for none).
expect_entry_errors <- function(fn, ..., .match = NULL) {
  cases <- list(...)
  for (i in seq_along(cases)) {
    case <- cases[[i]]
    re <- if (is.null(.match) || is.na(.match[i])) NULL else .match[i]
    arg <- as.character(case[[2]])
    expect_entry_error(eval(case[[3]], environment(case)), fn, arg, re)
  }
}

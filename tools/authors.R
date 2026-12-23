# Write inst/AUTHORS: the name, version, authors, licence and repository of
# every Rust crate bundled in src/rust/vendor.tar.xz, as CRAN's policy on Rust
# packages asks. The list comes from `cargo metadata` run against the vendored
# sources, so it covers exactly what the tarball ships. Also write
# inst/LICENSE.note with the licence text of each crate that ships none.
#
# Run from the package root after tools/vendor.sh (which calls it) and before
# a release:
#
#   Rscript tools/authors.R
#
# Needs cargo, xz and the jsonlite package.

local({
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("tools/authors.R needs the jsonlite package.", call. = FALSE)
  }
  if (!nzchar(Sys.which("cargo"))) {
    stop("tools/authors.R needs cargo on the PATH.", call. = FALSE)
  }

  rust_dir <- file.path("src", "rust")
  tarball <- file.path(rust_dir, "vendor.tar.xz")
  if (!file.exists(tarball)) {
    stop("Run tools/authors.R from the package root.", call. = FALSE)
  }

  tmp <- tempfile("vendor")
  dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
  utils::untar(tarball, exdir = tmp)
  vendor <- normalizePath(file.path(tmp, "vendor"), winslash = "/")

  json <- system2(
    "cargo",
    c(
      "metadata",
      "--format-version",
      "1",
      "--locked",
      "--offline",
      "--manifest-path",
      shQuote(file.path(rust_dir, "Cargo.toml")),
      "--config",
      shQuote('source.crates-io.replace-with="vendored-sources"'),
      "--config",
      shQuote(sprintf('source.vendored-sources.directory="%s"', vendor))
    ),
    stdout = TRUE
  )
  status <- attr(json, "status")
  if (!is.null(status) && status != 0) {
    stop("`cargo metadata` failed.", call. = FALSE)
  }

  crates <- jsonlite::fromJSON(
    paste(json, collapse = "\n"),
    simplifyVector = FALSE
  )$packages
  # The vellum crate itself has no source; everything else was vendored.
  crates <- Filter(function(crate) !is.null(crate$source), crates)
  crates <- crates[order(vapply(crates, `[[`, "", "name"))]

  # Many crates leave `authors` empty and credit their contributors in the
  # repository instead; name them as that project's developers.
  field <- function(crate) {
    authors <- unlist(crate$authors)
    authors <- if (length(authors)) {
      paste(sub(" *<[^>]*>", "", authors), collapse = ", ")
    } else {
      sprintf("The %s developers", crate$name)
    }
    c(
      paste0("Name:       ", crate$name, " ", crate$version),
      paste0("Authors:    ", authors),
      paste0("License:    ", crate$license),
      if (!is.null(crate$repository)) {
        paste0("Repository: ", crate$repository)
      },
      ""
    )
  }

  # Crates published without a licence file. Their MIT licence text is
  # written to inst/LICENSE.note with the copyright line of the crate's
  # repository; a crate that also offers Apache-2.0 is redistributed under MIT.
  no_licence_file <- c(
    "extendr-api" = "Copyright (c) 2020 extendr authors",
    "extendr-ffi" = "Copyright (c) 2020 extendr authors",
    "extendr-macros" = "Copyright (c) 2020 extendr authors",
    "i_key_sort" = "Copyright (c) 2024 iShape-Rust",
    "i_overlay" = "Copyright (c) 2023 iShape-Rust",
    "krilla" = "Copyright (c) 2024 Laurenz Stampfl"
  )
  has_licence_file <- function(crate) {
    any(grepl(
      "^(licen[cs]e|copying|unlicense)",
      list.files(file.path(vendor, basename(dirname(crate$manifest_path)))),
      ignore.case = TRUE
    ))
  }
  missing <- Filter(Negate(has_licence_file), crates)
  unknown <- setdiff(
    vapply(missing, `[[`, "", "name"),
    names(no_licence_file)
  )
  if (length(unknown)) {
    stop(
      "No licence file and no copyright line in tools/authors.R for: ",
      paste(unknown, collapse = ", "),
      ". Add the crate to `no_licence_file`.",
      call. = FALSE
    )
  }
  for (crate in missing) {
    if (!grepl("(^|[^A-Za-z-])MIT([^A-Za-z-]|$)", crate$license)) {
      stop(
        sprintf("%s (%s) is not MIT-licensed.", crate$name, crate$license),
        call. = FALSE
      )
    }
  }
  mit <- c(
    "Permission is hereby granted, free of charge, to any person obtaining a copy",
    "of this software and associated documentation files (the \"Software\"), to deal",
    "in the Software without restriction, including without limitation the rights",
    "to use, copy, modify, merge, publish, distribute, sublicense, and/or sell",
    "copies of the Software, and to permit persons to whom the Software is",
    "furnished to do so, subject to the following conditions:",
    "",
    "The above copyright notice and this permission notice shall be included in all",
    "copies or substantial portions of the Software.",
    "",
    "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR",
    "IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,",
    "FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE",
    "AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER",
    "LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,",
    "OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE",
    "SOFTWARE."
  )
  note <- c(
    "Licence texts for the Rust crates bundled in src/rust/vendor.tar.xz that",
    "ship without a licence file of their own (see inst/AUTHORS). Each is",
    "MIT-licensed; those that also offer Apache-2.0 are redistributed under MIT.",
    "This file is generated by tools/authors.R; do not edit it by hand.",
    unlist(lapply(missing, function(crate) {
      c(
        "",
        strrep("-", 78),
        paste0(crate$name, " ", crate$version, " (", crate$license, ")"),
        "",
        "MIT License",
        "",
        no_licence_file[[crate$name]],
        "",
        mit
      )
    }))
  )
  writeLines(note, file.path("inst", "LICENSE.note"))

  header <- c(
    "vellum bundles the source code of the Rust crates below in",
    "src/rust/vendor.tar.xz. Each is distributed under its own licence, as",
    "listed. The licence texts are in each crate's directory in that archive;",
    "for the crates that ship none they are in inst/LICENSE.note.",
    "This file is generated by tools/authors.R; do not edit it by hand.",
    ""
  )

  lines <- c(header, unlist(lapply(crates, field)))
  writeLines(
    lines[-length(lines)],
    file.path("inst", "AUTHORS")
  )
  message(sprintf(
    "Wrote inst/AUTHORS (%d crates) and inst/LICENSE.note (%d crates).",
    length(crates),
    length(missing)
  ))
})

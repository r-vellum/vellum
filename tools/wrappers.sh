#!/usr/bin/env sh
# Regenerate R/extendr-wrappers.R from the Rust crate's #[extendr] metadata.
#
# The package build does not do this (it would compile every crate a second
# time on each install), so run it after changing an exported Rust function's
# signature or doc comment, then `devtools::document()`.
#
#   tools/wrappers.sh          rewrite R/extendr-wrappers.R
#   tools/wrappers.sh --check  fail if the committed file is out of date (CI)
set -eu
cd "$(dirname "$0")/../src"
# The `document` binary links libR. R CMD INSTALL puts R's lib directory on
# the library path for the build; a plain shell does not, so add it here.
R_LIB_DIR="$(R RHOME)/lib"
export LD_LIBRARY_PATH="${R_LIB_DIR}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
# The `document` binary writes ../R/extendr-wrappers.R relative to src/.
cargo run --quiet --manifest-path rust/Cargo.toml --bin document --target-dir rust/target
if [ "${1:-}" = "--check" ]; then
  if ! git diff --exit-code -- ../R/extendr-wrappers.R; then
    echo "R/extendr-wrappers.R is out of date: run tools/wrappers.sh and commit it." >&2
    exit 1
  fi
fi

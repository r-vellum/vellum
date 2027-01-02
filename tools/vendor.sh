#!/usr/bin/env sh
# Regenerate the vendored Rust crate tree and repack the committed tarball in one
# step, so `src/rust/vendor.tar.xz` can never drift from `src/rust/Cargo.lock` by
# hand. Run from anywhere after changing `src/rust/Cargo.toml` / `Cargo.lock`.
#
# It vendors against the EXISTING Cargo.lock (it does not update dependencies).
# To upgrade a crate first bump `Cargo.toml` and run `cargo update` yourself, then
# run this. See tools/UPGRADING-crates.md.
set -eu

PKG_ROOT=$(cd "$(dirname "$0")/.." && pwd)
RUST_DIR="$PKG_ROOT/src/rust"

command -v cargo >/dev/null 2>&1 || { echo "error: cargo not found on PATH" >&2; exit 1; }
command -v xz    >/dev/null 2>&1 || { echo "error: xz not found on PATH (needed to pack vendor.tar.xz)" >&2; exit 1; }
[ -f "$RUST_DIR/Cargo.lock" ] || { echo "error: $RUST_DIR/Cargo.lock missing; run 'cargo generate-lockfile' first" >&2; exit 1; }

echo "== vendoring crates into src/rust/vendor (from the committed Cargo.lock) =="
rm -rf "$RUST_DIR/vendor"
# No --versioned-dirs: keep cargo's default layout (only duplicate majors get a
# version suffix), matching the committed tarball.
cargo vendor --locked --manifest-path "$RUST_DIR/Cargo.toml" "$RUST_DIR/vendor" >/dev/null

echo "== pruning files the build never reads from the vendored crates =="
# CRAN caps a source tarball at 5 MB, and a crate's tests, benches, examples,
# CI config and changelogs are a third of the vendored tree. Licence files and
# READMEs stay: authors.R reads the former, and some crates include the latter
# as their crate docs. Cargo verifies every file listed in a crate's
# .cargo-checksum.json, so the file list is emptied; the "package" hash, which
# ties the crate to Cargo.lock, is kept. Without tests/ some crates' own unit
# tests no longer build (fdeflate, weezl read fixtures from it); only vellum's
# tests are ever run against the vendored tree.
for crate in "$RUST_DIR"/vendor/*/; do
  rm -rf "$crate"tests "$crate"benches "$crate"examples "$crate"docs \
    "$crate".github "$crate".circleci "$crate".vim "$crate"scripts \
    "$crate"readme "$crate"debug_metadata "$crate".cargo
  rm -f "$crate"Cargo.toml.orig "$crate"Cargo.lock "$crate"CHANGELOG* \
    "$crate"RELEASES.md
  checksum="$crate.cargo-checksum.json"
  sed -E 's/"files":\{[^}]*\}/"files":{}/' "$checksum" > "$checksum.tmp"
  grep -q '"files":{},"package":"[0-9a-f]*"}$' "$checksum.tmp" || {
    echo "error: unexpected format in $checksum" >&2
    exit 1
  }
  mv "$checksum.tmp" "$checksum"
done

echo "== stubbing crates that Cargo.lock lists but no target ever builds =="
# A weak feature such as kurbo's "euclid?/std" puts the optional crate in
# Cargo.lock even though nothing enables it, and cargo refuses to resolve the
# lock offline without that crate in the vendor directory. Such a crate keeps
# its manifest, checksum and licence files and gets a src/lib.rs that fails to
# compile with a message naming this script; cargo reads the manifest to
# resolve and never compiles the stub. Dev-dependencies count as used, so the
# offline `cargo test` job builds them from real sources, and a stub that does
# get compiled (a dependency added without re-running this script) says why
# instead of failing with unresolved imports in the crate that uses it.
cargo tree --locked --offline --manifest-path "$RUST_DIR/Cargo.toml" \
  --config 'source.crates-io.replace-with="vendored-sources"' \
  --config "source.vendored-sources.directory=\"$RUST_DIR/vendor\"" \
  --target all -e normal,build,dev --prefix none --format '{p}' |
  awk '{print $1 " " $2}' | LC_ALL=C sort -u > "$RUST_DIR/vendor-used.txt"
for crate in "$RUST_DIR"/vendor/*/; do
  manifest="$crate"Cargo.toml
  name=$(sed -n '/^\[package\]/,/^\[/s/^name = "\(.*\)"$/\1/p' "$manifest")
  version=$(sed -n '/^\[package\]/,/^\[/s/^version = "\(.*\)"$/\1/p' "$manifest")
  [ -n "$name" ] && [ -n "$version" ] || {
    echo "error: no package name or version in $manifest" >&2
    exit 1
  }
  grep -qx "$name v$version" "$RUST_DIR/vendor-used.txt" && continue
  echo "   $name $version"
  find "$crate" -mindepth 1 -maxdepth 1 ! -name Cargo.toml \
    ! -name .cargo-checksum.json ! -name 'LICENSE*' ! -name 'LICENCE*' \
    ! -name 'COPYING*' ! -name 'COPYRIGHT*' -exec rm -rf {} +
  mkdir "$crate"src
  echo 'compile_error!("vendor stub: re-run tools/vendor.sh");' > "$crate"src/lib.rs
done
rm -f "$RUST_DIR/vendor-used.txt"

echo "== packing src/rust/vendor.tar.xz (top-level 'vendor/') =="
# The archive is byte-reproducible, so re-running this script on an unchanged
# Cargo.lock leaves vendor.tar.xz unchanged in git: sorted names, owner 0, a
# fixed mtime, no macOS extended attributes (GNU tar also warns about those),
# and single-threaded xz. xz -9e saves a further 5% over the default level,
# and lc=4,pb=0 (more literal context for text, no position alignment) about
# 12 KB more on Rust sources.
if tar --version 2>/dev/null | grep -q bsdtar; then
  tar_flags="--uid 0 --gid 0 --uname root --gname root --numeric-owner \
    --no-xattrs --no-acls --no-fflags --no-mac-metadata"
else
  tar_flags="--owner=0 --group=0 --numeric-owner --format=gnu"
fi
find "$RUST_DIR/vendor" -exec env TZ=UTC touch -h -t 197001010000 {} +
(cd "$RUST_DIR" && find vendor -type f | LC_ALL=C sort > vendor-files.txt)
# shellcheck disable=SC2086
COPYFILE_DISABLE=1 tar cf - $tar_flags -C "$RUST_DIR" -T "$RUST_DIR/vendor-files.txt" |
  xz -T1 --lzma2=preset=9e,lc=4,pb=0 > "$RUST_DIR/vendor.tar.xz"
rm -f "$RUST_DIR/vendor-files.txt"

echo "== removing the working vendor dir (git-ignored; rebuilt on demand) =="
rm -rf "$RUST_DIR/vendor"

echo "== listing the vendored crates' authors and licences in inst/AUTHORS =="
(cd "$PKG_ROOT" && Rscript tools/authors.R)

echo
echo "done. Sanity-check the source config still matches vendor-config.toml, then"
echo "commit src/rust/Cargo.lock, src/rust/vendor.tar.xz, inst/AUTHORS and"
echo "inst/LICENSE.note together."

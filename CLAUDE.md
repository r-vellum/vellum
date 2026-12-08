# vellum

## Source comments

- Comments in `R/` and `src/rust/src` explain why the code does what it
  does, in the present tense. They do not cite tracker ids (VR-, VL-,
  VP-, VW-, X-, D-, PERF-, F-), sprints, phases or review rounds; those
  belong in PR bodies.

## Tests

- `tests/testthat/test-<file>.R` tests `R/<file>.R`; split a file past
  ~1,500 lines as `test-<file>-<topic>.R`. Suites that cross many files
  keep their own names: `test-backend-parity.R`, `test-contract.R`,
  `test-fuzz.R`, `test-print-methods.R`, `test-rust-defensive.R`,
  `test-snapshot.R`.
- Name each test, and write each comment, after the behaviour it checks.
  No tracker ids (VR-, VL-, VP-, VW-, X-, D-), sprint or review-round
  numbers, and no “fix”, “audit” or “regression for”. This holds for the
  Rust `#[test]` modules in `src/rust` too. A GitHub issue link (`#123`)
  may stay where it explains why a test exists.
- Shared helpers live in `tests/testthat/helper-*.R`; do not redefine
  them locally in a test file.
- Snapshots in `_snaps/<file>.md` follow their test file and test name:
  renaming either renames the snapshot, and the snapshot content must
  not change in a rename. Leave no orphaned snapshots or `.new.md`
  files.

## Commit messages and PR titles (NEWS.md via fledge)

NEWS.md is built by fledge from the squash-merged PR titles, so every PR
title becomes one NEWS bullet. Write it for the user who reads NEWS.md
later.

- **Format:** `type: description`, one sentence in the present tense, no
  trailing period (fledge adds the `(#123).` itself). Example:
  `fix: mark_rule() warns when it drops an NA intercept`.
- **Types** map to NEWS sections: `feat` (Features), `fix` (Bug fixes),
  `docs` (Documentation), `perf` (Performance), `refactor`, `test`,
  `ci`, `build`, `chore`, `style`. Pick the type honestly:
  non-user-facing work (`test`, `ci`, `chore`, `refactor`) is easy to
  prune from NEWS before a release.
- **Breaking changes:** add `!` before the colon (`feat!: ...`,
  `fix!: ...`); fledge prefixes the bullet with “Breaking change:”. Say
  what users must change.
- **No scopes** (`fix(scales): ...`): fledge turns a scope into a `###`
  heading, which our NEWS style does not use. Name the function in the
  description instead.
- **Say what changed for the user,** with functions and arguments in
  backticks and `()` after function names. No tracker ids (VP-, VW-,
  VL-, VR-, X-, D-, F-), sprint or review references, file names or
  implementation narrative in the title; those go in the PR body.
- **One change per PR.** A PR that bundles unrelated fixes makes a bad
  bullet; split it, or title it by its main user-visible change.
- **Linked issues:** put `Closes #123` in the PR body; fledge adds the
  issue to the bullet.
- **NEWS.md is written by fledge.** Do not edit it in a PR; the PR title
  is the entry.
- **Direct commits to main** (releases and version bumps) start with
  `fledge:`. fledge skips those, but reads any other conventional
  message on main as a NEWS entry.

### Releases

Run on an up-to-date `main` with `GITHUB_PAT` set (fledge reads PR
titles from the GitHub API).

1.  `fledge::bump_version("minor")` (or `"patch"`, `"major"`) collects
    the PR titles since the last tag into a new NEWS section, sets the
    version and commits `fledge: Bump version to X.Y.Z`.
2.  Edit that NEWS section for users: drop `test`, `ci`, `chore` and
    `refactor` bullets nobody needs, merge related bullets. Then
    `fledge::finalize_version(push = TRUE)` amends the commit, tags
    `vX.Y.Z` and pushes both.
3.  Once CI passes, `gh release create vX.Y.Z --title "vellum X.Y.Z"`
    with the NEWS section as notes.
4.  Set `Version: X.Y.Z.9000`, add `# vellum (development version)`
    below the NEWS preamble and commit as
    `fledge: Bump to development version X.Y.Z.9000`.

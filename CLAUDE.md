# vellum

## Source comments

- Comments in `R/` and `src/rust/src` explain why the code does what it
  does, in the present tense. They do not cite tracker ids (VR-, VL-,
  VP-, VW-, X-, D-, PERF-, F-), sprints, phases or review rounds; those
  belong in NEWS.md and commit messages.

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

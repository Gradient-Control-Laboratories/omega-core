# Implementation Plan: Rename `@surface` Annotation to `@treatment`

## Overview

This plan executes `spec.md` in three phases on branch `rename-surface-to-treatment`:

1. **Phase 1 (`gsl fix` `treatment` Fixer & `registry` Ordering — FR-3):** Reorder `registry` in
   `cmd/fix/internal/fix/fix.go` so token/text-based fixers precede parser-dependent fixers (with
   a separator comment), and implement the token-based `treatmentFixer` with unit and CLI flag
   tests so it can be dogfooded directly on `stdlib/material/` in Phase 2.
2. **Phase 2 (Schema, Parser, Consumers & Stdlib — FR-1, FR-2, FR-4):** Rename `Surface` /
   `SurfaceKind` to `Treatment` / `TreatmentKind` in `program/program.proto` and Go helpers,
   introduce `@treatment` in `parser` while rejecting legacy `@surface` with an actionable
   migration error, update `internal/assembler/annotation` and `tool/materialswatch`, dogfood
   `gsl fix -treatment` across all 12 `stdlib/material/` `.gsl` files, rebuild all
   pre-parsed `package.pb` bundles, and verify end-to-end single-pass `gsl fix` + parse
   integration.
3. **Phase 3 (Docs, Golden Verification, Clean Test Guards & Finalization — FR-5, NFRs):** Update
   preamble, language specs, design docs, viewer comments, and `CHANGELOG.md`; execute the Golden
   Verification Protocol and `clean-go-test-guards` audit; run full repository quality gates; and
   finalize metrics and track metadata.

## Execution Metrics & Effort Tracking

| Metric             | Elapsed Time |
| :----------------- | :----------- |
| **Spec Creation**  | `~87 mins`   |
| **Plan Creation**  | `~7 mins`    |
| **Implementation** | `~8 mins`    |
| **Code Review**    | `~15 mins`   |
| **Effort**         | `~95k tokens`|

## Phase 1: `gsl fix` `treatment` Fixer & `registry` Ordering

- [x] Task: Compute and record active **Spec Creation** and **Plan Creation** times via transcript
  turn deltas (10-minute idle cutoff), display the breakdown in chat, and record the
  implementation start timestamp in `plan.md`.

- [x] Task: Write failing unit and CLI tests for `treatmentFixer` and `registry` ordering (Red
  Phase)
  - [x] Create `cmd/fix/internal/fix/treatment_test.go` covering:
    - Single-line, multi-line (`@surface\nfn(...) { ... }`), comment-separated, and stacked
      annotations (`@deprecated("...") @surface fn(...)` and `@surface @deprecated("...") fn(...)`)
      rewritten to `@treatment`.
    - Preservation of PR #273-style top-level `@surface` variable assignments (single-line,
      multi-line, comment-separated, multi-name).
    - Preservation of comments (`//`, `/* ... */`), string literals, nested functions (brace depth
      > 0), parameter annotations, `@surface(...)` with arguments, keywords (`return`, `audio`,
      `import`), malformed `@surface foo(1);`, and non-adjacent `@ surface`.
    - CRLF preservation and idempotency on already-fixed and PR #273-style files.
    - Registry lookup (`fix.ByName("treatment")`) and ordering assertion verifying all
      token/text-based fixers run before parser-dependent fixers.
  - [x] Add/extend a CLI test in `cmd/fix/internal/cli/` or `cmd/fix/internal/config/` verifying
    `gsl fix -treatment` selects and runs `treatmentFixer`.

- [x] Task: Implement `treatmentFixer` and reorder `registry` in `cmd/fix/internal/fix` (Green
  Phase)
  - [x] Implement `treatmentFixer` in `cmd/fix/internal/fix/treatment.go` using `tokenizeGSL`,
    `extractCodeTokens`, and `findMatchingCloseParen` per FR-3.3.
  - [x] Reorder `registry` in `cmd/fix/internal/fix/fix.go` so token/text-based fixers
    (`treatmentFixer`, `omegaImportFixer`, `domainFixer`, `textureFixer`, `logicalFixer`,
    `operatorsFixer`, `uiControlsFixer`) precede parser-dependent fixers (`sceneFixer`,
    `rangeFixer`, `stdlibFixer`), with an explicit separator comment between the two groups.
  - [x] Run targeted tests: `go test -count=1 ./cmd/fix/...`.

- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

## Phase 2: Schema, Parser, Consumers & Stdlib Rename

- [x] Task: Rename `Surface` / `SurfaceKind` to `Treatment` / `TreatmentKind` in `program` (TDD)
  - [x] Write/update failing unit tests in `program/clone_test.go` (`TestCloneTreatment`) asserting
    `CloneTreatment`, `TreatmentKind_TREATMENT_MATERIAL`, `TreatmentKind_TREATMENT_FINISH`,
    `Assignment.Treatment`, and `Function.Treatment`.
  - [x] Rename `Surface` -> `Treatment`, `SurfaceKind` -> `TreatmentKind`, `SURFACE_*` ->
    `TREATMENT_*` (preserving wire numbers `0..3`), `Function.surface` -> `Function.treatment`, and
    `Assignment.surface` -> `Assignment.treatment` in `program/program.proto`.
  - [x] Regenerate `program/program.pb.go` via `./tool/build-proto.sh`.
  - [x] Rename `CloneSurface` -> `CloneTreatment` and update `CloneAssignment` / `CloneFunction` in
    `program/clone.go`.
  - [x] Run targeted tests: `go test -count=1 ./program/...`.

- [x] Task: Rename `(*FnScope).SetSurface` to `(*FnScope).SetTreatment` in `internal/scope` (TDD)
  - [x] Add/update unit test in `internal/scope/` verifying `(*FnScope).SetTreatment` stores
    `Function.Treatment`.
  - [x] Rename `SetSurface` -> `SetTreatment` in `internal/scope/fn.go`.
  - [x] Run targeted tests: `go test -count=1 ./internal/scope/...`.

- [x] Task: Rename `@surface` to `@treatment` and reject legacy `@surface` in `parser` (TDD)
  - [x] Write/update failing tests in `parser/internal/annotation/annotation_test.go` and
    `parser/internal/parser2/annotation_test.go` verifying:
    - `@treatment` parses on top-level function declarations with 0 arguments and sets
      `Function.Treatment.Kind == TreatmentKind_TREATMENT_PRESET`.
    - `@material` and `@finish` set `TREATMENT_MATERIAL` and `TREATMENT_FINISH` on
      `Function.Treatment` / `Assignment.Treatment`.
    - `@treatment` on a constant, parameter, expression, nested function, or with arguments fails
      with the expected targeted errors.
    - Legacy `@surface` on a function declaration fails with an actionable parse error advising
      `@treatment` and `gsl fix`.
    - `@surface` on an assignment, parameter, or inline expression fails cleanly with an
      unsupported-annotation error (no silent fallthrough while `'surface'` stays in
      `AnnotationDirective`).
  - [x] Update `parser/internal/annotation/annotation.go` and `validate.go`: rename
    `annotation.Surface` -> `annotation.Treatment` (`"treatment"`) and
    `annotation.SurfaceKind` -> `annotation.TreatmentKind`.
  - [x] Update `parser/internal/parser2/grammar.go` (add `'treatment'`, keep `'surface'` in
    `AnnotationDirective` so legacy `@surface` reaches `build_annotation.go`) and
    `parser/internal/parser2/build_annotation.go` (`buildSurfaceDeclaration` ->
    `buildTreatmentDeclaration`, `makeSurface` -> `makeTreatment`, `surfKind` -> `treatmentKind`,
    plus dedicated rejection of `"surface"` advising `@treatment` and `gsl fix`).
  - [x] Rename `parser/internal/parser2/testdata/surface_annotations.{gsl,yaml}` to
    `treatment_annotations.{gsl,yaml}` and update fixtures/goldens.
  - [x] Run targeted tests: `go test -count=1 ./parser/...`.

- [x] Task: Update assembler annotation validator, `tool/materialswatch`, and migrate
  `stdlib/material/` via `gsl fix` (TDD)
  - [x] Update `internal/assembler/annotation/returns.go` and `annotation_test.go`
    (`fn.Treatment`, `TreatmentKind_TREATMENT_MATERIAL`,
    `TestTreatmentPresetIsAnOverloadOfItsOperator`).
  - [x] Update `tool/materialswatch/{adjust,operators,catalog,main,operators_test}.go` to use
    `fn.Treatment`, `TreatmentKind_TREATMENT_*`, and `@treatment` diagnostics/comments.
  - [x] Build `gsl` (`./tool/build-cli.sh`) and run `bin/gsl fix -treatment` across
    `stdlib/material/` to migrate all 12 `.gsl` files (and update any remaining `@surface`
    comments in those files), then rebuild all embedded `package.pb` bundles via
    `./tool/build-stdlib.sh --force`.
  - [x] Add an end-to-end integration test in `cmd/fix/internal/fix/treatment_test.go` verifying
    that a single `gsl fix` pass on a file containing both legacy `@surface fn(...)` and
    `.min`/`.max` slider properties produces valid GSL that parses cleanly via
    `parser.ParsePackage`.
  - [x] Run targeted tests:
    `go test -count=1 ./cmd/fix/... ./internal/assembler/annotation/... ./stdlib/... ./tool/materialswatch/...`.

- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

## Phase 3: Documentation, Golden Verification, Clean Test Guards & Finalization

- [x] Task: Update preamble, documentation, viewer comments, and `CHANGELOG.md` (FR-5)
  - [x] Update `program/preamble/gsl_description.go` (lines 161-174) and
    `program/preamble/lookup_deprecated_test.go`.
  - [x] Update `doc/gsl_lang_spec_current.md`, `doc/gsl_lang_spec_future.md`, `doc/roadmap.md`,
    and active syntax sections of `doc/material_composition.md` and `doc/material_library.md`
    (leaving historical design-history notes untouched).
  - [x] Update viewer panel comments in `examples/viewer/panels/material-assign.js` and
    `examples/viewer/panels/material-grid.js`.
  - [x] Document the breaking `@surface` -> `@treatment` rename and `gsl fix` migration under
    `## [Unreleased]` in `CHANGELOG.md` (leaving historical entries untouched).
  - [x] Run targeted tests: `go test -count=1 ./program/preamble/...` and
    `./tool/check.sh --shard docs`.

- [x] Task: Execute Golden Verification Protocol (`.agents/skills/golden-verification/SKILL.md`)
  - [x] Review `parser/internal/parser2/testdata/treatment_annotations.yaml` diff and verify zero
    unintended diffs in backend goldens (`.wgsl`, `.glsl`, `.js`).
  - [x] Author `golden_verification_report.md` in
    `conductor/tracks/rename_surface_to_treatment_20261227/`.

- [x] Task: Clean Test Guards Audit (`clean-go-test-guards`)
  - [x] Audit all modified Go production files for test-induced nil guards, redundant defensive
    checks, or unused parameters, and clean up while preserving system-boundary checks.

- [x] Task: Repository-Wide Quality & Test Verification
  - [x] Run `./tool/check.sh --shard lint`, `./tool/check.sh --shard docs`, and full Go test suite
    (`./tool/test-go.sh`).

- [x] Task: Update Track Registry & Finalize Execution Metrics
  - [x] Update `conductor/tracks.md` and
    `conductor/tracks/rename_surface_to_treatment_20261227/metadata.json`.
  - [x] Compute elapsed implementation time, accumulated code review time, and total Effort tokens
    across transcripts, and record them in the `Execution Metrics & Effort Tracking` table above.

- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

## Phase: Review Fixes

- [x] Task: Apply review suggestions `d9a03733`

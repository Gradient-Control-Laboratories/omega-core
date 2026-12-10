# Implementation Plan: First-Class `UIControl` Representation in `program.proto`

## Overview

This plan executes `spec.md` in two review-sized PR phases plus a final verification/hardening
phase:

1. **Phase 1 (PR 1):** Introduce `UIControlKind` and `UIControl` in `program/program.proto`,
   replace `Parameter.kind` and `Parameter.anchor` with `Parameter.uiControl`, update `program`,
   `internal/scope`, and `parser/internal/parser2`, and regenerate `stdlib/*/package.pb`.
2. **Phase 2 (PR 2):** Add `Operand.uiControl`, add the `gsl fix` legacy `ui*` migration pass,
   switch parser annotation building to attach `Operand.uiControl` directly (rejecting raw `ui*`
   calls as a parse error while keeping them in `program/reserved.go`), migrate all anchor-aware
   and value-only compiler passes (`link`, `refs`, `deadcode`, `types`, `eval`, `inline`,
   `property`, `topofold`, `build`, `assembler/ui`, `assembler/variation`), and migrate first-party
   call sites and tests.
3. **Phase 3 (Verification, Golden Audit & Finalization):** Execute golden verification, clean
   test guards audit, repository-wide checks, changelog/registry updates, and metrics finalization.

## Execution Metrics & Effort Tracking

| Metric | Elapsed Time |
| :--- | :--- |
| **Spec Creation** | `~47 mins` |
| **Plan Creation** | `~14 mins` |
| **Implementation** | `Started 2026-12-10T17:47:28-05:00` |
| **Code Review** | `TBD` |
| **Effort** | `TBD tokens` |

## Phase 1 (PR 1): `UIControl` Schema & `Parameter.uiControl`

- [x] Task: Compute and record active **Spec Creation** and **Plan Creation** times via
  transcript turn deltas (10-minute idle cutoff), display the breakdown in chat, and record the
  implementation start timestamp in `plan.md`.

- [x] Task: Define `UIControlKind` and `UIControl` in `program/program.proto` and update
  `Parameter` (TDD)
  - [x] Write failing unit tests in `program/clone_test.go` covering `CloneUIControl` (including
    `Anchor` deep copy) and `CloneParameter` with `UiControl`.
  - [x] Add `enum UIControlKind` and `message UIControl` to `program/program.proto`, and replace
    `Parameter.kind = 5` / `Parameter.anchor = 6` with `UIControl uiControl = 5`.
  - [x] Regenerate `program/program.pb.go` via `./tool/build-proto.sh`.
  - [x] Implement `CloneUIControl` and update `CloneParameter` in `program/clone.go`.
  - [x] Run targeted tests: `go test -count=1 ./program/...`.

- [x] Task: Replace `SetParamKind` with `(*FnScope).SetParamControl` in `internal/scope` (TDD)
  - [x] Write failing unit tests in `internal/scope/scope_test.go` verifying
    `(*FnScope).SetParamControl` records `Parameter.UiControl` (with and without `Anchor`).
  - [x] Add `SetParamControl(index int, ctrl *program.UIControl)` strictly on `*scope.FnScope`
    (with non-nil `f.Function` invariant) and remove `SetParamKind` from `BuilderScope` and
    `PkgFileScope`.
  - [x] Run targeted tests: `go test -count=1 ./internal/scope/...`.

- [x] Task: Update `parser/internal/parser2/build_func.go` to populate `Parameter.uiControl` (TDD)
  - [x] Update/add parser tests in `parser/internal/parser2/` asserting `Parameter.UiControl`
    (`Kind`, `Start`/`End`, and `Anchor` `Reference` for `@direction(origin)`) and existing
    rejection cases (`@spline` on parameter, self-anchor, non-parameter anchor).
  - [x] Add `annotation.UIControlKind(name) (program.UIControlKind, bool)` in
    `parser/internal/annotation/annotation.go` (with tests in `annotation_test.go`) and update
    `buildFunction` in `parser/internal/parser2/build_func.go` to construct `*program.UIControl`
    and call `unwrapScope(fnScope).(*scope.FnScope).SetParamControl(...)`.
  - [x] Regenerate all 59 stdlib protobufs via `./tool/build-stdlib.sh --force`.
  - [x] Run targeted checks: `./tool/check.sh --shard lint` and
    `go test -count=1 ./program/... ./internal/scope/... ./parser/... ./stdlib/... ./assembler/...`.

- [x] Task: PR 1 Readiness (`CHANGELOG.md`, Clean Test Guards & Docs Check)
  - [x] Run `clean-go-test-guards` audit on all Go files modified in Phase 1.
  - [x] Update `CHANGELOG.md` under `## [Unreleased]` (`### Changed` for `UIControl` and
    `Parameter.uiControl`, without internal backlog IDs).
  - [x] Run `./tool/check.sh --shard lint` and `./tool/check.sh --shard docs`.

- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

## Phase 2 (PR 2): `Operand.uiControl`, Pass Migration & Legacy `ui*` Removal

- [ ] Task: Add `Operand.uiControl` to `program/program.proto` and `program/clone.go` (TDD)
  - [ ] Write failing unit test in `program/clone_test.go` verifying `CloneOperand` deep-copies
    `UiControl` and `UiControl.Anchor`.
  - [ ] Add `UIControl uiControl = 10` to `message Operand` in `program/program.proto`, regenerate
    `program/program.pb.go`, and update `CloneOperand` in `program/clone.go`.
  - [ ] Run targeted tests: `go test -count=1 ./program/...`.

- [ ] Task: Add source/token-level `gsl fix` migration pass for legacy `ui*` calls in
  `cmd/fix/internal/fix` (TDD)
  - [ ] Write failing unit tests in `cmd/fix/internal/fix/` covering `uiPoint(x)`,
    `uiTransform(x)`, `uiDirection(x)`, `uiDirection(x, anchor)`, `uiSpline(x)`, and `uiColor(x)`
    on both assignments (`x = uiPoint(...)` -> `@point x = ...`) and inline expressions
    (`sphere(uiPoint([1,2,3]), 5)` -> `sphere(@point [1,2,3], 5)`), idempotency, and a round-trip
    test verifying that a legacy `ui*` document fails parsing before `gsl fix` and parses/assembles
    cleanly after `gsl fix`.
  - [ ] Implement a source/token-level `ui*` fixer in `cmd/fix/internal/fix/` (independent of
    `parser.ParsePackage`, matching existing syntax-removal fixers in `cmd/fix`) and wire it into
    `cmd/fix` CLI flags/defaults.
  - [ ] Run targeted tests: `go test -count=1 ./cmd/fix/...`.

- [ ] Task: Migrate parser to emit `Operand.uiControl` and reject legacy `ui*` calls (TDD)
  - [ ] Write failing parser tests in `parser/internal/parser2/` verifying:
    - `@point`, `@transform`, `@direction`, `@direction(anchor)`, `@spline`, `@color` on
      assignments and inline expressions set `Operand.UiControl` without wrapping in `FnCall`.
    - `op.Start`..`op.End` marks the value span and `op.UiControl.Start`..`op.UiControl.End`
      marks the `@...` directive span.
    - Post-build `@spline` element promotion attaches `UI_CONTROL_TRANSFORM` to non-reference
      elements that lack `UiControl` (preserving postfix-modifier cases like `[x[0]]`).
    - Stacking two `UIControl` annotations on the same element returns a parse error.
    - Calling `uiPoint(...)`, `uiTransform(...)`, `uiDirection(...)`, `uiSpline(...)`, or
      `uiColor(...)` directly returns a parse error suggesting `@...` and `gsl fix`.
  - [ ] Update `parser/internal/parser2/build_annotation.go` and `build_func.go` to implement the
    above; remove `TargetBuiltin` from `parser/internal/annotation/annotation.go` (updating
    `annotation_test.go`) and remove `uiPoint`/`uiTransform`/`uiDirection`/`uiSpline`/`uiColor`
    from `program/builtin.go` while keeping them in `program/reserved.go`.
  - [ ] Run targeted tests: `go test -count=1 ./parser/...`.

- [ ] Task: Migrate anchor-aware compiler passes (`link`, `refs`, `deadcode`, `types`, `eval`,
  `inline`, `topofold`, `assemble`) (TDD)
  - [ ] Write failing unit tests covering:
    - `internal/link`: linking references inside `op.UiControl.Anchor`.
    - `program/refs` and `internal/assembler/deadcode`: keeping a variable alive when referenced
      only via `@direction(center)`'s `UiControl.Anchor`.
    - `internal/types`: type-checking `UIControl` operands and optional `Anchor` (vec3/scalar for
      `POINT`/`COLOR`/`DIRECTION`/anchor; 4x4 matrix for `TRANSFORM`; non-empty matrix list for
      `SPLINE`).
    - `internal/eval`: stamping `ConstValues` on `UIControl` operands without collapsing editable
      literals, and folding `UiControl.Anchor`.
    - `internal/assembler/inline`: preserving `UiControl` and substituting `UiControl.Anchor`
      during inlining and constant-argument substitution.
  - [ ] Implement updates across `internal/link`, `program/refs`, `internal/assembler/deadcode`,
    `internal/types`, `internal/eval/fold.go`, `internal/eval/const.go`,
    `internal/assembler/inline`, `internal/assembler/topofold`, `internal/suggest`, and
    `assembler/assemble.go` (`findMarkers`).
  - [ ] Run targeted tests:
    `go test -count=1 ./internal/link/... ./program/refs/... ./internal/assembler/... ./internal/types/... ./internal/eval/...`.

- [ ] Task: Migrate value-only passes & UI consumers (`build`, `property`, `assembler/ui`,
  `assembler/variation`) (TDD)
  - [ ] Write/update unit tests in `assembler/ui/` and `assembler/variation/` using `@point`,
    `@transform`, `@direction`, `@direction(anchor)`, `@spline`, and `@color` annotations.
  - [ ] Update `assembler/ui/ui.go` (`Extract`, `ExtractWithOperands`, `RewriteSplineControls`)
    and `assembler/variation/variation.go` to inspect `op.UiControl` and `op.Start`..`op.End`.
  - [ ] Remove synthetic `ui*` special-cases from `internal/build/visit_function.go` and
    `internal/assembler/property/derivative.go` (relying on value-only `program.VisitOperand`).
  - [ ] Run targeted tests:
    `go test -count=1 ./internal/build/... ./assembler/... ./backend/...`.

- [ ] Task: Migrate first-party call sites, test fixtures, and parser golden YAMLs
  - [ ] Update `examples/viewer/panels/mesh-import.js` to emit `@transform` instead of
    `uiTransform(...)`.
  - [ ] Update `program/preamble/` docs/descriptions to reflect `@...` annotations and removal of
    raw `ui*` builtins.
  - [ ] Migrate remaining test fixtures across `assembler/`, `backend/`, `eval/`, `internal/`, and
    `parser/` from legacy `ui*` calls to `@...` annotations, and regenerate
    `parser/internal/parser2/testdata/*.yaml`.
  - [ ] Run targeted tests across `eval/`, `backend/`, `cmd/`, and `parser/`.

- [ ] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

## Phase 3: Golden Verification, Clean Test Guards & Finalization

- [ ] Task: Execute Golden Verification Protocol (`.agents/skills/golden-verification/SKILL.md`)
  - [ ] Review all updated `parser/internal/parser2/testdata/*.yaml` diffs and verify zero
    unintended diffs in backend goldens (`.wgsl`, `.glsl`, `.js`).
  - [ ] Author `golden_verification_report.md` in `conductor/tracks/ui_control_proto_20261210/`.

- [ ] Task: Clean Test Guards Audit (`clean-go-test-guards`)
  - [ ] Audit all modified Go production files for test-induced nil guards, redundant defensive
    checks, or unused parameters, and clean up while preserving system-boundary checks.

- [ ] Task: Repository-Wide Quality & Test Verification
  - [ ] Run `./tool/check.sh --shard lint`, `./tool/check.sh --shard docs`, and full Go test
    suite (`go test ./...`).

- [ ] Task: Documentation, Changelog & Registry Updates
  - [ ] Update `CHANGELOG.md` under `## [Unreleased]` (`### Breaking` for removal of legacy `ui*`
    calls and `### Changed` / `### Added` for `UIControl` and `gsl fix`, without internal backlog
    IDs).
  - [ ] Update `conductor/tracks.md`, `conductor/tracks/ui_control_proto_20261210/metadata.json`,
    and `conductor/backlog.md` if applicable.

- [ ] Task: Finalize Execution Metrics & Effort Tracking
  - [ ] Compute elapsed implementation time, accumulated code review time, and total Effort tokens
    across transcripts, and record them in the `Execution Metrics & Effort Tracking` table above.

- [ ] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

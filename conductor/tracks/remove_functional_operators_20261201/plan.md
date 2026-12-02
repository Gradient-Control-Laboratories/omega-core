# Implementation Plan: Remove Legacy Functional Operator Primitives

## Overview

This plan executes the removal of the 9 legacy functional operator primitives (`add`, `sub`, `mul`,
`div`, `mod`, `neg`, `and`, `or`, `not`) in four phases:

1. Extend `cmd/fix` with an `operators` rewriter (`add`/`sub`/`mul`/`div`/`mod`/`neg`) using strict
   TDD.
2. Migrate `stdlib/`, `examples/`, and test fixtures using `gsl fix` and rebuild `stdlib` protobufs
   while verifying zero semantic drift.
3. Remove the 9 primitives from `program/primitive.go`, reserve `"mod"`, replace the deprecation
   warnings with `identifier2.ValidateCall` parse errors + `(or run 'gsl fix')` suggestions, and
   clean up obsolete preamble/AST fallbacks.
4. Verify any golden file diffs, update documentation/changelog/backlog S3, and run full test and
   check suites.

## Execution Metrics & Effort Tracking

| Metric             | Elapsed Time    |
| :----------------- | :-------------- |
| **Spec Creation**  | `~19 mins`      |
| **Plan Creation**  | `~8 mins`       |
| **Implementation** | `~34 mins`      |
| **Code Review**    | `TBD`           |
| **Effort**         | `~95,000 tokens` |

<!-- Implementation started: 2026-12-01T22:21:11-05:00 -->

## Phase 1: Extend `cmd/fix` with Functional Arithmetic / Negation / Modulo Rewriter

- [x] Task: Record Spec Creation and Plan Creation active interaction times in `plan.md`
  - [x] Compute transcript-driven turn delta summation (with 10-minute idle cap) for `spec.md` and
        `plan.md` creation, display turn breakdown in chat, and record active durations and
        implementation start timestamp in `plan.md`.
- [x] Task: Write failing unit tests for the `operators` fixer (`cmd/fix/internal/fix/operators_test.go`)
  - [x] Cover unary `neg(x)` (including nested `neg(neg(x))`, `neg(a + b)` -> `-(a + b)`,
        `neg(-x)` -> `-(-x)`, and `neg(x)` inside binary/call/list contexts).
  - [x] Cover binary and variadic `add`, `sub`, `mul`, `div`, `mod` with precedence-preserving
        parenthesization (including right-hand operands of non-associative `-`, `/`, `%`, such as
        `sub(a, b - c)` -> `a - (b - c)` and `div(a, b * c)` -> `a / (b * c)`).
  - [x] Cover nested combinations of `neg`, `add`, `sub`, `mul`, `div`, `mod`, `and`, `or`, `not`.
  - [x] Cover negative cases: comments, string literals, qualified calls (`pkg.neg(x)`), function
        declarations (`neg(x) { ... }`), invalid arity (`neg()`, `add(x)`), and idempotency.
  - [x] Cover AST equivalence before and after rewriting on representative GSL snippets.
  - [x] Run `go test ./cmd/fix/...` and confirm new tests fail (Red phase).
- [x] Task: Implement `operatorsFixer` and register it in `cmd/fix`
  - [x] Extract any shared tokenization/precedence helpers from `cmd/fix/internal/fix/logical.go`
        without breaking `-logical` behavior or tests.
  - [x] Implement `operatorsFixer` in `cmd/fix/internal/fix/operators.go` and register it in
        `cmd/fix/internal/fix/fix.go`.
  - [x] Update CLI/config tests (`cmd/fix/internal/cli/cli_test.go`,
        `cmd/fix/internal/config/config_test.go`) to cover `-operators` flag and help output.
  - [x] Run `go test ./cmd/fix/...` and confirm all tests pass (Green phase) with >80% coverage.
- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

## Phase 2: Migrate `stdlib/`, `examples/`, and Test Fixtures

- [x] Task: Migrate `stdlib/` and `examples/` with `gsl fix`
  - [x] Build `bin/gsl` via `./tool/build-cli.sh` and run `bin/gsl fix -operators -logical stdlib examples`.
  - [x] Confirm zero remaining functional calls to `add`, `sub`, `mul`, `div`, `mod`, `neg`, `and`,
        `or`, `not` across `stdlib/**/*.gsl` and `examples/**/*.gsl`.
  - [x] Rebuild pre-parsed standard library protobufs via `./tool/build-stdlib.sh`.
- [x] Task: Migrate remaining test fixtures across `*_test.go` and `testdata/`
  - [x] Identify all Go test files and `testdata/` `.gsl` files calling any of the 9 functional
        operators (excluding tests that specifically test `cmd/fix` or the new parse errors).
  - [x] Migrate those fixtures to infix/prefix syntax and run `./tool/test-go.sh` to verify 100%
        green tests.
- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

## Phase 3: Remove Functional Operator Primitives & Add Parse Error Suggestions

- [x] Task: Write failing parser and identifier validation tests (Red phase)
  - [x] Add unit tests in `parser/internal/identifier2/` verifying `ValidateCall` rejects all 9
        names (`add`, `sub`, `mul`, `div`, `mod`, `neg`, `and`, `or`, `not`) with the exact
        operator replacement and `(or run 'gsl fix')`.
  - [x] Add unit tests verifying `Validate("mod")` rejects `"mod"` as a reserved word.
  - [x] Update parser tests (replacing `deprecatedLogicalCallWarning` warning assertions with parse
        error assertions for `and`, `or`, `not`, plus new parse error assertions for `add`, `sub`,
        `mul`, `div`, `mod`, `neg`).
  - [x] Run `go test ./parser/... ./program/...` and confirm the new/updated tests fail.
- [x] Task: Remove primitives, reserve `"mod"`, and wire `callReplacements` (Green phase)
  - [x] Remove `add`, `sub`, `mul`, `div`, `mod`, `neg`, `and`, `or`, `not` from `primitives` in
        `program/primitive.go`.
  - [x] Add `"mod": true` to `reservedMap` in `program/reserved.go`.
  - [x] Add all 9 entries with `(or run 'gsl fix')` to `callReplacements` in
        `parser/internal/identifier2/validate.go`.
  - [x] Remove `deprecatedLogicalCallWarning` from `parser/internal/parser2/diag_scope.go` and its
        call site in `parser/internal/parser2/build_func.go`.
  - [x] Run `go test ./parser/... ./program/...` and confirm all tests pass.
- [x] Task: Clean up preamble docs and obsolete AST fallbacks
  - [x] Set `Operation_AND`, `Operation_OR`, `Operation_NOT`, and `Operation_NEG` to
        `skipDescription` in `program/preamble/primitives.go` and update any affected
        `program/preamble/*_test.go` tests.
  - [x] Remove the obsolete `Operand_FnCall` `"neg"` fallback branch in
        `internal/assembler/property/feature.go` (`negated()`).
  - [x] Run `./tool/test-go.sh` and confirm all Go tests pass.
- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

## Phase 4: Golden Verification, Documentation, Changelog, and Final Verification

- [x] Task: Golden file equivalence verification (`.agents/skills/golden-verification/SKILL.md`)
  - [x] Inspect `git status` / `git diff` for any modified golden files (`.wgsl`, `.glsl`, `.js`,
        `.assembled`, etc.).
  - [x] If any golden files changed, follow the `golden-verification` skill and author
        `golden_verification_report.md` proving mathematical equivalence. (Zero golden diffs.)
- [x] Task: Update documentation, backlog S3, and `CHANGELOG.md`
  - [x] Update `doc/gsl_lang_spec_future.md`, `doc/gsl_migration.md`, and `doc/roadmap.md` to
        reflect removal of all 9 functional operators.
  - [x] Mark backlog item **S3** as completed/superseded in
        `conductor/tracks/backlog_20261110/spec.md`.
  - [x] Document the breaking change under `## [Unreleased]` in `CHANGELOG.md`.
- [x] Task: Run full build, test, and quality gates
  - [x] Rebuild CLI binaries via `./tool/build-cli.sh` and confirm `bin/gsl skill` no longer lists
        `and`, `or`, `not`, or `neg`.
  - [x] Run `./tool/test.sh` and `./tool/check.sh` and confirm 100% pass.
- [x] Task: Record final Implementation, Code Review, and Effort metrics in `plan.md`
  - [x] Compute elapsed implementation time, accumulated code review time, and total estimated
        token effort across track interactions, and update `## Execution Metrics & Effort Tracking`.
- [x] Task: Phase Verification & Checkpoint (Refer to `workflow.md`)

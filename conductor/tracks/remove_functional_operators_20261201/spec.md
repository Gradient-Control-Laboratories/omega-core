# Specification: Remove Legacy Functional Operator Primitives

## Overview

GSL provides standard prefix and infix operators for arithmetic (`+`, `-`, `*`, `/`, `%`, unary `-`)
and boolean logic (`&&`, `||`, `!`).
Legacy functional equivalents (`add`, `sub`, `mul`, `div`, `mod`, `neg`, `and`, `or`, `not`) remain
in `program/primitive.go`, with `and`, `or`, and `not` already emitting parser deprecation warnings
(backlog item S3).

This chore track removes all nine functional operator primitives from the GSL parser, replaces them
with parse errors that suggest the operator form and `gsl fix` (matching `eq`, `ne`, `gt`, `ge`,
`lt`, `le`, and `modulo`), extends `cmd/fix` to automatically migrate arithmetic/negation/modulo
calls, migrates `stdlib/`, `examples/`, and test fixtures, and cleans up obsolete documentation and
fallback code.
This track supersedes backlog item **S3**.

## Functional Requirements

### 1. Remove Functional Primitives & Reserve `"mod"`

- Remove the following 9 entries from `primitives` in `program/primitive.go`:
  `add`, `sub`, `mul`, `div`, `mod`, `neg`, `and`, `or`, `not`.
- Preserve all underlying AST `program.Operation` enum values (`Operation_ADD`, `Operation_SUB`,
  `Operation_MUL`, `Operation_DIV`, `Operation_MODULO`, `Operation_NEG`, `Operation_AND`,
  `Operation_OR`, `Operation_NOT`) and all assembler/evaluator/backend support, because prefix and
  infix operators still lower to these operations.
- Add `"mod": true` to `reservedMap` in `program/reserved.go` (alongside existing `"add"`, `"sub"`,
  `"mul"`, `"div"`, `"modulo"`, `"neg"`, `"and"`, `"or"`, `"not"`), so `"mod"` cannot be declared
  as a user identifier or function name and triggers `ValidateCall` when called.

### 2. Parse Errors with Replacement Suggestions

- Remove `deprecatedLogicalCallWarning` from `parser/internal/parser2/diag_scope.go` and its call
  site in `parser/internal/parser2/build_func.go` (retaining `warnSpan` and `diagBuilderScope` for
  other parser warnings).
- Add all 9 removed operator names to `callReplacements` in `parser/internal/identifier2/validate.go`
  so calling any of them fails parsing via `ValidateCall` with:
  `'<name>' is a reserved word, not a GSL function; use <replacement>`.
- Include `(or run 'gsl fix')` in the suggestion for every operator that `gsl fix` can rewrite:

| Name  | Parse Error Suggestion        |
| :---- | :---------------------------- |
| `add` | `a + b (or run 'gsl fix')`    |
| `sub` | `a - b (or run 'gsl fix')`    |
| `mul` | `a * b (or run 'gsl fix')`    |
| `div` | `a / b (or run 'gsl fix')`    |
| `mod` | `a % b (or run 'gsl fix')`    |
| `neg` | `-x (or run 'gsl fix')`       |
| `and` | `a && b (or run 'gsl fix')`   |
| `or`  | `a \|\| b (or run 'gsl fix')` |
| `not` | `!x (or run 'gsl fix')`       |

- Qualified member calls (e.g., `pkg.add(...)`, `pkg.mod(...)`) continue to be handled consistently
  with existing `ValidateCall` behavior.
- Non-callable identifier declarations (e.g., `neg = 1;` or `mod = 2;`) continue to be rejected by
  `identifier2.Validate` as reserved words.

### 3. Extend `cmd/fix` with an Arithmetic / Negation / Modulo Rewriter

- Add a new registered fixer (`operators`, enabled by default and selectable via `-operators`) in
  `cmd/fix/internal/fix/` that rewrites functional arithmetic, negation, and modulo calls to
  prefix/infix syntax:
  - `neg(x)` -> `-x` (parenthesizing `x` when its top-level operator has lower precedence than
    unary `-`, and handling `- -x` / `-(-x)` cleanly so it never emits invalid or ambiguous tokens).
  - `add(a, b, ...)` -> `a + b + ...`
  - `sub(a, b, ...)` -> `a - b - ...`
  - `mul(a, b, ...)` -> `a * b * ...`
  - `div(a, b, ...)` -> `a / b / ...`
  - `mod(a, b, ...)` -> `a % b % ...`
- Preserve exact GSL evaluation semantics across nested and variadic calls:
  - Respect GSL operator precedence (`unary -` > `* / %` > `+ -` > comparisons > `&&` > `||` > `?:`),
    inserting parentheses around child arguments or the rewritten result whenever needed to preserve
    semantics (including right-hand operands of non-associative `-`, `/`, `%`, e.g., `sub(a, b - c)`
    -> `a - (b - c)` and `div(a, b * c)` -> `a / (b * c)`).
  - Skip matches inside comments, string literals, qualified calls (`pkg.neg(x)`), and function
    declarations (`neg(x) { ... }`).
  - Leave calls with invalid arity untouched (e.g., `neg()` or `add(x)` with 1 arg).
- Keep the existing `logical` fixer (`-logical`) registered for backward compatibility so existing
  scripts and tests targeting `-logical` continue to work, sharing common token/precedence helpers
  between `logical.go` and `operators.go` where appropriate.
- Ensure `gsl fix` is idempotent: running it twice produces no changes on the second pass.

### 4. Migrate `stdlib/`, `examples/`, and Test Fixtures

- Run `gsl fix -operators -logical` across `stdlib/` and `examples/` to migrate all remaining
  functional calls (`~235` `neg` and `~51` `mod` in `stdlib/`; `~79` `neg`, `2` `mod`, `2` `add`
  in `examples/`).
- Rebuild all pre-parsed standard library protobufs (`./tool/build-stdlib.sh`).
- Migrate remaining test fixtures across `*_test.go` and `testdata/` that rely on functional
  `add`/`sub`/`mul`/`div`/`mod`/`neg`/`and`/`or`/`not` calls (except tests explicitly verifying
  the new parse errors or `cmd/fix` rewriting).
- Verify any affected compiler/backend golden files follow the `golden-verification` protocol to
  confirm mathematical equivalence.

### 5. Cleanup, Documentation, and Changelog

- Update `program/preamble/primitives.go` to set `Operation_AND`, `Operation_OR`, `Operation_NOT`,
  and `Operation_NEG` to `skipDescription` (matching `Operation_ADD`/`SUB`/`MUL`/`DIV`/`MODULO`).
- Remove the obsolete `Operand_FnCall` `"neg"` fallback branch in
  `internal/assembler/property/feature.go` (`negated()`), keeping the `Operation_NEG` check.
- Update `doc/gsl_lang_spec_future.md`, `doc/gsl_migration.md`, and `doc/roadmap.md` to reflect
  removal of all 9 functional operators.
- Mark backlog item **S3** as completed/superseded in `conductor/tracks/backlog_20261110/spec.md`.
- Document the breaking change under `## [Unreleased]` in `CHANGELOG.md`.

## Non-Functional Requirements

- **Zero semantic regressions:** Migrating `stdlib/` and `examples/` from functional calls to
  infix/prefix operators MUST produce mathematically identical ASTs and backend outputs (verified by
  test suites and golden equivalence checks).
- **Pass separation & standalone SDK invariants:** No new external dependencies; preserve strict
  compiler pass boundaries.

## Acceptance Criteria

1. Parsing any call to `add(...)`, `sub(...)`, `mul(...)`, `div(...)`, `mod(...)`, `neg(...)`,
   `and(...)`, `or(...)`, or `not(...)` returns a parse error containing the expected operator
   suggestion and `(or run 'gsl fix')`.
2. Declaring a variable or function named `mod` (or any of the other 8 names) is rejected as a
   reserved word.
3. `gsl fix` cleanly rewrites unary, binary, variadic, and nested calls to all 9 operators with
   correct parenthesization, preserving comments/strings/qualified calls, and is idempotent.
4. Zero calls to any of the 9 removed functional operators remain in `stdlib/` or `examples/*.gsl`,
   and `./tool/build-stdlib.sh` produces up-to-date `package.pb` files with no diff.
5. `bin/gsl skill` no longer lists `and`, `or`, `not`, or `neg` as callable primitive functions.
6. `./tool/test.sh` and `./tool/check.sh` pass 100%, and any golden file diffs are verified via
   `golden_verification_report.md`.
7. `CHANGELOG.md` and `conductor/tracks/backlog_20261110/spec.md` (S3) are updated.

## Out of Scope

- Removing other callable primitives that have no infix/prefix operator form (`min`, `max`, `abs`,
  `pow`, `square`, `sqrt`, `floor`, `ceil`, `round`, trigonometric/log/exp functions, `remap`,
  `collect`, `map`, `reduce`, `select`, `compare`, `access`).
- Removing `Operation_*` protobuf enum values or changing backend code generation for arithmetic
  and logical operations.
- Migrating `.gsl` files in external repositories outside `omega-core` (such as `omega`), which
  can be migrated separately using the updated `gsl fix` binary.

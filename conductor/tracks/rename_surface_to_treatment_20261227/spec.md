# Track Specification: Rename `@surface` Annotation to `@treatment`

## Overview

`omega-core` currently uses `@surface` on top-level function declarations to mark surface-operator
presets in the material catalog (`program.SurfaceKind_SURFACE_PRESET`).
In parallel, PR #273 ("Prototype: design from quilts, claims and parts, with a bench vise")
introduces `@quilt` on top-level variable assignments for nominal geometric surfaces, which will be
renamed to `@surface` before or upon merge.

To free the `@surface` annotation name for geometric surfaces without ambiguity, this track renames
the existing material-operator `@surface` annotation to `@treatment`, renames the associated
`program.proto` and Go AST types from `Surface*` to `Treatment*`, updates all embedded standard
library material packages and documentation, and adds a `gsl fix` migration pass that safely
distinguishes legacy `@surface` function annotations from PR #273's `@surface` variable
assignments.

This is a **breaking language change** for existing GSL source files using `@surface` on function
declarations.

## Functional Requirements

### FR-1: Language & Parser (`@treatment` Annotation)

1. **Rename `@surface` to `@treatment`:**
   - Add `'treatment'` to `AnnotationDirective` in `parser/internal/parser2/grammar.go` and
     replace `annotation.Surface` with `annotation.Treatment` in
     `parser/internal/annotation/annotation.go` and `validate.go`.
   - `@treatment` remains valid **only** on top-level function declarations (`TargetFunction`) and
     takes **0 arguments**.
   - Applying `@treatment` to a variable assignment, function parameter, expression, nested
     function, or with arguments produces the same targeted parse errors previously emitted for
     `@surface`.
2. **Breaking Rejection of Legacy `@surface`:**
   - Keep `'surface'` in `AnnotationDirective` (`parser/internal/parser2/grammar.go`) so the parser
     recognizes `@surface` and intercepts it in `parser/internal/parser2/build_annotation.go`
     with an actionable parse error directing authors to `@treatment` and `gsl fix` (for example:
     `@surface on a function declaration was renamed to @treatment; run 'gsl fix' to update`).
   - Keeping `'surface'` in `AnnotationDirective` also simplifies PR #273's rebase, where
     `@surface` will be accepted on `TargetAssignment` while retaining the migration hint on
     `TargetFunction`.
   - Compilation semantics are unchanged: `@treatment` is recorded on `Function.treatment` and
     never lowered.

### FR-2: Protobuf Schema & Go Symbol Renames

1. **`program/program.proto` (and regenerated `program/program.pb.go`):**
   - Rename `message Surface` to `message Treatment`.
   - Rename `enum SurfaceKind` to `enum TreatmentKind`.
   - Rename enum values `SURFACE_UNSPECIFIED`, `SURFACE_MATERIAL`, `SURFACE_FINISH`,
     `SURFACE_PRESET` to `TREATMENT_UNSPECIFIED`, `TREATMENT_MATERIAL`, `TREATMENT_FINISH`,
     `TREATMENT_PRESET` (preserving wire numbers `0`, `1`, `2`, `3`).
   - Rename `Function.surface` (field 6) to `Function.treatment`.
   - Rename `Assignment.surface` (field 6) to `Assignment.treatment`.
2. **Go Packages, Helpers & Tests:**
   - `program/clone.go` & `program/clone_test.go`: `CloneSurface` -> `CloneTreatment`,
     `TestCloneSurface` -> `TestCloneTreatment`.
   - `internal/scope/fn.go`: `(*FnScope).SetSurface` -> `(*FnScope).SetTreatment`.
   - `parser/internal/annotation/annotation.go` & `annotation_test.go`:
     `annotation.Surface` -> `annotation.Treatment`,
     `annotation.SurfaceKind` -> `annotation.TreatmentKind`.
   - `parser/internal/parser2/build_annotation.go`:
     `buildSurfaceDeclaration` -> `buildTreatmentDeclaration`,
     `makeSurface` -> `makeTreatment`, `surfKind` -> `treatmentKind`.
   - `parser/internal/parser2/testdata/`: rename `surface_annotations.gsl` and
     `surface_annotations.yaml` to `treatment_annotations.gsl` and `treatment_annotations.yaml`
     and update golden expectations.
   - `internal/assembler/annotation/returns.go` & `annotation_test.go`: update `fn.Surface` ->
     `fn.Treatment`, `SurfaceKind_SURFACE_MATERIAL` -> `TreatmentKind_TREATMENT_MATERIAL`, and
     `TestSurfacePresetIsAnOverloadOfItsOperator` -> `TestTreatmentPresetIsAnOverloadOfItsOperator`.
   - `tool/materialswatch/adjust.go`, `operators.go`, `catalog.go`, `main.go`, `operators_test.go`:
     update `fn.Surface` -> `fn.Treatment`, `SurfaceKind_SURFACE_*` -> `TreatmentKind_TREATMENT_*`,
     and error/comment references from `@surface` to `@treatment`.

### FR-3: `gsl fix` Migration (`treatment` Fixer)

1. **New Fixer Registration & `registry` Ordering:**
   - Add a `treatment` fixer in `cmd/fix/internal/fix/treatment.go` and register it in `registry`
     in `cmd/fix/internal/fix/fix.go`.
   - Reorder `registry` so all token/text-based fixers that do **not** require the file to parse
     (`treatmentFixer`, `omegaImportFixer`, `domainFixer`, `textureFixer`, `logicalFixer`,
     `operatorsFixer`, `uiControlsFixer`) run **before** all parser-dependent fixers that invoke
     `parser.ParsePackage` (`sceneFixer`, `rangeFixer`, `stdlibFixer`).
   - Add an explicit separator comment in `cmd/fix/internal/fix/fix.go` between the two groups
     documenting this invariant so future fixers preserve it.
   - Add an integration test verifying that a single `gsl fix` pass migrates a file containing
     both legacy `@surface fn(...)` and `.min`/`.max` slider properties and leaves it valid GSL.
2. **Syntactic Disambiguation Between Legacy `@surface` and PR #273 `@surface`:**
   - Legacy `@surface` (to be renamed) and PR #273's `@quilt` -> `@surface` (to be preserved) are
     syntactically disjoint:

| Characteristic        | Legacy `@surface` (Rename to `@treatment`) | PR #273 `@quilt` -> `@surface` (Preserve) |
| :-------------------- | :----------------------------------------- | :---------------------------------------- |
| Target construct      | Top-level function declaration             | Top-level single-variable assignment      |
| Tokens after target   | `<ident> '(' ... ')' '{' ... '}'`          | `<ident> '=' <expr> ';'`                  |
| Annotation arguments  | None (0 arguments)                         | None (0 arguments)                        |
| Scope                 | Top-level (brace depth 0)                  | Top-level (brace depth 0)                 |

3. **Token-Based Implementation:**
   - Implement the fixer using `tokenizeGSL` and `extractCodeTokens` (not `parser.ParsePackage`),
     because legacy files containing `@surface fn(...)` will no longer parse after FR-1.
   - Decision flow at brace depth 0:

```text
@ adjacent to ident("surface") at brace depth 0
  |
  +--> followed by '(' (has arguments) ---------------------> [Leave untouched]
  |
  +--> skip any stacked @annotations on same decl
         |
         +--> <non-keyword-ident> '(' ... ')' '{' ----------> [Rename "surface" -> "treatment"]
         |
         +--> <ident> '=' or ',' ---------------------------> [Leave untouched (PR #273 @surface)]
         |
         +--> anything else --------------------------------> [Leave untouched]
```

   - Exclude GSL keywords (`return`, `audio`, `import`) from `<non-keyword-ident>`, verify the
     matching `)` via `findMatchingCloseParen` is immediately followed by `{`, and require `@` to
     be immediately adjacent to `surface` (`atTok.End == surfaceTok.Start`).

   - Comments (`//`, `/* ... */`) and string literals MUST NOT be modified.
   - Non-top-level occurrences (brace depth > 0) and parameter annotations MUST NOT be modified.
   - Multi-line annotations (`@surface\nfn(...) { ... }`) and comments between `@surface` and the
     function name MUST be handled cleanly.
   - Preserve line endings (LF / CRLF) and untouched whitespace.
   - Idempotent: re-running `gsl fix` on already-migrated files or files using PR #273's `@surface`
     on variable assignments produces zero changes.

### FR-4: Standard Library & Pre-Parsed Packages

- Rename `@surface` to `@treatment` across all 12 standard library material files under
  `stdlib/material/` (`bulk/ceramic`, `coat/{coating,plated,weathering}`,
  `collection/{classic,playful}`, `material.gsl`,
  `process/{cast,machined,molded,printed,sheet}`).
- Rebuild all embedded pre-parsed `package.pb` files via `./tool/build-stdlib.sh`.

### FR-5: Documentation, Preamble & Changelog

- Update `program/preamble/gsl_description.go` (lines 161-174) and
  `program/preamble/lookup_deprecated_test.go`.
- Update language specs and design docs:
  - `doc/gsl_lang_spec_current.md`
  - `doc/gsl_lang_spec_future.md`
  - `doc/material_composition.md` (update active syntax references to `@treatment`; leave
    historical design-history notes such as parked `@surface(4)` sketches untouched)
  - `doc/material_library.md` (update active syntax references to `@treatment`; leave historical
    design notes untouched)
  - `doc/roadmap.md`
- Update viewer panel comments in `examples/viewer/panels/material-assign.js` and
  `examples/viewer/panels/material-grid.js`.
- Document the breaking rename and `gsl fix` migration under `## [Unreleased]` in `CHANGELOG.md`
  (leave historical `CHANGELOG.md` entries and completed track specs untouched).

## Non-Functional Requirements

- **Behavioral Equivalence:** No changes to compiled WGSL, mesh, tape, audio, or evaluation
  outputs for any valid GSL program (zero golden diffs outside AST annotation schema/testdata).
- **Tooling & Quality Gates:** `./tool/build-proto.sh`, `./tool/build-stdlib.sh`,
  `./tool/test-go.sh`, and `./tool/check.sh` must pass cleanly.

## Acceptance Criteria

1. `@treatment` parses on top-level function declarations with 0 arguments and populates
   `Function.treatment` with `TreatmentKind_TREATMENT_PRESET`.
2. `@material` and `@finish` populate `Function.treatment` / `Assignment.treatment` with
   `TREATMENT_MATERIAL` and `TREATMENT_FINISH`.
3. `@surface` on a function declaration fails parsing with a clear error recommending `@treatment`
   and `gsl fix`.
4. `gsl fix` (and `gsl fix --fixers treatment`) rewrites top-level `@surface` function declarations
   (single-line, multi-line, comment-separated, and stacked with other annotations) to `@treatment`
   while leaving top-level `@surface` variable assignments, comments, strings, and nested code
   untouched.
5. `tool/materialswatch` (`ReadOperators` and `adjust`) passes all tests against the updated
   embedded `stdlib/material/` packages.
6. All Go unit/integration tests and `./tool/check.sh` pass with zero regressions.

## Out of Scope

- Implementing or renaming PR #273's `@quilt` annotation to `@surface` (handled in PR #273).
- Renaming unrelated geometric "surface" APIs or variable templates (such as `cmd/compile`'s
  `surface` eval op or `${body}Surface` variable templates in `tool/materialswatch/adjust.go`).
- Adding structured error codes (`program.Diagnostic.ErrCode` / byte `Offset`) or multi-error
  recovery in `parser2` (tracked separately in `conductor/backlog.md`).

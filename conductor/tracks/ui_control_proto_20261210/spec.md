# Specification: First-Class `UIControl` Representation in `program.proto`

## 1. Overview & Motivation

GSL viewport and UI interaction annotations (`@point`, `@transform`, `@direction`, `@spline`,
`@color`, and `@frame`) are currently represented in two inconsistent ways in
`program/program.proto`:

1. **On function parameters (`Parameter`):** Stored as ad-hoc string fields `string kind = 5` and
   `string anchor = 6` (marked with `TODO: review how annotations are manifest in the program
   tree` in `program/program.proto`).
2. **On variable assignments and inline expressions (`Operand`):** No protobuf annotation struct
   exists. Instead, `parser/internal/parser2` wraps the annotated expression in a synthetic
   `FnCall` to `uiPoint`, `uiTransform`, `uiDirection`, `uiSpline`, or `uiColor` (and promotes
   non-reference `@spline` list elements into `uiTransform(...)` calls). Seven or more downstream
   compiler passes (`assembler`, `assembler/ui`, `assembler/variation`, `internal/assembler/inline`,
   `internal/assembler/property`, `internal/assembler/topofold`, `internal/build`, `internal/eval`,
   `internal/types`) must special-case those five synthetic function names.

This track introduces a dedicated, typed `UIControl` message and `UIControlKind` enum in
`program/program.proto` attached directly to `Parameter` and `Operand`, unifying both
representations and eliminating synthetic `ui*` function-call wrappers from the AST.

## 2. Scope & Phased PR Delivery

This refactor is delivered as two focused, sequential PRs:

### Phase 1 (PR 1): `UIControl` Schema & `Parameter.uiControl`

- Add `enum UIControlKind` and `message UIControl` to `program/program.proto`.
- Replace `Parameter.kind` (`string = 5`) and `Parameter.anchor` (`string = 6`) with
  `UIControl uiControl = 5`.
- Update `program/clone.go` (`CloneUIControl`, `CloneParameter`), `internal/scope` (add
  `SetParamControl(index int, ctrl *program.UIControl)` strictly on `*scope.FnScope` and remove
  `SetParamKind` from `BuilderScope` and `PkgFileScope`), and
  `parser/internal/parser2/build_func.go`.
- Regenerate `program/program.pb.go` and embedded `stdlib/*/package.pb` files.

### Phase 2 (PR 2): `Operand.uiControl`, Removal of Synthetic `ui*` Lowering & `gsl fix`

- Add `UIControl uiControl = 10` to `message Operand` in `program/program.proto` and update
  `CloneOperand` in `program/clone.go`.
- Update `parser/internal/parser2/build_annotation.go` so `@point`, `@transform`, `@direction`,
  `@spline`, and `@color` attach `Operand.uiControl` directly to the parsed RHS expression (for
  both `@<ann> name = expr;` assignments and inline `@<ann> expr` expressions) instead of wrapping
  in `uiPoint`/`uiTransform`/`uiDirection`/`uiSpline`/`uiColor` `FnCall`s.
- Preserve `@spline` element promotion by attaching `UI_CONTROL_TRANSFORM` directly onto each
  non-reference element `Operand` of the spline's collection literal.
- Migrate all downstream passes (`internal/types`, `internal/eval`, `internal/link`,
  `internal/assembler/inline`, `internal/assembler/property`, `internal/assembler/topofold`,
  `internal/build`, `assembler/ui`, `assembler/variation`, `assembler/assemble.go`) to inspect
  `op.UiControl` instead of matching synthetic `ui*` function calls.
- Reject raw `uiPoint(...)`, `uiTransform(...)`, `uiDirection(...)`, `uiSpline(...)`, and
  `uiColor(...)` calls with a parse error suggesting the equivalent `@...` annotation and
  `gsl fix`, keep those names in `program/reserved.go`, add a `gsl fix` migration pass in
  `cmd/fix`, and update `examples/viewer/panels/mesh-import.js` and existing tests.

## 3. Protobuf Data Model (`program/program.proto`)

```protobuf
enum UIControlKind {
    UI_CONTROL_UNSPECIFIED = 0;
    UI_CONTROL_POINT       = 1;
    UI_CONTROL_TRANSFORM   = 2;
    UI_CONTROL_DIRECTION   = 3;
    UI_CONTROL_SPLINE      = 4;
    UI_CONTROL_COLOR       = 5;
    UI_CONTROL_FRAME       = 6;
}

message UIControl {
    // Source span of the annotation directive (from '@' through ')' or name).
    Location      start  = 1;
    Location      end    = 2;
    UIControlKind kind   = 3;

    // For UI_CONTROL_DIRECTION: optional anchor point where the viewport arrow
    // originates. On an Operand this may be a variable reference or point
    // literal; on a Parameter it is a Reference to a sibling parameter.
    Operand       anchor = 4;
}
```

### Container Attachments

- `message Parameter`:
  - Remove `string kind = 5;` and `string anchor = 6;`.
  - Add `UIControl uiControl = 5;`.
- `message Operand`:
  - Add `UIControl uiControl = 10;`.

### Mutual Exclusivity Invariant

`UIControlKind` values are mutually exclusive on any single `Parameter` or `Operand`: a value has
at most one `UIControl` hint. Stacking two conflicting `UIControl` annotations on the same
declaration or expression is a parse error.

## 4. Functional Requirements

### 4.1 Parser Semantics

- **Parameters (`build_func.go`):**
  - `@point`, `@transform`, `@color`, `@frame`, and `@direction` (with optional sibling parameter
    anchor `@direction(origin)`) populate `Parameter.uiControl` with the corresponding
    `UIControlKind`, `Start`/`End` locations, and (when anchored) an `Operand` containing a
    `Reference{Name: anchor}`.
  - Invalid parameter annotations (e.g., `@spline` on a parameter, self-anchor, or non-parameter
    anchor) continue to fail with the existing parse error messages.
- **Assignments & Expressions (`build_annotation.go`):**
  - `@point x = [1, 2, 3];` and `x = @point [1, 2, 3];` both attach `UIControl{Kind:
    UI_CONTROL_POINT}` to the RHS `Operand`.
  - `@direction(anchor) d = [0, 0, 1];` attaches `UIControl{Kind: UI_CONTROL_DIRECTION, Anchor:
    anchorOp}` to the RHS `Operand`.
  - `@spline s = [m1, m2];` attaches `UIControl{Kind: UI_CONTROL_SPLINE}` to the collection
    `Operand`. After building the collection literal's elements, each element `Operand` that is not
    a plain `Reference` and does not already carry a `UiControl` receives
    `UIControl{Kind: UI_CONTROL_TRANSFORM}` (preserving postfix-modifier cases such as `[x[0]]`).
  - **Span Contract:** `op.Start`..`op.End` always marks the editable value expression span (e.g.,
    `[1, 2, 3]` or `[[...]]`), while `op.UiControl.Start`..`op.UiControl.End` marks the `@...`
    annotation directive span. `assembler/ui` (`Control.Span`, `Param.Span`, and
    `RewriteSplineControls`) reads `op.Start`..`op.End` directly so source edits rewrite only the
    value expression and preserve the annotation directive.

### 4.2 Linker, Type Checker, Constant Folding & Reference Tracking

- **AST Visitor Contract (`program.VisitOperand`):** `program.VisitOperand` remains strictly
  value-only and does **not** visit `op.UiControl.Anchor`. Value-only passes (`internal/build`,
  `internal/assembler/property/derivative`, `backend/*`) therefore never emit code or derivatives
  for viewport-only anchors. Anchor-aware passes explicitly inspect `op.UiControl.Anchor` when
  non-nil:
- **Linker (`internal/link`):** Explicitly traverses `op.UiControl.Anchor` so variable references
  inside `@direction(center)` are linked and resolved to their `pkgPath`/`refPath`.
- **Reference Analysis & Dead-Code Elimination (`program/refs`, `internal/assembler/deadcode`):**
  Explicitly traverse `op.UiControl.Anchor` so a variable referenced only as a `@direction` anchor
  is kept alive through dead-code elimination until `assembler/ui` extracts it.
- **Type Checker (`internal/types`):** Validates the value type of any `Operand` carrying
  `op.UiControl` (vec3 or scalar broadcast for `POINT`/`COLOR`/`DIRECTION`; 4x4 matrix for
  `TRANSFORM`; non-empty list of 4x4 matrices for `SPLINE`; vec3 or scalar broadcast for
  `UI_CONTROL_DIRECTION`'s optional `anchor`), preserving existing diagnostic clarity.
- **Constant Folding (`internal/eval/fold.go`):** Stamps `ConstValues` on `UIControl` operands and
  their editable literals without collapsing literals inside a `UIControl` subtree so
  `assembler/ui` can bind editable spans by `*program.Operand`. Explicitly folds
  `op.UiControl.Anchor` so `assembler/ui` reads its evaluated constant coordinates.

### 4.3 Assembler, Inliner, Autodiff & Backends

- **Inlining (`internal/assembler/inline`):** Cloning/substituting an `Operand` preserves
  `UiControl` (including substituting references inside `UiControl.Anchor`). Must not drop
  `UiControl` metadata during constant-argument substitution.
- **Autodiff (`internal/assembler/property/derivative.go`):** Differentiating an `Operand` with
  `UiControl` differentiates the underlying value directly (ignoring `UiControl.Anchor`, which
  only places the viewport handle).
- **UI Extraction (`assembler/ui`):** `Extract` and `ExtractWithOperands` inspect `op.UiControl`
  instead of matching `FnCall` names `uiPoint`/`uiTransform`/`uiDirection`/`uiSpline`/`uiColor`.
  `RewriteSplineControls` and all `ui.Control` JSON outputs remain identical.
- **Backend Traversal (`internal/build`):** Backends evaluate the `Operand` directly without any
  special `VisitFnCall` unwrap branch for synthetic `ui*` names.

### 4.4 Removal of Legacy `ui*` Builtin Calls & `gsl fix` Migration (Breaking)

- **Parse-Time Error:** Calling `uiPoint(...)`, `uiTransform(...)`, `uiDirection(...)`,
  `uiSpline(...)`, or `uiColor(...)` directly in GSL source is a parse error advising the user to
  use the corresponding annotation (`@point`, `@transform`, `@direction`, `@spline`, `@color`) and
  run `gsl fix`.
- **Reserved Words:** Retain `uiPoint`, `uiTransform`, `uiDirection`, `uiSpline`, and `uiColor` in
  `program/reserved.go` so they remain reserved identifiers and cannot be shadowed by user
  declarations.
- **Automated Migration (`cmd/fix`):** Add a `gsl fix` fixer that rewrites legacy `uiPoint(x)`,
  `uiTransform(x)`, `uiDirection(x)`, `uiDirection(x, anchor)`, `uiSpline(x)`, and `uiColor(x)`
  calls into their `@point`, `@transform`, `@direction`, `@direction(anchor)`, `@spline`, and
  `@color` annotation forms.
- **First-Party Call Sites:** Update `examples/viewer/panels/mesh-import.js` to emit `@transform`
  and migrate existing test fixtures from `ui*(...)` calls to `@...` annotations.

## 5. Non-Functional Requirements & Constraints

- **Zero Behavioral Regression:** All WGSL, Fidget/MDC mesh, bytecode tape, and audio outputs must
  remain mathematically and structurally equivalent for all existing GSL programs.
- **Pass Separation:** Respect `omega-core` architectural invariants verified by
  `./tool/check.sh --shard lint` (`tool/analyze-deps -rules`).
- **Golden Verification:** Any parser golden YAML updates (`parser/internal/parser2/testdata/*.yaml`)
  must be reviewed for structural equivalence, and backend goldens (`.wgsl`, `.glsl`, `.js`) must
  produce zero unintended diffs.
- **Documentation & Changelog:** Update `CHANGELOG.md` under `## [Unreleased]` (without internal
  backlog IDs) and keep all markdown paths strictly relative (`./tool/check.sh --shard docs`).

## 6. Out of Scope

- `@range` (`Assignment.range` and `Parameter.range`) remains separate for now.
- `@material`, `@finish`, and `@surface` (`PackageFile.annotations`) are unchanged in this track.
- `@scene`, `@duration`, and `@caption` (`Package` directives) are unchanged.
- `@values` remains unimplemented/unsupported in this track.

## 7. Acceptance Criteria

1. `program/program.proto` defines `UIControlKind` and `UIControl`, replacing `Parameter.kind` /
   `Parameter.anchor` (Phase 1) and adding `Operand.uiControl` (Phase 2).
2. All 59 embedded `stdlib/*/package.pb` packages regenerate cleanly via `./tool/build-stdlib.sh`.
3. Parser tests cover all `UIControl` annotations on parameters, assignments, and inline
   expressions, including `@direction(anchor)` and `@spline` element promotion.
4. `assembler/ui` extraction, `RewriteSplineControls`, `assembler/variation`, WGSL shader
   generation, and `eval` tests pass with identical runtime behavior.
5. `./tool/check.sh --shard lint`, `./tool/check.sh --shard docs`, and full Go test suite pass.

## 8. Downstream Migration Notes

- **Phase 1 (`Parameter.uiControl`):** Zero changes required in `omega`, `omega-release`,
  `dm_omega`, or saved `.gsl` documents.
- **Phase 2 (breaking removal of legacy `ui*` calls):**
  - `omega-release` and `dm_omega` require no code changes.
  - `omega` must be updated when bumping `omega-core` (specifically `common/web/mesh-import.js`,
    `webai/agent/canvas/internal/agent/branch_gates.go`,
    `webai/agent/canvas/internal/agent/branch_source.go`, and ~11 test files) to emit and match
    `@transform`/`@spline`/`@point` instead of `uiTransform(...)`/`uiSpline(...)`/`uiPoint(...)`.
  - Saved `.gsl` documents containing legacy `uiTransform(...)` / `uiPoint(...)` calls (e.g., in
    `dm/documents/`) should be migrated with `gsl fix`.

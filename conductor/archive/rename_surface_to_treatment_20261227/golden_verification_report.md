# Golden Verification Report: Rename `@surface` Annotation to `@treatment`

## Summary

- **Track:** `rename_surface_to_treatment_20261227`
- **Base revision:** `origin/main` (`8f1afe9c`)
- **Backend golden diffs (`.wgsl`, `.glsl`, `.js`, `.assembled`):** **0 diffs** (behavior-preserving
  annotation and protobuf schema rename; no compiled output changed).
- **Parser AST golden diffs:** 1 file renamed and updated:
  - `parser/internal/parser2/testdata/surface_annotations.yaml` ->
    `parser/internal/parser2/testdata/treatment_annotations.yaml`

## Verification Details

1. **AST Snapshot Diff (`treatment_annotations.yaml`):**
   - Only the annotation field and enum value changed (`surface: { kind: SURFACE_PRESET }` ->
     `treatment: { kind: TREATMENT_PRESET }`), matching `program/program.proto` field 6 and enum
     wire value `3`.
   - All parameters, assignments, returns, and `UIControl` fields (`UI_CONTROL_COLOR`,
     `UI_CONTROL_FRAME`) are identical.
2. **Embedded Standard Library (`stdlib/*/package.pb`):**
   - All 59 `package.pb` files were regenerated via `./tool/build-stdlib.sh --force` after
     migrating the 12 `stdlib/material/**/*.gsl` files with `gsl fix -treatment`.
   - Protobuf wire numbers (`Function.treatment = 6`, `Assignment.treatment = 6`,
     `TreatmentKind` values `0..3`) are unchanged; zero geometry or shading semantics changed.
3. **Backend Equivalence:**
   - Zero `.wgsl`, `.glsl`, `.js`, or `.assembled` test goldens were modified.
   - `tool/materialswatch` (`ReadOperators` and `adjust`) and compiler tests pass without
     regression.

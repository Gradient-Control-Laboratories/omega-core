# Golden Verification Report: `ui_control_proto_20261210`

## Summary

- **Backend Goldens (`.wgsl`, `.glsl`, `.js`, `.assembled`):** **Zero diffs.** All WGSL, audio,
  mesh, and eval outputs remain mathematically and structurally identical.
- **Parser AST Goldens (`parser/internal/parser2/testdata/*.yaml`):** 7 golden YAML files were
  intentionally updated to reflect the new `UIControl` protobuf representation:
  - Phase 1: `param_annotations.yaml`, `surface_annotations.yaml` — `Parameter.kind` /
    `Parameter.anchor` replaced by `Parameter.uiControl` (`kind: UI_CONTROL_*`, optional
    `anchor: { reference: { name: ... } }`).
  - Phase 2: `color_annotations.yaml`, `direction_annotations.yaml`, `point_annotations.yaml`,
    `spline_annotations.yaml`, `transform_annotations.yaml` — synthetic `FnCall` wrappers
    (`uiColor`, `uiDirection`, `uiPoint`, `uiSpline`, `uiTransform`) replaced by `uiControl`
    directly on the annotated `Operand` (and `UI_CONTROL_TRANSFORM` on promoted `@spline`
    collection elements).

## Verification

- `go test -count=1 ./parser/...` — all parser golden assertions pass.
- `go test -count=1 ./backend/wgsl/... ./backend/audio/... ./assembler/...` — all backend and UI
  extraction tests pass with zero backend golden regressions.

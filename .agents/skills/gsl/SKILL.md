---
name: gsl
description: Author and verify GSL (.gsl) geometry files from the command line — evaluate expressions, box shapes, measure certified clearances, prove non-interference, and project points onto surfaces. Use whenever writing or editing .gsl documents and before declaring any spatial relationship (touching, clearing, containing) correct.
---

# Skill: GSL Authoring with Verified Geometry

GSL documents are implicit geometry: every shape is a signed-distance field (SDF) over the
implicit point `p` — negative inside, positive outside, magnitude = distance to the surface.
Read the language and standard libraries from `bin/gsl skill` (built below): it prints the language,
the built-ins and one line per package, and `bin/gsl skill PACKAGE...` prints a package in full
(`bin/gsl skill builtin matrix`). It is generated from `program/preamble/` and the embedded stdlib, so
it matches what the compiler accepts. This skill is about *verifying* what you write.

## Toolchain & Evaluation

Build the `omega-core` CLI tools once per session:

```bash
./tool/build-cli.sh
./bin/gsl help
```

For spatial evaluation, bounds, extrema, interval certification, and surface projection, use the
`eval` package (`github.com/Gradient-Control-Laboratories/omega-core/eval`) or the `gsl` evaluation CLI if available.

## The Contract for Changing Geometry

- Open with a brief before writing any code: the target dimensions, datums, and frames, and the
  acceptance checks you will run (`Eval`, `Bounds`, `Extremum`, `Certify`, or `bin/gsl compile`).
- Run every check in the brief before calling the work done; when one fails, apply the smallest
  fix that addresses the failure and re-run that check. Never weaken a check to make it pass.

## Conventions That Matter

- GSL matrices are lists of COLUMNS: `[[col0...], [col1...], ...]`.
  `vector.multiplyPoint(m, p)` transforms a point (w = 1); `vector.multiplyVector(m, d)` transforms
  a direction (w = 0, translation ignored). Place a shape under transform `T` with
  `remap(shape, vector.multiplyPoint(matrix.inverse(T), p))`.
- To turn a shape, `transform.rotateX` / `rotateY` / `rotateZ(shape, angle)` or
  `transform.rotate(shape, axisOrigin, axisDirection, angle)`: counterclockwise looking down the
  axis toward the origin. Rotation matrices: `matrix.rotation(axisOrigin, axisDirection, angle)`
  (4x4) and `matrix.rotation3(axisDirection, angle)` (3x3), the same sense. The Euler-angle
  constructors (`matrix.rotationEuler`, `rotationEuler3`, `compose`) are deprecated and turn the
  other way. Do not invent constructors that are not in `bin/gsl skill matrix`.
- Prefer vector math (`repeatCentered(p.xy, cell)`, `dot(v, v)`, `length(v)`) over per-component
  scalar code.

## Known Failure Classes

- Double-call: `shape(args)` already yields the field value — `shape(args)()` is a parse error.
- `remap`'s first argument must be a field VALUE, so an inline thunk must be called:
  `remap(() { return cyl(r, h); }(), q)` works; `remap(() { ... }, q)` fails with
  `expected numeric type, got FnType`.
- `remap` takes a POINT second argument: `p.xy` is a vec2 and will not build — use a vec3 (such as
  `p.zyx` or `[p.x, p.y, 0.0]`).
- Builds but shows nothing: check the bounding box of each returned shape; if empty, the field is
  positive everywhere — check sign convention (negative = inside) and dimension scale.


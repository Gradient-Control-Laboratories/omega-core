---
name: gsl
description: Model parts as implicit distance fields in GSL, omega-core's geometry language. Check, render, view live and mesh them. Use for GSL, SDF or implicit models, or a .gsl file.
---

# GSL implicit models (omega-core)

An implicit model is a distance field: negative inside, zero on the surface, positive outside. A design is one
`.gsl` file. GSL has no B-rep and no STEP: what comes out is a rendered still, a live 3D view, a mesh, and facts
about the field.

## Running gsl

Run every command through `scripts/gsl` in this skill's folder (written `SKILL_DIR` below). It runs the `gsl` on
PATH when that is the version this skill was built from, otherwise the skill's own Linux x86_64 build, unpacked
on first use. Anywhere else it says which `pip install omega-core==VERSION` to run.

| What | Command |
|---|---|
| Check (parse, link, type) | `SKILL_DIR/scripts/gsl compile -t ast --no-meta -o /dev/null F.gsl` (silent on success) |
| Look at it | `SKILL_DIR/scripts/gsl render --views iso,top,front --size 560x420 -o OUT.png F.gsl` |
| Live 3D view | `SKILL_DIR/scripts/viewer F.gsl OUT.html` (below) |
| Mesh | `SKILL_DIR/scripts/gsl compile -t stl --subdivision 7 --no-meta -o OUT.stl F.gsl` |
| Facts (JSON) | `SKILL_DIR/scripts/gsl eval REQUEST.json`; `SKILL_DIR/scripts/gsl eval --help` lists the ops (`describe`, `eval`, `bounds`, `volume`, `certify`, `extremum`, `surface`, `mesh`, `render`, `shader`) |

- Where `/mnt/user-data/outputs` exists, write what the person should see (stills, meshes, the viewer page) there,
  so it reaches them. Otherwise write next to the design or in a scratch folder.
- One CPU is slow for meshing: show stills first and mesh only when asked. Subdivision 7 takes tens of seconds on
  one CPU; each step up costs several times more.
- The mesh is made in the returned value's `.box` where it is bounded, else the `@scene` box; pass `--bbox` only to
  override it. Several returns are several bodies, and one STL cannot hold them: name the output `.zip`, or mesh to
  one GLB with a body each through `eval`'s `mesh` op.
- Quote `certify` verdicts as given: `proven` / `disproven` / `indeterminate`. `bounds` is a proof only when it
  answers `"proven": true`.

## Live 3D view

`SKILL_DIR/scripts/viewer F.gsl OUT.html` writes one self-contained HTML page: the field compiled to WebGPU, an
orbit camera (drag to turn, wheel to zoom, double-click to reset), and a slider for each `@range` value. It needs
a browser with WebGPU. Give the person the page. Where you can make artifacts, also show it as an HTML artifact
without being asked: copy the file's text in whole and unchanged (tens of KB), since one changed character can
break the shader. A design that reads a texture (noise, imported meshes) can't be viewed this way yet; show
stills instead.

## Loop

1. Write or edit the `.gsl`.
2. Check it. Fix every error before looking. Errors name the line and suggest renames.
3. Render 2-4 views and look at them. Confirm features are where the numbers say (holes through, fillets on the
   right edges, nothing floating) before reporting.
4. Give the person the stills, and the live view when they'll want to turn it or move its sliders.

## Language and library: ask gsl

The reference comes from the `gsl` that runs, so never work from a remembered or copied API:

- `gsl skill`: the language and an index of the library's packages. Read it once per session.
- `gsl skill PACKAGE`: a package in full (`gsl skill drill fastener`).
- `gsl skill NAME`: one function's every form (`gsl skill unionRound`, `gsl skill domain.axisAt`).
- `gsl skill --grep TEXT`: find a function by what its docs say.

Read a package before calling it.

## Essentials that bite

- `p` (vec3, mm) and `time` are implicit; never parameters. All lengths are mm (`2.0 * inch` for inches).
- SSA: each name is assigned once. Top-level names must be declared before use.
- `@scene(size[, grid])` is the very first line, with no semicolon. It sets the view, and the mesh's box where the
  returned value has no bounded `.box`.
- `return a, b;` returns separate bodies, not their union. For one solid, `return unionSharp(a, b);`.
- Library packages are used by their last path segment with no import: `drill.hole`, `transform.translate`,
  `metal.aluminum`.
- Reserved words and builtin names can't be identifiers: `part`, `audio`, `select`, `atan2`, `map`, `box`,
  `sphere`, and others. The compiler suggests a rename.
- `remap(shape, q)` re-evaluates `shape` at point `q`, and it clears `.box`. To move a shape and keep its bounds,
  use `transform.translate / rotateX|Y|Z / rotate / scale`.
- Indent with 2 spaces.
- `@range(lo, hi) name = value;` makes a top-level number a slider in the live view. Make the design's driving
  dimensions sliders.

## Mechanical idioms

```gsl
@scene(120, 10)
t = 6.0;

// Extrude: a 2D XY profile made solid between z = 0 and z = t.
baseProfile = rectangleXYCentered([0, 0], [80, 50], intersectRound(6));   // corners R6
base = max(baseProfile, abs(p.z - t / 2) - t / 2);

// Box with every edge rounded.
upright = boxCentered([-37, 0, 30], [6, 50, 60], intersectRound(1.5));

// Inside-corner fillet r = 4 as its own solid: corner square minus the fillet circle, run along Y.
// NOT unionRound(base, upright, 4): their bottom and outer faces are flush, and it bulges there.
r = 4.0;
cx = -34 + r;
cz = t + r;
fillet = max(p.x - cx, p.z - cz, -37 - p.x, t / 2 - p.z,
             r - length([p.x - cx, p.z - cz]), abs(p.y) - 25);
body = min(base, upright, fillet);

// Revolve: a 2D profile in (radius, height) turned about +Z.
bossProfile = (q) { return max(q.x - 9, -q.x + 4, -q.y, q.y - 12); };   // tube r 4..9, h 12
boss = transform.translate(remap(bossProfile([length(p.xy), p.z]), p), [20, 0, t]);

// Holes are void solids cut down from z = 0, placed on a face by its point and outward normal.
cb = drill.hole([drill.thru(5.5), drill.bore(9.5, 5.5)], 0);            // counterbored M5
h1 = remap(cb, domain.axisAt([0, 15, t], [0, 0, 1]));
side = remap(drill.hole([drill.thru(6.6)], 0), domain.axisAt([-34, 0, 40], [1, 0, 0]));

// Difference: max(target, -tool, ...).
bracket = max(unionRound(body, boss, 2), -h1, -side);
mat, col = metal.aluminum();
bracket.material = mat;
bracket.color = col;
return bracket;
```

- Booleans: `min` / `unionSharp` (union), `max` / `intersectSharp` (intersect), `max(a, -b)` /
  `differenceSharp` (subtract). Blended variants are `*Round(r)`, `*Chamfer(s)`, `*ChamferRound`, `*Lp`,
  `*Exponential`, and the `*RoundExact` forms, which keep an exact distance.
- Primitives that take a `blend` (`box`, `boxCentered`, `cylinderCapped`, `rectangleXY*`) round or chamfer their
  own edges: `intersectRound(r)`, `intersectChamfer(s)`.
- Shell a solid: `shell(d, thickness[, bias])`. Offset: `d - r` grows, `d + r` shrinks.
- Patterns, fasteners, threads, gears and joints are library packages (`domain`, `fastener`, `thread`, `gears`,
  `joint`): read each with `gsl skill PACKAGE` before calling it. `examples/gears.gsl` is a worked gear pair.

## Honest limits: tell the person when they matter

- `unionRound(a, b, r)` bulges wherever `a` and `b` have flush faces (coplanar, facing the same way, such as a base
  and an upright sharing a bottom face). It fillets cleanly only where one body sits on the other, like the boss
  on the base. For an L-corner, union sharply and add an explicit fillet solid as in the example. Check the outer
  faces in a render.
- `unionRound(a, b, r)` is a constant-radius fillet only where exact distance fields meet at 90°. Elsewhere it
  departs from one: by 1.2 / 2.5 / 5.2 mm at 60 / 45 / 30° air angle for r = 3, and by bumps where an internal
  face of either body comes within r of the surface. `unionRoundExact(a, b, r, a.dp, b.dp)` with exact inputs
  keeps a fillet at any angle; a max of planes is not exact at convex corners.
- Every boolean and blend acts on whole fields. You can't fillet "this one edge" by selecting it; restructure the
  booleans so that edge is the only seam the blend touches.
- No STEP. If the person needs a B-rep, the concept is a reference for a remodel in a B-rep tool, not an export.
- An STL holds one body and no colour.

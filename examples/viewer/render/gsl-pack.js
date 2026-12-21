// Packing a fragment's per-shape and per-slider arguments.
//
// WGSL caps a function at 255 parameters, and the fragments three.js calls
// took one per return's colour (c1..cN), one per return's visibility
// (vis1..visN) and one per slider, beside some thirty of their own: a document
// of a hundred returns or so ran out. Each is still the uniform it was; at the
// fragment's boundary they travel four to a parameter instead, colours four
// to a mat4x4 (a column each) and the rest four to a vec4, and the fragment's
// first lines unpack them into the names it always used, so its body is
// unchanged.
//
// packedParams writes the packed parameter list and those first lines, and a
// spec saying which values make up each packed parameter; packedArgs turns the
// spec and the values' TSL nodes into the nodes a call binds, and packedValue
// one packed parameter's components, for a snapshot that bakes them
// (gsl-render-job.js).

import { vec4, mat4, float } from "three/tsl";

// splitParams reads ", name: type, ..." (sdShape's extra parameters) as a list.
function splitParams(suffix) {
  return suffix
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean)
    .map((s) => {
      const i = s.indexOf(":");
      return { name: s.slice(0, i).trim(), type: s.slice(i + 1).trim() };
    });
}

// packedParams packs colors (vec3 names), scalars (f32 names) and the f32
// parameters among extraParamsWGSL; the extra parameters of other types
// (textures, samplers, vectors) are kept as they are. prefix keeps two packed
// lists in one shader apart.
//   paramsWGSL  the parameter list, without a leading comma
//   unpackWGSL  the statements that declare each original name
//   spec        [{ name, type, parts, kind }], kind "color" or "scalar"
export function packedParams({ colors = [], scalars = [], extraParamsWGSL = "", prefix = "gsl_pk" }) {
  const extra = splitParams(extraParamsWGSL);
  const sliders = extra.filter((p) => p.type === "f32").map((p) => p.name);
  const kept = extra.filter((p) => p.type !== "f32");
  const spec = [];
  const unpack = [];
  for (let i = 0; i < colors.length; i += 4) {
    const name = `${prefix}C${i / 4}`;
    const parts = colors.slice(i, i + 4);
    spec.push({ name, type: "mat4x4<f32>", parts, kind: "color" });
    parts.forEach((c, k) => unpack.push(`let ${c} = ${name}[${k}].xyz;`));
  }
  const allScalars = [...scalars, ...sliders];
  for (let i = 0; i < allScalars.length; i += 4) {
    const name = `${prefix}S${i / 4}`;
    const parts = allScalars.slice(i, i + 4);
    spec.push({ name, type: "vec4<f32>", parts, kind: "scalar" });
    parts.forEach((s, k) => unpack.push(`let ${s} = ${name}.${"xyzw"[k]};`));
  }
  const params = [...spec.map((s) => `${s.name}: ${s.type}`), ...kept.map((p) => `${p.name}: ${p.type}`)];
  return { paramsWGSL: params.join(", "), unpackWGSL: unpack.join(" "), spec };
}

// packedArgs is the TSL node for each packed parameter of spec, built from
// nodes, the nodes the unpacked names were bound to. A missing slot is 0.
export function packedArgs(spec, nodes) {
  const out = {};
  for (const s of spec) {
    if (s.kind === "color") {
      const cols = [0, 1, 2, 3].map((k) => (s.parts[k] ? vec4(nodes[s.parts[k]], 0) : vec4(0, 0, 0, 0)));
      out[s.name] = mat4(...cols);
    } else {
      const comps = [0, 1, 2, 3].map((k) => (s.parts[k] ? nodes[s.parts[k]] : float(0)));
      out[s.name] = vec4(...comps);
    }
  }
  return out;
}

// packedValue is one packed parameter's components, column by column for a
// mat4x4, from valueOf(part), each part's value: a number, an array or a
// THREE vector.
export function packedValue(s, valueOf) {
  const comps = (v) => (typeof v === "number" ? [v] : Array.isArray(v) ? v : v?.toArray ? v.toArray() : [Number(v)]);
  const out = [];
  for (let k = 0; k < 4; k++) {
    const part = s.parts[k];
    if (s.kind === "color") {
      const c = part ? comps(valueOf(part)) : [0, 0, 0];
      out.push(c[0] ?? 0, c[1] ?? 0, c[2] ?? 0, 0);
    } else {
      out.push(part ? comps(valueOf(part))[0] ?? 0 : 0);
    }
  }
  return out;
}

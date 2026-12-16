// The overlay of a document's interface model: its quilts, drawn as thin
// transparent sheets over the model, its attachments, drawn as the curves where
// those meet, and the faces and edges of the parts the Claims panel has selected.
//
// It is a pass of its own over the finished picture, with the overlay shader the
// compile answered (internal/compile/model.go), so a document is drawn as it
// would be without a model, and hiding every quilt costs nothing. A sheet is not a
// thin solid and is not drawn as glass: each pixel finds where its ray meets each quilt,
// from the camera to the surface the model's own pass found, and lays a film over the
// picture there. The ones that are lit, being selected, are followed on through the
// parts, so they show on top of the design.
//
// EACH QUILT IS FOUND BY ITSELF. Marched together, every one of them holds up the ray for
// all the others, and a couple of dozen take more steps than there are. Most are planes
// besides, and along a ray a plane's field is a straight line, which says from its ends
// where it is zero. Only the others are marched.
//
// A curve is where both of an attachment's fields are zero. That is the edge of the sheet
// that stops there, so it is drawn with the sheet, at a width in pixels on the screen.
// One with no such sheet drawn is marched, by its distance: the library's
// normalizeCurve(a, b), the length of a + b and a - b each over the length of its own
// gradient. That is the distance to the curve at whatever angle the two meet, where they
// are as steep as each other.
//
// The same shader, drawn into one pixel, says what is under the cursor.

import * as THREE from "three";
import { wgslFn, texture as tslTexture, uniform, viewportUV } from "three/tsl";
import { GSL_SHAPE_STRUCT_WGSL } from "./gsl-host.js";

// MAX_MARKS is how many faces and edges can be lit at once, and QUILT_BITS how
// many quilts' visibility one number of quiltMask carries exactly, or curves' of
// curveMask.
export const MAX_MARKS = 16;
const QUILT_BITS = 24;

// QUILT_PLACES is what a quilt's item counts in where a pick answers with both in
// one number: more than the quilts there can be (four masks of QUILT_BITS).
const QUILT_PLACES = 128;

// EDGE_PLACES is the same for a part's nearest sharp edge and the curve in front.
const EDGE_PLACES = 4096;

// MEETINGS is how many times a ray can meet the quilts, the nearest where it is more, and
// MARCH_STEPS how long it looks for one that is not flat.
const MEETINGS = 24;
const MARCH_STEPS = 96;

// CURVE_PICK is how near in pixels a click has to be to a curve, and CURVE_COLOR
// its colour, sRGB 0..1.
const CURVE_PICK = 4;
export const CURVE_COLOR = [0.97, 0.92, 0.76];

// HELD_DEPTH is the most of the far distance the model's pass writes as a depth
// (gsl-render-graph.js): half of one is all its alpha has room for.
const HELD_DEPTH = 0.498;

// The colours of quilts, sRGB 0..1, in turn.
export const QUILT_COLORS = [
  [0.98, 0.45, 0.72], [0.35, 0.78, 0.98], [0.62, 0.88, 0.42], [0.99, 0.74, 0.33],
  [0.72, 0.58, 0.98], [0.36, 0.90, 0.78], [0.98, 0.56, 0.46], [0.80, 0.82, 0.40],
];

// Where a pixel's ray has met the quilts: [over, t, quilt, 0] and what ovl_numbers has of
// the sheet there, [trim, item, stop], in the order they are drawn in. The ones drawn
// over the design come first, then each as far as it is; where two lie on each other, as a
// plane does with what is made of it, the one declared first, and not whichever rounding
// has nearer.
const STATE_WGSL = `
var<private> ovl_met: array<vec4<f32>, ${MEETINGS}>;
var<private> ovl_sheet: array<vec3<f32>, ${MEETINGS}>;
var<private> ovl_count: u32 = 0u;
fn ovl_meet(over: f32, t: f32, quilt: u32, sheet: vec3<f32>, apart: f32) {
    var i = ovl_count;
    for (; i > 0u; i = i - 1u) {
        let m = ovl_met[i - 1u];
        if (m.x > over || (m.x == over && m.y < t + apart)) { break; }
        if (i < ${MEETINGS}u) { ovl_met[i] = m; ovl_sheet[i] = ovl_sheet[i - 1u]; }
    }
    if (i >= ${MEETINGS}u) { return; }
    ovl_met[i] = vec4<f32>(over, t, f32(quilt), 0.0);
    ovl_sheet[i] = sheet;
    ovl_count = min(ovl_count + 1u, ${MEETINGS}u);
}`;

const linear = (c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);

// maskOf is a bit for each of all that is in names, QUILT_BITS of them to a number.
function maskOf(all, names) {
  const out = [0, 0, 0, 0];
  all.forEach((name, i) => {
    if (names.has(name) && i < 4 * QUILT_BITS) out[Math.floor(i / QUILT_BITS)] += 2 ** (i % QUILT_BITS);
  });
  return out;
}

// overlayShaderWGSL is the pass's fragment. params are the names of the
// document's uniforms the generated shader takes after (p, time, index), and flat the
// mask of the quilts that are planes.
export function overlayShaderWGSL({ quiltCount, claimCount, curveCount, flat, params }) {
  const paramsWGSL = params.map((p) => `, ${p}: f32`).join("");
  const argsWGSL = params.map((p) => `, ${p}`).join("");
  const marks = Array.from({ length: MAX_MARKS }, (_, i) => `mark${i}: vec4<f32>`).join(", ");
  const colors = QUILT_COLORS.map((c) => `vec3<f32>(${c.map((v) => linear(v).toFixed(4)).join(", ")})`).join(", ");
  const owners = Array.from({ length: claimCount }, (_, i) =>
    `if (shape == u32(claimShapes${Math.floor(i / 4)}[${i % 4}] + 0.5)) { return ${quiltCount + i + 1}u; }`).join(" ");
  const claimShapes = Array.from({ length: Math.max(1, Math.ceil(claimCount / 4)) }, (_, i) => `claimShapes${i}: vec4<f32>`).join(", ");
  const claimShown = Array.from({ length: claimCount }, (_, i) => `, claimShown${i}: f32`).join("");
  const claimArgs = claimShapes.replace(/: vec4<f32>/g, "");
  return {
    owner: `
fn ovl_owner(shape: u32, ${claimShapes}) -> u32 {
    ${owners}
    return 0u;
}`,
    // One quilt's field on the ray: origin and dir, at t.
    field: `
fn ovl_field(origin: vec3<f32>, dir: vec3<f32>, t: f32, time: f32, quilt: u32${paramsWGSL}) -> f32 {
    return ovl_numbers(origin + dir * t, time, quilt${argsWGSL}).x;
}`,
    body: `
fn ovl_body(p: vec3<f32>, time: f32, owner: u32, cut: vec4<f32>${paramsWGSL}) -> f32 {
    return max(ovl_numbers(p, time, owner + ${claimCount}u${argsWGSL}).x, dot(cut.xyz, p) + cut.w);
}`,
    fragment: `
fn ovl_fragment(
    uv: vec2<f32>, shapeRGBA: vec4<f32>,
    camPosZUp: vec3<f32>, camRight: vec3<f32>, camUp: vec3<f32>, camFwd: vec3<f32>,
    camTanFov: vec2<f32>, camOrtho: f32, nearFar: vec2<f32>, pixelScale: f32, time: f32,
    fieldActive: f32, fieldNormal: vec3<f32>, fieldHeight: f32, worldExtent: f32,
    quiltMask: vec4<f32>, quiltLit: vec4<f32>, curveMask: vec4<f32>, curveLit: vec4<f32>, curveAlone: vec4<f32>, picking: f32,
    ${claimShapes}${claimShown}, ${marks}${paramsWGSL}
) -> vec4<f32> {
    ovl_count = 0u;
    let ndc = vec2<f32>(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
    let rayOffset = ndc.x * camTanFov.x * camRight + ndc.y * camTanFov.y * camUp;
    let origin = camPosZUp + rayOffset * camOrtho;
    let dir = normalize(mix(camFwd + rayOffset, camFwd, camOrtho));

    // The body this pixel shows, and how far along the ray it is: the alpha of
    // the model's pass is its index, a half for the section plane's far side, and
    // its depth.
    let shape = u32(shapeRGBA.a);
    let raw = shapeRGBA.a - f32(shape);
    let depth = raw - select(0.0, 0.5, raw >= 0.5);
    var bodyT = select(1e9, depth * nearFar.y / dot(dir, camFwd), shape > 0u);
    let owner = ovl_owner(shape, ${claimArgs});
    // That depth stops at ${HELD_DEPTH} of the far plane, and a body past it reads as a
    // flat sheet in front of itself. From there a claim is marched on to its
    // surface, cut by the section plane as the model is, and as the model's march
    // does it: from where the ray enters the scene, each step divided by how fast
    // the field falls along the ray, since a blend's can fall faster than a
    // distance, and back by halves from a step that went through. A ray the model
    // only just took as a hit, on an outline, may come to none here, and has the
    // nearest it came.
    let cutSide = select(-1.0, 1.0, dot(fieldNormal, camPosZUp) >= fieldHeight) / max(length(fieldNormal), 1e-6);
    let cut = vec4<f32>(fieldNormal * cutSide, select(-1e9, -fieldHeight * cutSide, fieldActive > 0.5));
    if (owner > 0u && depth > ${HELD_DEPTH} - 0.0005) {
        let s1 = (vec3<f32>(-worldExtent) - origin) / dir;
        let s2 = (vec3<f32>(worldExtent) - origin) / dir;
        bodyT = max(bodyT, max(max(min(s1.x, s2.x), min(s1.y, s2.y)), min(s1.z, s2.z)));
        let leaves = min(min(max(s1.x, s2.x), max(s1.y, s2.y)), max(s1.z, s2.z));
        var front = bodyT;
        var nearest = vec2<f32>(1e9, bodyT);
        for (var i = 0u; i < 160u; i = i + 1u) {
            let d = ovl_body(origin + dir * bodyT, time, owner, cut${argsWGSL});
            let hit = max(0.001, pixelScale * mix(max(bodyT, 1.0), 1.0, camOrtho) * 0.25);
            if (abs(d) < nearest.x) { nearest = vec2<f32>(abs(d), bodyT); }
            if (abs(d) < hit || bodyT > leaves) { break; }
            if (d < 0.0) {
                bodyT = 0.5 * (front + bodyT);
                continue;
            }
            front = bodyT;
            let ahead = max(hit, d * 0.05);
            let fall = (d - ovl_body(origin + dir * (bodyT + ahead), time, owner, cut${argsWGSL})) / ahead;
            bodyT = bodyT + 0.9 * d / max(fall, 1.0);
        }
        bodyT = nearest.y;
    }
    let bodyPixel = pixelScale * mix(max(bodyT, 1.0), 1.0, camOrtho);
    // A march stops up to half a pixel short. One step of the claim's own field
    // the rest of the way, so how far a quilt is in front of the face is the same
    // all over it.
    if (owner > 0u) {
        let ahead = max(0.001, bodyPixel * 0.25);
        let d = ovl_body(origin + dir * bodyT, time, owner, cut${argsWGSL});
        let fall = (d - ovl_body(origin + dir * (bodyT + ahead), time, owner, cut${argsWGSL})) / ahead;
        if (fall > 0.05) { bodyT = bodyT + clamp(d / fall, -8.0 * ahead, 8.0 * ahead); }
    }

    // Where the ray meets the section plane inside a part, the picture has that part's cut
    // face, and nothing past it shows. The model's pass does not always say so: where a
    // screw fills the part it is threaded into, it may have gone on to the screw.
    let toward = dot(cut.xyz, dir);
    let beyond = dot(cut.xyz, origin) + cut.w;
    if (fieldActive > 0.5 && toward < -1e-6 && beyond > 0.0) {
        let face = -beyond / toward;
        let q = origin + dir * face;
        var solid = false;
        ${Array.from({ length: claimCount }, (_, i) => `if (!solid && claimShown${i} > 0.5) { solid = ovl_numbers(q, time, ${quiltCount + claimCount + i + 1}u${argsWGSL}).x < 0.0; }`).join("\n        ")}
        if (solid) { bodyT = min(bodyT, face); }
    }

    // What of the part makes its surface there: (item, sharp edge, its distance).
    var item = vec3<f32>(0.0, 0.0, 1e9);
    if (owner > 0u) { item = ovl_numbers(origin + dir * bodyT, time, owner${argsWGSL}).xyz; }

    // The quilts in front of it, front to back.
    var film = vec3<f32>(0.0);
    var cover = 0.0;
    var firstQuilt = 0u;
    var firstItem = 0.0;
    let marks = array<vec4<f32>, ${MAX_MARKS}>(${Array.from({ length: MAX_MARKS }, (_, i) => `mark${i}`).join(", ")});
    let inv = 1.0 / dir;
    let t1 = (vec3<f32>(-worldExtent) - origin) * inv;
    let t2 = (vec3<f32>(worldExtent) - origin) * inv;
    var tNear = max(max(min(t1.x, t2.x), min(t1.y, t2.y)), min(t1.z, t2.z));
    var tFar = min(min(max(t1.x, t2.x), max(t1.y, t2.y)), max(t1.z, t2.z));
    // The section plane cuts the sheets and the curves as it cuts the bodies, or what stands
    // in the half that is gone would hang there with nothing round it.
    if (toward > 1e-6) { tFar = min(tFar, -beyond / toward); }
    else if (toward < -1e-6) { tNear = max(tNear, -beyond / toward); }
    else if (beyond > 0.0) { tFar = -1.0; }
    let colors = array<vec3<f32>, ${QUILT_COLORS.length}>(${colors});

    // The curves no sheet drawn here ends at, and for a click all of them: the one that
    // covers this pixel, and the nearest.
    let curves = vec4<u32>(select(curveAlone, curveMask, picking > 0.5));
    // Each is marched by the norm of its fields, no faster than two at any angle let
    // it fall, and by normalizeCurve within a few pixels.
    var curve = vec3<f32>(0.0, 1e9, 0.0); // how much it covers, where, whether it is lit
    var nearCurve = vec2<f32>(0.0, 1e9); // which, and how many pixels off
    for (var k = 0u; k < ${curveCount}u; k = k + 1u) {
        if (((curves[k / ${QUILT_BITS}u] >> (k % ${QUILT_BITS}u)) & 1u) == 0u) { continue; }
        let lit = ((u32(curveLit[k / ${QUILT_BITS}u]) >> (k % ${QUILT_BITS}u)) & 1u) == 1u;
        let wide = select(1.25, 2.25, lit);
        let index = ${quiltCount + 2 * claimCount + 1}u + k;
        var here = vec3<f32>(0.0, 1e9, select(0.0, 1.0, lit));
        var s = max(tNear, 0.0) + 1e-3;
        for (var i = 0u; i < 128u && s < tFar; i = i + 1u) {
            let q = origin + dir * s;
            let pixel = pixelScale * mix(max(s, 1.0), 1.0, camOrtho);
            if (s - wide * pixel > bodyT) { break; }
            let v = ovl_numbers(q, time, index${argsWGSL}).xyz;
            let norm = max(length(v.xy), 1e-9);
            if (norm > 12.0 * pixel) {
                s = s + 0.6 * norm;
                continue;
            }
            let h = max(pixel * 0.5, 1e-3);
            let dx = ovl_numbers(q + vec3<f32>(h, 0.0, 0.0), time, index${argsWGSL}).xy - v.xy;
            let dy = ovl_numbers(q + vec3<f32>(0.0, h, 0.0), time, index${argsWGSL}).xy - v.xy;
            let dz = ovl_numbers(q + vec3<f32>(0.0, 0.0, h), time, index${argsWGSL}).xy - v.xy;
            let da = vec3<f32>(dx.x, dy.x, dz.x) / h;
            let db = vec3<f32>(dx.y, dy.y, dz.y) / h;
            let off = length(vec2<f32>((v.x + v.y) / max(length(da + db), 1e-4), (v.x - v.y) / max(length(da - db), 1e-4)));
            if (v.z < 0.0) {
                let covers = 1.0 - smoothstep(wide - 0.5, wide + 0.5, off / pixel);
                if (covers > here.x + 0.01) { here = vec3<f32>(covers, s, here.z); }
                if (off / pixel < nearCurve.y) { nearCurve = vec2<f32>(f32(k + 1u), off / pixel); }
            }
            s = s + max(0.5 * off, 0.35 * pixel);
        }
        // The one in front where two cover it, or else the one that covers it more.
        let both = min(here.x, curve.x) > 0.5;
        if ((both && (here.y < curve.y)) || (!both && (here.x > curve.x))) { curve = here; }
    }
    let curveTint = select(vec3<f32>(${CURVE_COLOR.map((v) => linear(v).toFixed(4)).join(", ")}), vec3<f32>(1.0, 0.55, 0.02), curve.z > 0.5);
    // Where the ray meets each quilt that is drawn: as far as the part, and a little past it
    // for the edge of one that lies on its face. The lit ones are followed on through the
    // parts, and drawn first. A click goes by the order they stand in. The masks are whole
    // numbers, and as large as a float has room for: they are not rounded.
    let drawnBits = vec4<u32>(quiltMask);
    let litBits = vec4<u32>(quiltLit);
    let shownCurves = vec4<u32>(curveMask);
    let litCurves = vec4<u32>(curveLit);
    let flatBits = vec4<u32>(${flat.map((n) => `${n}u`).join(", ")});
    let begins = max(tNear, 0.0) + 1e-3;
    for (var quilt = 1u; quilt <= ${quiltCount}u; quilt = quilt + 1u) {
        let k = quilt - 1u;
        let bit = 1u << (k % ${QUILT_BITS}u);
        if ((drawnBits[k / ${QUILT_BITS}u] & bit) == 0u) { continue; }
        let over = select(0.0, 1.0, picking < 0.5 && (litBits[k / ${QUILT_BITS}u] & bit) != 0u);
        let ends = select(min(tFar, bodyT + 8.0 * bodyPixel), tFar, over > 0.5);
        if (ends <= begins) { continue; }
        var a = begins;
        var da = ovl_field(origin, dir, a, time, quilt${argsWGSL});
        let dEnd = ovl_field(origin, dir, ends, time, quilt${argsWGSL});

        // A plane is met where the line between those is zero, if it is.
        let isFlat = (flatBits[k / ${QUILT_BITS}u] & bit) != 0u;
        if (isFlat && da * dEnd > 0.0) { continue; }
        let flat = select(-1.0, a + (ends - a) * da / (da - dEnd), isFlat);

        // Any other is marched, and a step that comes out on the other side has gone through
        // it. Nothing is nearer than the field says, so a step is as long as what is clear of
        // both its ends covers, if the field goes on changing as it did; where it turns out
        // not to, the step is taken again at what is clear of its start alone.
        var coming = 0.0; // how fast it is, along the ray
        var sure = true;
        for (var i = 0u; i < ${MARCH_STEPS}u && a < ends; i = i + 1u) {
            var t = flat;
            var b = ends;
            if (flat < 0.0) {
                let least = max(0.001, pixelScale * mix(max(a, 1.0), 1.0, camOrtho) * 0.35);
                let reach = select(1.96 / max(1.0 + coming, 0.25), 0.98, sure);
                b = min(a + max(abs(da) * reach, least), ends);
                let db = ovl_field(origin, dir, b, time, quilt${argsWGSL});
                if (!sure && b - a > max(abs(da) + abs(db), least * 1.01)) {
                    sure = true;
                    continue;
                }
                sure = false;
                if ((da < 0.0) == (db < 0.0)) {
                    coming = (abs(da) - abs(db)) / max(b - a, 1e-6);
                    a = b;
                    da = db;
                    continue;
                }
                // Between a and b, closed in on from both sides.
                var lo = a;
                var dlo = da;
                var hi = b;
                var dhi = db;
                for (var j = 0u; j < 5u; j = j + 1u) {
                    t = clamp(lo + (hi - lo) * dlo / (dlo - dhi), mix(lo, hi, 0.05), mix(lo, hi, 0.95));
                    let d = ovl_field(origin, dir, t, time, quilt${argsWGSL});
                    if ((d < 0.0) == (dlo < 0.0)) { lo = t; dlo = d; } else { hi = t; dhi = d; }
                }
                t = lo + (hi - lo) * dlo / (dlo - dhi);
                a = hi;
                da = dhi;
                sure = true;
            }
            let pixel = pixelScale * mix(max(t, 1.0), 1.0, camOrtho);
            let sheet = ovl_numbers(origin + dir * t, time, ${quiltCount + 2 * claimCount + curveCount}u + quilt${argsWGSL}).xyz;
            if (sheet.x < 12.0 * pixel) { ovl_meet(over, t, quilt, sheet, 0.1 * pixel); }
            if (flat >= 0.0) { break; }
        }
    }

    var last = vec2<f32>(-1e9, -1.0); // the last sheet laid: how far, and whether over the design
    for (var i = 0u; i < ovl_count && cover < 0.96; i = i + 1u) {
        let over = ovl_met[i].x > 0.5;
        let t = ovl_met[i].y;
        let quilt = u32(ovl_met[i].z + 0.5);
        let numbers = ovl_sheet[i];
        let p = origin + dir * t;
        let pixel = pixelScale * mix(max(t, 1.0), 1.0, camOrtho);

        // Its normal, from its own field.
        let h = max(pixel * 0.5, 1e-3);
        let n = normalize(vec3<f32>(
            ovl_numbers(p + vec3<f32>(h, 0.0, 0.0), time, quilt${argsWGSL}).x - ovl_numbers(p - vec3<f32>(h, 0.0, 0.0), time, quilt${argsWGSL}).x,
            ovl_numbers(p + vec3<f32>(0.0, h, 0.0), time, quilt${argsWGSL}).x - ovl_numbers(p - vec3<f32>(0.0, h, 0.0), time, quilt${argsWGSL}).x,
            ovl_numbers(p + vec3<f32>(0.0, 0.0, h), time, quilt${argsWGSL}).x - ovl_numbers(p - vec3<f32>(0.0, 0.0, h), time, quilt${argsWGSL}).x) + vec3<f32>(1e-9));
        let along = dot(n, dir);
        let facing = max(abs(along), 0.04);
        // How far in front of the part it is, in pixels. A quilt a face lies on shows as the
        // face, and one so near that the two are within a pixel goes out as it comes to it.
        let ahead = (bodyT - t) * facing / bodyPixel;
        let clear = select(smoothstep(0.15, 0.6, ahead), 1.0, over);

        let k = quilt - 1u;
        var lit = (litBits[k / ${QUILT_BITS}u] & (1u << (k % ${QUILT_BITS}u))) != 0u;
        for (var j = 0u; j < ${MAX_MARKS}u && numbers.y > 0.5; j = j + 1u) {
            let m = marks[j];
            lit = lit || (abs(m.x + f32(quilt)) < 0.5 && numbers.y >= m.y - 0.5 && numbers.y <= m.z + 0.5);
        }
        let tint = select(colors[k % ${QUILT_COLORS.length}u], vec3<f32>(1.0, 0.75, 0.05), lit);

        // Where it stops is a curve, as wide on the screen however the sheet is turned: what
        // one pixel either way on it does to the trim says how many off the edge is.
        if (numbers.z > 0.5 && abs(numbers.x) < 4.0 * pixel / facing) {
            let stop = u32(numbers.z + 0.5) - 1u;
            let curveBit = 1u << (stop % ${QUILT_BITS}u);
            let shown = (shownCurves[stop / ${QUILT_BITS}u] & curveBit) != 0u;
            let curveIsLit = (litCurves[stop / ${QUILT_BITS}u] & curveBit) != 0u;
            let slant = select(min(along, -0.04), max(along, 0.04), along > 0.0);
            let across = (camRight - dir * (dot(camRight, n) / slant)) * pixel;
            let upward = (camUp - dir * (dot(camUp, n) / slant)) * pixel;
            let trims = ${quiltCount + 2 * claimCount + curveCount}u + quilt;
            let turns = vec2<f32>(ovl_numbers(p + across, time, trims${argsWGSL}).x, ovl_numbers(p + upward, time, trims${argsWGSL}).x) - numbers.x;
            let off = abs(numbers.x) / max(length(turns), 1e-6);
            let wide = select(1.25, 2.25, curveIsLit);
            let seen = select(smoothstep(-2.0, -1.0, ahead), 1.0, over);
            // A curve whose box is clear is the sheet's own edge, and only inside it.
            let covers = (1.0 - smoothstep(wide - 0.5, wide + 0.5, off)) * select(0.85 * clear * select(0.0, 1.0, numbers.x < 0.0), seen, shown);
            let line = select(tint, select(vec3<f32>(${CURVE_COLOR.map((v) => linear(v).toFixed(4)).join(", ")}), vec3<f32>(1.0, 0.55, 0.02), curveIsLit), shown);
            film = film + (1.0 - cover) * covers * line;
            cover = cover + (1.0 - cover) * covers;
        }
        // One that lies on the sheet before it is not laid twice.
        let twice = select(0.0, 1.0, over) == last.y && t - last.x < 0.1 * pixel / facing;
        if (numbers.x >= 0.0 || clear <= 0.0 || twice) { continue; }
        last = vec2<f32>(t, select(0.0, 1.0, over));
        // A curve marched by itself is in front of the sheets it is on.
        if (curve.x > 0.0 && curve.y < t + 4.0 * pixel) {
            film = film + (1.0 - cover) * curve.x * curveTint;
            cover = cover + (1.0 - cover) * curve.x;
            curve.x = 0.0;
        }
        if (firstQuilt == 0u && clear > 0.5) {
            firstQuilt = quilt;
            firstItem = numbers.y;
        }
        // Thicker to the eye edge on, as a film is.
        let a = (select(0.13, 0.30, lit) + 0.30 * pow(1.0 - facing, 3.0)) * clear;
        film = film + (1.0 - cover) * a * tint * (0.65 + 0.35 * facing);
        cover = cover + (1.0 - cover) * a;
    }
    film = film + (1.0 - cover) * curve.x * curveTint;
    cover = cover + (1.0 - cover) * curve.x;

    if (picking > 0.5) {
        let clicked = select(0.0, nearCurve.x, nearCurve.y <= ${CURVE_PICK}.0);
        return vec4<f32>(f32(firstQuilt) + firstItem * ${QUILT_PLACES}.0, item.x, item.y + clicked * ${EDGE_PLACES}.0, item.z / bodyPixel);
    }

    // The selected faces and edges: (body, first item, last item, edge or 0). A
    // quilt's sheet is a body numbered down from -1, lit above.
    var glow = 0.0;
    for (var i = 0u; i < ${MAX_MARKS}u; i = i + 1u) {
        let m = marks[i];
        if (m.x < 0.5 || u32(m.x + 0.5) != shape) { continue; }
        if (item.x >= m.y - 0.5 && item.x <= m.z + 0.5 && item.x > 0.5) { glow = max(glow, 0.55); }
        if (m.w > 0.5 && abs(item.y - m.w) < 0.5) { glow = max(glow, 0.95 * (1.0 - smoothstep(1.5, 3.0, item.z / bodyPixel))); }
    }
    let lit = (1.0 - cover) * glow;
    film = film + lit * vec3<f32>(1.0, 0.55, 0.02);
    cover = cover + lit;
    if (cover < 0.002) { discard; }
    return vec4<f32>(film / cover, cover);
}`,
  };
}

// ClaimsOverlay holds the pass. uniforms are the viewer's camera, as its own
// fragments take them, with time.
export class ClaimsOverlay {
  constructor(uniforms) {
    this.uniforms = uniforms;
    this.scene = null;
    this.quilts = [];
    this.curves = [];
    this.mask = uniform(new THREE.Vector4());
    this.lit = uniform(new THREE.Vector4());
    this.curveMask = uniform(new THREE.Vector4());
    this.curveLit = uniform(new THREE.Vector4());
    this.curveAlone = uniform(new THREE.Vector4());
    this.marks = Array.from({ length: MAX_MARKS }, () => uniform(new THREE.Vector4()));
    this.pickUV = uniform(new THREE.Vector2());
    this.pickTarget = null;
  }

  // set makes the pass for one compile: overlay is its { wgsl, quilts, claims,
  // attachments, params }, or null; shapeOf maps a claim's name to its body's index, and
  // shownOf to the uniform that is 1 while that body is shown; live maps a
  // uniform's name to it; shapeTexture is the model's pass.
  set({ overlay, shapeOf, shownOf, live, shapeTexture }) {
    this.dispose();
    this.quilts = overlay?.quilts ?? [];
    this.curves = overlay?.attachments ?? [];
    if (!overlay) return;
    const params = overlay.params.filter((p) => live.has(p));
    if (params.length !== overlay.params.length) {
      console.warn("[claims] the overlay reads a uniform the document has not:", overlay.params.filter((p) => !live.has(p)));
      return;
    }
    const src = overlayShaderWGSL({ quiltCount: overlay.quilts.length, claimCount: overlay.claims.length, curveCount: overlay.attachments.length, flat: maskOf(overlay.quilts, new Set(overlay.flat)), params });
    const struct = new THREE.CodeNode(GSL_SHAPE_STRUCT_WGSL, [], "wgsl");
    const state = new THREE.CodeNode(STATE_WGSL, [], "wgsl");
    const numbers = new THREE.CodeNode(overlay.wgsl, [struct], "wgsl");
    const owner = wgslFn(src.owner);
    const field = wgslFn(src.field, [numbers]);
    const body = wgslFn(src.body, [numbers]);
    const fragment = wgslFn(src.fragment, [state, numbers, owner, field, body]);

    this.shapeTex = tslTexture(shapeTexture);
    const claimShapes = {};
    for (let i = 0; i < Math.max(1, Math.ceil(overlay.claims.length / 4)); i++) {
      const at = (j) => shapeOf(overlay.claims[4 * i + j]) || -1;
      claimShapes[`claimShapes${i}`] = uniform(new THREE.Vector4(at(0), at(1), at(2), at(3)));
    }
    const claimShown = Object.fromEntries(overlay.claims.map((name, i) => [`claimShown${i}`, shownOf(name)]));
    const shared = {
      ...this.uniforms,
      ...claimShown,
      quiltMask: this.mask,
      quiltLit: this.lit,
      curveMask: this.curveMask,
      curveLit: this.curveLit,
      curveAlone: this.curveAlone,
      ...claimShapes,
      ...Object.fromEntries(this.marks.map((m, i) => [`mark${i}`, m])),
      ...Object.fromEntries(params.map((p) => [p, live.get(p)])),
    };
    const quad = (uv, picking) => {
      const material = new THREE.MeshBasicNodeMaterial({
        transparent: !picking,
        blending: picking ? THREE.NoBlending : THREE.NormalBlending,
        depthTest: false,
        depthWrite: false,
      });
      material.fragmentNode = fragment({ ...shared, uv, shapeRGBA: this.shapeTex.sample(uv), picking: uniform(picking ? 1 : 0) });
      const scene = new THREE.Scene();
      scene.add(new THREE.Mesh(new THREE.PlaneGeometry(2, 2), material));
      return scene;
    };
    this.scene = quad(viewportUV, false);
    this.pickScene = quad(this.pickUV, true);
  }

  dispose() {
    for (const scene of [this.scene, this.pickScene]) {
      scene?.children[0].material.dispose();
      scene?.children[0].geometry.dispose();
    }
    this.scene = this.pickScene = null;
  }

  // show says which quilts and attachments are drawn and which of them are lit, by
  // name. stopping has the quilts that stop at each attachment, whose sheets are drawn to
  // its curve.
  show(visible, lit, stopping) {
    this.mask.value.fromArray(maskOf(this.quilts, visible));
    this.lit.value.fromArray(maskOf(this.quilts, lit));
    this.curveMask.value.fromArray(maskOf(this.curves, visible));
    this.curveLit.value.fromArray(maskOf(this.curves, lit));
    const alone = [...visible].filter((name) => !stopping.get(name)?.some((quilt) => visible.has(quilt)));
    this.curveAlone.value.fromArray(maskOf(this.curves, new Set(alone)));
  }

  // mark lights faces and edges of bodies: [{ shape, first, last, edge }], where
  // shape -1 is the first quilt's sheet, -2 the second's and so on.
  mark(marks) {
    this.marks.forEach((u, i) => {
      const m = marks[i];
      u.value.set(m?.shape ?? 0, m?.first ?? 0, m?.last ?? 0, m?.edge ?? 0);
    });
  }

  // worthDrawing is false when the pass would change no pixel.
  worthDrawing() {
    const any = ({ value: m }) => m.x + m.y + m.z + m.w > 0;
    return !!this.scene && (any(this.mask) || any(this.curveMask) || this.marks.some((u) => u.value.x !== 0));
  }

  // draw lays the overlay on the canvas.
  draw(renderer, camera, shapeTexture) {
    this.shapeTex.value = shapeTexture;
    const autoClear = renderer.autoClear;
    renderer.autoClear = false;
    renderer.render(this.scene, camera);
    renderer.autoClear = autoClear;
  }

  // pick reads what is at uv (0..1 from the top left): { attachment, quilt,
  // quiltItem, item, edge, edgePixels }, the attachment whose curve is there, the
  // nearest quilt's name and the item of it there, the item that makes the body's
  // surface, and its nearest sharp edge with how far off it is on screen.
  async pick(renderer, camera, uv, shapeTexture) {
    if (!this.pickScene) return null;
    this.pickTarget ??= new THREE.WebGLRenderTarget(1, 1, {
      format: THREE.RGBAFormat, type: THREE.FloatType, minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter,
    });
    this.pickUV.value.set(uv.x, uv.y);
    this.shapeTex.value = shapeTexture;
    const colorSpace = renderer.outputColorSpace;
    renderer.outputColorSpace = THREE.LinearSRGBColorSpace;
    renderer.setRenderTarget(this.pickTarget);
    renderer.render(this.pickScene, camera);
    renderer.setRenderTarget(null);
    renderer.outputColorSpace = colorSpace;
    const [quilt, item, edge, edgePixels] = await renderer.readRenderTargetPixelsAsync(this.pickTarget, 0, 0, 1, 1);
    const places = Math.round(quilt);
    const edges = Math.round(edge);
    return {
      attachment: this.curves[Math.floor(edges / EDGE_PLACES) - 1] ?? "",
      quilt: this.quilts[(places % QUILT_PLACES) - 1] ?? "", quiltItem: Math.floor(places / QUILT_PLACES),
      item: Math.round(item), edge: edges % EDGE_PLACES, edgePixels,
    };
  }
}

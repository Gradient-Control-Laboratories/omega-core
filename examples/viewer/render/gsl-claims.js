// The overlay of a document's interface model: its quilts, drawn as thin
// transparent sheets over the model, its attachments, drawn as the curves where
// those meet, and the faces and edges of the parts the Claims panel has selected.
//
// It is a pass of its own over the finished picture, with the overlay shader the
// compile answered (internal/compile/model.go), so a document is drawn as it
// would be without a model, and hiding every quilt costs nothing. A sheet is not a
// thin solid and is not drawn as glass: each pixel marches the quilts' fields
// alone, from the camera to the surface the model's own pass found, and lays a
// film over the picture at each crossing.
//
// A curve is where both of an attachment's fields are zero, drawn at a width in pixels
// by its distance: the library's normalizeCurve(a, b), the length of a + b and a - b
// each over the length of its own gradient. That is the distance to the curve at
// whatever angle the two meet, where they are as steep as each other.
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

// What the overlay's functions share for a pixel: which quilts are drawn, the only one
// to look at (0 for all of them), and which of the first 32 the last point looked at
// is inside, and which it is on, within ovl_reach: a bit each.
const STATE_WGSL = `
var<private> ovl_mask: vec4<f32>;
var<private> ovl_only: u32 = 0u;
var<private> ovl_sides: u32;
var<private> ovl_here: u32;
var<private> ovl_reach: f32 = 0.0;
fn ovl_bit(index: u32) -> u32 { return select(0u, 1u << ((index - 1u) & 31u), index <= 32u); }
fn ovl_note(index: u32, distance: f32) {
    if (distance < 0.0) { ovl_sides |= ovl_bit(index); }
    if (abs(distance) <= ovl_reach) { ovl_here |= ovl_bit(index); }
}`;

const linear = (c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);

// overlayShaderWGSL is the pass's fragment. params are the names of the
// document's uniforms the generated shader takes after (p, time).
export function overlayShaderWGSL({ quiltCount, claimCount, curveCount, params }) {
  const paramsWGSL = params.map((p) => `, ${p}: f32`).join("");
  const argsWGSL = params.map((p) => `, ${p}`).join("");
  const marks = Array.from({ length: MAX_MARKS }, (_, i) => `mark${i}: vec4<f32>`).join(", ");
  const colors = QUILT_COLORS.map((c) => `vec3<f32>(${c.map((v) => linear(v).toFixed(4)).join(", ")})`).join(", ");
  const owners = Array.from({ length: claimCount }, (_, i) =>
    `if (shape == u32(claimShapes${Math.floor(i / 4)}[${i % 4}] + 0.5)) { return ${quiltCount + i + 1}u; }`).join(" ");
  const claimShapes = Array.from({ length: Math.max(1, Math.ceil(claimCount / 4)) }, (_, i) => `claimShapes${i}: vec4<f32>`).join(", ");
  const claimArgs = claimShapes.replace(/: vec4<f32>/g, "");
  return {
    min: `
fn ovl_min(a: gsl_shape, b: gsl_shape) -> gsl_shape {
    var ra = a;
    var rb = b;
    if (!ovl_drawn(a.shapeIndex)) { ra = gsl_shape(1e9, 0u); }
    else { ovl_note(a.shapeIndex, a.distance); }
    if (!ovl_drawn(b.shapeIndex)) { rb = gsl_shape(1e9, 0u); }
    else { ovl_note(b.shapeIndex, b.distance); }
    // Where two lie on each other, as a plane does with what is made of it, the one
    // declared first, and not whichever rounding has nearer.
    if (abs(ra.distance) < abs(rb.distance) + 2e-4) { return ra; }
    return rb;
}`,
    drawn: `
fn ovl_drawn(index: u32) -> bool {
    if (index == 0u || index > ${quiltCount}u) { return false; }
    if (ovl_only != 0u) { return index == ovl_only; }
    let k = index - 1u;
    return ((u32(ovl_mask[k / ${QUILT_BITS}u] + 0.5) >> (k % ${QUILT_BITS}u)) & 1u) == 1u;
}`,
    owner: `
fn ovl_owner(shape: u32, ${claimShapes}) -> u32 {
    ${owners}
    return 0u;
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
    quiltMask: vec4<f32>, quiltLit: vec4<f32>, curveMask: vec4<f32>, curveLit: vec4<f32>, picking: f32,
    ${claimShapes}, ${marks}${paramsWGSL}
) -> vec4<f32> {
    ovl_mask = quiltMask;
    ovl_only = 0u;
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
    let tNear = max(max(min(t1.x, t2.x), min(t1.y, t2.y)), min(t1.z, t2.z));
    let tFar = min(min(max(t1.x, t2.x), max(t1.y, t2.y)), max(t1.z, t2.z));
    let end = min(tFar, bodyT);
    let colors = array<vec3<f32>, ${QUILT_COLORS.length}>(${colors});

    // The curves: the one that covers this pixel, and for a click the nearest.
    // Each is marched by the norm of its fields, no faster than two at any angle let
    // it fall, and by normalizeCurve within a few pixels.
    var curve = vec3<f32>(0.0, 1e9, 0.0); // how much it covers, where, whether it is lit
    var nearCurve = vec2<f32>(0.0, 1e9); // which, and how many pixels off
    for (var k = 0u; k < ${curveCount}u; k = k + 1u) {
        if (((u32(curveMask[k / ${QUILT_BITS}u] + 0.5) >> (k % ${QUILT_BITS}u)) & 1u) == 0u) { continue; }
        let lit = ((u32(curveLit[k / ${QUILT_BITS}u] + 0.5) >> (k % ${QUILT_BITS}u)) & 1u) == 1u;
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
    var t = max(tNear, 0.0) + 1e-3;
    var beforeT = t;
    var before = 0u; // which quilts the last step was inside
    var passed = 0u; // and the one it was on, which it is going through
    var any = false;
    let anyDrawn = quiltMask.x + quiltMask.y + quiltMask.z + quiltMask.w > 0.5;
    for (var i = 0u; anyDrawn && i < 160u && t < end && cover < 0.96; i = i + 1u) {
        let p = origin + dir * t;
        let pixel = pixelScale * mix(max(t, 1.0), 1.0, camOrtho);
        let hit = max(0.001, pixel * 0.35);
        ovl_sides = 0u;
        ovl_here = 0u;
        ovl_reach = hit;
        var near = ovl_shape(p, time${argsWGSL});
        if (near.shapeIndex == 0u) { break; }
        if (abs(near.distance) > hit) {
            // A field can fall faster than a distance, and a step through any sheet
            // goes back by halves.
            let crossed = (ovl_sides ^ before) & ~passed;
            if (any && t - beforeT > hit && crossed != 0u) {
                t = 0.5 * (beforeT + t);
                continue;
            }
            before = ovl_sides;
            passed = 0u;
            any = true;
            beforeT = t;
            t = t + max(abs(near.distance) * 0.98, hit);
            continue;
        }
        before = ovl_sides;
        passed = ovl_here | ovl_bit(near.shapeIndex);
        any = true;
        beforeT = t;
        // One that is stopped short of here does not hide another that lies on it.
        var numbers = ovl_numbers(p, time, near.shapeIndex${argsWGSL}).xy;
        for (var others = passed & ~ovl_bit(near.shapeIndex); others != 0u && numbers.x >= 0.0; others = others & (others - 1u)) {
            let other = countTrailingZeros(others) + 1u;
            let at = ovl_numbers(p, time, other${argsWGSL}).xy;
            if (at.x < 0.0) {
                numbers = at;
                ovl_only = other;
                near = ovl_shape(p, time${argsWGSL});
            }
        }
        // Its normal, from its own field alone.
        let quilt = near.shapeIndex;
        let h = max(pixel * 0.5, 1e-3);
        ovl_only = quilt;
        let n = normalize(vec3<f32>(
            ovl_shape(p + vec3<f32>(h, 0.0, 0.0), time${argsWGSL}).distance - ovl_shape(p - vec3<f32>(h, 0.0, 0.0), time${argsWGSL}).distance,
            ovl_shape(p + vec3<f32>(0.0, h, 0.0), time${argsWGSL}).distance - ovl_shape(p - vec3<f32>(0.0, h, 0.0), time${argsWGSL}).distance,
            ovl_shape(p + vec3<f32>(0.0, 0.0, h), time${argsWGSL}).distance - ovl_shape(p - vec3<f32>(0.0, 0.0, h), time${argsWGSL}).distance) + vec3<f32>(1e-9));
        ovl_only = 0u;
        let facing = max(abs(dot(n, dir)), 0.04);
        let trim = numbers.x;
        // A quilt a face lies on shows as the face, and one so near that the two
        // are within a pixel goes out as it comes to it.
        let off = near.distance / select(-facing, facing, dot(n, dir) > 0.0);
        let clear = smoothstep(0.15, 0.6, (bodyT - t + off) * facing / bodyPixel);
        if (trim < 0.0 && clear > 0.0) {
            // The curve is on the sheets that meet there, so it is in front of them.
            if (curve.x > 0.0 && curve.y < t + 4.0 * pixel) {
                film = film + (1.0 - cover) * curve.x * curveTint;
                cover = cover + (1.0 - cover) * curve.x;
                curve.x = 0.0;
            }
            if (firstQuilt == 0u && clear > 0.5) {
                firstQuilt = quilt;
                firstItem = numbers.y;
            }
            let k = quilt - 1u;
            var lit = ((u32(quiltLit[k / ${QUILT_BITS}u] + 0.5) >> (k % ${QUILT_BITS}u)) & 1u) == 1u;
            for (var j = 0u; j < ${MAX_MARKS}u && numbers.y > 0.5; j = j + 1u) {
                let m = marks[j];
                lit = lit || (abs(m.x + f32(quilt)) < 0.5 && numbers.y >= m.y - 0.5 && numbers.y <= m.z + 0.5);
            }
            let tint = select(colors[k % ${QUILT_COLORS.length}u], vec3<f32>(1.0, 0.75, 0.05), lit);
            // Thicker to the eye edge on, as a film is, and a line where the
            // sheet stops. One that nothing stops runs to the edge of the scene.
            let line = 1.0 - smoothstep(0.75, 1.75, -trim / pixel);
            let body = select(0.13, 0.30, lit) + 0.30 * pow(1.0 - facing, 3.0);
            let a = mix(body, 0.85, line) * clear;
            let shade = 0.65 + 0.35 * facing;
            film = film + (1.0 - cover) * a * tint * shade;
            cover = cover + (1.0 - cover) * a;
        }
        // Past the sheet, however the ray grazes it.
        t = t + hit * 2.5 / facing;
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
    this.marks = Array.from({ length: MAX_MARKS }, () => uniform(new THREE.Vector4()));
    this.pickUV = uniform(new THREE.Vector2());
    this.pickTarget = null;
  }

  // set makes the pass for one compile: overlay is its { wgsl, quilts, claims,
  // attachments, params }, or null; shapeOf maps a claim's name to its body's index; live maps a
  // uniform's name to it; shapeTexture is the model's pass.
  set({ overlay, shapeOf, live, shapeTexture }) {
    this.dispose();
    this.quilts = overlay?.quilts ?? [];
    this.curves = overlay?.attachments ?? [];
    if (!overlay) return;
    const params = overlay.params.filter((p) => live.has(p));
    if (params.length !== overlay.params.length) {
      console.warn("[claims] the overlay reads a uniform the document has not:", overlay.params.filter((p) => !live.has(p)));
      return;
    }
    const src = overlayShaderWGSL({ quiltCount: overlay.quilts.length, claimCount: overlay.claims.length, curveCount: overlay.attachments.length, params });
    const struct = new THREE.CodeNode(GSL_SHAPE_STRUCT_WGSL, [], "wgsl");
    const state = new THREE.CodeNode(STATE_WGSL, [], "wgsl");
    const drawn = wgslFn(src.drawn, [state]);
    const min = wgslFn(src.min, [struct, drawn]);
    const field = new THREE.CodeNode(overlay.wgsl, [struct, min], "wgsl");
    const owner = wgslFn(src.owner);
    const body = wgslFn(src.body, [struct, field]);
    const fragment = wgslFn(src.fragment, [struct, state, field, owner, body]);

    this.shapeTex = tslTexture(shapeTexture);
    const claimShapes = {};
    for (let i = 0; i < Math.max(1, Math.ceil(overlay.claims.length / 4)); i++) {
      const at = (j) => shapeOf(overlay.claims[4 * i + j]) || -1;
      claimShapes[`claimShapes${i}`] = uniform(new THREE.Vector4(at(0), at(1), at(2), at(3)));
    }
    const shared = {
      ...this.uniforms,
      quiltMask: this.mask,
      quiltLit: this.lit,
      curveMask: this.curveMask,
      curveLit: this.curveLit,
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
  // name.
  show(visible, lit) {
    const bits = (all, names) => {
      const out = [0, 0, 0, 0];
      all.forEach((name, i) => {
        if (names.has(name) && i < 4 * QUILT_BITS) out[Math.floor(i / QUILT_BITS)] += 2 ** (i % QUILT_BITS);
      });
      return out;
    };
    this.mask.value.fromArray(bits(this.quilts, visible));
    this.lit.value.fromArray(bits(this.quilts, lit));
    this.curveMask.value.fromArray(bits(this.curves, visible));
    this.curveLit.value.fromArray(bits(this.curves, lit));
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

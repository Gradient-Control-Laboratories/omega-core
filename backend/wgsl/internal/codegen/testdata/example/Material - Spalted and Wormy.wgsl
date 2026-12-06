fn gsl_floored(a: f32, n: f32) -> f32 {
  return a - n * floor(a / n);
}

fn builtin_intersectSharp_2(fields: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  return max(max(fields.x, fields.y), fields.z);
}

fn builtin_intersectRound_2(fields: vec3<f32>, radius: f32, noiseTex: texture_3d<f32>) -> f32 {
  let sharp = builtin_intersectSharp_2(fields, noiseTex);
  let sumOfSquares = 0.0 + max(fields.x + radius, 0.0) * max(fields.x + radius, 0.0) + max(fields.y + radius, 0.0) * max(fields.y + radius, 0.0) + max(fields.z + radius, 0.0) * max(fields.z + radius, 0.0);
  return min(sharp, 0.000000000000000000000000000001 - radius) + sqrt(max(sumOfSquares, 0.000000000000000000000000000001));
}

fn builtin_gcl_closure_intersectRound_2(fields: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  return builtin_intersectRound_2(fields, 1.0, noiseTex);
}

fn builtin_gcl_closure_boxCentered(p: vec3<f32>, center: vec3<f32>, size: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let halfSize = size * 0.5;
  let d = abs(p - center) - halfSize;
  let solid = builtin_gcl_closure_intersectRound_2(vec3<f32>(d.x, d.y, d.z), noiseTex);
  return solid;
}

fn domain_axisAt(p: vec3<f32>, origin: vec3<f32>, axis: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let d = p - origin;
  let n = normalize(axis);
  let sz = sign(n.z);
  let s = sz + 1.0 - abs(sz);
  let a = -1.0 / (s + n.z);
  let b = n.x * n.y * a;
  let t1 = vec3<f32>(1.0 + s * n.x * n.x * a, s * b, -(s * n.x));
  let t2 = vec3<f32>(b, s + n.y * n.y * a, -n.y);
  return vec3<f32>(dot(d, t1), dot(d, t2), dot(d, n));
}

fn ease_cubic(t: f32, noiseTex: texture_3d<f32>) -> f32 {
  return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

fn noise_cellHash3(cell: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return fract(textureLoad(noiseTex, vec3<i32>(floor(cell)) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((cell) / 64.0)) & vec3<i32>(63), 0).rgb);
}

fn noise_cornerGradient(cell: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return normalize(noise_cellHash3(cell, noiseTex) * 2.0 - 1.0);
}

fn noise_gradientLattice_gsl_anon(pi: vec3<f32>, pf: vec3<f32>, u: f32, v: f32, w: f32, acc: f32, o: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let wx = o.x * u + (1.0 - o.x) * (1.0 - u);
  let wy = o.y * v + (1.0 - o.y) * (1.0 - v);
  let wz = o.z * w + (1.0 - o.z) * (1.0 - w);
  let g = noise_cornerGradient(pi + o, noiseTex);
  let d = pf - o;
  return acc + wx * wy * wz * dot(g, d);
}

fn noise_gradientLattice(q: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let pi = floor(q);
  let pf = q - pi;
  let u = ease_cubic(pf.x, noiseTex);
  let v = ease_cubic(pf.y, noiseTex);
  let w = ease_cubic(pf.z, noiseTex);
  var gsl_fold = 0.0;
  for (var gsl_i = 0; gsl_i < 8; gsl_i = gsl_i + 1) {
    gsl_fold = noise_gradientLattice_gsl_anon(pi, pf, u, v, w, gsl_fold, gsl_foldK[gsl_i], noiseTex);
  }
  return gsl_fold;
}

fn ease_quadratic(t: f32, noiseTex: texture_3d<f32>) -> f32 {
  return t * t * (3.0 - 2.0 * t);
}

fn pattern_mask(field: f32, edge: f32, width: f32, noiseTex: texture_3d<f32>) -> f32 {
  let t = clamp((field - edge) / width * 0.5 + 0.5, 0.0, 1.0);
  return ease_quadratic(t, noiseTex);
}

fn color_linearToSrgbChannel(l: f32, noiseTex: texture_3d<f32>) -> f32 {
  return select(1.055 * pow(l, 0.41666666) - 0.055, l * 12.92, l <= 0.0031308);
}

fn color_gammaEncode(c: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(color_linearToSrgbChannel(c.x, noiseTex), color_linearToSrgbChannel(c.y, noiseTex), color_linearToSrgbChannel(c.z, noiseTex));
}

fn pattern_fadeDetail(size: f32, noiseTex: texture_3d<f32>) -> f32 {
  return 1.0 - pattern_mask(gsl_pw, 0.375 * size, 0.125 * size, noiseTex);
}

fn color_srgbToLinearChannel(s: f32, noiseTex: texture_3d<f32>) -> f32 {
  return select(pow((s + 0.055) / 1.055, 2.4), s / 12.92, s <= 0.04045);
}

fn color_linearize(c: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(color_srgbToLinearChannel(c.x, noiseTex), color_srgbToLinearChannel(c.y, noiseTex), color_srgbToLinearChannel(c.z, noiseTex));
}

fn color_cbrt(x: f32, noiseTex: texture_3d<f32>) -> f32 {
  return sign(x) * pow(abs(x), 0.33333334);
}

fn color_rgb2oklab(c: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let lin = color_linearize(c, noiseTex);
  let l = dot(vec3<f32>(0.41222146, 0.53633255, 0.051445995), lin);
  let l_ = color_cbrt(l, noiseTex);
  let m = dot(vec3<f32>(0.2119035, 0.6806995, 0.10739696), lin);
  let m_ = color_cbrt(m, noiseTex);
  let s = dot(vec3<f32>(0.08830246, 0.28171885, 0.6299787), lin);
  let s_ = color_cbrt(s, noiseTex);
  let lms = vec3<f32>(l_, m_, s_);
  return vec3<f32>(dot(vec3<f32>(0.21045426, 0.7936178, -0.004072047), lms), dot(vec3<f32>(1.9779985, -2.4285922, 0.4505937), lms), dot(vec3<f32>(0.025904037, 0.78277177, -0.80867577), lms));
}

fn color_oklab2rgb(c: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let l_ = c.x + 0.39633778 * c.y + 0.21580376 * c.z;
  let l = l_ * l_ * l_;
  let m_ = c.x - 0.105561346 * c.y - 0.06385417 * c.z;
  let m = m_ * m_ * m_;
  let s_ = c.x - 0.08948418 * c.y - 1.2914855 * c.z;
  let s = s_ * s_ * s_;
  let lms = vec3<f32>(l, m, s);
  let lin = vec3<f32>(dot(vec3<f32>(4.0767417, -3.3077116, 0.23096994), lms), dot(vec3<f32>(-1.268438, 2.6097574, -0.34131938), lms), dot(vec3<f32>(-0.0041960864, -0.7034186, 1.7076147), lms));
  return color_gammaEncode(lin, noiseTex);
}

fn color_mixOklab(a: vec3<f32>, b: vec3<f32>, t: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let la = color_rgb2oklab(a, noiseTex);
  let lb = color_rgb2oklab(b, noiseTex);
  return color_oklab2rgb(la + (lb - la) * t, noiseTex);
}

fn noise_gradientLatticeVector_gsl_anon(pi: vec3<f32>, pf: vec3<f32>, e: vec3<f32>, acc: vec3<f32>, o: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let weight = (o.x * e.x + (1.0 - o.x) * (1.0 - e.x)) * (o.y * e.y + (1.0 - o.y) * (1.0 - e.y)) * (o.z * e.z + (1.0 - o.z) * (1.0 - e.z));
  let g = noise_cornerGradient(pi + o, noiseTex);
  let d = pf - o;
  return acc + weight * vec3<f32>(dot(g, d), dot(vec3<f32>(g.y, g.z, g.x), d), dot(vec3<f32>(g.z, g.x, g.y), d));
}

fn noise_gradientLatticeVector(q: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let pi = floor(q);
  let pf = q - pi;
  let e = vec3<f32>(ease_cubic(pf.x, noiseTex), ease_cubic(pf.y, noiseTex), ease_cubic(pf.z, noiseTex));
  var gsl_fold = vec3<f32>(0.0, 0.0, 0.0);
  for (var gsl_i = 0; gsl_i < 8; gsl_i = gsl_i + 1) {
    gsl_fold = noise_gradientLatticeVector_gsl_anon(pi, pf, e, gsl_fold, gsl_foldK[gsl_i], noiseTex);
  }
  return gsl_fold;
}

fn noise_colonyCell(base: vec3<f32>, i: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return base + vec3<f32>(gsl_floored(i, 3.0) - 1.0, gsl_floored(floor(i / 3.0), 3.0) - 1.0, floor(i / 9.0) - 1.0);
}

fn noise_colonyHash(cell: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(cell.x + 211.0, cell.y + 5.0, cell.z - 97.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(cell.x + 211.0, cell.y + 5.0, cell.z - 97.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
}

fn noise_colonyArrival(q: vec3<f32>, cell: vec3<f32>, h: vec3<f32>, spread: f32, noiseTex: texture_3d<f32>) -> f32 {
  return length(q - (cell + 0.1 + 0.8 * h)) + spread * fract(dot(h, vec3<f32>(13.7, 7.3, 3.1)));
}

fn noise_colonyWallsLattice_gsl_anon(base: vec3<f32>, q: vec3<f32>, spread: f32, best: vec2<f32>, i: f32, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let cell = noise_colonyCell(base, i, noiseTex);
  let arrival = noise_colonyArrival(q, cell, noise_colonyHash(cell, noiseTex), spread, noiseTex);
  return select(best, vec2<f32>(arrival, i), arrival < best.x);
}

fn noise_colonyWallsLattice_gsl_anon_2(first: vec3<f32>, q: vec3<f32>, spread: f32, owner: vec2<f32>, firstWay: vec3<f32>, size: vec3<f32>, firstHash: vec3<f32>, doubledShare: f32, offset: f32, nearestWall: f32, i: f32, noiseTex: texture_3d<f32>) -> f32 {
  let cell = noise_colonyCell(first, i, noiseTex);
  let h = noise_colonyHash(cell, noiseTex);
  let seed = cell + 0.1 + 0.8 * h;
  let way = (q - seed) / max(length(q - seed), 0.000001);
  let toWall = (noise_colonyArrival(q, cell, h, spread, noiseTex) - owner.x) / max(length((way - firstWay) / size), 0.000001);
  let doubled = select(0.0, 1.0, fract(dot(firstHash + h, vec3<f32>(5.3, 11.9, 2.7))) < doubledShare);
  return select(min(nearestWall, select(toWall, abs(toWall - offset), doubled > 0.5)), nearestWall, i == 13.0);
}

fn noise_colonyWallsLattice(q: vec3<f32>, size: vec3<f32>, spread: f32, doubledShare: f32, offset: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  let base = floor(q);
  var gsl_fold = vec2<f32>(1000.0, 0.0);
  for (var gsl_i = 0; gsl_i < 27; gsl_i = gsl_i + 1) {
    gsl_fold = noise_colonyWallsLattice_gsl_anon(base, q, spread, gsl_fold, f32(gsl_i), noiseTex);
  }
  let owner = gsl_fold;
  let first = noise_colonyCell(base, owner.y, noiseTex);
  let firstHash = noise_colonyHash(first, noiseTex);
  let firstSeed = first + 0.1 + firstHash * 0.8;
  let firstWay = (q - firstSeed) / max(length(q - firstSeed), 0.000001);
  var gsl_fold_2 = 1000.0;
  for (var gsl_i_2 = 0; gsl_i_2 < 27; gsl_i_2 = gsl_i_2 + 1) {
    gsl_fold_2 = noise_colonyWallsLattice_gsl_anon_2(first, q, spread, owner, firstWay, size, firstHash, doubledShare, offset, gsl_fold_2, f32(gsl_i_2), noiseTex);
  }
  let wall = gsl_fold_2;
  return vec4<f32>(wall, firstSeed.x, firstSeed.y, firstSeed.z);
}

fn pattern_coverageLine(gsl_var_distance: f32, width: f32, noiseTex: texture_3d<f32>) -> f32 {
  let half = max(0.5 * width, 0.5 * gsl_pw);
  return (1.0 - pattern_mask(gsl_var_distance, half, 0.25 * half, noiseTex)) * 0.5 * width / half;
}

fn noise_rehash(h: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return fract(vec3<f32>(h.y, h.z, h.x) * 97.31 + vec3<f32>(h.z, h.x, h.y) * 41.77 + h * 13.13);
}

fn builtin_intersectExponential(fields: vec2<f32>, width: f32, noiseTex: texture_3d<f32>) -> f32 {
  let peak = builtin_intersectSharp(fields, noiseTex);
  let scale = width / 2.0;
  let total = 0.0 + exp((fields.x - peak) / scale) + exp((fields.y - peak) / scale);
  return peak + scale * log(total);
}

fn builtin_unionExponential(fields: vec2<f32>, width: f32, noiseTex: texture_3d<f32>) -> f32 {
  let negated = vec2<f32>(-fields.x, -fields.y);
  return -builtin_intersectExponential(negated, width, noiseTex);
}

fn material_filmKeeps(wavelength: f32, build: f32, noiseTex: texture_3d<f32>) -> f32 {
  let x = wavelength / (15.0 * max(build, 0.0001));
  return 1.0 - exp(-x * x);
}

fn material_hiddenShare(fade: f32, standIn: f32, noiseTex: texture_3d<f32>) -> f32 {
  return select(1.0 - fade * gsl_dispDrawn, 1.0, standIn > 0.5);
}

fn material_make(rough: f32, metal: f32, index: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return mat4x4<f32>(vec4<f32>(rough, metal, index, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
}

fn material_withLay(m: mat4x4<f32>, direction: vec3<f32>, anisotropy: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return mat4x4<f32>(m[0], m[1], m[2], vec4<f32>(direction.x, direction.y, direction.z, anisotropy));
}

fn material_withDisplacement(m: mat4x4<f32>, height: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let volume = m[2];
  return mat4x4<f32>(m[0], m[1], vec4<f32>(volume.x, volume.y, height, volume.w), m[3]);
}

fn material_roughness(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let surface = m[0];
  return surface.x;
}

fn material_withRoughness(m: mat4x4<f32>, rough: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let surface = m[0];
  return mat4x4<f32>(vec4<f32>(rough, surface.y, surface.z, surface.w), m[1], m[2], m[3]);
}

fn material_displacement(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let volume = m[2];
  return volume.z;
}

fn builtin_intersectSharp(fields: vec2<f32>, noiseTex: texture_3d<f32>) -> f32 {
  return max(fields.x, fields.y);
}

fn builtin_intersectRound(fields: vec2<f32>, radius: f32, noiseTex: texture_3d<f32>) -> f32 {
  let sharp = builtin_intersectSharp(fields, noiseTex);
  let sumOfSquares = 0.0 + max(fields.x + radius, 0.0) * max(fields.x + radius, 0.0) + max(fields.y + radius, 0.0) * max(fields.y + radius, 0.0);
  return min(sharp, 0.000000000000000000000000000001 - radius) + sqrt(max(sumOfSquares, 0.000000000000000000000000000001));
}

fn builtin_gcl_closure_intersectRound(fields: vec2<f32>, noiseTex: texture_3d<f32>) -> f32 {
  return builtin_intersectRound(fields, 0.0, noiseTex);
}

fn builtin_gcl_closure_cylinderCapped__lift1(p: vec3<f32>, pointA: vec3<f32>, pointB: vec3<f32>, radius: f32, gsl_lift1: f32, gsl_lift2: f32, gsl_lift3: f32, noiseTex: texture_3d<f32>) -> f32 {
  let pa = p - pointA;
  let ba = pointB - pointA;
  let paba = dot(pa, ba);
  let t = clamp(paba / gsl_lift1, 0.0, 1.0);
  let radialDistance = length(pa - ba * t) - radius;
  let axialDistance = (abs(paba - gsl_lift2) - gsl_lift2) / gsl_lift3;
  let form = builtin_gcl_closure_intersectRound(vec2<f32>(radialDistance, axialDistance), noiseTex);
  return form;
}

fn wood_pickSpecies(number: f32, whiteOak: vec4<f32>, redOak: vec4<f32>, liveOak: vec4<f32>, japaneseElm: vec4<f32>, walnut: vec4<f32>, cherry: vec4<f32>, sugarMaple: vec4<f32>, norwayMaple: vec4<f32>, beech: vec4<f32>, rosewood: vec4<f32>, macassarEbony: vec4<f32>, ebony: vec4<f32>, yew: vec4<f32>, douglasFir: vec4<f32>, pine: vec4<f32>, chestnut: vec4<f32>, japaneseWalnut: vec4<f32>, keyaki: vec4<f32>, cherryBirch: vec4<f32>, sycamore: vec4<f32>, sakura: vec4<f32>, horseChestnut: vec4<f32>, hinoki: vec4<f32>, sugi: vec4<f32>, ginkgo: vec4<f32>, poplar: vec4<f32>, darkPoplar: vec4<f32>, butternut: vec4<f32>, englishWalnut: vec4<f32>, honeyLocust: vec4<f32>, hickory: vec4<f32>, teak: vec4<f32>, padauk: vec4<f32>, mahogany: vec4<f32>, americanElm: vec4<f32>, dutchElm: vec4<f32>, chineseElm: vec4<f32>, whiteAsh: vec4<f32>, europeanAsh: vec4<f32>, oliveAsh: vec4<f32>, osageOrange: vec4<f32>, europeanSycamore: vec4<f32>, purpleheart: vec4<f32>, zebrawood: vec4<f32>, lacewood: vec4<f32>, spruce: vec4<f32>, westernRedCedar: vec4<f32>, aromaticCedar: vec4<f32>, holly: vec4<f32>, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(select(holly, aromaticCedar, number < 47.5), westernRedCedar, number < 46.5), spruce, number < 45.5), lacewood, number < 44.5), zebrawood, number < 43.5), purpleheart, number < 42.5), europeanSycamore, number < 41.5), osageOrange, number < 40.5), oliveAsh, number < 39.5), europeanAsh, number < 38.5), whiteAsh, number < 37.5), chineseElm, number < 36.5), dutchElm, number < 35.5), americanElm, number < 34.5), mahogany, number < 33.5), padauk, number < 32.5), teak, number < 31.5), hickory, number < 30.5), honeyLocust, number < 29.5), englishWalnut, number < 28.5), butternut, number < 27.5), darkPoplar, number < 26.5), poplar, number < 25.5), ginkgo, number < 24.5), sugi, number < 23.5), hinoki, number < 22.5), horseChestnut, number < 21.5), sakura, number < 20.5), sycamore, number < 19.5), cherryBirch, number < 18.5), keyaki, number < 17.5), japaneseWalnut, number < 16.5), chestnut, number < 15.5), pine, number < 14.5), douglasFir, number < 13.5), yew, number < 12.5), ebony, number < 11.5), macassarEbony, number < 10.5), rosewood, number < 9.5), beech, number < 8.5), norwayMaple, number < 7.5), sugarMaple, number < 6.5), cherry, number < 5.5), walnut, number < 4.5), japaneseElm, number < 3.5), liveOak, number < 2.5), redOak, number < 1.5), whiteOak, number < 0.5);
}

fn wood_speciesRings(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(1.5, 0.6, 0.3, 0.09), vec4<f32>(1.9, 0.6, 0.3, 0.09), vec4<f32>(2.0, 0.45, 0.45, 0.06), vec4<f32>(4.5, 0.6, 0.3, 0.175), vec4<f32>(3.3, 0.45, 0.45, 0.15), vec4<f32>(2.8, 0.45, 0.45, 0.125), vec4<f32>(2.0, 0.45, 0.45, 0.125), vec4<f32>(2.0, 0.45, 0.45, 0.125), vec4<f32>(2.7, 0.45, 0.45, 0.125), vec4<f32>(3.0, 0.45, 0.45, 0.1), vec4<f32>(2.5, 0.45, 0.45, 0.075), vec4<f32>(2.0, 0.45, 0.45, 0.05), vec4<f32>(1.5, 0.25, 0.1, 0.2), vec4<f32>(3.0, 0.35, 0.05, 0.225), vec4<f32>(4.0, 0.4, 0.3, 0.2), vec4<f32>(3.5, 0.6, 0.3, 0.09), vec4<f32>(8.8, 0.45, 0.45, 0.15), vec4<f32>(3.85, 0.6, 0.3, 0.09), vec4<f32>(4.4, 0.45, 0.45, 0.125), vec4<f32>(3.6, 0.45, 0.45, 0.125), vec4<f32>(4.9, 0.45, 0.45, 0.125), vec4<f32>(1.8, 0.45, 0.45, 0.125), vec4<f32>(2.2, 0.2, 0.08, 0.2), vec4<f32>(5.9, 0.35, 0.15, 0.2), vec4<f32>(5.5, 0.3, 0.2, 0.2), vec4<f32>(4.0, 0.45, 0.45, 0.1), vec4<f32>(4.0, 0.45, 0.45, 0.1), vec4<f32>(4.0, 0.45, 0.45, 0.15), vec4<f32>(3.5, 0.45, 0.45, 0.15), vec4<f32>(3.5, 0.6, 0.3, 0.09), vec4<f32>(3.0, 0.6, 0.3, 0.09), vec4<f32>(4.0, 0.45, 0.45, 0.15), vec4<f32>(3.0, 0.45, 0.45, 0.1), vec4<f32>(4.0, 0.45, 0.45, 0.1), vec4<f32>(3.5, 0.7, 0.3, 0.12), vec4<f32>(3.5, 0.7, 0.3, 0.12), vec4<f32>(3.0, 0.7, 0.3, 0.12), vec4<f32>(3.5, 0.7, 0.3, 0.1), vec4<f32>(3.5, 0.7, 0.3, 0.1), vec4<f32>(3.5, 0.7, 0.3, 0.1), vec4<f32>(3.0, 0.7, 0.3, 0.12), vec4<f32>(2.0, 0.45, 0.45, 0.125), vec4<f32>(3.0, 0.45, 0.45, 0.1), vec4<f32>(3.0, 0.25, 0.1, 0.3), vec4<f32>(4.0, 0.45, 0.45, 0.1), vec4<f32>(1.2, 0.2, 0.3, 0.15), vec4<f32>(2.8, 0.15, 0.1, 0.2), vec4<f32>(1.6, 0.15, 0.3, 0.25), vec4<f32>(1.4, 0.45, 0.45, 0.125), noiseTex);
}

fn wood_speciesEarlywood(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.621, 0.515, 0.403, 0.5), vec4<f32>(0.814, 0.706, 0.574, 0.5), vec4<f32>(0.49, 0.38, 0.24, 0.3), vec4<f32>(0.64, 0.53, 0.44, 0.45), vec4<f32>(0.543, 0.431, 0.35, 0.29), vec4<f32>(0.66, 0.52, 0.43, 0.14), vec4<f32>(0.79, 0.67, 0.53, 0.09), vec4<f32>(0.72, 0.59, 0.52, 0.09), vec4<f32>(0.75, 0.61, 0.53, 0.1), vec4<f32>(0.33, 0.25, 0.21, 0.35), vec4<f32>(0.37, 0.26, 0.15, 0.15), vec4<f32>(0.11, 0.11, 0.09, 0.15), vec4<f32>(0.72, 0.53, 0.28, 0.0), vec4<f32>(0.76, 0.63, 0.5, 0.0), vec4<f32>(0.93, 0.8, 0.67, 0.0), vec4<f32>(0.68, 0.58, 0.51, 0.5), vec4<f32>(0.6, 0.52, 0.46, 0.29), vec4<f32>(0.62, 0.47, 0.35, 0.5), vec4<f32>(0.7, 0.58, 0.53, 0.15), vec4<f32>(0.76, 0.63, 0.56, 0.09), vec4<f32>(0.67, 0.53, 0.44, 0.14), vec4<f32>(0.76, 0.64, 0.57, 0.08), vec4<f32>(0.84, 0.73, 0.66, 0.0), vec4<f32>(0.7, 0.57, 0.49, 0.0), vec4<f32>(0.82, 0.68, 0.55, 0.0), vec4<f32>(0.97, 0.89, 0.71, 0.12), vec4<f32>(0.78, 0.78, 0.6, 0.12), vec4<f32>(0.81, 0.72, 0.6, 0.35), vec4<f32>(0.55, 0.46, 0.37, 0.29), vec4<f32>(0.79, 0.62, 0.48, 0.5), vec4<f32>(0.62, 0.47, 0.33, 0.45), vec4<f32>(0.41, 0.29, 0.14, 0.35), vec4<f32>(0.45, 0.2, 0.05, 0.35), vec4<f32>(0.58, 0.41, 0.22, 0.3), vec4<f32>(0.81, 0.7, 0.55, 0.4), vec4<f32>(0.62, 0.49, 0.43, 0.4), vec4<f32>(0.74, 0.52, 0.34, 0.3), vec4<f32>(0.82, 0.71, 0.57, 0.45), vec4<f32>(0.9, 0.77, 0.68, 0.45), vec4<f32>(0.83, 0.67, 0.58, 0.45), vec4<f32>(0.84, 0.7, 0.42, 0.4), vec4<f32>(0.69, 0.6, 0.44, 0.09), vec4<f32>(0.55, 0.36, 0.38, 0.2), vec4<f32>(0.72, 0.57, 0.4, 0.25), vec4<f32>(0.7, 0.56, 0.45, 0.15), vec4<f32>(0.98, 0.86, 0.71, 0.0), vec4<f32>(0.46, 0.34, 0.19, 0.0), vec4<f32>(0.68, 0.49, 0.45, 0.0), vec4<f32>(0.98, 0.9, 0.74, 0.08), noiseTex);
}

fn wood_speciesLatewood(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.562, 0.465, 0.363, 1.0), vec4<f32>(0.755, 0.642, 0.519, 1.0), vec4<f32>(0.45, 0.34, 0.21, 0.2), vec4<f32>(0.58, 0.47, 0.39, 1.0), vec4<f32>(0.502, 0.39, 0.309, 0.5), vec4<f32>(0.64, 0.5, 0.41, 0.2), vec4<f32>(0.72, 0.61, 0.47, 0.0), vec4<f32>(0.66, 0.53, 0.47, 0.0), vec4<f32>(0.69, 0.55, 0.47, 0.0), vec4<f32>(0.3, 0.23, 0.19, 0.3), vec4<f32>(0.34, 0.24, 0.13, 0.0), vec4<f32>(0.06, 0.05, 0.04, 0.0), vec4<f32>(0.42, 0.24, 0.05, 0.0), vec4<f32>(0.55, 0.36, 0.18, 0.0), vec4<f32>(0.79, 0.65, 0.5, 0.0), vec4<f32>(0.62, 0.52, 0.46, 1.0), vec4<f32>(0.55, 0.47, 0.41, 0.5), vec4<f32>(0.57, 0.42, 0.31, 1.0), vec4<f32>(0.64, 0.52, 0.48, 0.0), vec4<f32>(0.69, 0.57, 0.5, 0.0), vec4<f32>(0.61, 0.48, 0.39, 0.2), vec4<f32>(0.69, 0.58, 0.51, 0.0), vec4<f32>(0.59, 0.44, 0.34, 0.0), vec4<f32>(0.53, 0.38, 0.31, 0.0), vec4<f32>(0.72, 0.55, 0.4, 0.0), vec4<f32>(0.88, 0.81, 0.64, 0.0), vec4<f32>(0.71, 0.71, 0.54, 0.0), vec4<f32>(0.74, 0.65, 0.54, 0.5), vec4<f32>(0.5, 0.42, 0.33, 0.5), vec4<f32>(0.72, 0.56, 0.43, 1.0), vec4<f32>(0.57, 0.42, 0.29, 1.0), vec4<f32>(0.37, 0.26, 0.12, 0.5), vec4<f32>(0.41, 0.17, 0.02, 0.1), vec4<f32>(0.53, 0.37, 0.19, 0.0), vec4<f32>(0.74, 0.64, 0.5, 1.0), vec4<f32>(0.56, 0.45, 0.39, 1.0), vec4<f32>(0.67, 0.47, 0.31, 0.8), vec4<f32>(0.75, 0.65, 0.52, 1.0), vec4<f32>(0.82, 0.7, 0.62, 1.0), vec4<f32>(0.76, 0.61, 0.53, 1.0), vec4<f32>(0.76, 0.64, 0.38, 1.0), vec4<f32>(0.63, 0.55, 0.4, 0.0), vec4<f32>(0.5, 0.33, 0.35, 0.0), vec4<f32>(0.4, 0.3, 0.2, 0.2), vec4<f32>(0.64, 0.51, 0.41, 0.0), vec4<f32>(0.84, 0.71, 0.54, 0.0), vec4<f32>(0.19, 0.12, 0.03, 0.0), vec4<f32>(0.61, 0.42, 0.39, 0.0), vec4<f32>(0.91, 0.83, 0.67, 0.15), noiseTex);
}

fn wood_speciesPoreRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.442, 0.306, 0.187, 1.0), vec4<f32>(0.539, 0.393, 0.252, 1.0), vec4<f32>(0.3, 0.22, 0.15, 1.0), vec4<f32>(0.45, 0.33, 0.25, 0.0), vec4<f32>(0.369, 0.255, 0.172, 0.2), vec4<f32>(0.43, 0.28, 0.21, 0.3), vec4<f32>(0.6, 0.47, 0.4, 0.3), vec4<f32>(0.6, 0.47, 0.4, 0.3), vec4<f32>(0.6, 0.46, 0.38, 0.7), vec4<f32>(0.15, 0.11, 0.1, 0.0), vec4<f32>(0.12, 0.1, 0.09, 0.0), vec4<f32>(0.05, 0.05, 0.05, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.54, 0.39, 0.25, 0.1), vec4<f32>(0.47, 0.34, 0.26, 0.2), vec4<f32>(0.39, 0.23, 0.15, 0.4), vec4<f32>(0.53, 0.44, 0.4, 0.3), vec4<f32>(0.58, 0.48, 0.42, 1.0), vec4<f32>(0.51, 0.4, 0.33, 0.3), vec4<f32>(0.58, 0.49, 0.43, 0.1), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.74, 0.68, 0.54, 0.2), vec4<f32>(0.6, 0.6, 0.46, 0.2), vec4<f32>(0.55, 0.45, 0.35, 0.2), vec4<f32>(0.3, 0.22, 0.17, 0.2), vec4<f32>(0.5, 0.33, 0.22, 0.3), vec4<f32>(0.45, 0.33, 0.22, 0.3), vec4<f32>(0.25, 0.17, 0.08, 0.1), vec4<f32>(0.25, 0.1, 0.03, 0.1), vec4<f32>(0.33, 0.21, 0.1, 0.3), vec4<f32>(0.52, 0.42, 0.3, 0.3), vec4<f32>(0.4, 0.3, 0.25, 0.3), vec4<f32>(0.48, 0.32, 0.2, 0.3), vec4<f32>(0.55, 0.45, 0.34, 0.2), vec4<f32>(0.6, 0.48, 0.4, 0.2), vec4<f32>(0.56, 0.42, 0.34, 0.2), vec4<f32>(0.72, 0.6, 0.34, 0.2), vec4<f32>(0.55, 0.47, 0.36, 0.35), vec4<f32>(0.38, 0.22, 0.24, 0.3), vec4<f32>(0.45, 0.35, 0.24, 0.2), vec4<f32>(0.5, 0.38, 0.3, 1.2), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.74, 0.63, 0.56, 0.5), noiseTex);
}

fn wood_speciesKnotRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.345, 0.283, 0.216, 1.0), vec4<f32>(0.513, 0.435, 0.354, 0.8), vec4<f32>(0.27, 0.2, 0.12, 1.2), vec4<f32>(0.36, 0.28, 0.23, 1.0), vec4<f32>(0.315, 0.251, 0.192, 1.0), vec4<f32>(0.39, 0.3, 0.25, 0.3), vec4<f32>(0.45, 0.37, 0.28, 0.25), vec4<f32>(0.41, 0.32, 0.28, 0.25), vec4<f32>(0.43, 0.34, 0.28, 0.45), vec4<f32>(0.17, 0.13, 0.1, 1.0), vec4<f32>(0.2, 0.14, 0.06, 1.0), vec4<f32>(0.02, 0.02, 0.01, 1.0), vec4<f32>(0.45, 0.28, 0.2, 1.0), vec4<f32>(0.34, 0.21, 0.1, 1.0), vec4<f32>(0.561, 0.387, 0.262, 1.0), vec4<f32>(0.38, 0.32, 0.28, 0.6), vec4<f32>(0.34, 0.28, 0.25, 1.0), vec4<f32>(0.35, 0.25, 0.18, 0.6), vec4<f32>(0.39, 0.32, 0.29, 0.3), vec4<f32>(0.43, 0.35, 0.3, 0.7), vec4<f32>(0.37, 0.29, 0.23, 0.3), vec4<f32>(0.43, 0.36, 0.31, 0.2), vec4<f32>(0.5, 0.32, 0.22, 1.0), vec4<f32>(0.45, 0.28, 0.2, 1.0), vec4<f32>(0.45, 0.34, 0.24, 1.0), vec4<f32>(0.55, 0.5, 0.39, 0.3), vec4<f32>(0.44, 0.44, 0.33, 0.3), vec4<f32>(0.46, 0.4, 0.33, 1.0), vec4<f32>(0.3, 0.25, 0.19, 1.0), vec4<f32>(0.45, 0.34, 0.26, 0.6), vec4<f32>(0.35, 0.25, 0.17, 0.5), vec4<f32>(0.22, 0.15, 0.06, 0.5), vec4<f32>(0.25, 0.09, 0.01, 0.5), vec4<f32>(0.32, 0.22, 0.1, 0.4), vec4<f32>(0.42, 0.33, 0.24, 0.4), vec4<f32>(0.33, 0.25, 0.21, 0.4), vec4<f32>(0.38, 0.26, 0.17, 0.4), vec4<f32>(0.45, 0.36, 0.27, 0.3), vec4<f32>(0.49, 0.39, 0.32, 0.3), vec4<f32>(0.45, 0.34, 0.27, 0.3), vec4<f32>(0.55, 0.42, 0.2, 0.4), vec4<f32>(0.4, 0.33, 0.25, 0.3), vec4<f32>(0.3, 0.18, 0.18, 0.4), vec4<f32>(0.35, 0.26, 0.16, 0.4), vec4<f32>(0.4, 0.3, 0.24, 2.5), vec4<f32>(0.59, 0.42, 0.28, 1.0), vec4<f32>(0.36, 0.25, 0.09, 1.0), vec4<f32>(0.49, 0.36, 0.33, 1.0), vec4<f32>(0.56, 0.5, 0.4, 0.5), noiseTex);
}

fn wood_speciesSapwood(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.671, 0.565, 0.463, 20.0), vec4<f32>(0.967, 0.883, 0.699, 8.0), vec4<f32>(0.54, 0.43, 0.29, 12.0), vec4<f32>(0.74, 0.63, 0.54, 3.0), vec4<f32>(0.821, 0.685, 0.528, 13.0), vec4<f32>(0.75, 0.66, 0.6, 10.0), vec4<f32>(0.92, 0.86, 0.78, 50.0), vec4<f32>(0.9, 0.84, 0.76, 40.0), vec4<f32>(0.79, 0.65, 0.56, 30.0), vec4<f32>(0.78, 0.71, 0.61, 12.0), vec4<f32>(0.8, 0.66, 0.42, 24.0), vec4<f32>(0.78, 0.68, 0.55, 42.0), vec4<f32>(0.76, 0.64, 0.47, 12.0), vec4<f32>(0.76, 0.67, 0.55, 13.0), vec4<f32>(0.94, 0.86, 0.75, 15.0), vec4<f32>(0.84, 0.8, 0.72, 5.0), vec4<f32>(0.74, 0.68, 0.63, 2.0), vec4<f32>(0.65, 0.59, 0.51, 8.0), vec4<f32>(0.88, 0.82, 0.68, 15.0), vec4<f32>(0.85, 0.76, 0.74, 17.0), vec4<f32>(0.86, 0.75, 0.69, 8.0), vec4<f32>(0.76, 0.64, 0.57, 40.0), vec4<f32>(0.87, 0.79, 0.74, 16.0), vec4<f32>(0.92, 0.84, 0.74, 15.0), vec4<f32>(0.82, 0.68, 0.55, 20.0), vec4<f32>(0.95, 0.92, 0.84, 10.0), vec4<f32>(0.95, 0.92, 0.84, 10.0), vec4<f32>(0.98, 0.92, 0.8, 6.0), vec4<f32>(0.71, 0.61, 0.52, 12.0), vec4<f32>(0.92, 0.84, 0.71, 10.0), vec4<f32>(0.88, 0.78, 0.61, 17.0), vec4<f32>(0.51, 0.43, 0.26, 9.0), vec4<f32>(0.57, 0.48, 0.35, 27.0), vec4<f32>(0.68, 0.62, 0.49, 9.0), vec4<f32>(0.93, 0.83, 0.68, 3.0), vec4<f32>(0.71, 0.58, 0.53, 3.0), vec4<f32>(0.9, 0.84, 0.72, 4.0), vec4<f32>(0.87, 0.79, 0.66, 25.0), vec4<f32>(0.9, 0.77, 0.68, 22.0), vec4<f32>(0.95, 0.78, 0.69, 22.0), vec4<f32>(0.88, 0.78, 0.6, 2.0), vec4<f32>(0.69, 0.6, 0.44, 40.0), vec4<f32>(0.83, 0.74, 0.65, 15.0), vec4<f32>(0.83, 0.73, 0.59, 33.0), vec4<f32>(0.82, 0.72, 0.61, 8.0), vec4<f32>(0.98, 0.89, 0.73, 60.0), vec4<f32>(0.9, 0.84, 0.72, 10.0), vec4<f32>(0.86, 0.7, 0.55, 12.0), vec4<f32>(0.97, 0.91, 0.78, 40.0), noiseTex);
}

fn wood_speciesStreakRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.48, 0.3, 0.22, 0.35), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.2, 0.15, 0.15, 0.7), vec4<f32>(0.1, 0.09, 0.07, 1.0), vec4<f32>(0.14, 0.11, 0.09, 0.25), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.72, 0.72, 0.55, 0.25), vec4<f32>(0.4, 0.34, 0.42, 0.8), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.4, 0.3, 0.22, 0.4), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.3, 0.2, 0.1, 0.5), vec4<f32>(0.36, 0.14, 0.04, 0.3), vec4<f32>(0.5, 0.33, 0.17, 0.35), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.55, 0.42, 0.33, 0.7), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.4, 0.29, 0.15, 0.6), vec4<f32>(0.86, 0.7, 0.55, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.0), noiseTex);
}

fn wood_speciesSurfaceRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.3, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.3, 0.2, 0.0, 0.0), vec4<f32>(0.25, 0.15, 0.0, 0.0), vec4<f32>(0.35, 0.6, 120.0, 0.0), vec4<f32>(0.45, 0.8, 0.0, 0.3), vec4<f32>(0.5, 0.8, 450.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.45, 0.4, 0.0, 0.0), vec4<f32>(0.4, 0.2, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.4, 0.2, 0.0, 0.0), vec4<f32>(0.45, 0.6, 250.0, 0.0), vec4<f32>(0.45, 0.8, 300.0, 0.0), vec4<f32>(0.45, 0.4, 0.0, 0.0), vec4<f32>(0.45, 0.25, 0.0, 0.0), vec4<f32>(0.45, 0.25, 0.0, 0.0), vec4<f32>(0.4, 0.3, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.45, 0.4, 0.0, 0.0), vec4<f32>(0.45, 0.35, 0.0, 0.0), vec4<f32>(0.35, 0.25, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.45, 0.3, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.45, 0.3, 0.0, 0.0), vec4<f32>(0.45, 0.8, 550.0, 0.2), vec4<f32>(0.5, 0.8, 350.0, 0.0), vec4<f32>(0.4, 0.5, 150.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), noiseTex);
}

fn wood_speciesAgeRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.704, 0.592, 0.211, 0.0), vec4<f32>(0.858, 0.739, 0.553, 0.0), vec4<f32>(0.804, 0.681, 0.351, 0.0), vec4<f32>(0.932, 0.869, 0.777, 0.0), vec4<f32>(1.668, 1.777, 1.554, 0.0), vec4<f32>(0.923, 0.801, 0.974, 0.0), vec4<f32>(0.74, 0.631, 0.476, 0.0), vec4<f32>(0.726, 0.599, 0.476, 0.0), vec4<f32>(0.947, 0.774, 0.635, 0.0), vec4<f32>(0.725, 0.612, 0.645, 0.0), vec4<f32>(0.843, 0.74, 0.578, 0.0), vec4<f32>(0.768, 0.585, 0.375, 0.0), vec4<f32>(0.876, 0.734, 0.484, 0.0), vec4<f32>(0.842, 0.633, 0.359, 0.0), vec4<f32>(0.823, 0.581, 0.303, 0.0), vec4<f32>(0.87, 0.755, 0.595, 0.0), vec4<f32>(1.534, 1.61, 1.445, 0.0), vec4<f32>(0.839, 0.719, 0.482, 0.0), vec4<f32>(0.724, 0.594, 0.483, 0.0), vec4<f32>(0.737, 0.615, 0.498, 0.0), vec4<f32>(0.706, 0.579, 0.502, 0.0), vec4<f32>(0.739, 0.619, 0.503, 0.0), vec4<f32>(0.877, 0.666, 0.459, 0.0), vec4<f32>(0.837, 0.607, 0.36, 0.0), vec4<f32>(0.853, 0.65, 0.392, 0.0), vec4<f32>(0.895, 0.77, 0.538, 0.0), vec4<f32>(0.911, 0.688, 0.537, 0.0), vec4<f32>(1.196, 1.217, 1.17, 0.0), vec4<f32>(1.573, 1.677, 1.527, 0.0), vec4<f32>(0.869, 0.766, 0.57, 0.0), vec4<f32>(0.836, 0.719, 0.459, 0.0), vec4<f32>(0.696, 0.538, 0.267, 0.0), vec4<f32>(1.164, 1.328, 1.163, 0.0), vec4<f32>(0.758, 0.62, 0.405, 0.0), vec4<f32>(0.932, 0.869, 0.777, 0.0), vec4<f32>(0.932, 0.869, 0.777, 0.0), vec4<f32>(0.932, 0.869, 0.777, 0.0), vec4<f32>(0.85, 0.74, 0.52, 0.0), vec4<f32>(0.85, 0.74, 0.52, 0.0), vec4<f32>(0.85, 0.74, 0.52, 0.0), vec4<f32>(0.2, 0.065, 0.15, 0.0), vec4<f32>(0.726, 0.599, 0.476, 0.0), vec4<f32>(1.186, 1.153, 0.463, 0.0), vec4<f32>(0.85, 0.75, 0.6, 0.0), vec4<f32>(0.85, 0.75, 0.6, 0.0), vec4<f32>(0.876, 0.604, 0.288, 0.0), vec4<f32>(0.832, 0.731, 0.597, 0.0), vec4<f32>(0.948, 0.977, 0.706, 0.0), vec4<f32>(0.937, 0.863, 0.707, 0.0), noiseTex);
}

fn wood_speciesBandRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 1.5), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.25, 0.3, 0.6, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.7), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.4), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 4.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.25, 0.3, 0.5, 0.5), vec4<f32>(0.25, 0.3, 0.5, 0.5), vec4<f32>(0.25, 0.25, 0.4, 0.5), vec4<f32>(0.05, 0.4, 0.7, 0.5), vec4<f32>(0.05, 0.4, 0.7, 4.0), vec4<f32>(0.05, 0.4, 0.7, 0.5), vec4<f32>(0.3, 0.35, 0.5, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 6.0), vec4<f32>(0.0, 0.0, 0.0, 2.0), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 3.0), noiseTex);
}

fn wood_speciesBoundaryRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.4, 0.32, 0.26, 0.5), vec4<f32>(0.375, 0.279, 0.197, 0.4), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.6, 0.45, 0.32, 0.6), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.72, 0.58, 0.36, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.82, 0.62, 0.55, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.55, 0.45, 0.3, 0.6), vec4<f32>(0.55, 0.45, 0.3, 0.6), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.38, 0.31, 0.24, 0.4), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.3, 0.22, 0.12, 0.4), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.4, 0.32, 0.26, 0.5), vec4<f32>(0.4, 0.32, 0.26, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.55, 0.45, 0.35, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), noiseTex);
}

fn wood_speciesWeeksRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(0.78, 0.69, 0.6, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(0.61, 1.31, 1.6, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(0.718, 0.852, 1.959, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(0.948, 0.977, 0.706, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0), noiseTex);
}

fn wood_speciesStainRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.8, 0.8, 1.6, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.6), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(0.8, 0.8, 1.04, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.3), vec4<f32>(0.63, 0.57, 1.5, 0.1), vec4<f32>(0.4, 0.4, 0.52, 0.1), vec4<f32>(0.3, 0.3, 0.39, 0.1), vec4<f32>(1.3, 0.5, 1.0, 0.2), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.6), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.7), vec4<f32>(1.0, 1.0, 1.3, 0.4), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.99, 0.81, 2.7, 0.1), vec4<f32>(0.525, 0.475, 1.25, 0.1), vec4<f32>(0.6, 0.6, 1.2, 0.1), vec4<f32>(1.0, 1.0, 2.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.66, 0.54, 1.8, 0.1), vec4<f32>(0.8, 0.8, 1.04, 0.5), vec4<f32>(0.6, 0.6, 0.78, 0.1), vec4<f32>(0.8, 0.8, 1.6, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.1), vec4<f32>(1.3, 0.5, 1.0, 0.6), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.04, 0.4, 0.8, 0.2), vec4<f32>(1.0, 1.0, 1.3, 0.2), noiseTex);
}

fn wood_speciesKnotStyle(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.3, 0.5), vec4<f32>(6.0, 2.0, 0.4, 0.0), vec4<f32>(6.0, 0.0, 0.7, 0.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(6.0, 0.0, 0.4, 1.0), vec4<f32>(6.0, 0.0, 0.4, 0.5), vec4<f32>(4.0, 0.0, 0.55, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.31, 0.0), vec4<f32>(4.0, 0.0, 0.4, 1.0), vec4<f32>(4.0, 0.0, 0.5, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), noiseTex);
}

fn wood_rawChannel(v: f32, noiseTex: texture_3d<f32>) -> f32 {
  return select(pow((v + 0.055) / 1.055, 2.4), v / 12.92, v <= 0.04045);
}

fn wood_charredColor__lift1(c: vec3<f32>, gsl_lift1: vec3<f32>, gsl_lift2: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let browned = c * gsl_lift1;
  return browned + (vec3<f32>(0.02, 0.018, 0.016) - browned) * gsl_lift2;
}

fn wood_finishedColor__lift1(raw: vec3<f32>, aging: vec3<f32>, stainGain: vec3<f32>, uptake: f32, wetting: f32, coatTint: vec3<f32>, gsl_lift1: vec3<f32>, gsl_lift2: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let c = wood_charredColor__lift1(vec3<f32>(wood_rawChannel(raw.x, noiseTex), wood_rawChannel(raw.y, noiseTex), wood_rawChannel(raw.z, noiseTex)) * aging, gsl_lift1, gsl_lift2, noiseTex) * vec3<f32>(pow(stainGain.x, uptake), pow(stainGain.y, uptake), pow(stainGain.z, uptake));
  let wet = min(vec3<f32>(pow(c.x, 1.403), pow(c.y, 1.403), pow(c.z, 1.403)) * 1.042, vec3<f32>(1.0, 1.0, 1.0));
  return color_gammaEncode(min((c + (wet - c) * wetting) * coatTint, vec3<f32>(1.0, 1.0, 1.0)), noiseTex);
}

fn gsl_wood_stemGrowthAt_remap(p: vec3<f32>, axisDirection: vec3<f32>, axisOrigin: vec3<f32>, ringWidth: f32, noiseTex: texture_3d<f32>) -> f32 {
  return noise_gradientLattice(p / 60.0, noiseTex) + 0.5 * noise_gradientLattice(p / 30.0, noiseTex);
}

fn gsl_wood_stemGrowthAt_remap_2(p: vec3<f32>, axisDirection: vec3<f32>, axisOrigin: vec3<f32>, ringWidth: f32, noiseTex: texture_3d<f32>) -> f32 {
  return noise_gradientLattice(p / 25.0, noiseTex);
}

fn wood_stemGrowthAt(p: vec3<f32>, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, ringWidth: f32, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let local = domain_axisAt(p, axisOrigin, axisDirection, noiseTex);
  let radius = length(local.xy);
  let around = local.xy / max(radius, 0.001) * 40.0;
  let wobble = gsl_wood_stemGrowthAt_remap(vec3<f32>(around.x, around.y, local.z * 0.25), axisDirection, axisOrigin, ringWidth, noiseTex);
  let drift = gsl_wood_stemGrowthAt_remap_2(vec3<f32>(local.x, local.y, local.z * 0.2), axisDirection, axisOrigin, ringWidth, noiseTex);
  return vec2<f32>(radius * (1.0 + 0.08 * wobble) / ringWidth + 0.3 * drift, 0.0);
}

fn wood_whorlTime(local: vec3<f32>, whorl: f32, ringWidth: f32, spacing: f32, branchRate: f32, seed: f32, style: vec4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let gsl_tmp_91 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 0.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 0.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_96 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_91.y - 0.5)) * spacing);
  let gsl_tmp_94 = (0.0 + 0.6 * gsl_tmp_91.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_95 = vec2<f32>(cos(gsl_tmp_94), sin(gsl_tmp_94));
  let gsl_tmp_97 = max(dot(gsl_tmp_96.xy, gsl_tmp_95), 0.0);
  let gsl_tmp_98 = length(gsl_tmp_96.xy - gsl_tmp_95 * gsl_tmp_97);
  let gsl_tmp_92 = 1.0 + 0.6 * gsl_tmp_91.z * gsl_tmp_91.z;
  let gsl_tmp_93 = style.z * (0.34 + 1.2 * (min(gsl_tmp_92, 1.0) - 0.45));
  let gsl_tmp_99 = gsl_tmp_93 / (1.0 + gsl_tmp_97 / 60.0);
  let gsl_tmp_100 = (gsl_tmp_96.z - gsl_tmp_93 * 60.0 * log(1.0 + gsl_tmp_97 / 60.0)) / sqrt(1.0 + gsl_tmp_99 * gsl_tmp_99);
  let gsl_tmp_101 = sqrt(gsl_tmp_98 * gsl_tmp_98 + gsl_tmp_100 * gsl_tmp_100);
  let gsl_tmp_102 = select(1000.0, min(1000.0, (gsl_tmp_101 + 4.0 * max(gsl_tmp_101 - 12.5 * gsl_tmp_92, 0.0)) / (ringWidth * branchRate)), 0.0 < style.x);
  let gsl_tmp_103 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 7.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 7.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_108 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_103.y - 0.5)) * spacing);
  let gsl_tmp_106 = (1.0 + 0.6 * gsl_tmp_103.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_107 = vec2<f32>(cos(gsl_tmp_106), sin(gsl_tmp_106));
  let gsl_tmp_109 = max(dot(gsl_tmp_108.xy, gsl_tmp_107), 0.0);
  let gsl_tmp_110 = length(gsl_tmp_108.xy - gsl_tmp_107 * gsl_tmp_109);
  let gsl_tmp_104 = 0.45 + 0.4 * gsl_tmp_103.z;
  let gsl_tmp_105 = style.z * (0.34 + 1.2 * (min(gsl_tmp_104, 1.0) - 0.45));
  let gsl_tmp_111 = gsl_tmp_105 / (1.0 + gsl_tmp_109 / 60.0);
  let gsl_tmp_112 = (gsl_tmp_108.z - gsl_tmp_105 * 60.0 * log(1.0 + gsl_tmp_109 / 60.0)) / sqrt(1.0 + gsl_tmp_111 * gsl_tmp_111);
  let gsl_tmp_113 = sqrt(gsl_tmp_110 * gsl_tmp_110 + gsl_tmp_112 * gsl_tmp_112);
  let gsl_tmp_114 = select(gsl_tmp_102, min(gsl_tmp_102, (gsl_tmp_113 + 4.0 * max(gsl_tmp_113 - 12.5 * gsl_tmp_104, 0.0)) / (ringWidth * branchRate)), 1.0 < style.x);
  let gsl_tmp_115 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 14.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 14.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_120 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_115.y - 0.5)) * spacing);
  let gsl_tmp_118 = (2.0 + 0.6 * gsl_tmp_115.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_119 = vec2<f32>(cos(gsl_tmp_118), sin(gsl_tmp_118));
  let gsl_tmp_121 = max(dot(gsl_tmp_120.xy, gsl_tmp_119), 0.0);
  let gsl_tmp_122 = length(gsl_tmp_120.xy - gsl_tmp_119 * gsl_tmp_121);
  let gsl_tmp_116 = 0.45 + 0.4 * gsl_tmp_115.z;
  let gsl_tmp_117 = style.z * (0.34 + 1.2 * (min(gsl_tmp_116, 1.0) - 0.45));
  let gsl_tmp_123 = gsl_tmp_117 / (1.0 + gsl_tmp_121 / 60.0);
  let gsl_tmp_124 = (gsl_tmp_120.z - gsl_tmp_117 * 60.0 * log(1.0 + gsl_tmp_121 / 60.0)) / sqrt(1.0 + gsl_tmp_123 * gsl_tmp_123);
  let gsl_tmp_125 = sqrt(gsl_tmp_122 * gsl_tmp_122 + gsl_tmp_124 * gsl_tmp_124);
  let gsl_tmp_126 = select(gsl_tmp_114, min(gsl_tmp_114, (gsl_tmp_125 + 4.0 * max(gsl_tmp_125 - 12.5 * gsl_tmp_116, 0.0)) / (ringWidth * branchRate)), 2.0 < style.x);
  let gsl_tmp_127 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 21.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 21.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_132 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_127.y - 0.5)) * spacing);
  let gsl_tmp_130 = (3.0 + 0.6 * gsl_tmp_127.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_131 = vec2<f32>(cos(gsl_tmp_130), sin(gsl_tmp_130));
  let gsl_tmp_133 = max(dot(gsl_tmp_132.xy, gsl_tmp_131), 0.0);
  let gsl_tmp_134 = length(gsl_tmp_132.xy - gsl_tmp_131 * gsl_tmp_133);
  let gsl_tmp_128 = 0.45 + 0.4 * gsl_tmp_127.z;
  let gsl_tmp_129 = style.z * (0.34 + 1.2 * (min(gsl_tmp_128, 1.0) - 0.45));
  let gsl_tmp_135 = gsl_tmp_129 / (1.0 + gsl_tmp_133 / 60.0);
  let gsl_tmp_136 = (gsl_tmp_132.z - gsl_tmp_129 * 60.0 * log(1.0 + gsl_tmp_133 / 60.0)) / sqrt(1.0 + gsl_tmp_135 * gsl_tmp_135);
  let gsl_tmp_137 = sqrt(gsl_tmp_134 * gsl_tmp_134 + gsl_tmp_136 * gsl_tmp_136);
  let gsl_tmp_138 = select(gsl_tmp_126, min(gsl_tmp_126, (gsl_tmp_137 + 4.0 * max(gsl_tmp_137 - 12.5 * gsl_tmp_128, 0.0)) / (ringWidth * branchRate)), 3.0 < style.x);
  let gsl_tmp_139 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 28.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 28.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_144 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_139.y - 0.5)) * spacing);
  let gsl_tmp_142 = (4.0 + 0.6 * gsl_tmp_139.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_143 = vec2<f32>(cos(gsl_tmp_142), sin(gsl_tmp_142));
  let gsl_tmp_145 = max(dot(gsl_tmp_144.xy, gsl_tmp_143), 0.0);
  let gsl_tmp_146 = length(gsl_tmp_144.xy - gsl_tmp_143 * gsl_tmp_145);
  let gsl_tmp_140 = 0.45 + 0.4 * gsl_tmp_139.z;
  let gsl_tmp_141 = style.z * (0.34 + 1.2 * (min(gsl_tmp_140, 1.0) - 0.45));
  let gsl_tmp_147 = gsl_tmp_141 / (1.0 + gsl_tmp_145 / 60.0);
  let gsl_tmp_148 = (gsl_tmp_144.z - gsl_tmp_141 * 60.0 * log(1.0 + gsl_tmp_145 / 60.0)) / sqrt(1.0 + gsl_tmp_147 * gsl_tmp_147);
  let gsl_tmp_149 = sqrt(gsl_tmp_146 * gsl_tmp_146 + gsl_tmp_148 * gsl_tmp_148);
  let gsl_tmp_150 = select(gsl_tmp_138, min(gsl_tmp_138, (gsl_tmp_149 + 4.0 * max(gsl_tmp_149 - 12.5 * gsl_tmp_140, 0.0)) / (ringWidth * branchRate)), 4.0 < style.x);
  let gsl_tmp_151 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 35.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 35.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_156 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_151.y - 0.5)) * spacing);
  let gsl_tmp_154 = (5.0 + 0.6 * gsl_tmp_151.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_155 = vec2<f32>(cos(gsl_tmp_154), sin(gsl_tmp_154));
  let gsl_tmp_157 = max(dot(gsl_tmp_156.xy, gsl_tmp_155), 0.0);
  let gsl_tmp_158 = length(gsl_tmp_156.xy - gsl_tmp_155 * gsl_tmp_157);
  let gsl_tmp_152 = 0.45 + 0.4 * gsl_tmp_151.z;
  let gsl_tmp_153 = style.z * (0.34 + 1.2 * (min(gsl_tmp_152, 1.0) - 0.45));
  let gsl_tmp_159 = gsl_tmp_153 / (1.0 + gsl_tmp_157 / 60.0);
  let gsl_tmp_160 = (gsl_tmp_156.z - gsl_tmp_153 * 60.0 * log(1.0 + gsl_tmp_157 / 60.0)) / sqrt(1.0 + gsl_tmp_159 * gsl_tmp_159);
  let gsl_tmp_161 = sqrt(gsl_tmp_158 * gsl_tmp_158 + gsl_tmp_160 * gsl_tmp_160);
  return select(gsl_tmp_150, min(gsl_tmp_150, (gsl_tmp_161 + 4.0 * max(gsl_tmp_161 - 12.5 * gsl_tmp_152, 0.0)) / (ringWidth * branchRate)), 5.0 < style.x);
}

fn wood_interTime(local: vec3<f32>, whorl: f32, ringWidth: f32, spacing: f32, branchRate: f32, seed: f32, count: f32, noiseTex: texture_3d<f32>) -> f32 {
  let gsl_tmp_162 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 101.0 + seed, 3.0 * whorl + 5.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 101.0 + seed, 3.0 * whorl + 5.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_164 = local - vec3<f32>(0.0, 0.0, (whorl + 0.2 + 0.6 * gsl_tmp_162.y) * spacing);
  let gsl_tmp_163 = vec2<f32>(cos(6.2831855 * gsl_tmp_162.x), sin(6.2831855 * gsl_tmp_162.x));
  let gsl_tmp_165 = max(dot(gsl_tmp_164.xy, gsl_tmp_163), 0.0);
  let gsl_tmp_166 = length(gsl_tmp_164.xy - gsl_tmp_163 * gsl_tmp_165);
  let gsl_tmp_167 = (gsl_tmp_164.z - 0.1 * gsl_tmp_165) / 1.005;
  let gsl_tmp_168 = sqrt(gsl_tmp_166 * gsl_tmp_166 + gsl_tmp_167 * gsl_tmp_167);
  let gsl_tmp_169 = select(1000.0, min(1000.0, (gsl_tmp_168 + 4.0 * max(gsl_tmp_168 - 3.5 - 2.0 * gsl_tmp_162.z, 0.0)) / (ringWidth * branchRate)), 0.0 < count);
  let gsl_tmp_170 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 114.0 + seed, 3.0 * whorl + 5.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 114.0 + seed, 3.0 * whorl + 5.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_172 = local - vec3<f32>(0.0, 0.0, (whorl + 0.2 + 0.6 * gsl_tmp_170.y) * spacing);
  let gsl_tmp_171 = vec2<f32>(cos(6.2831855 * gsl_tmp_170.x), sin(6.2831855 * gsl_tmp_170.x));
  let gsl_tmp_173 = max(dot(gsl_tmp_172.xy, gsl_tmp_171), 0.0);
  let gsl_tmp_174 = length(gsl_tmp_172.xy - gsl_tmp_171 * gsl_tmp_173);
  let gsl_tmp_175 = (gsl_tmp_172.z - 0.1 * gsl_tmp_173) / 1.005;
  let gsl_tmp_176 = sqrt(gsl_tmp_174 * gsl_tmp_174 + gsl_tmp_175 * gsl_tmp_175);
  return select(gsl_tmp_169, min(gsl_tmp_169, (gsl_tmp_176 + 4.0 * max(gsl_tmp_176 - 3.5 - 2.0 * gsl_tmp_170.z, 0.0)) / (ringWidth * branchRate)), 1.0 < count);
}

fn wood_knotTime(local: vec3<f32>, ringWidth: f32, spacing: f32, branchRate: f32, seed: f32, style: vec4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let radius = length(local.xy);
  let middle = floor((local.z - 0.4 * style.z * radius) / spacing + 0.5);
  let lower = min(wood_whorlTime(local, middle - 1.0, ringWidth, spacing, branchRate, seed, style, noiseTex), wood_whorlTime(local, middle, ringWidth, spacing, branchRate, seed, style, noiseTex));
  let whorls = min(lower, wood_whorlTime(local, middle + 1.0, ringWidth, spacing, branchRate, seed, style, noiseTex));
  let between = select(1000.0, wood_interTime(local, floor((local.z - 0.1 * radius) / spacing), ringWidth, spacing, branchRate, seed, style.y, noiseTex), style.y > 0.0);
  return min(whorls, between);
}

fn wood_powerSmoothMin(a: f32, b: f32, k: f32, noiseTex: texture_3d<f32>) -> f32 {
  return a * b / pow(pow(a, k) + pow(b, k), 1.0 / k);
}

fn wood_knottedGrowthAt(p: vec3<f32>, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, ringWidth: f32, knotSpacing: f32, knotStyle: vec4<f32>, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let stemTime = wood_stemGrowthAt(p, axisOrigin, axisDirection, ringWidth, noiseTex).x;
  let branchTime = wood_knotTime(domain_axisAt(p, axisOrigin, axisDirection, noiseTex), ringWidth, max(knotSpacing, 1.0), 0.45, 7.0, knotStyle, noiseTex);
  return vec2<f32>(wood_powerSmoothMin(max(stemTime, 0.001), branchTime, 4.0, noiseTex), pattern_mask(stemTime - branchTime * 1.15, 0.0, 0.6, noiseTex));
}

fn wood_ringBoundary(k: f32, seed: f32, noiseTex: texture_3d<f32>) -> f32 {
  return k + (fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(k, k + seed, 2.0 * k + 17.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(k, k + seed, 2.0 * k + 17.0)) / 64.0)) & vec3<i32>(63), 0).rgb).x - 0.5) * 0.5;
}

fn wood_ringAt(u: f32, seed: f32, noiseTex: texture_3d<f32>) -> gsl_struct {
  let k = floor(u);
  let b1 = wood_ringBoundary(k + 1.0, seed, noiseTex);
  let above = u >= b1;
  let b0 = wood_ringBoundary(k, seed, noiseTex);
  let below = u < b0;
  let ringIndex = select(select(k, k + 1.0, above), k - 1.0, below);
  let bLow = wood_ringBoundary(k - 1.0, seed, noiseTex);
  let inner = select(select(b0, b1, above), bLow, below);
  let bHigh = wood_ringBoundary(k + 2.0, seed, noiseTex);
  let outer = select(select(b1, bHigh, above), b0, below);
  var gsl_result : gsl_struct;
  gsl_result.v_1 = ringIndex;
  gsl_result.v_2 = (u - inner) / (outer - inner);
  return gsl_result;
}

fn wood_fibreShade(column: vec2<f32>, z: f32, noiseTex: texture_3d<f32>) -> f32 {
  let run = z / 8.0 + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(column.x, column.y, column.x - column.y + 7919.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(column.x, column.y, column.x - column.y + 7919.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let index = floor(run);
  let here = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(column.x, column.y, index))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(column.x, column.y, index)) / 64.0)) & vec3<i32>(63), 0).rgb).x;
  let next = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(column.x, column.y, index + 1.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(column.x, column.y, index + 1.0)) / 64.0)) & vec3<i32>(63), 0).rgb).x;
  return here + (next - here) * pattern_mask(run - index, 0.925, 0.075, noiseTex);
}

fn wood_fibreFile(file: f32, radius: f32, z: f32, noiseTex: texture_3d<f32>) -> f32 {
  let q = radius / 0.45 + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(file, file + 3.0, 2.0 * file + 7919.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(file, file + 3.0, 2.0 * file + 7919.0)) / 64.0)) & vec3<i32>(63), 0).rgb).x - 0.5;
  let cell = floor(q);
  let here = wood_fibreShade(vec2<f32>(file, cell), z, noiseTex);
  let t = q - cell;
  return here + (wood_fibreShade(vec2<f32>(file, cell + 1.0), z, noiseTex) - here) * t * t * (3.0 - 2.0 * t);
}

fn wood_poreZoneShare(poreZone: f32, ringWidth: f32, noiseTex: texture_3d<f32>) -> f32 {
  return select(0.3, min(poreZone / ringWidth, 0.3), poreZone > 0.0);
}

fn wood_poreSizeShare(progress: f32, ringPorosity: f32, poreZone: f32, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let semiSize = 1.0 - 0.5 * progress;
  let earlywoodRamp = 1.0 - pattern_mask(progress, poreZone, poreZone, noiseTex);
  let ringSize = 0.35 + 0.65 * earlywoodRamp;
  let diffuseSize = 1.0 - 0.15 * progress;
  let size = select(semiSize + (ringSize - semiSize) * (2.0 * ringPorosity - 1.0), diffuseSize + (semiSize - diffuseSize) * 2.0 * ringPorosity, ringPorosity < 0.5);
  return vec2<f32>(size, 0.35 + 0.45 * max(2.0 * ringPorosity - 1.0, 0.0));
}

fn wood_poreDistanceAt(local: vec3<f32>, progress: f32, poreSize: f32, ringPorosity: f32, poreZone: f32, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let poreCellSize = max(poreSize, 0.01);
  let poreQ = local.xy / poreCellSize;
  let poreBase = floor(poreQ - 0.5);
  let gsl_tmp_177 = poreBase + vec2<f32>(0.0, 0.0);
  let gsl_tmp_178 = local.z / (poreCellSize * 8.0) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_177.x, gsl_tmp_177.y, gsl_tmp_177.x - gsl_tmp_177.y + 6007.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_177.x, gsl_tmp_177.y, gsl_tmp_177.x - gsl_tmp_177.y + 6007.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let gsl_tmp_179 = floor(gsl_tmp_178);
  let gsl_tmp_180 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_177.x, gsl_tmp_177.y, gsl_tmp_179))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_177.x, gsl_tmp_177.y, gsl_tmp_179)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let sizeShare = wood_poreSizeShare(progress, ringPorosity, poreZone, noiseTex);
  let size = sizeShare.x;
  let poreShare = sizeShare.y;
  let gsl_tmp_181 = select(10.0, min(10.0, length(vec2<f32>(length(poreQ - (gsl_tmp_177 + gsl_tmp_180.xy)), max(abs(gsl_tmp_178 - gsl_tmp_179 - 0.5) - 0.2 - 0.25 * gsl_tmp_180.x, 0.0) * 8.0)) / size), gsl_tmp_180.z < poreShare);
  let gsl_tmp_182 = poreBase + vec2<f32>(1.0, 0.0);
  let gsl_tmp_183 = local.z / (poreCellSize * 8.0) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_182.x, gsl_tmp_182.y, gsl_tmp_182.x - gsl_tmp_182.y + 6007.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_182.x, gsl_tmp_182.y, gsl_tmp_182.x - gsl_tmp_182.y + 6007.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let gsl_tmp_184 = floor(gsl_tmp_183);
  let gsl_tmp_185 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_182.x, gsl_tmp_182.y, gsl_tmp_184))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_182.x, gsl_tmp_182.y, gsl_tmp_184)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_186 = select(gsl_tmp_181, min(gsl_tmp_181, length(vec2<f32>(length(poreQ - (gsl_tmp_182 + gsl_tmp_185.xy)), max(abs(gsl_tmp_183 - gsl_tmp_184 - 0.5) - 0.2 - 0.25 * gsl_tmp_185.x, 0.0) * 8.0)) / size), gsl_tmp_185.z < poreShare);
  let gsl_tmp_187 = poreBase + vec2<f32>(0.0, 1.0);
  let gsl_tmp_188 = local.z / (poreCellSize * 8.0) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_187.x, gsl_tmp_187.y, gsl_tmp_187.x - gsl_tmp_187.y + 6007.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_187.x, gsl_tmp_187.y, gsl_tmp_187.x - gsl_tmp_187.y + 6007.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let gsl_tmp_189 = floor(gsl_tmp_188);
  let gsl_tmp_190 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_187.x, gsl_tmp_187.y, gsl_tmp_189))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_187.x, gsl_tmp_187.y, gsl_tmp_189)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_191 = select(gsl_tmp_186, min(gsl_tmp_186, length(vec2<f32>(length(poreQ - (gsl_tmp_187 + gsl_tmp_190.xy)), max(abs(gsl_tmp_188 - gsl_tmp_189 - 0.5) - 0.2 - 0.25 * gsl_tmp_190.x, 0.0) * 8.0)) / size), gsl_tmp_190.z < poreShare);
  let gsl_tmp_192 = poreBase + vec2<f32>(1.0, 1.0);
  let gsl_tmp_193 = local.z / (poreCellSize * 8.0) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_192.x, gsl_tmp_192.y, gsl_tmp_192.x - gsl_tmp_192.y + 6007.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_192.x, gsl_tmp_192.y, gsl_tmp_192.x - gsl_tmp_192.y + 6007.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let gsl_tmp_194 = floor(gsl_tmp_193);
  let gsl_tmp_195 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_192.x, gsl_tmp_192.y, gsl_tmp_194))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_192.x, gsl_tmp_192.y, gsl_tmp_194)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let nearestPore = select(gsl_tmp_191, min(gsl_tmp_191, length(vec2<f32>(length(poreQ - (gsl_tmp_192 + gsl_tmp_195.xy)), max(abs(gsl_tmp_193 - gsl_tmp_194 - 0.5) - 0.2 - 0.25 * gsl_tmp_195.x, 0.0) * 8.0)) / size), gsl_tmp_195.z < poreShare);
  return vec2<f32>(nearestPore, size);
}

fn wood_resinCanal(local: vec3<f32>, share: f32, noiseTex: texture_3d<f32>) -> f32 {
  let q = local.xy / 1.2 + 0.382;
  let cell = floor(q);
  let h = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(cell.x, cell.y, cell.x - cell.y + 9173.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(cell.x, cell.y, cell.x - cell.y + 9173.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let run = floor(local.z / 30.0 + h.z);
  let held = select(0.0, 1.0, fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(cell.x, cell.y, run))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(cell.x, cell.y, run)) / 64.0)) & vec3<i32>(63), 0).rgb).x < share);
  let across = length(q - cell - 0.2 - h.xy * 0.6) * 1.2;
  return held * (1.0 - pattern_mask(across, 0.06, 0.02, noiseTex)) * (1.0 - pattern_mask(gsl_pw, 0.045, 0.015, noiseTex));
}

fn wood_solidWood(p: vec3<f32>, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, ringWidth: f32, latewoodFraction: f32, latewoodSoftness: f32, earlyColor: vec3<f32>, lateColor: vec3<f32>, poreSize: f32, ringPorosity: f32, poreColor: vec3<f32>, rayStrength: f32, raySize: f32, knotSpacing: f32, knotStyle: vec4<f32>, knotColor: vec3<f32>, heartRings: f32, sapColor: vec3<f32>, resinCanals: f32, streak: f32, streakColor: vec3<f32>, ringVariation: f32, bandStrength: f32, bandSpacing: f32, poreZone: f32, sapTransition: f32, lineColor: vec3<f32>, lineStrength: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let earlyLab = color_rgb2oklab(earlyColor, noiseTex);
  let grown = select(wood_stemGrowthAt(p, axisOrigin, axisDirection, ringWidth, noiseTex), wood_knottedGrowthAt(p, axisOrigin, axisDirection, ringWidth, knotSpacing, knotStyle, noiseTex), knotSpacing > 0.0);
  let gsl_result = wood_ringAt(grown.x, 3.0, noiseTex);
  let progress = gsl_result.v_2;
  let ringIndex = gsl_result.v_1;
  let ringHash = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(ringIndex, ringIndex + 11.0, 3.0 * ringIndex + 41.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(ringIndex, ringIndex + 11.0, 3.0 * ringIndex + 41.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let ringShift = (ringHash.x - 0.5) * 0.3 * ringVariation;
  let ringContrast = 1.0 + (ringHash.y - 0.5) * 2.0 * ringVariation;
  let latewood = pattern_mask(progress, 1.0 - latewoodFraction + ringShift, latewoodSoftness, noiseTex) * ringContrast;
  let ringTint = (fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(ringIndex, ringIndex + 5.0, 2.0 * ringIndex + 29.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(ringIndex, ringIndex + 5.0, 2.0 * ringIndex + 29.0)) / 64.0)) & vec3<i32>(63), 0).rgb).x - 0.5) * 0.08;
  let local = domain_axisAt(p, axisOrigin, axisDirection, noiseTex);
  let radius = length(local.xy);
  var gsl_detailValue = 0.0;
  if (max(gsl_pw, gsl_detailPw) < 0.075) { let gsl_detailOuterPw = gsl_pw; gsl_pw = max(gsl_pw, gsl_detailPw);
    let fileTurn = (atan2(local.y, local.x) + 3.1415927) / 6.2831855 * 3351.0 - 0.5;
    let fileBase = floor(fileTurn);
    let fileShadeA = wood_fibreFile(gsl_floored(fileBase, 3351.0), radius, local.z, noiseTex);
    let fileShadeB = wood_fibreFile(gsl_floored((fileBase + 1.0), 3351.0), radius, local.z, noiseTex);
    let fileT = fileTurn - fileBase;
    let fibreBlend = fileShadeA + (fileShadeB - fileShadeA) * fileT * fileT * (3.0 - 2.0 * fileT);
    gsl_detailValue = (fibreBlend - 0.5) * 0.08 * (1.0 - 0.6 * latewood) * pattern_fadeDetail(min(0.15, 6.2831855 * radius / 3351.0), noiseTex);
    gsl_pw = gsl_detailOuterPw;
  }
  let fibre = gsl_detailValue;
  let rayCells = floor(250.0 / max(raySize, 0.05) + 0.001);
  let turn = (atan2(local.y, local.x) + 3.1415927) / 6.2831855 * rayCells;
  let rayIndex = gsl_floored(floor(turn), rayCells);
  let rayZ = local.z / (12.0 * raySize) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(rayIndex, rayIndex + 17.0, 3.0 * rayIndex + 5.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(rayIndex, rayIndex + 17.0, 3.0 * rayIndex + 5.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let rayHash = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(rayIndex, floor(rayZ), rayIndex + 401.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(rayIndex, floor(rayZ), rayIndex + 401.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let rayAcross = abs(turn - floor(turn) - 0.2 - 0.6 * rayHash.x) * 6.2831855 * radius / rayCells;
  let rayAlong = abs(rayZ - floor(rayZ) - 0.5) * 2.0 / (0.35 + 0.65 * rayHash.y);
  let ray = rayStrength * select(0.0, 1.0, rayHash.z < 0.5) * (1.0 - pattern_mask(rayAcross, 0.15 * raySize, 0.05 * raySize, noiseTex)) * (1.0 - pattern_mask(rayAlong, 1.0, 0.1, noiseTex)) * pattern_fadeDetail(0.3 * raySize, noiseTex);
  let bandPhase = radius / max(bandSpacing, 0.01) + noise_gradientLattice(vec3<f32>(local.x / 0.22, local.y / 0.22, local.z / 6.0), noiseTex);
  let bandLine = 1.0 - pattern_mask(abs(bandPhase - floor(bandPhase) - 0.5), 0.2, 0.08, noiseTex);
  let bandBreak = pattern_mask(noise_gradientLattice(vec3<f32>(local.x / 0.6 + 31.0, local.y / 0.6 + 7.0, local.z / 8.0), noiseTex), -0.3, 0.2, noiseTex);
  let bandFine = pattern_fadeDetail(0.5 * max(bandSpacing, 0.01), noiseTex);
  let bandShade = (bandLine * bandBreak - 0.25) * bandFine + (0.8 * bandBreak - 0.5) * (1.0 - bandFine) * (1.0 - pattern_mask(gsl_pw, 0.225, 0.075, noiseTex));
  let band = select(0.0, bandStrength * latewood * bandShade, bandStrength > 0.0);
  let wood = earlyLab + (color_rgb2oklab(lateColor, noiseTex) - earlyLab) * latewood + vec3<f32>(ringTint + fibre + 0.1 * ray + band, 0.0, 0.0);
  let sapwood = pattern_mask(grown.x, heartRings, 0.5 * sapTransition + 0.05, noiseTex);
  let sapped = wood + (color_rgb2oklab(sapColor, noiseTex) - earlyLab) * sapwood;
  let boundaryLine = lineStrength * (1.0 - pattern_mask(abs(grown.x - heartRings + 0.3), 0.3, 0.1, noiseTex));
  let lined = sapped + (color_rgb2oklab(lineColor, noiseTex) - sapped) * boundaryLine;
  let streakNoise = select(0.0, noise_gradientLattice(vec3<f32>(grown.x * 0.45, local.z / 120.0 + local.x * 0.01, local.y * 0.01 + local.z * 0.002), noiseTex), streak > 0.0);
  let streaks = streak * pattern_mask(streakNoise, 0.15, 0.12, noiseTex);
  let streaked = lined + (color_rgb2oklab(streakColor, noiseTex) - lined) * streaks;
  let poreCellSize = max(poreSize, 0.01);
  let poreScale = wood_poreSizeShare(progress, ringPorosity, wood_poreZoneShare(poreZone, ringWidth, noiseTex), noiseTex).x;
  var gsl_detailValue_2 = select(0.0, 0.05 * poreScale * poreScale, poreSize > 0.0);
  if (max(gsl_pw, gsl_detailPw) < 0.5 * (0.56 * poreCellSize)) { let gsl_detailOuterPw_2 = gsl_pw; gsl_pw = max(gsl_pw, gsl_detailPw);
    let poreHere = wood_poreDistanceAt(local, progress, poreSize, ringPorosity, wood_poreZoneShare(poreZone, ringWidth, noiseTex), noiseTex);
    let poreDistance = poreHere.x;
    let poreFade = pattern_fadeDetail(poreCellSize * 0.56 * poreHere.y, noiseTex);
    gsl_detailValue_2 = select(0.0, (1.0 - pattern_mask(poreDistance, 0.28, 0.06, noiseTex)) * poreFade + 0.05 * poreHere.y * poreHere.y * (1.0 - poreFade), poreSize > 0.0);
    gsl_pw = gsl_detailOuterPw_2;
  }
  let pore = gsl_detailValue_2;
  let resin = select(0.0, wood_resinCanal(local, resinCanals, noiseTex) * latewood, resinCanals > 0.0);
  let withPores = streaked + (color_rgb2oklab(poreColor, noiseTex) - streaked) * 0.85 * pore - vec3<f32>(0.2 * resin, 0.0, 0.0);
  let inKnot = grown.y;
  return color_oklab2rgb(withPores + (color_rgb2oklab(knotColor, noiseTex) - withPores) * 0.8 * inKnot, noiseTex);
}

fn wood_woodStandIn(earlyColor: vec3<f32>, lateColor: vec3<f32>, latewoodFraction: f32, weather: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let ringsLab = color_rgb2oklab(color_mixOklab(earlyColor, lateColor, latewoodFraction, noiseTex), noiseTex);
  return color_oklab2rgb(ringsLab + (vec3<f32>(0.6675783, 0.0015017033, 0.01586319) - ringsLab) * 0.375 * max(weather, 0.0), noiseTex);
}

fn wood_woodChecks(local: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let fissure = abs(noise_gradientLattice(vec3<f32>(local.x / 6.0, local.y / 6.0, local.z / 60.0), noiseTex));
  let patchy = pattern_mask(noise_gradientLattice(vec3<f32>(local.x / 30.0 + 17.0, local.y / 30.0, local.z / 150.0), noiseTex), 0.25, 0.08, noiseTex);
  return (1.0 - pattern_mask(fissure, 0.08, 0.025, noiseTex)) * patchy;
}

fn wood_weatheredColor(p: vec3<f32>, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, freshColor: vec3<f32>, amount: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let freshLab = color_rgb2oklab(freshColor, noiseTex);
  let checks = wood_woodChecks(domain_axisAt(p, axisOrigin, axisDirection, noiseTex), noiseTex) * amount;
  return color_oklab2rgb(freshLab + (vec3<f32>(0.6675783, 0.0015017033, 0.01586319) - freshLab) * 0.375 * amount - vec3<f32>(0.25 * checks, 0.0, 0.0), noiseTex);
}

fn wood_colorFromRowsFinished__lift1(p: vec3<f32>, rings: vec4<f32>, early: vec4<f32>, late: vec4<f32>, pore: vec4<f32>, knot: vec4<f32>, sap: vec4<f32>, streak: vec4<f32>, surface: vec4<f32>, age: vec4<f32>, bands: vec4<f32>, boundary: vec4<f32>, weeks: vec4<f32>, uptake: vec4<f32>, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, knotStyle: vec4<f32>, barkRadius: f32, normal: vec3<f32>, stain: mat2x4<f32>, topcoat: mat2x4<f32>, gsl_lift1: f32, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: f32, gsl_lift6: vec3<f32>, gsl_lift7: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let aged = clamp(look.y, 0.0, 1.0);
  let aging = (vec3<f32>(1.0, 1.0, 1.0) + (weeks.xyz - vec3<f32>(1.0, 1.0, 1.0)) * (1.0 - pow(1.0 - aged, 37.0))) * (vec3<f32>(1.0, 1.0, 1.0) + (age.xyz - vec3<f32>(1.0, 1.0, 1.0)) * aged);
  let stainLook = stain[0];
  let n = normal / max(length(normal), 0.000001);
  let endGrain = dot(n, axisDirection) / max(length(axisDirection), 0.000001);
  let local = domain_axisAt(p, axisOrigin, axisDirection, noiseTex);
  let blotch = pattern_mask(noise_gradientLattice(vec3<f32>(local.x / 6.0, local.y / 6.0, local.z / 40.0), noiseTex), 0.1, 0.25, noiseTex);
  let taken = stainLook.w * (1.0 + 1.5 * endGrain * endGrain) * (1.0 + 0.6 * uptake.w * blotch * (1.0 - endGrain * endGrain)) * gsl_lift1;
  let earlyTaken = taken * uptake.x;
  let coatFilm = topcoat[1];
  let wetting = coatFilm.z;
  let tint = gsl_lift2 * (vec3<f32>(1.0, 1.0, 1.0) + vec3<f32>(0.0, -0.1, -0.3) * coatFilm.w * aged);
  let stand = wood_woodStandIn(wood_finishedColor__lift1(early.xyz, aging, gsl_lift3, earlyTaken, wetting, tint, gsl_lift4, gsl_lift5, noiseTex), wood_finishedColor__lift1(late.xyz, aging, gsl_lift3, taken * uptake.y, wetting, tint, gsl_lift6, gsl_lift7, noiseTex), rings.y, look.z, noiseTex);
  var gsl_simpleValue = stand;
  if (gsl_simpleDetail > 0.0) {
    let stainKind = stain[1];
    let pigment = stainKind.x;
    let poreTaken = taken * select(uptake.x, uptake.z, pigment > 0.5);
    let knots = select(knotSpacing, surface.z, knotSpacing < 0.0);
    let heartRings = barkRadius / rings.x - sap.w + select(1000000.0, 0.0, barkRadius > 0.0);
    let sapAging = vec3<f32>(1.0, 1.0, 1.0) + (age.xyz - vec3<f32>(1.0, 1.0, 1.0)) * aged;
    let fresh = wood_solidWood(p, axisOrigin, axisDirection, rings.x, rings.y, rings.z, wood_finishedColor__lift1(early.xyz, aging, gsl_lift3, earlyTaken, wetting, tint, gsl_lift4, gsl_lift5, noiseTex), wood_finishedColor__lift1(late.xyz, aging, gsl_lift3, taken * uptake.y, wetting, tint, gsl_lift6, gsl_lift7, noiseTex), early.w, late.w, wood_finishedColor__lift1(pore.xyz, aging, gsl_lift3, poreTaken, wetting, tint, gsl_lift4, gsl_lift5, noiseTex), pore.w, knot.w, knots, knotStyle, wood_finishedColor__lift1(knot.xyz, aging, gsl_lift3, earlyTaken, wetting, tint, gsl_lift6, gsl_lift7, noiseTex), heartRings, wood_finishedColor__lift1(sap.xyz, sapAging, gsl_lift3, earlyTaken, wetting, tint, gsl_lift4, gsl_lift5, noiseTex), surface.w, streak.w, wood_finishedColor__lift1(streak.xyz, aging, gsl_lift3, earlyTaken, wetting, tint, gsl_lift4, gsl_lift5, noiseTex), rings.w, bands.x, bands.y, bands.z, bands.w, wood_finishedColor__lift1(boundary.xyz, aging, gsl_lift3, earlyTaken, wetting, tint, gsl_lift4, gsl_lift5, noiseTex), boundary.w, noiseTex);
    gsl_simpleValue = mix(gsl_simpleValue, select(fresh, wood_weatheredColor(p, axisOrigin, axisDirection, fresh, look.z, noiseTex), look.z > 0.0), gsl_simpleDetail);
  }
  let wood = gsl_simpleValue;
  return wood;
}

fn wood_speciesColor__lift1(p: vec3<f32>, number: f32, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, barkRadius: f32, normal: vec3<f32>, stain: mat2x4<f32>, topcoat: mat2x4<f32>, gsl_lift1: f32, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: f32, gsl_lift6: vec3<f32>, gsl_lift7: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return wood_colorFromRowsFinished__lift1(p, wood_speciesRings(number, noiseTex), wood_speciesEarlywood(number, noiseTex), wood_speciesLatewood(number, noiseTex), wood_speciesPoreRow(number, noiseTex), wood_speciesKnotRow(number, noiseTex), wood_speciesSapwood(number, noiseTex), wood_speciesStreakRow(number, noiseTex), wood_speciesSurfaceRow(number, noiseTex), wood_speciesAgeRow(number, noiseTex), wood_speciesBandRow(number, noiseTex), wood_speciesBoundaryRow(number, noiseTex), wood_speciesWeeksRow(number, noiseTex), wood_speciesStainRow(number, noiseTex), axisOrigin, axisDirection, look, knotSpacing, wood_speciesKnotStyle(number, noiseTex), barkRadius, normal, stain, topcoat, gsl_lift1, gsl_lift2, gsl_lift3, gsl_lift4, gsl_lift5, gsl_lift6, gsl_lift7, noiseTex);
}

fn wood_decayReach(grown: f32, heartRings: f32, amount: f32, noiseTex: texture_3d<f32>) -> f32 {
  let sap = pattern_mask(grown, heartRings, 0.5, noiseTex);
  let heart = clamp(2.0 * amount - 1.0, 0.0, 1.0);
  return max(sap * clamp(2.0 * amount, 0.0, 1.0), heart * pattern_mask(grown, heartRings * (1.0 - heart), 2.0, noiseTex));
}

fn wood_zoneLineAt(local: vec3<f32>, around: vec2<f32>, ringWise: f32, reach: f32, wander: f32, noiseTex: texture_3d<f32>) -> f32 {
  let jogged = (local + vec3<f32>(around.x, around.y, 0.0) * 1.5 * ringWise + vec3<f32>(-around.y, around.x, 0.0) * wander) / vec3<f32>(30.0, 30.0, 180.0);
  let bent = jogged + noise_gradientLatticeVector(jogged / 1.5 + vec3<f32>(41.0, 7.0, 23.0), noiseTex) * 0.3;
  let q = bent + noise_gradientLatticeVector(bent / 0.6 + vec3<f32>(3.0, 59.0, 17.0), noiseTex) * 0.15;
  let walls = noise_colonyWallsLattice(q, vec3<f32>(30.0, 30.0, 180.0), 0.5, 0.33, 1.0, noiseTex);
  let lives = pattern_mask(2.0 * reach - 1.0 - 1.5 * noise_gradientLattice(vec3<f32>(walls.y, walls.z, walls.w) * 1.5 + vec3<f32>(31.0, 7.0, 3.0), noiseTex), 0.0, 0.05, noiseTex);
  return pattern_coverageLine(walls.x, 0.15, noiseTex) * lives;
}

fn wood_ellipsoidDistance(q: vec3<f32>, r: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let k0 = length(q / r);
  let k1 = length(q / (r * r));
  return k0 * (k0 - 1.0) / max(k1, 0.000001);
}

fn wood_moldAt_gsl_anon(base: vec3<f32>, cellSize: vec3<f32>, heartRadius: f32, barkRadius: f32, share: f32, local: vec3<f32>, around: vec2<f32>, ringRadius: f32, radius: f32, total: f32, o: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let cell = base + o;
  let h = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(cell.x, cell.y, cell.z + 5003.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(cell.x, cell.y, cell.z + 5003.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let centre = (cell + 0.2 + 0.6 * h) * cellSize;
  let centreRadius = length(vec2<f32>(centre.x, centre.y));
  let outward = (centreRadius - heartRadius) / max(barkRadius - heartRadius, 1.0);
  let k = noise_rehash(h, noiseTex);
  let present = select(0.0, 1.0, outward > 0.0 && outward < 1.0 && k.z < share * (0.6 + 0.4 * outward));
  let delta = local - centre;
  let size = vec3<f32>(25.0 + 25.0 * k.x, 15.0 + 20.0 * k.y, 40.0 + 40.0 * h.z) * (0.6 + 0.4 * share);
  let e = vec3<f32>((around.x * delta.y - around.y * delta.x) / size.x, (ringRadius - centreRadius * ringRadius / max(radius, 0.001)) / size.y, delta.z / size.z);
  return total + present * exp(-wood_ellipsoidDistance(e * size, size, noiseTex) / 5.0);
}

fn wood_moldAt(local: vec3<f32>, ringRadius: f32, heartRadius: f32, barkRadius: f32, ringWise: f32, amount: f32, fine: f32, noiseTex: texture_3d<f32>) -> f32 {
  let base = floor(local / vec3<f32>(80.0, 80.0, 160.0) - vec3<f32>(0.0, 0.0, 0.5));
  let cellSize = vec3<f32>(80.0, 80.0, 160.0);
  let share = clamp(2.0 * amount, 0.0, 1.0);
  let radius = length(local.xy);
  let around = local.xy / max(radius, 0.001);
  var gsl_fold = 0.0;
  for (var gsl_i = 0; gsl_i < 18; gsl_i = gsl_i + 1) {
    gsl_fold = wood_moldAt_gsl_anon(base, cellSize, heartRadius, barkRadius, share, local, around, ringRadius, radius, gsl_fold, gsl_foldK_2[gsl_i], noiseTex);
  }
  let pockets = gsl_fold;
  let field = -5.0 * log(max(pockets, 0.00000000000000000001)) + 2.0 * ringWise + 5.0 * noise_gradientLattice(vec3<f32>(local.x / 15.0 + 17.0, local.y / 15.0 + 43.0, local.z / 50.0), noiseTex) + 2.5 * fine;
  return pattern_mask(ringRadius, heartRadius, 1.0, noiseTex) * (1.0 - pattern_mask(field, 0.0, 6.0, noiseTex));
}

fn wood_spaltAt(local: vec3<f32>, grown: f32, heartRings: f32, sapRings: f32, ringWidth: f32, amount: f32, fine: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  let reach = wood_decayReach(grown, heartRings, amount, noiseTex);
  let q = vec3<f32>(local.x / 20.0, local.y / 20.0, local.z / 120.0);
  let colony = 2.0 * reach - 1.0 - 1.5 * noise_gradientLattice(q + vec3<f32>(31.0, 7.0, 3.0), noiseTex);
  let softColony = pattern_mask(colony, 0.0, 0.4, noiseTex);
  let radius = length(local.xy);
  let around = local.xy / max(radius, 0.001);
  let pigmentAt = vec3<f32>(around.x * 2.5 + local.z / 150.0 + 5.0, around.y * 2.5 + 97.0, radius / 100.0);
  let ragged = noise_gradientLatticeVector(pigmentAt * 2.5 + vec3<f32>(61.0, 13.0, 37.0), noiseTex);
  let ringWise = noise_gradientLattice(vec3<f32>(grown / 1.5, around.x * 2.0 + 11.0, around.y * 2.0 + local.z / 300.0), noiseTex);
  let bleach = softColony * pattern_mask(noise_gradientLattice(vec3<f32>(around.x * 4.0 + local.z / 200.0 + 71.0, around.y * 4.0 + 13.0, radius / 60.0), noiseTex) + 0.5 * ragged.y + 0.25 * ringWise, 0.05, 0.25, noiseTex);
  let walls = wood_zoneLineAt(local, around, ringWise, reach, fine, noiseTex);
  let mold = wood_moldAt(local, grown * ringWidth, heartRings * ringWidth, (heartRings + sapRings) * ringWidth, ringWise, amount, fine, noiseTex);
  let pigmentNoise = noise_gradientLattice(pigmentAt, noiseTex) + 0.5 * ragged.x + 0.25 * ringWise;
  let pigment = softColony * (pattern_mask(pigmentNoise, 0.25, 0.15, noiseTex) - pattern_mask(-pigmentNoise, 0.25, 0.15, noiseTex));
  return vec4<f32>(bleach, walls, mold, pigment);
}

fn wood_wormAt_gsl_anon(turn: f32, local: vec3<f32>, cells: f32, pinShare: f32, grubShare: f32, radius: f32, pinRadius: f32, grubRadius: f32, grubElongation: f32, barkRadius: f32, pinReach: f32, pinSapwoodOnly: f32, heartRadius: f32, grubHeartwood: f32, early: f32, heart: f32, best: vec4<f32>, o: vec2<f32>, noiseTex: texture_3d<f32>) -> vec4<f32> {
  let column = floor(turn) + o.x;
  let wrapped = gsl_floored(column, cells);
  let level = floor(local.z / 100.0) + o.y;
  let h = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(wrapped, level, wrapped - level + 4099.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(wrapped, level, wrapped - level + 4099.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let pin = select(0.0, 1.0, h.z < pinShare);
  let grub = select(0.0, 1.0, h.z >= pinShare && h.z < pinShare + grubShare);
  let across = radius * sin((turn - column - 0.2 - 0.6 * h.x) * 6.2831855 / cells);
  let along = local.z - (level + 0.2 + 0.6 * h.y) * 100.0;
  let g = noise_rehash(h, noiseTex);
  let tilt = select(2.0 * g.z - 1.0, 0.0, pin > 0.5);
  let grubInner = select(heartRadius + 0.5 * (barkRadius - heartRadius) * g.y, max(heartRadius - 25.0 * early * g.y, 0.0) * (1.0 - heart * (0.4 + 0.6 * g.y)), grubHeartwood > 0.5);
  let pinInner = barkRadius - pinReach * (0.42 + 0.58 * g.y);
  let sapwoodPinInner = select(pinInner, max(pinInner, heartRadius), pinSapwoodOnly > 0.5);
  let inner = select(grubInner, sapwoodPinInner, pin > 0.5);
  let elongation = select(grubElongation, 1.0, pin > 0.5);
  let radialOutward = max(inner - radius, 0.0) + max(radius - barkRadius, 0.0);
  let size = max(select(grubRadius * (0.67 + 0.66 * g.x), pinRadius * (0.8 + 0.4 * g.x), pin > 0.5), 0.05);
  let radialU = length(vec3<f32>(across, (along - tilt * (radius - inner)) / elongation, radialOutward)) / size;
  let galleryU = length(vec3<f32>(across, radius - inner, max(abs(along) - 15.0 - 30.0 * g.z, 0.0) / elongation)) / size;
  let alongGrain = select(0.0, 1.0, pin < 0.5 && grubHeartwood < 0.5);
  let u = select(radialU, galleryU, alongGrain > 0.5);
  let hole = (pin + grub) * (1.0 - pattern_mask(u, 1.0, 0.1, noiseTex)) * pattern_fadeDetail(2.0 * size, noiseTex);
  let cover = hole * (1.0 - alongGrain);
  let depth = select(1.5, 0.3, alongGrain > 0.5) * size / 3.1622777;
  let height = -(pin + grub) * depth * max(1.0 - u * u, 0.0) * pattern_fadeDetail(2.0 * size, noiseTex);
  let tunnelHalf = max(0.5 * (barkRadius - inner), 1.0);
  let streakLength = 60.0 + 240.0 * g.z;
  let tunnel = wood_ellipsoidDistance(vec3<f32>(across, radius - inner - tunnelHalf, along), vec3<f32>(size + 1.0 + 1.5 * h.x, tunnelHalf, 0.5 * streakLength), noiseTex);
  let brood = wood_ellipsoidDistance(vec3<f32>(across, radius - inner - 2.0, along), vec3<f32>(size + 1.5 + 2.0 * h.x, 5.0, 0.4 * streakLength), noiseTex);
  let stain = select(1000.0, builtin_unionExponential(vec2<f32>(tunnel, brood), 1.0, noiseTex), pin > 0.5);
  let frass = hole * alongGrain;
  return vec4<f32>(max(best.x, cover), min(best.y, height), builtin_unionExponential(vec2<f32>(best.z, stain), 1.5, noiseTex), max(best.w, frass));
}

fn wood_wormAt(local: vec3<f32>, barkRadius: f32, heartRadius: f32, amount: f32, pins: vec4<f32>, grubs: vec4<f32>, fine: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  let turn = (atan2(local.y, local.x) + 3.1415927) / 6.2831855 * 60.0;
  let cells = 60.0;
  let early = clamp(2.0 * amount, 0.0, 1.0);
  let pinShare = pins.y * early;
  let grubShare = grubs.y * early;
  let radius = length(local.xy);
  let pinRadius = pins.x;
  let grubRadius = grubs.x;
  let grubElongation = max(grubs.w, 1.0);
  let pinReach = pins.z;
  let pinSapwoodOnly = pins.w;
  let grubHeartwood = grubs.z;
  let heart = clamp(2.0 * amount - 1.0, 0.0, 1.0);
  var gsl_fold = vec4<f32>(0.0, 0.0, 1000.0, 0.0);
  for (var gsl_i = 0; gsl_i < 15; gsl_i = gsl_i + 1) {
    gsl_fold = wood_wormAt_gsl_anon(turn, local, cells, pinShare, grubShare, radius, pinRadius, grubRadius, grubElongation, barkRadius, pinReach, pinSapwoodOnly, heartRadius, grubHeartwood, early, heart, gsl_fold, gsl_foldK_3[gsl_i], noiseTex);
  }
  let found = gsl_fold;
  let ragged = found.z + 1.5 * fine;
  return vec4<f32>(found.x, found.y, 1.0 - pattern_mask(ragged, 0.0, 2.5, noiseTex), found.w);
}

fn wood_speciesDecay(p: vec3<f32>, number: f32, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, knotSpacing: f32, barkRadius: f32, spalting: f32, wormholes: f32, insects: mat3x4<f32>, noiseTex: texture_3d<f32>) -> mat2x4<f32> {
  let local = domain_axisAt(p, axisOrigin, axisDirection, noiseTex);
  let rings = wood_speciesRings(number, noiseTex);
  let surface = wood_speciesSurfaceRow(number, noiseTex);
  let knots = select(knotSpacing, surface.z, knotSpacing < 0.0);
  let grown = select(wood_stemGrowthAt(p, axisOrigin, axisDirection, rings.x, noiseTex), wood_knottedGrowthAt(p, axisOrigin, axisDirection, rings.x, knots, wood_speciesKnotStyle(number, noiseTex), noiseTex), knots > 0.0).x;
  let sap = wood_speciesSapwood(number, noiseTex);
  let heartRings = barkRadius / rings.x - sap.w + select(1000000.0, 0.0, barkRadius > 0.0);
  let fine = noise_gradientLattice(vec3<f32>(local.x / 6.0 + 41.0, local.y / 6.0 + 3.0, local.z / 30.0), noiseTex);
  let spalt = wood_spaltAt(local, grown, heartRings, sap.w, rings.x, spalting, fine, noiseTex);
  let wood = select(1.0, 0.0, barkRadius > 0.0 && length(local.xy) > barkRadius);
  let worm = wood_wormAt(local, barkRadius, barkRadius - sap.w * rings.x, wormholes, insects[0], insects[2], fine, noiseTex);
  return mat2x4<f32>(vec4<f32>(spalt.x, spalt.y, spalt.z, spalt.w) * wood, vec4<f32>(worm.x, worm.y, worm.z, worm.w) * wood);
}

fn wood_decayTones__lift1(number: f32, axisDirection: vec3<f32>, look: vec3<f32>, normal: vec3<f32>, stain: mat2x4<f32>, topcoat: mat2x4<f32>, fungi: array<vec4<f32>, 5>, insects: mat3x4<f32>, gsl_lift1: f32, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let bleaching = fungi[1];
  let age = wood_speciesAgeRow(number, noiseTex);
  let aged = clamp(look.y, 0.0, 1.0);
  let aging = vec3<f32>(1.0, 1.0, 1.0) + (age.xyz - vec3<f32>(1.0, 1.0, 1.0)) * aged;
  let stainLook = stain[0];
  let n = normal / max(length(normal), 0.000001);
  let endGrain = dot(n, axisDirection) / max(length(axisDirection), 0.000001);
  let uptake = wood_speciesStainRow(number, noiseTex);
  let taken = stainLook.w * (1.0 + 1.5 * endGrain * endGrain) * gsl_lift1 * uptake.x;
  let coatFilm = topcoat[1];
  let tint = gsl_lift2 * (vec3<f32>(1.0, 1.0, 1.0) + vec3<f32>(0.0, -0.1, -0.3) * coatFilm.w * aged);
  let bleached = wood_finishedColor__lift1(bleaching.xyz, aging, gsl_lift3, taken, coatFilm.z, tint, gsl_lift4, gsl_lift5, noiseTex);
  let lines = fungi[0];
  let line = wood_finishedColor__lift1(lines.xyz, aging, gsl_lift3, taken, coatFilm.z, tint, gsl_lift4, gsl_lift5, noiseTex);
  let molding = fungi[4];
  let mold = wood_finishedColor__lift1(molding.xyz, aging, gsl_lift3, taken, coatFilm.z, tint, gsl_lift4, gsl_lift5, noiseTex);
  let streaking = insects[1];
  let streak = wood_finishedColor__lift1(streaking.xyz, aging, gsl_lift3, taken, coatFilm.z, tint, gsl_lift4, gsl_lift5, noiseTex);
  return mat4x4<f32>(vec4<f32>(bleached.x, bleached.y, bleached.z, bleaching.w), vec4<f32>(line.x, line.y, line.z, lines.w), vec4<f32>(mold.x, mold.y, mold.z, molding.w), vec4<f32>(streak.x, streak.y, streak.z, streaking.w));
}

fn wood_decayedColor(sound: vec3<f32>, spalt: vec4<f32>, worm: vec4<f32>, tones: mat4x4<f32>, fungi: array<vec4<f32>, 5>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let lab = color_rgb2oklab(sound, noiseTex);
  let bleachedTone = tones[0];
  let bleachedLab = lab + (color_rgb2oklab(bleachedTone.xyz, noiseTex) - lab) * 0.8 * bleachedTone.w * spalt.x;
  let bleachedRgb = color_oklab2rgb(bleachedLab, noiseTex);
  let firstPigment = fungi[2];
  let firstLab = bleachedLab + (color_rgb2oklab(bleachedRgb * firstPigment.xyz, noiseTex) - bleachedLab) * 0.45 * firstPigment.w * max(spalt.w, 0.0);
  let secondPigment = fungi[3];
  let dyedLab = firstLab + (color_rgb2oklab(bleachedRgb * secondPigment.xyz, noiseTex) - firstLab) * 0.45 * secondPigment.w * max(-spalt.w, 0.0);
  let moldTone = tones[2];
  let moldLab = dyedLab + (color_rgb2oklab(moldTone.xyz, noiseTex) - dyedLab) * 0.4 * moldTone.w * spalt.z;
  let streakTone = tones[3];
  let streakLab = moldLab + (color_rgb2oklab(streakTone.xyz, noiseTex) - moldLab) * 0.3 * streakTone.w * worm.z;
  let lineTone = tones[1];
  let linedLab = streakLab + (color_rgb2oklab(lineTone.xyz, noiseTex) - streakLab) * 0.9 * lineTone.w * spalt.y;
  let frassLab = linedLab + (vec3<f32>(0.8561406, 0.0024789847, 0.04013172) - linedLab) * 0.7 * worm.w;
  let holedLab = frassLab + (vec3<f32>(0.14792441, 0.0025707083, 0.0067731356) - frassLab) * 0.9 * worm.x;
  return color_oklab2rgb(holedLab, noiseTex);
}

fn wood_finishedStandColor__lift1(number: f32, axisDirection: vec3<f32>, look: vec3<f32>, normal: vec3<f32>, stain: mat2x4<f32>, topcoat: mat2x4<f32>, gsl_lift1: f32, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: f32, gsl_lift6: vec3<f32>, gsl_lift7: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let early = wood_speciesEarlywood(number, noiseTex);
  let weeks = wood_speciesWeeksRow(number, noiseTex);
  let aged = clamp(look.y, 0.0, 1.0);
  let age = wood_speciesAgeRow(number, noiseTex);
  let aging = (vec3<f32>(1.0, 1.0, 1.0) + (weeks.xyz - vec3<f32>(1.0, 1.0, 1.0)) * (1.0 - pow(1.0 - aged, 37.0))) * (vec3<f32>(1.0, 1.0, 1.0) + (age.xyz - vec3<f32>(1.0, 1.0, 1.0)) * aged);
  let stainLook = stain[0];
  let n = normal / max(length(normal), 0.000001);
  let endGrain = dot(n, axisDirection) / max(length(axisDirection), 0.000001);
  let taken = stainLook.w * (1.0 + 1.5 * endGrain * endGrain) * gsl_lift1;
  let uptake = wood_speciesStainRow(number, noiseTex);
  let coatFilm = topcoat[1];
  let tint = gsl_lift2 * (vec3<f32>(1.0, 1.0, 1.0) + vec3<f32>(0.0, -0.1, -0.3) * coatFilm.w * aged);
  let late = wood_speciesLatewood(number, noiseTex);
  let rings = wood_speciesRings(number, noiseTex);
  return wood_woodStandIn(wood_finishedColor__lift1(early.xyz, aging, gsl_lift3, taken * uptake.x, coatFilm.z, tint, gsl_lift4, gsl_lift5, noiseTex), wood_finishedColor__lift1(late.xyz, aging, gsl_lift3, taken * uptake.y, coatFilm.z, tint, gsl_lift6, gsl_lift7, noiseTex), rings.y, 0.0, noiseTex);
}

fn wood_spaltStand(amount: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return vec4<f32>(0.39, 0.016, 0.06, 0.21) * clamp(2.0 * amount, 0.0, 1.0);
}

fn wood_decayedStandColor(stand: vec3<f32>, spalting: f32, wormholes: f32, insects: mat3x4<f32>, tones: mat4x4<f32>, fungi: array<vec4<f32>, 5>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let second = wood_decayedColor(stand, vec4<f32>(0.0, 0.0, 0.0, -0.14 * clamp(2.0 * spalting, 0.0, 1.0)), vec4<f32>(0.0, 0.0, 0.0, 0.0), tones, fungi, noiseTex);
  let pins = insects[0];
  let streak = 0.19 * pins.y * clamp(2.0 * wormholes, 0.0, 1.0);
  return wood_decayedColor(second, wood_spaltStand(spalting, noiseTex), vec4<f32>(0.0, 0.0, streak, 0.0), tones, fungi, noiseTex);
}

fn wood_weatheredStandIn(c: vec3<f32>, weather: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let lab = color_rgb2oklab(c, noiseTex);
  return color_oklab2rgb(lab + (vec3<f32>(0.6675783, 0.0015017033, 0.01586319) - lab) * 0.375 * max(weather, 0.0), noiseTex);
}

fn wood_speciesColor__lift2(p: vec3<f32>, number: f32, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, barkRadius: f32, normal: vec3<f32>, stain: mat2x4<f32>, topcoat: mat2x4<f32>, spalting: f32, wormholes: f32, fungi: array<vec4<f32>, 5>, insects: mat3x4<f32>, gsl_lift1: f32, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: f32, gsl_lift6: vec3<f32>, gsl_lift7: f32, gsl_lift8: f32, gsl_lift9: vec3<f32>, gsl_lift10: vec3<f32>, gsl_lift11: vec3<f32>, gsl_lift12: f32, gsl_lift13: f32, gsl_lift14: vec3<f32>, gsl_lift15: vec3<f32>, gsl_lift16: vec3<f32>, gsl_lift17: f32, gsl_lift18: vec3<f32>, gsl_lift19: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let tones = wood_decayTones__lift1(number, axisDirection, look, normal, stain, topcoat, fungi, insects, gsl_lift8, gsl_lift9, gsl_lift10, gsl_lift11, gsl_lift12, noiseTex);
  var gsl_simpleValue = wood_weatheredStandIn(wood_decayedStandColor(wood_finishedStandColor__lift1(number, axisDirection, look, normal, stain, topcoat, gsl_lift13, gsl_lift14, gsl_lift15, gsl_lift16, gsl_lift17, gsl_lift18, gsl_lift19, noiseTex), spalting, wormholes, insects, tones, fungi, noiseTex), look.z, noiseTex);
  if (gsl_simpleDetail > 0.0) {
    let sound = wood_speciesColor__lift1(p, number, axisOrigin, axisDirection, vec3<f32>(look.x, look.y, 0.0), knotSpacing, barkRadius, normal, stain, topcoat, gsl_lift1, gsl_lift2, gsl_lift3, gsl_lift4, gsl_lift5, gsl_lift6, gsl_lift7, noiseTex);
    let decay = wood_speciesDecay(p, number, axisOrigin, axisDirection, knotSpacing, barkRadius, spalting, wormholes, insects, noiseTex);
    let spalt = decay[0];
    let worm = decay[1];
    let decayed = wood_decayedColor(sound, spalt, worm, tones, fungi, noiseTex);
    gsl_simpleValue = mix(gsl_simpleValue, select(decayed, wood_weatheredColor(p, axisOrigin, axisDirection, decayed, look.z, noiseTex), look.z > 0.0), gsl_simpleDetail);
  }
  let wood = gsl_simpleValue;
  return wood;
}

fn wood_poreSurfaceAt(local: vec3<f32>, progress: f32, ringWidth: f32, poreSize: f32, ringPorosity: f32, poreZone: f32, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let poreHere = wood_poreDistanceAt(local, progress, poreSize, ringPorosity, wood_poreZoneShare(poreZone, ringWidth, noiseTex), noiseTex);
  let u = min(poreHere.x / 0.28, 1.0);
  let fade = pattern_fadeDetail(poreSize * 0.56 * poreHere.y, noiseTex);
  return vec2<f32>(-0.28 * poreSize * poreHere.y * (1.0 - u * u) * fade, (1.0 - pattern_mask(poreHere.x, 0.28, 0.06, noiseTex)) * fade);
}

fn wood_crackPoints(local: vec3<f32>, depth: f32, noiseTex: texture_3d<f32>) -> mat2x4<f32> {
  let block = 3.0 + 3.0 * depth;
  return mat2x4<f32>(vec4<f32>(local.x / (3.0 * block), local.y / (3.0 * block), local.z / (0.6 * block), 0.0), vec4<f32>(local.x / (0.6 * block) + 17.0, local.y / (0.6 * block) + 5.0, local.z / (3.0 * block), 0.0));
}

fn wood_sandingPoint__lift1(local: vec3<f32>, gsl_lift1: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(local.x, local.y, local.z / 40.0) / gsl_lift1;
}

fn wood_fibrePoint(local: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(local.x / 0.15, local.y / 0.15, local.z / 2.0);
}

fn wood_sandedHeight__lift1(scratches: f32, gsl_lift1: f32, noiseTex: texture_3d<f32>) -> f32 {
  let groove = max(1.0 - abs(scratches) / 0.15, 0.0);
  return -0.12 * gsl_lift1 * groove * groove * pattern_fadeDetail(gsl_lift1, noiseTex);
}

fn wood_sawnHeight__lift1(s: f32, noisiness: f32, wander: f32, washboard: f32, fibres: f32, gsl_lift1: f32, gsl_lift2: f32, noiseTex: texture_3d<f32>) -> f32 {
  let depth = 0.18 + 0.62 * noisiness;
  let q = s / gsl_lift1 + 2.0 * noisiness * wander;
  let k = floor(q);
  let uneven = 1.0 + (fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(k, k + 29.0, 2.0 * k + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(k, k + 29.0, 2.0 * k + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb).x - 0.5) * (0.4 + 1.2 * noisiness);
  let t = q - k;
  let marks = depth * uneven * (abs(2.0 * t - 1.0) - 1.0) * pattern_fadeDetail(gsl_lift1, noiseTex);
  let flutter = (0.1 + 0.4 * noisiness) * washboard;
  let fuzz = (0.02 + 0.08 * noisiness) * fibres * (1.0 - pattern_mask(gsl_pw, 0.05625, 0.01875, noiseTex));
  return (marks + flutter + fuzz) / gsl_lift2;
}

fn wood_tableSawnHeight(sArbor: f32, bArbor: f32, jitter: f32, feedRate: f32, noiseTex: texture_3d<f32>) -> f32 {
  let turn = (sArbor + sqrt(max(16129.0 - bArbor * bArbor, 0.0))) / 1.2 + 0.3 * feedRate;
  return 0.5 * jitter * cos(6.2831855 * turn) * (1.0 - pattern_mask(gsl_pw, 0.45, 0.15, noiseTex));
}

fn wood_planedHeight(s: f32, scallop: f32, vibration: f32, noiseTex: texture_3d<f32>) -> f32 {
  let depth = scallop * scallop / 304.0;
  let q = s / max(scallop, 0.05);
  let k = floor(q);
  let uneven = 1.0 + (fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(k, k + 41.0, 2.0 * k + 11.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(k, k + 41.0, 2.0 * k + 11.0)) / 64.0)) & vec3<i32>(63), 0).rgb).x - 0.5) * 0.6;
  let t = q - k;
  let wave = 0.012 * vibration;
  return depth * uneven * (4.0 * (t - 0.5) * (t - 0.5) - 1.0) * pattern_fadeDetail(max(scallop, 0.05), noiseTex) + wave;
}

fn wood_wornProfile(progress: f32, noiseTex: texture_3d<f32>) -> f32 {
  return min(progress / 0.88, (1.0 - progress) / 0.12);
}

fn wood_torchedHeight__lift1(progress: f32, ringWidth: f32, depth: f32, acrossCrack: f32, alongCrack: f32, gsl_lift1: f32, noiseTex: texture_3d<f32>) -> f32 {
  let wear = 0.3 * min(depth, 2.0);
  let slope = wear / (0.12 * ringWidth);
  let block = 3.0 + 3.0 * depth;
  let cracks = (1.0 - pattern_mask(min(abs(acrossCrack), abs(alongCrack)), 0.05, 0.025, noiseTex)) * gsl_lift1 * pattern_fadeDetail(0.1 * block, noiseTex);
  return wear / sqrt(1.0 + slope * slope) * (wood_wornProfile(progress, noiseTex) - 0.5) - 0.4 * depth * cracks;
}

fn wood_prepHeight__lift1(p: vec3<f32>, prep: mat3x4<f32>, normal: vec3<f32>, local: vec3<f32>, progress: f32, ringWidth: f32, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: f32, gsl_lift4: f32, gsl_lift5: f32, gsl_lift6: f32, gsl_lift7: f32, gsl_lift8: f32, gsl_lift9: f32, gsl_lift10: f32, gsl_lift11: f32, gsl_lift12: f32, gsl_lift13: f32, noiseTex: texture_3d<f32>) -> f32 {
  let head = prep[0];
  let size = head.y;
  let cracks = wood_crackPoints(local, size, noiseTex);
  let crackAcross = cracks[0];
  let kind = head.x;
  let firstAt = select(select(select(select(crackAcross.xyz, p / 12.0 + 29.0, kind < 4.5), p / 40.0, kind < 3.5), wood_fibrePoint(local, noiseTex), kind < 2.5), wood_sandingPoint__lift1(local, gsl_lift4, noiseTex), kind < 1.5);
  let first = noise_gradientLattice(firstAt, noiseTex);
  let sanding = select(0.0, wood_sandedHeight__lift1(first, gsl_lift5, noiseTex) * gsl_lift6, kind < 1.5);
  let s = dot(p, gsl_lift1);
  let amount = head.z;
  let crackAlong = cracks[1];
  let secondAt = select(crackAlong.xyz, p / 30.0, kind < 4.5);
  let second = noise_gradientLattice(secondAt, noiseTex);
  let third = noise_gradientLattice(p / 40.0 + 13.0, noiseTex);
  let sawing = select(0.0, select(0.0, wood_sawnHeight__lift1(s, amount, second, third, first, gsl_lift7, gsl_lift8, noiseTex) * gsl_lift9, kind < 2.5), kind > 1.5);
  let blade = prep[2];
  let aboveCentre = blade.w + dot(p, gsl_lift2);
  let ripping = select(0.0, select(0.0, wood_tableSawnHeight(s, aboveCentre, amount, first, noiseTex) * gsl_lift10, kind < 3.5), kind > 2.5);
  let planing = select(0.0, select(0.0, wood_planedHeight(s, size, first, noiseTex) * gsl_lift11, kind < 4.5), kind > 3.5);
  let feed = prep[1];
  let n = normal / max(length(normal), 0.000001);
  let inSurface = pattern_mask(length(feed.xyz - n * dot(feed.xyz, n)) / gsl_lift3, 0.5, 0.2, noiseTex);
  let burning = select(0.0, wood_torchedHeight__lift1(progress, ringWidth, size, first, second, gsl_lift12, noiseTex) * gsl_lift13, kind > 4.5);
  return sanding + (sawing + ripping + planing) * inSurface + burning;
}

fn wood_weatheredSurfaceAt(local: vec3<f32>, progress: f32, ringWidth: f32, relief: f32, rough: f32, amount: f32, poreHeight: f32, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let wear = relief * amount;
  let slope = wear / (0.12 * ringWidth);
  let checks = wood_woodChecks(local, noiseTex) * amount;
  return vec2<f32>(rough + (0.9 - rough) * amount, wear / sqrt(1.0 + slope * slope) * (wood_wornProfile(progress, noiseTex) - 0.5) - 1.2 * checks + poreHeight);
}

fn wood_hiddenShare(size: f32, standIn: f32, noiseTex: texture_3d<f32>) -> f32 {
  return material_hiddenShare(pattern_fadeDetail(size, noiseTex), standIn, noiseTex);
}

fn wood_prepSlopes__lift1(prep: mat3x4<f32>, normal: vec3<f32>, grainIn: f32, ringWidth: f32, standIn: f32, gsl_lift1: f32, gsl_lift2: f32, gsl_lift3: f32, gsl_lift4: f32, gsl_lift5: f32, gsl_lift6: f32, gsl_lift7: f32, gsl_lift8: f32, gsl_lift9: f32, gsl_lift10: f32, gsl_lift11: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let head = prep[0];
  let size = head.y;
  let feed = prep[1];
  let n = normal / max(length(normal), 0.000001);
  let inSurface = pattern_mask(length(feed.xyz - n * dot(feed.xyz, n)) / gsl_lift1, 0.5, 0.2, noiseTex);
  let planeKeeps = gsl_lift9 * inSurface;
  let planing = 0.000119 * size * size * planeKeeps * planeKeeps * wood_hiddenShare(max(size, 0.05), standIn, noiseTex);
  let kind = head.x;
  let amount = head.z;
  let ripKeeps = gsl_lift8 * inSurface;
  let ripping = 6.85 * amount * amount * ripKeeps * ripKeeps * wood_hiddenShare(1.2, standIn, noiseTex);
  let spread = 0.4 + 1.2 * amount;
  let sawKeeps = gsl_lift4 * inSurface;
  let sawScale = sawKeeps * sawKeeps / gsl_lift5;
  let marks = 8.0 * gsl_lift6 * gsl_lift6 * (1.0 + spread * spread / 12.0) * sawScale * wood_hiddenShare(gsl_lift7, standIn, noiseTex);
  let alongFeed = select(select(select(select(0.0, planing, kind < 4.5), ripping, kind < 3.5), marks, kind < 2.5), 0.0, kind < 1.5);
  let wear = 0.3 * min(size, 2.0);
  let wearSlope = wear / (0.12 * ringWidth);
  let ringWear = 9.47 * wear * wear / (1.0 + wearSlope * wearSlope) / (ringWidth * ringWidth) * gsl_lift10 * gsl_lift10 * wood_hiddenShare(ringWidth, standIn, noiseTex);
  let fuzz = 22.2 * (0.02 + 0.08 * amount) * (0.02 + 0.08 * amount) * sawScale * wood_hiddenShare(0.15, standIn, noiseTex);
  let sanding = gsl_lift2 * gsl_lift2 * wood_hiddenShare(gsl_lift3, standIn, noiseTex);
  let acrossGrain = select(select(select(0.0, grainIn * ringWear, kind > 4.5), fuzz, kind < 2.5), 0.106 * grainIn * sanding, kind < 1.5);
  let block = 3.0 + 3.0 * size;
  let cracking = 118.0 * gsl_lift11 * gsl_lift11 * gsl_lift10 * gsl_lift10 * wood_hiddenShare(0.1 * block, standIn, noiseTex);
  let everyWay = select(select(0.0, (1.0 - grainIn) * ringWear + cracking, kind > 4.5), 0.101 * (1.0 - grainIn) * sanding, kind < 1.5);
  return vec3<f32>(alongFeed, acrossGrain, everyWay);
}

fn wood_poreSlopes__spec1(poreSize: f32, sizeShare: vec2<f32>, grainIn: f32, build: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let y = sizeShare.x;
  let cover = sizeShare.y * y * y;
  let keeps = material_filmKeeps(max(poreSize, 0.01), build, noiseTex);
  let hidden = select(0.0, cover * keeps * keeps * wood_hiddenShare(max(poreSize, 0.25) * 0.56 * y, 0.0, noiseTex), poreSize >= 0.25);
  return vec3<f32>(0.0, 0.38 * grainIn * hidden, 0.33 * (1.0 - grainIn) * hidden);
}

fn wood_poreSlopes__spec2(poreSize: f32, sizeShare: vec2<f32>, grainIn: f32, build: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let keeps = material_filmKeeps(max(poreSize, 0.01), build, noiseTex);
  let y = sizeShare.x;
  let hidden = select(0.0, 0.25 * keeps * keeps * wood_hiddenShare(max(poreSize, 0.25) * 0.56 * y, 1.0, noiseTex), poreSize >= 0.25);
  return vec3<f32>(0.0, 0.38 * grainIn * hidden, 0.33 * (1.0 - grainIn) * hidden);
}

fn wood_woodFinish(rough: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return material_make(rough, 0.0, 1.5, noiseTex);
}

fn wood_hiddenSlopeFinish(rough: f32, normal: vec3<f32>, grain: vec3<f32>, feed: vec3<f32>, slopes: vec3<f32>, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let base = rough * rough * rough * rough + slopes.z;
  let n = normal / max(length(normal), 0.000001);
  let feedIn = feed - n * dot(feed, n);
  let inPlane = grain - n * dot(grain, n);
  let inLength = length(inPlane);
  let u = select(normalize(cross(n, vec3<f32>(0.577, 0.577, 0.577)) + vec3<f32>(0.000001, 0.0, 0.0)), inPlane / max(inLength, 0.000001), inLength > 0.000001);
  let feedLength = max(length(feedIn), 0.000001);
  let fu = dot(feedIn, u) / feedLength;
  let tuu = base + slopes.x * fu * fu;
  let c = cross(n, u);
  let fc = dot(feedIn, c) / feedLength;
  let tcc = base + slopes.y + slopes.x * fc * fc;
  let mid = 0.5 * (tuu + tcc);
  let tuc = slopes.x * fu * fc;
  let half = sqrt(0.25 * (tuu - tcc) * (tuu - tcc) + tuc * tuc);
  let narrow = sqrt(max(mid - half, 0.000000000001));
  let wide = sqrt(mid + half);
  let angle = 0.5 * atan2(2.0 * tuc, tuu - tcc + 0.000000000001);
  let au = -sin(angle);
  let ac = cos(angle);
  let flip = select(select(select(1.0, -1.0, ac < 0.0), -1.0, au < -0.000001), 1.0, au > 0.000001);
  let stretch = (1.0 - clamp(narrow / wide, 0.1, 1.0)) / 0.9;
  return material_withLay(wood_woodFinish(sqrt(sqrt(narrow * wide)), noiseTex), (u * au + c * ac) * flip * min(stretch * 1000.0, 1.0), stretch, noiseTex);
}

fn wood_speciesMaterial__lift1(p: vec3<f32>, number: f32, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, normal: vec3<f32>, prep: mat3x4<f32>, topcoat: mat2x4<f32>, gsl_lift1: f32, gsl_lift2: f32, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: f32, gsl_lift6: f32, gsl_lift7: f32, gsl_lift8: f32, gsl_lift9: f32, gsl_lift10: f32, gsl_lift11: f32, gsl_lift12: f32, gsl_lift13: f32, gsl_lift14: f32, gsl_lift15: f32, gsl_lift16: f32, gsl_lift17: f32, gsl_lift18: f32, gsl_lift19: f32, gsl_lift20: f32, gsl_lift21: f32, gsl_lift22: f32, gsl_lift23: f32, gsl_lift24: f32, gsl_lift25: f32, gsl_lift26: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let grainDir = normalize(axisDirection);
  let feed = prep[1];
  let unit = normal / max(length(normal), 0.000001);
  let grainIn = 1.0 - dot(grainDir, unit) * dot(grainDir, unit);
  let rings = wood_speciesRings(number, noiseTex);
  let early = wood_speciesEarlywood(number, noiseTex);
  let poreSize = early.w;
  let coatFilm = topcoat[1];
  let build = coatFilm.y;
  let stand = wood_hiddenSlopeFinish(gsl_lift1, normal, grainDir, feed.xyz, wood_prepSlopes__lift1(prep, normal, grainIn, rings.x, 1.0, gsl_lift16, gsl_lift17, gsl_lift18, gsl_lift19, gsl_lift20, gsl_lift21, gsl_lift22, gsl_lift23, gsl_lift24, gsl_lift25, gsl_lift26, noiseTex) + wood_poreSlopes__spec2(poreSize, vec2<f32>(1.0, 1.0), grainIn, build, noiseTex), noiseTex);
  let local = domain_axisAt(p, axisOrigin, axisDirection, noiseTex);
  let surface = wood_speciesSurfaceRow(number, noiseTex);
  let knots = select(knotSpacing, surface.z, knotSpacing < 0.0);
  let knotStyle = wood_speciesKnotStyle(number, noiseTex);
  let gsl_result_2 = wood_ringAt(select(wood_stemGrowthAt(p, axisOrigin, axisDirection, rings.x, noiseTex), wood_knottedGrowthAt(p, axisOrigin, axisDirection, rings.x, knots, knotStyle, noiseTex), knots > 0.0).x, 3.0, noiseTex);
  let progress = gsl_result_2.v_2;
  let late = wood_speciesLatewood(number, noiseTex);
  let bands = wood_speciesBandRow(number, noiseTex);
  var gsl_detailValue = vec2<f32>(0.0, 0.0);
  if (max(gsl_pw, gsl_detailPw) < 0.5 * (0.56 * max(poreSize, 0.25))) { let gsl_detailOuterPw = gsl_pw; gsl_pw = max(gsl_pw, gsl_detailPw);
    gsl_detailValue = select(vec2<f32>(0.0, 0.0), wood_poreSurfaceAt(local, progress, rings.x, max(poreSize, 0.25), late.w, bands.z, noiseTex), poreSize >= 0.25);
    gsl_pw = gsl_detailOuterPw;
  }
  var gsl_simpleValue = stand;
  if (gsl_simpleDetail > 0.0) {
    let poreRelief = gsl_detailValue;
    let kind = coatFilm.x;
    let poreMatte = select(select(0.0, 0.5, kind < 1.5), 1.0, kind < 0.5);
    let poreRough = gsl_lift1 + gsl_lift2 * poreRelief.y * poreMatte;
    let relief = poreRelief.x * material_filmKeeps(max(poreSize, 0.01), build, noiseTex) + wood_prepHeight__lift1(p, prep, normal, local, progress, rings.x, gsl_lift3, gsl_lift4, gsl_lift5, gsl_lift6, gsl_lift7, gsl_lift8, gsl_lift9, gsl_lift10, gsl_lift11, gsl_lift12, gsl_lift13, gsl_lift14, gsl_lift15, noiseTex);
    let finished = select(vec2<f32>(poreRough, relief), wood_weatheredSurfaceAt(local, progress, rings.x, surface.y, poreRough, look.z, relief, noiseTex), look.z > 0.0);
    let sizeShare = wood_poreSizeShare(progress, late.w, wood_poreZoneShare(bands.z, rings.x, noiseTex), noiseTex);
    let slopes = wood_prepSlopes__lift1(prep, normal, grainIn, rings.x, 0.0, gsl_lift16, gsl_lift17, gsl_lift18, gsl_lift19, gsl_lift20, gsl_lift21, gsl_lift22, gsl_lift23, gsl_lift24, gsl_lift25, gsl_lift26, noiseTex) + wood_poreSlopes__spec1(poreSize, sizeShare, grainIn, build, noiseTex);
    let gsl_simpleFull = material_withDisplacement(wood_hiddenSlopeFinish(finished.x, normal, grainDir, feed.xyz, slopes, noiseTex), finished.y, noiseTex);
    gsl_simpleValue = mat4x4<f32>(mix(gsl_simpleValue[0], gsl_simpleFull[0], gsl_simpleDetail), mix(gsl_simpleValue[1], gsl_simpleFull[1], gsl_simpleDetail), mix(gsl_simpleValue[2], gsl_simpleFull[2], gsl_simpleDetail), mix(gsl_simpleValue[3], gsl_simpleFull[3], gsl_simpleDetail));
  }
  let surfaceMat = gsl_simpleValue;
  return surfaceMat;
}

fn wood_decayedMaterial(sound: mat4x4<f32>, spalt: vec4<f32>, worm: vec4<f32>, fungi: array<vec4<f32>, 5>, bare: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let rough = material_roughness(sound, noiseTex);
  let bleaching = fungi[1];
  let punk = spalt.x * bleaching.w;
  let punky = rough + (0.8 - rough) * punk * bare;
  let holed = punky + (0.9 - punky) * max(worm.x, worm.w);
  let decayed = material_withRoughness(sound, holed, noiseTex);
  return material_withDisplacement(decayed, material_displacement(sound, noiseTex) - 0.05 * punk + worm.y, noiseTex);
}

fn wood_finishedStandMaterial__lift1(number: f32, axisDirection: vec3<f32>, normal: vec3<f32>, prep: mat3x4<f32>, topcoat: mat2x4<f32>, gsl_lift1: f32, gsl_lift2: f32, gsl_lift3: f32, gsl_lift4: f32, gsl_lift5: f32, gsl_lift6: f32, gsl_lift7: f32, gsl_lift8: f32, gsl_lift9: f32, gsl_lift10: f32, gsl_lift11: f32, gsl_lift12: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let grainDir = normalize(axisDirection);
  let feed = prep[1];
  let unit = normal / max(length(normal), 0.000001);
  let grainIn = 1.0 - dot(grainDir, unit) * dot(grainDir, unit);
  let rings = wood_speciesRings(number, noiseTex);
  let early = wood_speciesEarlywood(number, noiseTex);
  let poreSize = early.w;
  let coatFilm = topcoat[1];
  let build = coatFilm.y;
  return wood_hiddenSlopeFinish(gsl_lift1, normal, grainDir, feed.xyz, wood_prepSlopes__lift1(prep, normal, grainIn, rings.x, 1.0, gsl_lift2, gsl_lift3, gsl_lift4, gsl_lift5, gsl_lift6, gsl_lift7, gsl_lift8, gsl_lift9, gsl_lift10, gsl_lift11, gsl_lift12, noiseTex) + wood_poreSlopes__spec2(poreSize, vec2<f32>(1.0, 1.0), grainIn, build, noiseTex), noiseTex);
}

fn wood_speciesMaterial__lift2(p: vec3<f32>, number: f32, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, barkRadius: f32, normal: vec3<f32>, prep: mat3x4<f32>, topcoat: mat2x4<f32>, spalting: f32, wormholes: f32, fungi: array<vec4<f32>, 5>, insects: mat3x4<f32>, gsl_lift1: f32, gsl_lift2: f32, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: f32, gsl_lift6: f32, gsl_lift7: f32, gsl_lift8: f32, gsl_lift9: f32, gsl_lift10: f32, gsl_lift11: f32, gsl_lift12: f32, gsl_lift13: f32, gsl_lift14: f32, gsl_lift15: f32, gsl_lift16: f32, gsl_lift17: f32, gsl_lift18: f32, gsl_lift19: f32, gsl_lift20: f32, gsl_lift21: f32, gsl_lift22: f32, gsl_lift23: f32, gsl_lift24: f32, gsl_lift25: f32, gsl_lift26: f32, gsl_lift27: f32, gsl_lift28: f32, gsl_lift29: f32, gsl_lift30: f32, gsl_lift31: f32, gsl_lift32: f32, gsl_lift33: f32, gsl_lift34: f32, gsl_lift35: f32, gsl_lift36: f32, gsl_lift37: f32, gsl_lift38: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let coatFilm = topcoat[1];
  let bare = select(0.3, 1.0, coatFilm.x < 0.5);
  var gsl_simpleValue = wood_decayedMaterial(wood_finishedStandMaterial__lift1(number, axisDirection, normal, prep, topcoat, gsl_lift27, gsl_lift28, gsl_lift29, gsl_lift30, gsl_lift31, gsl_lift32, gsl_lift33, gsl_lift34, gsl_lift35, gsl_lift36, gsl_lift37, gsl_lift38, noiseTex), wood_spaltStand(spalting, noiseTex), vec4<f32>(0.0, 0.0, 0.0, 0.0), fungi, bare, noiseTex);
  if (gsl_simpleDetail > 0.0) {
    let sound = wood_speciesMaterial__lift1(p, number, axisOrigin, axisDirection, look, knotSpacing, normal, prep, topcoat, gsl_lift1, gsl_lift2, gsl_lift3, gsl_lift4, gsl_lift5, gsl_lift6, gsl_lift7, gsl_lift8, gsl_lift9, gsl_lift10, gsl_lift11, gsl_lift12, gsl_lift13, gsl_lift14, gsl_lift15, gsl_lift16, gsl_lift17, gsl_lift18, gsl_lift19, gsl_lift20, gsl_lift21, gsl_lift22, gsl_lift23, gsl_lift24, gsl_lift25, gsl_lift26, noiseTex);
    let decay = wood_speciesDecay(p, number, axisOrigin, axisDirection, knotSpacing, barkRadius, spalting, wormholes, insects, noiseTex);
    let gsl_simpleFull = wood_decayedMaterial(sound, decay[0], decay[1], fungi, bare, noiseTex);
    gsl_simpleValue = mat4x4<f32>(mix(gsl_simpleValue[0], gsl_simpleFull[0], gsl_simpleDetail), mix(gsl_simpleValue[1], gsl_simpleFull[1], gsl_simpleDetail), mix(gsl_simpleValue[2], gsl_simpleFull[2], gsl_simpleDetail), mix(gsl_simpleValue[3], gsl_simpleFull[3], gsl_simpleDetail));
  }
  let decayed = gsl_simpleValue;
  return decayed;
}

fn sdShape(p: vec3<f32>, time: f32, gsl_param_34_25: f32, gsl_param_35_26: f32, gsl_param_36_20: f32, gsl_param_37_24: f32, noiseTex: texture_3d<f32>) -> gsl_shape {
  gsl_partNear = vec3<f32>(1e10, 1e10, 1e10);
  let gsl_partLo = vec3<f32>(-975.0, -490.0, -150.0);
  let gsl_partHi = vec3<f32>(975.01, 490.0, 180.0);
  let gsl_partBox = gsl_boxDistance(p, gsl_partLo, gsl_partHi);
  var gsl_part = gsl_partBox;
  if (gsl_vanishView.w <= 0.0 || gsl_partBox <= gsl_vanishView.w) {
    let gsl_partVanish = gsl_vanish(gsl_partLo, gsl_partHi);
    gsl_part = 1e10;
    if (gsl_partVanish.x > 0.0) { gsl_part = min(min(1000.0, min(min(min(1000.0, min(builtin_gcl_closure_cylinderCapped__lift1(p, vec3<f32>(-825.0, -340.0, 0.0), vec3<f32>(-825.0, -340.0, 30.0), 150.0, 900.0, 450.0, 30.0, noiseTex), builtin_gcl_closure_boxCentered(p, vec3<f32>(-325.0, -340.0, 10.0), vec3<f32>(600.0, 140.0, 20.0), noiseTex))), min(builtin_gcl_closure_cylinderCapped__lift1(p, vec3<f32>(-825.0, 0.0, 0.0), vec3<f32>(-825.0, 0.0, 30.0), 150.0, 900.0, 450.0, 30.0, noiseTex), builtin_gcl_closure_boxCentered(p, vec3<f32>(-325.0, 0.0, 10.0), vec3<f32>(600.0, 140.0, 20.0), noiseTex))), min(builtin_gcl_closure_cylinderCapped__lift1(p, vec3<f32>(-825.0, 340.0, 0.0), vec3<f32>(-825.0, 340.0, 30.0), 150.0, 900.0, 450.0, 30.0, noiseTex), builtin_gcl_closure_boxCentered(p, vec3<f32>(-325.0, 340.0, 10.0), vec3<f32>(600.0, 140.0, 20.0), noiseTex)))), min(min(min(1000.0, min(builtin_gcl_closure_cylinderCapped__lift1(p, vec3<f32>(175.0, -340.0, 0.0), vec3<f32>(175.0, -340.0, 30.0), 150.0, 900.0, 450.0, 30.0, noiseTex), builtin_gcl_closure_boxCentered(p, vec3<f32>(675.0, -340.0, 10.0), vec3<f32>(600.0, 140.0, 20.0), noiseTex))), min(builtin_gcl_closure_cylinderCapped__lift1(p, vec3<f32>(175.0, 0.0, 0.0), vec3<f32>(175.0, 0.0, 30.0), 150.0, 900.0, 450.0, 30.0, noiseTex), builtin_gcl_closure_boxCentered(p, vec3<f32>(675.0, 0.0, 10.0), vec3<f32>(600.0, 140.0, 20.0), noiseTex))), min(builtin_gcl_closure_cylinderCapped__lift1(p, vec3<f32>(175.0, 340.0, 0.0), vec3<f32>(175.0, 340.0, 30.0), 150.0, 900.0, 450.0, 30.0, noiseTex), builtin_gcl_closure_boxCentered(p, vec3<f32>(675.0, 340.0, 10.0), vec3<f32>(600.0, 140.0, 20.0), noiseTex)))) + gsl_partVanish.y; }
    if (abs(gsl_part) < gsl_partNear.x) { gsl_partNear = vec3<f32>(abs(gsl_part), gsl_partVanish.zw); }
  }
  let pieces = gsl_part;
  let gsl_s1 = gsl_shape(pieces, 1u);
  return gsl_s1;
}

fn gsl_colorField(p: vec3<f32>, time: f32, gsl_colorIdx: u32, gsl_param_34_25: f32, gsl_param_35_26: f32, gsl_param_36_20: f32, gsl_param_37_24: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  if (gsl_colorIdx == 1u) {
    let material_bulk_wood_pineNumber = 14.0;
    let material_bulk_wood_chestnutNumber = 15.0;
    let column = select(1.0, 0.0, p.x < 0.0);
    let row = clamp(floor(p.y / 340.0 + 1.5), 0.0, 2.0);
    let index = 3.0 * column + row;
    let material_bulk_wood_hollyNumber = 48.0;
    let material_bulk_wood_cherryBirchNumber = 18.0;
    let material_bulk_wood_beechNumber = 8.0;
    let material_bulk_wood_sugarMapleNumber = 6.0;
    let number = select(select(select(select(select(material_bulk_wood_pineNumber, material_bulk_wood_chestnutNumber, index < 4.5), material_bulk_wood_hollyNumber, index < 3.5), material_bulk_wood_cherryBirchNumber, index < 2.5), material_bulk_wood_beechNumber, index < 1.5), material_bulk_wood_sugarMapleNumber, index < 0.5);
    let pairX = select(500.0, -500.0, column < 0.5);
    let centreY = (row - 1.0) * 340.0;
    let inDisc = select(0.0, 1.0, p.x < pairX - 150.0);
    let stem = select(vec3<f32>(pairX - 125.0 - 317.0 * index, centreY, -100.0), vec3<f32>(pairX - 325.0, centreY, 0.0), inDisc > 0.5);
    let axis = select(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), inDisc > 0.5);
    let age = gsl_param_36_20;
    let weather = gsl_param_37_24;
    let look = vec3<f32>(0.0, age, weather);
    let gsl_tmp_51 = p - vec3<f32>(pairX + 175.0, centreY, 10.0);
    let gsl_tmp_53 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_54 = sign(gsl_tmp_51) * (vec3<f32>(1.0, 0.0, 0.0) - vec3<f32>(select(0.0, 0.0, column < 0.5), select(select(0.0, 0.0, clamp(gsl_tmp_53, 0.0, 2.0) < gsl_tmp_53), 0.0, clamp(gsl_tmp_53, 0.0, 2.0) > gsl_tmp_53) * 340.0, 0.0));
    let gsl_tmp_52 = abs(gsl_tmp_51) - vec3<f32>(300.0, 70.0, 10.0);
    let gsl_tmp_56 = select(0.0, gsl_tmp_54.x, gsl_tmp_52.x + 1.0 > 0.0);
    let gsl_tmp_57 = select(0.0, gsl_tmp_54.y, gsl_tmp_52.y + 1.0 > 0.0);
    let gsl_tmp_58 = select(0.0, gsl_tmp_54.z, gsl_tmp_52.z + 1.0 > 0.0);
    let gsl_tmp_55 = 0.0 + max(gsl_tmp_52.x + 1.0, 0.0) * max(gsl_tmp_52.x + 1.0, 0.0) + max(gsl_tmp_52.y + 1.0, 0.0) * max(gsl_tmp_52.y + 1.0, 0.0) + max(gsl_tmp_52.z + 1.0, 0.0) * max(gsl_tmp_52.z + 1.0, 0.0);
    let gsl_tmp_59 = p - vec3<f32>(pairX + 175.0, centreY, 10.0);
    let gsl_tmp_61 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_62 = sign(gsl_tmp_59) * (vec3<f32>(0.0, 1.0, 0.0) - vec3<f32>(select(0.0, 0.0, column < 0.5), select(select(0.0, 0.0, clamp(gsl_tmp_61, 0.0, 2.0) < gsl_tmp_61), 0.0, clamp(gsl_tmp_61, 0.0, 2.0) > gsl_tmp_61) * 340.0, 0.0));
    let gsl_tmp_60 = abs(gsl_tmp_59) - vec3<f32>(300.0, 70.0, 10.0);
    let gsl_tmp_64 = select(0.0, gsl_tmp_62.x, gsl_tmp_60.x + 1.0 > 0.0);
    let gsl_tmp_65 = select(0.0, gsl_tmp_62.y, gsl_tmp_60.y + 1.0 > 0.0);
    let gsl_tmp_66 = select(0.0, gsl_tmp_62.z, gsl_tmp_60.z + 1.0 > 0.0);
    let gsl_tmp_63 = 0.0 + max(gsl_tmp_60.x + 1.0, 0.0) * max(gsl_tmp_60.x + 1.0, 0.0) + max(gsl_tmp_60.y + 1.0, 0.0) * max(gsl_tmp_60.y + 1.0, 0.0) + max(gsl_tmp_60.z + 1.0, 0.0) * max(gsl_tmp_60.z + 1.0, 0.0);
    let gsl_tmp_67 = p - vec3<f32>(pairX + 175.0, centreY, 10.0);
    let gsl_tmp_69 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_70 = sign(gsl_tmp_67) * (vec3<f32>(0.0, 0.0, 1.0) - vec3<f32>(select(0.0, 0.0, column < 0.5), select(select(0.0, 0.0, clamp(gsl_tmp_69, 0.0, 2.0) < gsl_tmp_69), 0.0, clamp(gsl_tmp_69, 0.0, 2.0) > gsl_tmp_69) * 340.0, 0.0));
    let gsl_tmp_68 = abs(gsl_tmp_67) - vec3<f32>(300.0, 70.0, 10.0);
    let gsl_tmp_72 = select(0.0, gsl_tmp_70.x, gsl_tmp_68.x + 1.0 > 0.0);
    let gsl_tmp_73 = select(0.0, gsl_tmp_70.y, gsl_tmp_68.y + 1.0 > 0.0);
    let gsl_tmp_74 = select(0.0, gsl_tmp_70.z, gsl_tmp_68.z + 1.0 > 0.0);
    let gsl_tmp_71 = 0.0 + max(gsl_tmp_68.x + 1.0, 0.0) * max(gsl_tmp_68.x + 1.0, 0.0) + max(gsl_tmp_68.y + 1.0, 0.0) * max(gsl_tmp_68.y + 1.0, 0.0) + max(gsl_tmp_68.z + 1.0, 0.0) * max(gsl_tmp_68.z + 1.0, 0.0);
    let gsl_tmp_3 = p - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_4 = vec3<f32>(pairX - 325.0, centreY, 30.0) - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_7 = dot(gsl_tmp_3, gsl_tmp_4) - dot(gsl_tmp_4, gsl_tmp_4) * 0.5;
    let gsl_tmp_9 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_10 = select(select(0.0, 0.0, clamp(gsl_tmp_9, 0.0, 2.0) < gsl_tmp_9), 0.0, clamp(gsl_tmp_9, 0.0, 2.0) > gsl_tmp_9) * 340.0;
    let gsl_tmp_11 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_10, 0.0);
    let gsl_tmp_12 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_10, 0.0) - gsl_tmp_11;
    let gsl_tmp_13 = dot(gsl_tmp_3, gsl_tmp_12) + dot(vec3<f32>(1.0, 0.0, 0.0) - gsl_tmp_11, gsl_tmp_4);
    let gsl_tmp_8 = abs(gsl_tmp_7) - dot(gsl_tmp_4, gsl_tmp_4) * 0.5;
    let gsl_tmp_15 = ((sign(gsl_tmp_7) * (gsl_tmp_13 - (dot(gsl_tmp_4, gsl_tmp_12) + dot(gsl_tmp_12, gsl_tmp_4)) * 0.5) - (dot(gsl_tmp_4, gsl_tmp_12) + dot(gsl_tmp_12, gsl_tmp_4)) * 0.5) * sqrt(dot(gsl_tmp_4, gsl_tmp_4)) - gsl_tmp_8 * (dot(gsl_tmp_4, gsl_tmp_12) + dot(gsl_tmp_12, gsl_tmp_4)) / (2.0 * (sqrt(dot(gsl_tmp_4, gsl_tmp_4)) + 1.0 - select(0.0, 1.0, (sqrt(dot(gsl_tmp_4, gsl_tmp_4)) > 0.0))))) / (sqrt(dot(gsl_tmp_4, gsl_tmp_4)) * sqrt(dot(gsl_tmp_4, gsl_tmp_4)));
    let gsl_tmp_5 = clamp(dot(gsl_tmp_3, gsl_tmp_4) / dot(gsl_tmp_4, gsl_tmp_4), 0.0, 1.0);
    let gsl_tmp_14 = dot(clamp((gsl_tmp_3 - gsl_tmp_4 * gsl_tmp_5) / max(length(gsl_tmp_3 - gsl_tmp_4 * gsl_tmp_5), 0.00000000000000000001), vec3<f32>(-1.0), vec3<f32>(1.0)), vec3<f32>(1.0, 0.0, 0.0) - gsl_tmp_11 - (gsl_tmp_12 * gsl_tmp_5 + gsl_tmp_4 * select(select((gsl_tmp_13 * dot(gsl_tmp_4, gsl_tmp_4) - dot(gsl_tmp_3, gsl_tmp_4) * (dot(gsl_tmp_4, gsl_tmp_12) + dot(gsl_tmp_12, gsl_tmp_4))) / (dot(gsl_tmp_4, gsl_tmp_4) * dot(gsl_tmp_4, gsl_tmp_4)), 0.0, gsl_tmp_5 < dot(gsl_tmp_3, gsl_tmp_4) / dot(gsl_tmp_4, gsl_tmp_4)), 0.0, gsl_tmp_5 > dot(gsl_tmp_3, gsl_tmp_4) / dot(gsl_tmp_4, gsl_tmp_4))));
    let gsl_tmp_6 = length(gsl_tmp_3 - gsl_tmp_4 * gsl_tmp_5) - 150.0;
    let gsl_tmp_18 = select(0.0, gsl_tmp_14, gsl_tmp_6 + 0.0 > 0.0);
    let gsl_tmp_16 = gsl_tmp_8 / sqrt(dot(gsl_tmp_4, gsl_tmp_4)) + 0.0;
    let gsl_tmp_17 = 0.0 + max(gsl_tmp_6 + 0.0, 0.0) * max(gsl_tmp_6 + 0.0, 0.0) + max(gsl_tmp_16, 0.0) * max(gsl_tmp_16, 0.0);
    let gsl_tmp_19 = p - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_20 = vec3<f32>(pairX - 325.0, centreY, 30.0) - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_23 = dot(gsl_tmp_19, gsl_tmp_20) - dot(gsl_tmp_20, gsl_tmp_20) * 0.5;
    let gsl_tmp_25 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_26 = select(select(0.0, 0.0, clamp(gsl_tmp_25, 0.0, 2.0) < gsl_tmp_25), 0.0, clamp(gsl_tmp_25, 0.0, 2.0) > gsl_tmp_25) * 340.0;
    let gsl_tmp_27 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_26, 0.0);
    let gsl_tmp_28 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_26, 0.0) - gsl_tmp_27;
    let gsl_tmp_29 = dot(gsl_tmp_19, gsl_tmp_28) + dot(vec3<f32>(0.0, 1.0, 0.0) - gsl_tmp_27, gsl_tmp_20);
    let gsl_tmp_24 = abs(gsl_tmp_23) - dot(gsl_tmp_20, gsl_tmp_20) * 0.5;
    let gsl_tmp_31 = ((sign(gsl_tmp_23) * (gsl_tmp_29 - (dot(gsl_tmp_20, gsl_tmp_28) + dot(gsl_tmp_28, gsl_tmp_20)) * 0.5) - (dot(gsl_tmp_20, gsl_tmp_28) + dot(gsl_tmp_28, gsl_tmp_20)) * 0.5) * sqrt(dot(gsl_tmp_20, gsl_tmp_20)) - gsl_tmp_24 * (dot(gsl_tmp_20, gsl_tmp_28) + dot(gsl_tmp_28, gsl_tmp_20)) / (2.0 * (sqrt(dot(gsl_tmp_20, gsl_tmp_20)) + 1.0 - select(0.0, 1.0, (sqrt(dot(gsl_tmp_20, gsl_tmp_20)) > 0.0))))) / (sqrt(dot(gsl_tmp_20, gsl_tmp_20)) * sqrt(dot(gsl_tmp_20, gsl_tmp_20)));
    let gsl_tmp_21 = clamp(dot(gsl_tmp_19, gsl_tmp_20) / dot(gsl_tmp_20, gsl_tmp_20), 0.0, 1.0);
    let gsl_tmp_30 = dot(clamp((gsl_tmp_19 - gsl_tmp_20 * gsl_tmp_21) / max(length(gsl_tmp_19 - gsl_tmp_20 * gsl_tmp_21), 0.00000000000000000001), vec3<f32>(-1.0), vec3<f32>(1.0)), vec3<f32>(0.0, 1.0, 0.0) - gsl_tmp_27 - (gsl_tmp_28 * gsl_tmp_21 + gsl_tmp_20 * select(select((gsl_tmp_29 * dot(gsl_tmp_20, gsl_tmp_20) - dot(gsl_tmp_19, gsl_tmp_20) * (dot(gsl_tmp_20, gsl_tmp_28) + dot(gsl_tmp_28, gsl_tmp_20))) / (dot(gsl_tmp_20, gsl_tmp_20) * dot(gsl_tmp_20, gsl_tmp_20)), 0.0, gsl_tmp_21 < dot(gsl_tmp_19, gsl_tmp_20) / dot(gsl_tmp_20, gsl_tmp_20)), 0.0, gsl_tmp_21 > dot(gsl_tmp_19, gsl_tmp_20) / dot(gsl_tmp_20, gsl_tmp_20))));
    let gsl_tmp_22 = length(gsl_tmp_19 - gsl_tmp_20 * gsl_tmp_21) - 150.0;
    let gsl_tmp_34 = select(0.0, gsl_tmp_30, gsl_tmp_22 + 0.0 > 0.0);
    let gsl_tmp_32 = gsl_tmp_24 / sqrt(dot(gsl_tmp_20, gsl_tmp_20)) + 0.0;
    let gsl_tmp_33 = 0.0 + max(gsl_tmp_22 + 0.0, 0.0) * max(gsl_tmp_22 + 0.0, 0.0) + max(gsl_tmp_32, 0.0) * max(gsl_tmp_32, 0.0);
    let gsl_tmp_35 = p - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_36 = vec3<f32>(pairX - 325.0, centreY, 30.0) - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_39 = dot(gsl_tmp_35, gsl_tmp_36) - dot(gsl_tmp_36, gsl_tmp_36) * 0.5;
    let gsl_tmp_41 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_42 = select(select(0.0, 0.0, clamp(gsl_tmp_41, 0.0, 2.0) < gsl_tmp_41), 0.0, clamp(gsl_tmp_41, 0.0, 2.0) > gsl_tmp_41) * 340.0;
    let gsl_tmp_43 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_42, 0.0);
    let gsl_tmp_44 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_42, 0.0) - gsl_tmp_43;
    let gsl_tmp_45 = dot(gsl_tmp_35, gsl_tmp_44) + dot(vec3<f32>(0.0, 0.0, 1.0) - gsl_tmp_43, gsl_tmp_36);
    let gsl_tmp_40 = abs(gsl_tmp_39) - dot(gsl_tmp_36, gsl_tmp_36) * 0.5;
    let gsl_tmp_47 = ((sign(gsl_tmp_39) * (gsl_tmp_45 - (dot(gsl_tmp_36, gsl_tmp_44) + dot(gsl_tmp_44, gsl_tmp_36)) * 0.5) - (dot(gsl_tmp_36, gsl_tmp_44) + dot(gsl_tmp_44, gsl_tmp_36)) * 0.5) * sqrt(dot(gsl_tmp_36, gsl_tmp_36)) - gsl_tmp_40 * (dot(gsl_tmp_36, gsl_tmp_44) + dot(gsl_tmp_44, gsl_tmp_36)) / (2.0 * (sqrt(dot(gsl_tmp_36, gsl_tmp_36)) + 1.0 - select(0.0, 1.0, (sqrt(dot(gsl_tmp_36, gsl_tmp_36)) > 0.0))))) / (sqrt(dot(gsl_tmp_36, gsl_tmp_36)) * sqrt(dot(gsl_tmp_36, gsl_tmp_36)));
    let gsl_tmp_37 = clamp(dot(gsl_tmp_35, gsl_tmp_36) / dot(gsl_tmp_36, gsl_tmp_36), 0.0, 1.0);
    let gsl_tmp_46 = dot(clamp((gsl_tmp_35 - gsl_tmp_36 * gsl_tmp_37) / max(length(gsl_tmp_35 - gsl_tmp_36 * gsl_tmp_37), 0.00000000000000000001), vec3<f32>(-1.0), vec3<f32>(1.0)), vec3<f32>(0.0, 0.0, 1.0) - gsl_tmp_43 - (gsl_tmp_44 * gsl_tmp_37 + gsl_tmp_36 * select(select((gsl_tmp_45 * dot(gsl_tmp_36, gsl_tmp_36) - dot(gsl_tmp_35, gsl_tmp_36) * (dot(gsl_tmp_36, gsl_tmp_44) + dot(gsl_tmp_44, gsl_tmp_36))) / (dot(gsl_tmp_36, gsl_tmp_36) * dot(gsl_tmp_36, gsl_tmp_36)), 0.0, gsl_tmp_37 < dot(gsl_tmp_35, gsl_tmp_36) / dot(gsl_tmp_36, gsl_tmp_36)), 0.0, gsl_tmp_37 > dot(gsl_tmp_35, gsl_tmp_36) / dot(gsl_tmp_36, gsl_tmp_36))));
    let gsl_tmp_38 = length(gsl_tmp_35 - gsl_tmp_36 * gsl_tmp_37) - 150.0;
    let gsl_tmp_50 = select(0.0, gsl_tmp_46, gsl_tmp_38 + 0.0 > 0.0);
    let gsl_tmp_48 = gsl_tmp_40 / sqrt(dot(gsl_tmp_36, gsl_tmp_36)) + 0.0;
    let gsl_tmp_49 = 0.0 + max(gsl_tmp_38 + 0.0, 0.0) * max(gsl_tmp_38 + 0.0, 0.0) + max(gsl_tmp_48, 0.0) * max(gsl_tmp_48, 0.0);
    let normal = select(vec3<f32>(select(0.0, select(gsl_tmp_54.z, select(gsl_tmp_54.y, gsl_tmp_54.x, gsl_tmp_52.x > gsl_tmp_52.y), max(gsl_tmp_52.x, gsl_tmp_52.y) > gsl_tmp_52.z), max(max(gsl_tmp_52.x, gsl_tmp_52.y), gsl_tmp_52.z) < -1.0) + select(0.0, gsl_tmp_56 * max(gsl_tmp_52.x + 1.0, 0.0) + max(gsl_tmp_52.x + 1.0, 0.0) * gsl_tmp_56 + gsl_tmp_57 * max(gsl_tmp_52.y + 1.0, 0.0) + max(gsl_tmp_52.y + 1.0, 0.0) * gsl_tmp_57 + gsl_tmp_58 * max(gsl_tmp_52.z + 1.0, 0.0) + max(gsl_tmp_52.z + 1.0, 0.0) * gsl_tmp_58, gsl_tmp_55 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_55, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_55, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_62.z, select(gsl_tmp_62.y, gsl_tmp_62.x, gsl_tmp_60.x > gsl_tmp_60.y), max(gsl_tmp_60.x, gsl_tmp_60.y) > gsl_tmp_60.z), max(max(gsl_tmp_60.x, gsl_tmp_60.y), gsl_tmp_60.z) < -1.0) + select(0.0, gsl_tmp_64 * max(gsl_tmp_60.x + 1.0, 0.0) + max(gsl_tmp_60.x + 1.0, 0.0) * gsl_tmp_64 + gsl_tmp_65 * max(gsl_tmp_60.y + 1.0, 0.0) + max(gsl_tmp_60.y + 1.0, 0.0) * gsl_tmp_65 + gsl_tmp_66 * max(gsl_tmp_60.z + 1.0, 0.0) + max(gsl_tmp_60.z + 1.0, 0.0) * gsl_tmp_66, gsl_tmp_63 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_63, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_63, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_70.z, select(gsl_tmp_70.y, gsl_tmp_70.x, gsl_tmp_68.x > gsl_tmp_68.y), max(gsl_tmp_68.x, gsl_tmp_68.y) > gsl_tmp_68.z), max(max(gsl_tmp_68.x, gsl_tmp_68.y), gsl_tmp_68.z) < -1.0) + select(0.0, gsl_tmp_72 * max(gsl_tmp_68.x + 1.0, 0.0) + max(gsl_tmp_68.x + 1.0, 0.0) * gsl_tmp_72 + gsl_tmp_73 * max(gsl_tmp_68.y + 1.0, 0.0) + max(gsl_tmp_68.y + 1.0, 0.0) * gsl_tmp_73 + gsl_tmp_74 * max(gsl_tmp_68.z + 1.0, 0.0) + max(gsl_tmp_68.z + 1.0, 0.0) * gsl_tmp_74, gsl_tmp_71 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_71, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_71, 0.000000000000000000000000000001)) > 0.0))))), vec3<f32>(select(0.0, select(gsl_tmp_15, gsl_tmp_14, gsl_tmp_6 > gsl_tmp_8 / sqrt(dot(gsl_tmp_4, gsl_tmp_4))), max(gsl_tmp_6, gsl_tmp_8 / sqrt(dot(gsl_tmp_4, gsl_tmp_4))) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_18 * max(gsl_tmp_6 + 0.0, 0.0) + max(gsl_tmp_6 + 0.0, 0.0) * gsl_tmp_18 + select(0.0, gsl_tmp_15, gsl_tmp_16 > 0.0) * max(gsl_tmp_16, 0.0) + max(gsl_tmp_16, 0.0) * select(0.0, gsl_tmp_15, gsl_tmp_16 > 0.0), gsl_tmp_17 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_17, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_17, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_31, gsl_tmp_30, gsl_tmp_22 > gsl_tmp_24 / sqrt(dot(gsl_tmp_20, gsl_tmp_20))), max(gsl_tmp_22, gsl_tmp_24 / sqrt(dot(gsl_tmp_20, gsl_tmp_20))) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_34 * max(gsl_tmp_22 + 0.0, 0.0) + max(gsl_tmp_22 + 0.0, 0.0) * gsl_tmp_34 + select(0.0, gsl_tmp_31, gsl_tmp_32 > 0.0) * max(gsl_tmp_32, 0.0) + max(gsl_tmp_32, 0.0) * select(0.0, gsl_tmp_31, gsl_tmp_32 > 0.0), gsl_tmp_33 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_33, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_33, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_47, gsl_tmp_46, gsl_tmp_38 > gsl_tmp_40 / sqrt(dot(gsl_tmp_36, gsl_tmp_36))), max(gsl_tmp_38, gsl_tmp_40 / sqrt(dot(gsl_tmp_36, gsl_tmp_36))) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_50 * max(gsl_tmp_38 + 0.0, 0.0) + max(gsl_tmp_38 + 0.0, 0.0) * gsl_tmp_50 + select(0.0, gsl_tmp_47, gsl_tmp_48 > 0.0) * max(gsl_tmp_48, 0.0) + max(gsl_tmp_48, 0.0) * select(0.0, gsl_tmp_47, gsl_tmp_48 > 0.0), gsl_tmp_49 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_49, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_49, 0.000000000000000000000000000001)) > 0.0))))), inDisc > 0.5);
    let material_bulk_wood_noStain = mat2x4<f32>(vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    let material_bulk_wood_linseedOil = mat2x4<f32>(vec4<f32>(1.0, 0.99812025, 0.9884352, 4.0), vec4<f32>(1.0, 0.005, 0.91, 0.5));
    let spalting = gsl_param_34_25;
    let wormholes = gsl_param_35_26;
    let fungi = array<vec4<f32>, 5>(select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.106, 0.09, 0.078, 1.0), 0.0 == index), vec4<f32>(0.106, 0.09, 0.078, 1.0), 1.0 == index), vec4<f32>(0.106, 0.09, 0.078, 1.0), 2.0 == index), vec4<f32>(0.106, 0.09, 0.078, 1.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.106, 0.09, 0.078, 0.6), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.91, 0.886, 0.831, 1.0), 0.0 == index), vec4<f32>(0.91, 0.886, 0.831, 1.0), 1.0 == index), vec4<f32>(0.91, 0.886, 0.831, 1.0), 2.0 == index), vec4<f32>(0.91, 0.886, 0.831, 1.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.929, 0.902, 0.847, 0.8), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.89, 0.69, 0.643, 1.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.604, 0.353, 0.384, 1.0), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.49, 0.533, 0.576, 1.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.49, 0.533, 0.576, 1.0), 5.0 == index));
    let insects = mat3x4<f32>(select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.6, 0.67, 60.0, 0.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.522, 0.478, 0.408, 1.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0 == index), vec4<f32>(1.2, 0.3, 0.0, 1.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(2.4, 0.6, 1.0, 1.0), 4.0 == index), vec4<f32>(3.5, 0.15, 0.0, 1.5), 5.0 == index));
    return vec4<f32>(wood_speciesColor__lift2(p, number, stem, axis, look, 0.0, 150.0, normal, material_bulk_wood_noStain, material_bulk_wood_linseedOil, spalting, wormholes, fungi, insects, 1.0, vec3<f32>(1.0, 0.9957291, 0.97389305), vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0), 0.0, vec3<f32>(1.0, 1.0, 1.0), 0.0, 1.0, vec3<f32>(1.0, 0.9957291, 0.97389305), vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0), 0.0, 1.0, vec3<f32>(1.0, 0.9957291, 0.97389305), vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0), 0.0, vec3<f32>(1.0, 1.0, 1.0), 0.0, noiseTex), 1.0);
  }
  return vec4<f32>(0.0, 0.0, 0.0, 0.0);
}
fn gsl_materialField(p: vec3<f32>, time: f32, gsl_materialIdx: u32, gsl_param_34_25: f32, gsl_param_35_26: f32, gsl_param_36_20: f32, gsl_param_37_24: f32, noiseTex: texture_3d<f32>) -> gsl_material {
  if (gsl_materialIdx == 1u) {
    let material_bulk_wood_pineNumber = 14.0;
    let material_bulk_wood_chestnutNumber = 15.0;
    let column = select(1.0, 0.0, p.x < 0.0);
    let row = clamp(floor(p.y / 340.0 + 1.5), 0.0, 2.0);
    let index = 3.0 * column + row;
    let material_bulk_wood_hollyNumber = 48.0;
    let material_bulk_wood_cherryBirchNumber = 18.0;
    let material_bulk_wood_beechNumber = 8.0;
    let material_bulk_wood_sugarMapleNumber = 6.0;
    let number = select(select(select(select(select(material_bulk_wood_pineNumber, material_bulk_wood_chestnutNumber, index < 4.5), material_bulk_wood_hollyNumber, index < 3.5), material_bulk_wood_cherryBirchNumber, index < 2.5), material_bulk_wood_beechNumber, index < 1.5), material_bulk_wood_sugarMapleNumber, index < 0.5);
    let pairX = select(500.0, -500.0, column < 0.5);
    let centreY = (row - 1.0) * 340.0;
    let inDisc = select(0.0, 1.0, p.x < pairX - 150.0);
    let stem = select(vec3<f32>(pairX - 125.0 - 317.0 * index, centreY, -100.0), vec3<f32>(pairX - 325.0, centreY, 0.0), inDisc > 0.5);
    let axis = select(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), inDisc > 0.5);
    let age = gsl_param_36_20;
    let weather = gsl_param_37_24;
    let look = vec3<f32>(0.0, age, weather);
    let gsl_tmp_51 = p - vec3<f32>(pairX + 175.0, centreY, 10.0);
    let gsl_tmp_53 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_54 = sign(gsl_tmp_51) * (vec3<f32>(1.0, 0.0, 0.0) - vec3<f32>(select(0.0, 0.0, column < 0.5), select(select(0.0, 0.0, clamp(gsl_tmp_53, 0.0, 2.0) < gsl_tmp_53), 0.0, clamp(gsl_tmp_53, 0.0, 2.0) > gsl_tmp_53) * 340.0, 0.0));
    let gsl_tmp_52 = abs(gsl_tmp_51) - vec3<f32>(300.0, 70.0, 10.0);
    let gsl_tmp_56 = select(0.0, gsl_tmp_54.x, gsl_tmp_52.x + 1.0 > 0.0);
    let gsl_tmp_57 = select(0.0, gsl_tmp_54.y, gsl_tmp_52.y + 1.0 > 0.0);
    let gsl_tmp_58 = select(0.0, gsl_tmp_54.z, gsl_tmp_52.z + 1.0 > 0.0);
    let gsl_tmp_55 = 0.0 + max(gsl_tmp_52.x + 1.0, 0.0) * max(gsl_tmp_52.x + 1.0, 0.0) + max(gsl_tmp_52.y + 1.0, 0.0) * max(gsl_tmp_52.y + 1.0, 0.0) + max(gsl_tmp_52.z + 1.0, 0.0) * max(gsl_tmp_52.z + 1.0, 0.0);
    let gsl_tmp_59 = p - vec3<f32>(pairX + 175.0, centreY, 10.0);
    let gsl_tmp_61 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_62 = sign(gsl_tmp_59) * (vec3<f32>(0.0, 1.0, 0.0) - vec3<f32>(select(0.0, 0.0, column < 0.5), select(select(0.0, 0.0, clamp(gsl_tmp_61, 0.0, 2.0) < gsl_tmp_61), 0.0, clamp(gsl_tmp_61, 0.0, 2.0) > gsl_tmp_61) * 340.0, 0.0));
    let gsl_tmp_60 = abs(gsl_tmp_59) - vec3<f32>(300.0, 70.0, 10.0);
    let gsl_tmp_64 = select(0.0, gsl_tmp_62.x, gsl_tmp_60.x + 1.0 > 0.0);
    let gsl_tmp_65 = select(0.0, gsl_tmp_62.y, gsl_tmp_60.y + 1.0 > 0.0);
    let gsl_tmp_66 = select(0.0, gsl_tmp_62.z, gsl_tmp_60.z + 1.0 > 0.0);
    let gsl_tmp_63 = 0.0 + max(gsl_tmp_60.x + 1.0, 0.0) * max(gsl_tmp_60.x + 1.0, 0.0) + max(gsl_tmp_60.y + 1.0, 0.0) * max(gsl_tmp_60.y + 1.0, 0.0) + max(gsl_tmp_60.z + 1.0, 0.0) * max(gsl_tmp_60.z + 1.0, 0.0);
    let gsl_tmp_67 = p - vec3<f32>(pairX + 175.0, centreY, 10.0);
    let gsl_tmp_69 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_70 = sign(gsl_tmp_67) * (vec3<f32>(0.0, 0.0, 1.0) - vec3<f32>(select(0.0, 0.0, column < 0.5), select(select(0.0, 0.0, clamp(gsl_tmp_69, 0.0, 2.0) < gsl_tmp_69), 0.0, clamp(gsl_tmp_69, 0.0, 2.0) > gsl_tmp_69) * 340.0, 0.0));
    let gsl_tmp_68 = abs(gsl_tmp_67) - vec3<f32>(300.0, 70.0, 10.0);
    let gsl_tmp_72 = select(0.0, gsl_tmp_70.x, gsl_tmp_68.x + 1.0 > 0.0);
    let gsl_tmp_73 = select(0.0, gsl_tmp_70.y, gsl_tmp_68.y + 1.0 > 0.0);
    let gsl_tmp_74 = select(0.0, gsl_tmp_70.z, gsl_tmp_68.z + 1.0 > 0.0);
    let gsl_tmp_71 = 0.0 + max(gsl_tmp_68.x + 1.0, 0.0) * max(gsl_tmp_68.x + 1.0, 0.0) + max(gsl_tmp_68.y + 1.0, 0.0) * max(gsl_tmp_68.y + 1.0, 0.0) + max(gsl_tmp_68.z + 1.0, 0.0) * max(gsl_tmp_68.z + 1.0, 0.0);
    let gsl_tmp_3 = p - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_4 = vec3<f32>(pairX - 325.0, centreY, 30.0) - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_7 = dot(gsl_tmp_3, gsl_tmp_4) - dot(gsl_tmp_4, gsl_tmp_4) * 0.5;
    let gsl_tmp_9 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_10 = select(select(0.0, 0.0, clamp(gsl_tmp_9, 0.0, 2.0) < gsl_tmp_9), 0.0, clamp(gsl_tmp_9, 0.0, 2.0) > gsl_tmp_9) * 340.0;
    let gsl_tmp_11 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_10, 0.0);
    let gsl_tmp_12 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_10, 0.0) - gsl_tmp_11;
    let gsl_tmp_13 = dot(gsl_tmp_3, gsl_tmp_12) + dot(vec3<f32>(1.0, 0.0, 0.0) - gsl_tmp_11, gsl_tmp_4);
    let gsl_tmp_8 = abs(gsl_tmp_7) - dot(gsl_tmp_4, gsl_tmp_4) * 0.5;
    let gsl_tmp_15 = ((sign(gsl_tmp_7) * (gsl_tmp_13 - (dot(gsl_tmp_4, gsl_tmp_12) + dot(gsl_tmp_12, gsl_tmp_4)) * 0.5) - (dot(gsl_tmp_4, gsl_tmp_12) + dot(gsl_tmp_12, gsl_tmp_4)) * 0.5) * sqrt(dot(gsl_tmp_4, gsl_tmp_4)) - gsl_tmp_8 * (dot(gsl_tmp_4, gsl_tmp_12) + dot(gsl_tmp_12, gsl_tmp_4)) / (2.0 * (sqrt(dot(gsl_tmp_4, gsl_tmp_4)) + 1.0 - select(0.0, 1.0, (sqrt(dot(gsl_tmp_4, gsl_tmp_4)) > 0.0))))) / (sqrt(dot(gsl_tmp_4, gsl_tmp_4)) * sqrt(dot(gsl_tmp_4, gsl_tmp_4)));
    let gsl_tmp_5 = clamp(dot(gsl_tmp_3, gsl_tmp_4) / dot(gsl_tmp_4, gsl_tmp_4), 0.0, 1.0);
    let gsl_tmp_14 = dot(clamp((gsl_tmp_3 - gsl_tmp_4 * gsl_tmp_5) / max(length(gsl_tmp_3 - gsl_tmp_4 * gsl_tmp_5), 0.00000000000000000001), vec3<f32>(-1.0), vec3<f32>(1.0)), vec3<f32>(1.0, 0.0, 0.0) - gsl_tmp_11 - (gsl_tmp_12 * gsl_tmp_5 + gsl_tmp_4 * select(select((gsl_tmp_13 * dot(gsl_tmp_4, gsl_tmp_4) - dot(gsl_tmp_3, gsl_tmp_4) * (dot(gsl_tmp_4, gsl_tmp_12) + dot(gsl_tmp_12, gsl_tmp_4))) / (dot(gsl_tmp_4, gsl_tmp_4) * dot(gsl_tmp_4, gsl_tmp_4)), 0.0, gsl_tmp_5 < dot(gsl_tmp_3, gsl_tmp_4) / dot(gsl_tmp_4, gsl_tmp_4)), 0.0, gsl_tmp_5 > dot(gsl_tmp_3, gsl_tmp_4) / dot(gsl_tmp_4, gsl_tmp_4))));
    let gsl_tmp_6 = length(gsl_tmp_3 - gsl_tmp_4 * gsl_tmp_5) - 150.0;
    let gsl_tmp_18 = select(0.0, gsl_tmp_14, gsl_tmp_6 + 0.0 > 0.0);
    let gsl_tmp_16 = gsl_tmp_8 / sqrt(dot(gsl_tmp_4, gsl_tmp_4)) + 0.0;
    let gsl_tmp_17 = 0.0 + max(gsl_tmp_6 + 0.0, 0.0) * max(gsl_tmp_6 + 0.0, 0.0) + max(gsl_tmp_16, 0.0) * max(gsl_tmp_16, 0.0);
    let gsl_tmp_19 = p - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_20 = vec3<f32>(pairX - 325.0, centreY, 30.0) - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_23 = dot(gsl_tmp_19, gsl_tmp_20) - dot(gsl_tmp_20, gsl_tmp_20) * 0.5;
    let gsl_tmp_25 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_26 = select(select(0.0, 0.0, clamp(gsl_tmp_25, 0.0, 2.0) < gsl_tmp_25), 0.0, clamp(gsl_tmp_25, 0.0, 2.0) > gsl_tmp_25) * 340.0;
    let gsl_tmp_27 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_26, 0.0);
    let gsl_tmp_28 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_26, 0.0) - gsl_tmp_27;
    let gsl_tmp_29 = dot(gsl_tmp_19, gsl_tmp_28) + dot(vec3<f32>(0.0, 1.0, 0.0) - gsl_tmp_27, gsl_tmp_20);
    let gsl_tmp_24 = abs(gsl_tmp_23) - dot(gsl_tmp_20, gsl_tmp_20) * 0.5;
    let gsl_tmp_31 = ((sign(gsl_tmp_23) * (gsl_tmp_29 - (dot(gsl_tmp_20, gsl_tmp_28) + dot(gsl_tmp_28, gsl_tmp_20)) * 0.5) - (dot(gsl_tmp_20, gsl_tmp_28) + dot(gsl_tmp_28, gsl_tmp_20)) * 0.5) * sqrt(dot(gsl_tmp_20, gsl_tmp_20)) - gsl_tmp_24 * (dot(gsl_tmp_20, gsl_tmp_28) + dot(gsl_tmp_28, gsl_tmp_20)) / (2.0 * (sqrt(dot(gsl_tmp_20, gsl_tmp_20)) + 1.0 - select(0.0, 1.0, (sqrt(dot(gsl_tmp_20, gsl_tmp_20)) > 0.0))))) / (sqrt(dot(gsl_tmp_20, gsl_tmp_20)) * sqrt(dot(gsl_tmp_20, gsl_tmp_20)));
    let gsl_tmp_21 = clamp(dot(gsl_tmp_19, gsl_tmp_20) / dot(gsl_tmp_20, gsl_tmp_20), 0.0, 1.0);
    let gsl_tmp_30 = dot(clamp((gsl_tmp_19 - gsl_tmp_20 * gsl_tmp_21) / max(length(gsl_tmp_19 - gsl_tmp_20 * gsl_tmp_21), 0.00000000000000000001), vec3<f32>(-1.0), vec3<f32>(1.0)), vec3<f32>(0.0, 1.0, 0.0) - gsl_tmp_27 - (gsl_tmp_28 * gsl_tmp_21 + gsl_tmp_20 * select(select((gsl_tmp_29 * dot(gsl_tmp_20, gsl_tmp_20) - dot(gsl_tmp_19, gsl_tmp_20) * (dot(gsl_tmp_20, gsl_tmp_28) + dot(gsl_tmp_28, gsl_tmp_20))) / (dot(gsl_tmp_20, gsl_tmp_20) * dot(gsl_tmp_20, gsl_tmp_20)), 0.0, gsl_tmp_21 < dot(gsl_tmp_19, gsl_tmp_20) / dot(gsl_tmp_20, gsl_tmp_20)), 0.0, gsl_tmp_21 > dot(gsl_tmp_19, gsl_tmp_20) / dot(gsl_tmp_20, gsl_tmp_20))));
    let gsl_tmp_22 = length(gsl_tmp_19 - gsl_tmp_20 * gsl_tmp_21) - 150.0;
    let gsl_tmp_34 = select(0.0, gsl_tmp_30, gsl_tmp_22 + 0.0 > 0.0);
    let gsl_tmp_32 = gsl_tmp_24 / sqrt(dot(gsl_tmp_20, gsl_tmp_20)) + 0.0;
    let gsl_tmp_33 = 0.0 + max(gsl_tmp_22 + 0.0, 0.0) * max(gsl_tmp_22 + 0.0, 0.0) + max(gsl_tmp_32, 0.0) * max(gsl_tmp_32, 0.0);
    let gsl_tmp_35 = p - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_36 = vec3<f32>(pairX - 325.0, centreY, 30.0) - vec3<f32>(pairX - 325.0, centreY, 0.0);
    let gsl_tmp_39 = dot(gsl_tmp_35, gsl_tmp_36) - dot(gsl_tmp_36, gsl_tmp_36) * 0.5;
    let gsl_tmp_41 = floor(p.y / 340.0 + 1.5);
    let gsl_tmp_42 = select(select(0.0, 0.0, clamp(gsl_tmp_41, 0.0, 2.0) < gsl_tmp_41), 0.0, clamp(gsl_tmp_41, 0.0, 2.0) > gsl_tmp_41) * 340.0;
    let gsl_tmp_43 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_42, 0.0);
    let gsl_tmp_44 = vec3<f32>(select(0.0, 0.0, column < 0.5), gsl_tmp_42, 0.0) - gsl_tmp_43;
    let gsl_tmp_45 = dot(gsl_tmp_35, gsl_tmp_44) + dot(vec3<f32>(0.0, 0.0, 1.0) - gsl_tmp_43, gsl_tmp_36);
    let gsl_tmp_40 = abs(gsl_tmp_39) - dot(gsl_tmp_36, gsl_tmp_36) * 0.5;
    let gsl_tmp_47 = ((sign(gsl_tmp_39) * (gsl_tmp_45 - (dot(gsl_tmp_36, gsl_tmp_44) + dot(gsl_tmp_44, gsl_tmp_36)) * 0.5) - (dot(gsl_tmp_36, gsl_tmp_44) + dot(gsl_tmp_44, gsl_tmp_36)) * 0.5) * sqrt(dot(gsl_tmp_36, gsl_tmp_36)) - gsl_tmp_40 * (dot(gsl_tmp_36, gsl_tmp_44) + dot(gsl_tmp_44, gsl_tmp_36)) / (2.0 * (sqrt(dot(gsl_tmp_36, gsl_tmp_36)) + 1.0 - select(0.0, 1.0, (sqrt(dot(gsl_tmp_36, gsl_tmp_36)) > 0.0))))) / (sqrt(dot(gsl_tmp_36, gsl_tmp_36)) * sqrt(dot(gsl_tmp_36, gsl_tmp_36)));
    let gsl_tmp_37 = clamp(dot(gsl_tmp_35, gsl_tmp_36) / dot(gsl_tmp_36, gsl_tmp_36), 0.0, 1.0);
    let gsl_tmp_46 = dot(clamp((gsl_tmp_35 - gsl_tmp_36 * gsl_tmp_37) / max(length(gsl_tmp_35 - gsl_tmp_36 * gsl_tmp_37), 0.00000000000000000001), vec3<f32>(-1.0), vec3<f32>(1.0)), vec3<f32>(0.0, 0.0, 1.0) - gsl_tmp_43 - (gsl_tmp_44 * gsl_tmp_37 + gsl_tmp_36 * select(select((gsl_tmp_45 * dot(gsl_tmp_36, gsl_tmp_36) - dot(gsl_tmp_35, gsl_tmp_36) * (dot(gsl_tmp_36, gsl_tmp_44) + dot(gsl_tmp_44, gsl_tmp_36))) / (dot(gsl_tmp_36, gsl_tmp_36) * dot(gsl_tmp_36, gsl_tmp_36)), 0.0, gsl_tmp_37 < dot(gsl_tmp_35, gsl_tmp_36) / dot(gsl_tmp_36, gsl_tmp_36)), 0.0, gsl_tmp_37 > dot(gsl_tmp_35, gsl_tmp_36) / dot(gsl_tmp_36, gsl_tmp_36))));
    let gsl_tmp_38 = length(gsl_tmp_35 - gsl_tmp_36 * gsl_tmp_37) - 150.0;
    let gsl_tmp_50 = select(0.0, gsl_tmp_46, gsl_tmp_38 + 0.0 > 0.0);
    let gsl_tmp_48 = gsl_tmp_40 / sqrt(dot(gsl_tmp_36, gsl_tmp_36)) + 0.0;
    let gsl_tmp_49 = 0.0 + max(gsl_tmp_38 + 0.0, 0.0) * max(gsl_tmp_38 + 0.0, 0.0) + max(gsl_tmp_48, 0.0) * max(gsl_tmp_48, 0.0);
    let normal = select(vec3<f32>(select(0.0, select(gsl_tmp_54.z, select(gsl_tmp_54.y, gsl_tmp_54.x, gsl_tmp_52.x > gsl_tmp_52.y), max(gsl_tmp_52.x, gsl_tmp_52.y) > gsl_tmp_52.z), max(max(gsl_tmp_52.x, gsl_tmp_52.y), gsl_tmp_52.z) < -1.0) + select(0.0, gsl_tmp_56 * max(gsl_tmp_52.x + 1.0, 0.0) + max(gsl_tmp_52.x + 1.0, 0.0) * gsl_tmp_56 + gsl_tmp_57 * max(gsl_tmp_52.y + 1.0, 0.0) + max(gsl_tmp_52.y + 1.0, 0.0) * gsl_tmp_57 + gsl_tmp_58 * max(gsl_tmp_52.z + 1.0, 0.0) + max(gsl_tmp_52.z + 1.0, 0.0) * gsl_tmp_58, gsl_tmp_55 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_55, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_55, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_62.z, select(gsl_tmp_62.y, gsl_tmp_62.x, gsl_tmp_60.x > gsl_tmp_60.y), max(gsl_tmp_60.x, gsl_tmp_60.y) > gsl_tmp_60.z), max(max(gsl_tmp_60.x, gsl_tmp_60.y), gsl_tmp_60.z) < -1.0) + select(0.0, gsl_tmp_64 * max(gsl_tmp_60.x + 1.0, 0.0) + max(gsl_tmp_60.x + 1.0, 0.0) * gsl_tmp_64 + gsl_tmp_65 * max(gsl_tmp_60.y + 1.0, 0.0) + max(gsl_tmp_60.y + 1.0, 0.0) * gsl_tmp_65 + gsl_tmp_66 * max(gsl_tmp_60.z + 1.0, 0.0) + max(gsl_tmp_60.z + 1.0, 0.0) * gsl_tmp_66, gsl_tmp_63 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_63, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_63, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_70.z, select(gsl_tmp_70.y, gsl_tmp_70.x, gsl_tmp_68.x > gsl_tmp_68.y), max(gsl_tmp_68.x, gsl_tmp_68.y) > gsl_tmp_68.z), max(max(gsl_tmp_68.x, gsl_tmp_68.y), gsl_tmp_68.z) < -1.0) + select(0.0, gsl_tmp_72 * max(gsl_tmp_68.x + 1.0, 0.0) + max(gsl_tmp_68.x + 1.0, 0.0) * gsl_tmp_72 + gsl_tmp_73 * max(gsl_tmp_68.y + 1.0, 0.0) + max(gsl_tmp_68.y + 1.0, 0.0) * gsl_tmp_73 + gsl_tmp_74 * max(gsl_tmp_68.z + 1.0, 0.0) + max(gsl_tmp_68.z + 1.0, 0.0) * gsl_tmp_74, gsl_tmp_71 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_71, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_71, 0.000000000000000000000000000001)) > 0.0))))), vec3<f32>(select(0.0, select(gsl_tmp_15, gsl_tmp_14, gsl_tmp_6 > gsl_tmp_8 / sqrt(dot(gsl_tmp_4, gsl_tmp_4))), max(gsl_tmp_6, gsl_tmp_8 / sqrt(dot(gsl_tmp_4, gsl_tmp_4))) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_18 * max(gsl_tmp_6 + 0.0, 0.0) + max(gsl_tmp_6 + 0.0, 0.0) * gsl_tmp_18 + select(0.0, gsl_tmp_15, gsl_tmp_16 > 0.0) * max(gsl_tmp_16, 0.0) + max(gsl_tmp_16, 0.0) * select(0.0, gsl_tmp_15, gsl_tmp_16 > 0.0), gsl_tmp_17 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_17, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_17, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_31, gsl_tmp_30, gsl_tmp_22 > gsl_tmp_24 / sqrt(dot(gsl_tmp_20, gsl_tmp_20))), max(gsl_tmp_22, gsl_tmp_24 / sqrt(dot(gsl_tmp_20, gsl_tmp_20))) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_34 * max(gsl_tmp_22 + 0.0, 0.0) + max(gsl_tmp_22 + 0.0, 0.0) * gsl_tmp_34 + select(0.0, gsl_tmp_31, gsl_tmp_32 > 0.0) * max(gsl_tmp_32, 0.0) + max(gsl_tmp_32, 0.0) * select(0.0, gsl_tmp_31, gsl_tmp_32 > 0.0), gsl_tmp_33 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_33, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_33, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_47, gsl_tmp_46, gsl_tmp_38 > gsl_tmp_40 / sqrt(dot(gsl_tmp_36, gsl_tmp_36))), max(gsl_tmp_38, gsl_tmp_40 / sqrt(dot(gsl_tmp_36, gsl_tmp_36))) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_50 * max(gsl_tmp_38 + 0.0, 0.0) + max(gsl_tmp_38 + 0.0, 0.0) * gsl_tmp_50 + select(0.0, gsl_tmp_47, gsl_tmp_48 > 0.0) * max(gsl_tmp_48, 0.0) + max(gsl_tmp_48, 0.0) * select(0.0, gsl_tmp_47, gsl_tmp_48 > 0.0), gsl_tmp_49 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_49, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_49, 0.000000000000000000000000000001)) > 0.0))))), inDisc > 0.5);
    let material_bulk_wood_linseedOil = mat2x4<f32>(vec4<f32>(1.0, 0.99812025, 0.9884352, 4.0), vec4<f32>(1.0, 0.005, 0.91, 0.5));
    let spalting = gsl_param_34_25;
    let wormholes = gsl_param_35_26;
    let fungi = array<vec4<f32>, 5>(select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.106, 0.09, 0.078, 1.0), 0.0 == index), vec4<f32>(0.106, 0.09, 0.078, 1.0), 1.0 == index), vec4<f32>(0.106, 0.09, 0.078, 1.0), 2.0 == index), vec4<f32>(0.106, 0.09, 0.078, 1.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.106, 0.09, 0.078, 0.6), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.91, 0.886, 0.831, 1.0), 0.0 == index), vec4<f32>(0.91, 0.886, 0.831, 1.0), 1.0 == index), vec4<f32>(0.91, 0.886, 0.831, 1.0), 2.0 == index), vec4<f32>(0.91, 0.886, 0.831, 1.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.929, 0.902, 0.847, 0.8), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.89, 0.69, 0.643, 1.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.604, 0.353, 0.384, 1.0), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.49, 0.533, 0.576, 1.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.49, 0.533, 0.576, 1.0), 5.0 == index));
    let insects = mat3x4<f32>(select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.6, 0.67, 60.0, 0.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.522, 0.478, 0.408, 1.0), 0.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 4.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 5.0 == index), select(select(select(select(select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0 == index), vec4<f32>(1.2, 0.3, 0.0, 1.0), 1.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 2.0 == index), vec4<f32>(0.0, 0.0, 0.0, 0.0), 3.0 == index), vec4<f32>(2.4, 0.6, 1.0, 1.0), 4.0 == index), vec4<f32>(3.5, 0.15, 0.0, 1.5), 5.0 == index));
    let gsl_m = wood_speciesMaterial__lift2(p, number, stem, axis, look, 0.0, 150.0, normal, mat3x4<f32>(vec4<f32>(1.0, 180.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), material_bulk_wood_linseedOil, spalting, wormholes, fungi, insects, 0.474326, 0.425674, vec3<f32>(0.0, 0.0, 1.0), vec3<f32>(0.0, 0.0, 0.0), 1.0, 0.14222223, 0.08888889, 0.75455046, 2.0, 1.0230621, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.75455046, 0.08888889, 1.0, 1.046656, 0.09, 2.0, 1.0, 1.0, 1.0, 0.13259669, 0.474326, 1.0, 0.75455046, 0.08888889, 1.0, 1.046656, 0.09, 2.0, 1.0, 1.0, 1.0, 0.13259669, noiseTex); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0);
  }
  return gsl_material(vec4<f32>(0.5, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0);
}
var<private> gsl_vanishEye: vec4<f32>;
var<private> gsl_vanishView: vec4<f32>;
var<private> gsl_partNear: vec3<f32>;

fn gsl_vanish(lo: vec3<f32>, hi: vec3<f32>) -> vec4<f32> {
  if (gsl_vanishEye.w <= 0.0) { return vec4<f32>(1.0, 0.0, 1e10, 1e10); }
  let size = hi - lo;
  let dist = length(gsl_vanishEye.xyz - clamp(gsl_vanishEye.xyz, lo, hi));
  let pixel = gsl_vanishEye.w * mix(max(dist, 1.0), 1.0, gsl_vanishView.x);
  let edge = min(size.x, min(size.y, size.z));
  let px = edge / pixel;
  let w = smoothstep(gsl_vanishView.y, max(gsl_vanishView.z, gsl_vanishView.y + 1e-3), px);
  return vec4<f32>(w, (1.0 - w) * 0.5 * edge, px, edge);
}

fn gsl_boxDistance(q: vec3<f32>, lo: vec3<f32>, hi: vec3<f32>) -> f32 {
  return length(max(max(lo - q, q - hi), vec3<f32>(0.0)));
}

var<private> gsl_simpleDetail: f32 = 1.0;

var<private> gsl_dispDrawn: f32 = 0.0;

var<private> gsl_detailPw: f32 = 0.0;

const gsl_foldK = array<vec3<f32>, 8>(vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(1.0, 1.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), vec3<f32>(1.0, 0.0, 1.0), vec3<f32>(0.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0));

const gsl_foldK_2 = array<vec3<f32>, 18>(vec3<f32>(-1.0, -1.0, 0.0), vec3<f32>(0.0, -1.0, 0.0), vec3<f32>(1.0, -1.0, 0.0), vec3<f32>(-1.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(-1.0, 1.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(1.0, 1.0, 0.0), vec3<f32>(-1.0, -1.0, 1.0), vec3<f32>(0.0, -1.0, 1.0), vec3<f32>(1.0, -1.0, 1.0), vec3<f32>(-1.0, 0.0, 1.0), vec3<f32>(0.0, 0.0, 1.0), vec3<f32>(1.0, 0.0, 1.0), vec3<f32>(-1.0, 1.0, 1.0), vec3<f32>(0.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0));

const gsl_foldK_3 = array<vec2<f32>, 15>(vec2<f32>(-1.0, -2.0), vec2<f32>(0.0, -2.0), vec2<f32>(1.0, -2.0), vec2<f32>(-1.0, -1.0), vec2<f32>(0.0, -1.0), vec2<f32>(1.0, -1.0), vec2<f32>(-1.0, 0.0), vec2<f32>(0.0, 0.0), vec2<f32>(1.0, 0.0), vec2<f32>(-1.0, 1.0), vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 1.0), vec2<f32>(-1.0, 2.0), vec2<f32>(0.0, 2.0), vec2<f32>(1.0, 2.0));

struct gsl_struct {
  v_1 : f32,
  v_2 : f32,
}

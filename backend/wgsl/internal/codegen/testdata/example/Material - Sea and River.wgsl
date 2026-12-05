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

fn pattern_fadeDetail(size: f32, noiseTex: texture_3d<f32>) -> f32 {
  return 1.0 - pattern_mask(gsl_pw, 0.375 * size, 0.125 * size, noiseTex);
}

fn pattern_fadeTo(gsl_var_value: f32, mean: f32, size: f32, noiseTex: texture_3d<f32>) -> f32 {
  return mean + (gsl_var_value - mean) * pattern_fadeDetail(size, noiseTex);
}

fn color_linearToSrgbChannel(l: f32, noiseTex: texture_3d<f32>) -> f32 {
  return select(1.055 * pow(l, 0.41666666) - 0.055, l * 12.92, l <= 0.0031308);
}

fn color_gammaEncode(c: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(color_linearToSrgbChannel(c.x, noiseTex), color_linearToSrgbChannel(c.y, noiseTex), color_linearToSrgbChannel(c.z, noiseTex));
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

fn color_mixOklab__lift2(t: f32, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return color_oklab2rgb(gsl_lift1 + gsl_lift2 * t, noiseTex);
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

fn color_mixOklab__lift1(a: vec3<f32>, t: f32, gsl_lift1: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let la = color_rgb2oklab(a, noiseTex);
  return color_oklab2rgb(la + (gsl_lift1 - la) * t, noiseTex);
}

fn builtin_sphere(p: vec3<f32>, radius: f32, noiseTex: texture_3d<f32>) -> f32 {
  return length(p) - radius;
}

fn pattern_flowMix(a: f32, b: f32, weight: f32, noiseTex: texture_3d<f32>) -> f32 {
  return (weight * a + (1.0 - weight) * b) / sqrt(weight * weight + (1.0 - weight) * (1.0 - weight));
}

fn texture_reliefRoughness(roughness: f32, slope: f32, size: f32, noiseTex: texture_3d<f32>) -> f32 {
  return sqrt(roughness * roughness + (1.0 - pattern_fadeDetail(size, noiseTex) * gsl_dispDrawn) * slope * slope);
}

fn color_mixOklab(a: vec3<f32>, b: vec3<f32>, t: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let la = color_rgb2oklab(a, noiseTex);
  let lb = color_rgb2oklab(b, noiseTex);
  return color_oklab2rgb(la + (lb - la) * t, noiseTex);
}

fn builtin_intersectSharp(fields: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  return max(max(fields.x, fields.y), fields.z);
}

fn builtin_intersectRound(fields: vec3<f32>, radius: f32, noiseTex: texture_3d<f32>) -> f32 {
  let sharp = builtin_intersectSharp(fields, noiseTex);
  let sumOfSquares = 0.0 + max(fields.x + radius, 0.0) * max(fields.x + radius, 0.0) + max(fields.y + radius, 0.0) * max(fields.y + radius, 0.0) + max(fields.z + radius, 0.0) * max(fields.z + radius, 0.0);
  return min(sharp, 0.000000000000000000000000000001 - radius) + sqrt(max(sumOfSquares, 0.000000000000000000000000000001));
}

fn builtin_gcl_closure_intersectRound(fields: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  return builtin_intersectRound(fields, 0.0, noiseTex);
}

fn builtin_gcl_closure_boxCentered__lift1(p: vec3<f32>, center: vec3<f32>, gsl_lift1: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let d = abs(p - center) - gsl_lift1;
  let solid = builtin_gcl_closure_intersectRound(vec3<f32>(d.x, d.y, d.z), noiseTex);
  return solid;
}

fn builtin_gcl_closure_box__lift1(p: vec3<f32>, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  return builtin_gcl_closure_boxCentered__lift1(p, gsl_lift1, gsl_lift2, noiseTex);
}

fn builtin_box__lift1(p: vec3<f32>, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  return builtin_gcl_closure_box__lift1(p, gsl_lift1, gsl_lift2, noiseTex);
}

fn material_blend(a: mat4x4<f32>, b: mat4x4<f32>, t: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return mat4x4<f32>(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t);
}

fn material_make(rough: f32, metal: f32, index: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return mat4x4<f32>(vec4<f32>(rough, metal, index, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
}

fn material_withDisplacement(m: mat4x4<f32>, height: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let volume = m[2];
  return mat4x4<f32>(m[0], m[1], vec4<f32>(volume.x, volume.y, height, volume.w), m[3]);
}

fn material_translucent(m: mat4x4<f32>, transmission: f32, absorptionDistance: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let volume = m[2];
  return mat4x4<f32>(m[0], m[1], vec4<f32>(transmission, absorptionDistance, volume.z, volume.w), m[3]);
}

fn material_withTransmission(m: mat4x4<f32>, transmission: f32, absorptionDistance: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return material_translucent(m, transmission, absorptionDistance, noiseTex);
}

fn animated_riverRipple(q: vec3<f32>, size: f32, noiseTex: texture_3d<f32>) -> f32 {
  return noise_gradientLattice(q / size, noiseTex) + 0.5 * noise_gradientLattice(q / (0.45 * size) + vec3<f32>(31.0, 17.0, 5.0), noiseTex);
}

fn gcl_closure_gsl_anon(x: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(2.5, 0.8 * sin(x.y / 6.0), 0.0);
}

fn gsl_shapeParts(p: vec3<f32>, time: f32, gsl_param_11_27: f32, gsl_param_12_31: f32, gsl_param_16_27: f32, gsl_param_19_26: f32, noiseTex: texture_3d<f32>) -> array<f32, 2> {
  gsl_partNear = vec3<f32>(1e10, 1e10, 1e10);
  let windSpeed = gsl_param_11_27;
  let gsl_tmp_92 = 0.1 * windSpeed * windSpeed * 8.60337 / windSpeed * 8.60337 / windSpeed / 61.638046;
  let windAngle = gsl_param_12_31;
  let wind = vec3<f32>(cos(windAngle * 3.1415927 / 180.0), sin(windAngle * 3.1415927 / 180.0), 0.0);
  let choppiness = gsl_param_16_27;
  let gsl_tmp_93 = 0.0 + 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.5625 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.7225 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.9025 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.1025 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.44 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.96 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 2.89 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 4.41 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81;
  let gsl_tmp_94 = clamp(choppiness, 0.0, 1.0) / max(gsl_tmp_93, 1.0);
  let gsl_tmp_95 = vec3<f32>(0.0, 0.0, 0.0) + (normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917) * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.75 * 8.60337 / windSpeed * 0.75 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917, p) - 0.75 * 8.60337 / windSpeed * time + 0.0) + (normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396) * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.85 * 8.60337 / windSpeed * 0.85 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396, p) - 0.85 * 8.60337 / windSpeed * time + 2.1) + (normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022) * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.95 * 8.60337 / windSpeed * 0.95 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022, p) - 0.95 * 8.60337 / windSpeed * time + 4.4) + (normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414) * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.05 * 8.60337 / windSpeed * 1.05 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414, p) - 1.05 * 8.60337 / windSpeed * time + 1.3) + (normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552) * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.2 * 8.60337 / windSpeed * 1.2 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552, p) - 1.2 * 8.60337 / windSpeed * time + 5.2) + (normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726) * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.4 * 8.60337 / windSpeed * 1.4 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726, p) - 1.4 * 8.60337 / windSpeed * time + 3.3) + (normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767) * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.7 * 8.60337 / windSpeed * 1.7 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767, p) - 1.7 * 8.60337 / windSpeed * time + 0.7) + (normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804) * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(2.1 * 8.60337 / windSpeed * 2.1 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804, p) - 2.1 * 8.60337 / windSpeed * time + 2.9);
  let gsl_tmp_96 = 0.0 + 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.75 * 8.60337 / windSpeed * 0.75 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917, p + gsl_tmp_95) - 0.75 * 8.60337 / windSpeed * time + 0.0) + 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.85 * 8.60337 / windSpeed * 0.85 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396, p + gsl_tmp_95) - 0.85 * 8.60337 / windSpeed * time + 2.1) + 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.95 * 8.60337 / windSpeed * 0.95 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022, p + gsl_tmp_95) - 0.95 * 8.60337 / windSpeed * time + 4.4) + 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.05 * 8.60337 / windSpeed * 1.05 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414, p + gsl_tmp_95) - 1.05 * 8.60337 / windSpeed * time + 1.3) + 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.2 * 8.60337 / windSpeed * 1.2 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552, p + gsl_tmp_95) - 1.2 * 8.60337 / windSpeed * time + 5.2) + 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.4 * 8.60337 / windSpeed * 1.4 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726, p + gsl_tmp_95) - 1.4 * 8.60337 / windSpeed * time + 3.3) + 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.7 * 8.60337 / windSpeed * 1.7 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767, p + gsl_tmp_95) - 1.7 * 8.60337 / windSpeed * time + 0.7) + 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(2.1 * 8.60337 / windSpeed * 2.1 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804, p + gsl_tmp_95) - 2.1 * 8.60337 / windSpeed * time + 2.9);
  let seaHeight = gsl_tmp_96;
  let seaSlope = gsl_tmp_93 * (1.0 + gsl_tmp_94 * gsl_tmp_93);
  let sea = (builtin_sphere(p - vec3<f32>(-16.0, -0.0, 0.0), 12.0, noiseTex) - seaHeight) / (1.0 + seaSlope);
  let gsl_partLo = vec3<f32>(4.0, -12.0, -4.0);
  let gsl_partHi = vec3<f32>(28.0, 12.0, 4.0);
  let gsl_partBox = gsl_boxDistance(p, gsl_partLo, gsl_partHi);
  var gsl_part = gsl_partBox;
  if (gsl_vanishView.w <= 0.0 || gsl_partBox <= gsl_vanishView.w) {
    let gsl_partVanish = gsl_vanish(gsl_partLo, gsl_partHi);
    gsl_part = 1e10;
    if (gsl_partVanish.x > 0.0) { gsl_part = builtin_box__lift1(p - vec3<f32>(16.0, -0.0, 0.0), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(12.0, 12.0, 4.0), noiseTex) - 0.0 + gsl_partVanish.y; }
    if (abs(gsl_part) < gsl_partNear.x) { gsl_partNear = vec3<f32>(abs(gsl_part), gsl_partVanish.zw); }
  }
  let river = gsl_part;
  return array<f32, 2>(sea, river);
}

fn sdShape(p: vec3<f32>, time: f32, gsl_param_11_27: f32, gsl_param_12_31: f32, gsl_param_16_27: f32, gsl_param_19_26: f32, noiseTex: texture_3d<f32>) -> gsl_shape {
  let gsl_d = gsl_shapeParts(p, time, gsl_param_11_27, gsl_param_12_31, gsl_param_16_27, gsl_param_19_26, noiseTex);
  let gsl_s1 = gsl_shape(gsl_d[0], 1u);
  let gsl_s2 = gsl_shape(gsl_d[1], 2u);
  return gsl_min(gsl_s1, gsl_s2);
}
fn gsl_colorField(p: vec3<f32>, time: f32, gsl_colorIdx: u32, gsl_param_11_27: f32, gsl_param_12_31: f32, gsl_param_16_27: f32, gsl_param_19_26: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  if (gsl_colorIdx == 1u) {
    let windSpeed = gsl_param_11_27;
    let gsl_tmp_122 = vec3<f32>(0.2942459, -0.024305403, -0.06465217) + vec3<f32>(0.656123, 0.01909733, 0.06305345) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5);
    let gsl_tmp_123 = gsl_tmp_122.x + 0.39633778 * gsl_tmp_122.y + 0.21580376 * gsl_tmp_122.z;
    let gsl_tmp_124 = gsl_tmp_122.x - 0.105561346 * gsl_tmp_122.y - 0.06385417 * gsl_tmp_122.z;
    let gsl_tmp_125 = gsl_tmp_122.x - 0.08948418 * gsl_tmp_122.y - 1.2914855 * gsl_tmp_122.z;
    let gsl_tmp_126 = vec3<f32>(gsl_tmp_123 * gsl_tmp_123 * gsl_tmp_123, gsl_tmp_124 * gsl_tmp_124 * gsl_tmp_124, gsl_tmp_125 * gsl_tmp_125 * gsl_tmp_125);
    var gsl_simpleValue = color_gammaEncode(vec3<f32>(dot(vec3<f32>(4.0767417, -3.3077116, 0.23096994), gsl_tmp_126), dot(vec3<f32>(-1.268438, 2.6097574, -0.34131938), gsl_tmp_126), dot(vec3<f32>(-0.0041960864, -0.7034186, 1.7076147), gsl_tmp_126)), noiseTex);
    if (gsl_simpleDetail > 0.0) {
      let gsl_tmp_92 = 0.1 * windSpeed * windSpeed * 8.60337 / windSpeed * 8.60337 / windSpeed / 61.638046;
      let windAngle = gsl_param_12_31;
      let wind = vec3<f32>(cos(windAngle * 3.1415927 / 180.0), sin(windAngle * 3.1415927 / 180.0), 0.0);
      let choppiness = gsl_param_16_27;
      let gsl_tmp_93 = 0.0 + 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.5625 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.7225 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.9025 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.1025 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.44 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.96 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 2.89 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 4.41 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81;
      let gsl_tmp_94 = clamp(choppiness, 0.0, 1.0) / max(gsl_tmp_93, 1.0);
      let gsl_tmp_95 = vec3<f32>(0.0, 0.0, 0.0) + (normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917) * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.75 * 8.60337 / windSpeed * 0.75 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917, p) - 0.75 * 8.60337 / windSpeed * time + 0.0) + (normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396) * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.85 * 8.60337 / windSpeed * 0.85 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396, p) - 0.85 * 8.60337 / windSpeed * time + 2.1) + (normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022) * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.95 * 8.60337 / windSpeed * 0.95 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022, p) - 0.95 * 8.60337 / windSpeed * time + 4.4) + (normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414) * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.05 * 8.60337 / windSpeed * 1.05 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414, p) - 1.05 * 8.60337 / windSpeed * time + 1.3) + (normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552) * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.2 * 8.60337 / windSpeed * 1.2 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552, p) - 1.2 * 8.60337 / windSpeed * time + 5.2) + (normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726) * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.4 * 8.60337 / windSpeed * 1.4 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726, p) - 1.4 * 8.60337 / windSpeed * time + 3.3) + (normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767) * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.7 * 8.60337 / windSpeed * 1.7 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767, p) - 1.7 * 8.60337 / windSpeed * time + 0.7) + (normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804) * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(2.1 * 8.60337 / windSpeed * 2.1 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804, p) - 2.1 * 8.60337 / windSpeed * time + 2.9);
      let gsl_tmp_96 = 0.0 + 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.75 * 8.60337 / windSpeed * 0.75 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917, p + gsl_tmp_95) - 0.75 * 8.60337 / windSpeed * time + 0.0) + 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.85 * 8.60337 / windSpeed * 0.85 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396, p + gsl_tmp_95) - 0.85 * 8.60337 / windSpeed * time + 2.1) + 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.95 * 8.60337 / windSpeed * 0.95 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022, p + gsl_tmp_95) - 0.95 * 8.60337 / windSpeed * time + 4.4) + 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.05 * 8.60337 / windSpeed * 1.05 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414, p + gsl_tmp_95) - 1.05 * 8.60337 / windSpeed * time + 1.3) + 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.2 * 8.60337 / windSpeed * 1.2 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552, p + gsl_tmp_95) - 1.2 * 8.60337 / windSpeed * time + 5.2) + 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.4 * 8.60337 / windSpeed * 1.4 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726, p + gsl_tmp_95) - 1.4 * 8.60337 / windSpeed * time + 3.3) + 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.7 * 8.60337 / windSpeed * 1.7 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767, p + gsl_tmp_95) - 1.7 * 8.60337 / windSpeed * time + 0.7) + 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(2.1 * 8.60337 / windSpeed * 2.1 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804, p + gsl_tmp_95) - 2.1 * 8.60337 / windSpeed * time + 2.9);
      let gsl_tmp_97 = sqrt(0.0 + 0.5 * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed)) * gsl_tmp_92;
      let gsl_tmp_98 = 3.0819025 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92;
      let gsl_tmp_121 = sqrt(-2.0 * log(clamp(clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), 0.000001, 0.5)));
      let gsl_tmp_99 = pattern_mask(gsl_tmp_96 + 0.6 * gsl_tmp_97 * pattern_fadeTo(noise_gradientLattice((p - normalize(wind) * 9.81 / (8.60337 / windSpeed) * gsl_tmp_92 * time) / gsl_tmp_98 + vec3<f32>(13.0, 71.0, 5.0), noiseTex), 0.0, gsl_tmp_98, noiseTex), gsl_tmp_97 * (gsl_tmp_121 - (2.515517 + 0.802853 * gsl_tmp_121 + 0.010328 * gsl_tmp_121 * gsl_tmp_121) / (1.0 + 1.432788 * gsl_tmp_121 + 0.189269 * gsl_tmp_121 * gsl_tmp_121 + 0.001308 * gsl_tmp_121 * gsl_tmp_121 * gsl_tmp_121)), 0.3 * gsl_tmp_97, noiseTex);
      gsl_simpleValue = mix(gsl_simpleValue, color_mixOklab__lift1(color_mixOklab__lift2(0.5 * pattern_mask(gsl_tmp_96, gsl_tmp_97, gsl_tmp_97, noiseTex), vec3<f32>(0.27774504, -0.020378921, -0.067920335), vec3<f32>(0.20626076, -0.04908104, 0.04085196), noiseTex), gsl_tmp_99, vec3<f32>(0.95036894, -0.005208072, -0.0015987123), noiseTex), gsl_simpleDetail);
    }
    let seaColor = gsl_simpleValue;
    return vec4<f32>(seaColor, 1.0);
  }
  if (gsl_colorIdx == 2u) {
    let turbidity = gsl_param_19_26;
    let gsl_tmp_116 = vec3<f32>(0.36854938, -0.04843129, -0.022164032) + vec3<f32>(0.05757095, 0.05379556, 0.07194327) * turbidity;
    let gsl_tmp_117 = gsl_tmp_116.x + 0.39633778 * gsl_tmp_116.y + 0.21580376 * gsl_tmp_116.z;
    let gsl_tmp_118 = gsl_tmp_116.x - 0.105561346 * gsl_tmp_116.y - 0.06385417 * gsl_tmp_116.z;
    let gsl_tmp_119 = gsl_tmp_116.x - 0.08948418 * gsl_tmp_116.y - 1.2914855 * gsl_tmp_116.z;
    let gsl_tmp_120 = vec3<f32>(gsl_tmp_117 * gsl_tmp_117 * gsl_tmp_117, gsl_tmp_118 * gsl_tmp_118 * gsl_tmp_118, gsl_tmp_119 * gsl_tmp_119 * gsl_tmp_119);
    let gsl_tmp_36 = color_gammaEncode(vec3<f32>(dot(vec3<f32>(4.0767417, -3.3077116, 0.23096994), gsl_tmp_120), dot(vec3<f32>(-1.268438, 2.6097574, -0.34131938), gsl_tmp_120), dot(vec3<f32>(-0.0041960864, -0.7034186, 1.7076147), gsl_tmp_120)), noiseTex);
    var gsl_simpleValue_2 = color_mixOklab(gsl_tmp_36, color_mixOklab__lift1(gsl_tmp_36, 0.5, vec3<f32>(0.5153633, 0.0040272647, 0.041006744), noiseTex), 0.012, noiseTex);
    if (gsl_simpleDetail > 0.0) {
      let gsl_tmp_17 = gcl_closure_gsl_anon(p, noiseTex);
      let gsl_tmp_24 = gsl_tmp_17 * 1.2;
      let gsl_tmp_25 = time / 4.0;
      let gsl_tmp_26 = fract(gsl_tmp_25);
      let gsl_tmp_27 = floor(gsl_tmp_25);
      let gsl_tmp_28 = floor(gsl_tmp_25 + 0.5);
      let gsl_tmp_29 = pattern_flowMix(noise_gradientLattice((p - gsl_tmp_24 * 4.0 * gsl_tmp_26 + vec3<f32>(gsl_tmp_27 * 37.3, gsl_tmp_27 * 11.9, gsl_tmp_27 * 23.1)) / 3.0 + vec3<f32>(7.0, 3.0, 11.0), noiseTex), noise_gradientLattice((p - gsl_tmp_24 * 4.0 * fract(gsl_tmp_25 + 0.5) + vec3<f32>(gsl_tmp_28 * 37.3 + 17.7, gsl_tmp_28 * 11.9 + 5.3, gsl_tmp_28 * 23.1 + 29.9)) / 3.0 + vec3<f32>(7.0, 3.0, 11.0), noiseTex), 1.0 - abs(1.0 - 2.0 * gsl_tmp_26), noiseTex);
      let gsl_tmp_30 = pattern_mask(gsl_tmp_29, 0.35, 0.15, noiseTex);
      gsl_simpleValue_2 = mix(gsl_simpleValue_2, color_mixOklab(gsl_tmp_36, color_mixOklab__lift1(gsl_tmp_36, 0.5, vec3<f32>(0.5153633, 0.0040272647, 0.041006744), noiseTex), 0.3 * gsl_tmp_30, noiseTex), gsl_simpleDetail);
    }
    let riverColor = gsl_simpleValue_2;
    return vec4<f32>(riverColor, 1.0);
  }
  return vec4<f32>(0.0, 0.0, 0.0, 0.0);
}
fn gsl_materialField(p: vec3<f32>, time: f32, gsl_materialIdx: u32, gsl_param_11_27: f32, gsl_param_12_31: f32, gsl_param_16_27: f32, gsl_param_19_26: f32, noiseTex: texture_3d<f32>) -> gsl_material {
  if (gsl_materialIdx == 1u) {
    let windSpeed = gsl_param_11_27;
    let gsl_tmp_100 = mat4x4<f32>(vec4<f32>(sqrt(0.003 + 0.00512 * windSpeed), 0.0, 1.34, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    var gsl_simpleValue_3 = mat4x4<f32>(gsl_tmp_100[0] + (vec4<f32>(0.7, 0.0, 1.33, 0.0) - gsl_tmp_100[0]) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), gsl_tmp_100[1] + (vec4<f32>(0.0, 0.0, 0.0, 0.0) - gsl_tmp_100[1]) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), gsl_tmp_100[2] + (vec4<f32>(0.0, 0.0, 0.0, 0.0) - gsl_tmp_100[2]) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), gsl_tmp_100[3] + (vec4<f32>(0.0, 0.0, 0.0, 0.0) - gsl_tmp_100[3]) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5));
    if (gsl_simpleDetail > 0.0) {
      let gsl_tmp_92 = 0.1 * windSpeed * windSpeed * 8.60337 / windSpeed * 8.60337 / windSpeed / 61.638046;
      let windAngle = gsl_param_12_31;
      let wind = vec3<f32>(cos(windAngle * 3.1415927 / 180.0), sin(windAngle * 3.1415927 / 180.0), 0.0);
      let choppiness = gsl_param_16_27;
      let gsl_tmp_93 = 0.0 + 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.5625 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.7225 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.9025 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.1025 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.44 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.96 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 2.89 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 4.41 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81;
      let gsl_tmp_94 = clamp(choppiness, 0.0, 1.0) / max(gsl_tmp_93, 1.0);
      let gsl_tmp_95 = vec3<f32>(0.0, 0.0, 0.0) + (normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917) * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.75 * 8.60337 / windSpeed * 0.75 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917, p) - 0.75 * 8.60337 / windSpeed * time + 0.0) + (normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396) * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.85 * 8.60337 / windSpeed * 0.85 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396, p) - 0.85 * 8.60337 / windSpeed * time + 2.1) + (normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022) * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.95 * 8.60337 / windSpeed * 0.95 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022, p) - 0.95 * 8.60337 / windSpeed * time + 4.4) + (normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414) * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.05 * 8.60337 / windSpeed * 1.05 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414, p) - 1.05 * 8.60337 / windSpeed * time + 1.3) + (normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552) * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.2 * 8.60337 / windSpeed * 1.2 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552, p) - 1.2 * 8.60337 / windSpeed * time + 5.2) + (normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726) * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.4 * 8.60337 / windSpeed * 1.4 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726, p) - 1.4 * 8.60337 / windSpeed * time + 3.3) + (normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767) * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.7 * 8.60337 / windSpeed * 1.7 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767, p) - 1.7 * 8.60337 / windSpeed * time + 0.7) + (normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804) * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(2.1 * 8.60337 / windSpeed * 2.1 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804, p) - 2.1 * 8.60337 / windSpeed * time + 2.9);
      let gsl_tmp_96 = 0.0 + 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.75 * 8.60337 / windSpeed * 0.75 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917, p + gsl_tmp_95) - 0.75 * 8.60337 / windSpeed * time + 0.0) + 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.85 * 8.60337 / windSpeed * 0.85 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396, p + gsl_tmp_95) - 0.85 * 8.60337 / windSpeed * time + 2.1) + 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.95 * 8.60337 / windSpeed * 0.95 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022, p + gsl_tmp_95) - 0.95 * 8.60337 / windSpeed * time + 4.4) + 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.05 * 8.60337 / windSpeed * 1.05 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414, p + gsl_tmp_95) - 1.05 * 8.60337 / windSpeed * time + 1.3) + 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.2 * 8.60337 / windSpeed * 1.2 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552, p + gsl_tmp_95) - 1.2 * 8.60337 / windSpeed * time + 5.2) + 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.4 * 8.60337 / windSpeed * 1.4 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726, p + gsl_tmp_95) - 1.4 * 8.60337 / windSpeed * time + 3.3) + 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.7 * 8.60337 / windSpeed * 1.7 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767, p + gsl_tmp_95) - 1.7 * 8.60337 / windSpeed * time + 0.7) + 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(2.1 * 8.60337 / windSpeed * 2.1 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804, p + gsl_tmp_95) - 2.1 * 8.60337 / windSpeed * time + 2.9);
      let gsl_tmp_97 = sqrt(0.0 + 0.5 * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed)) * gsl_tmp_92;
      let gsl_tmp_98 = 3.0819025 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92;
      let gsl_tmp_121 = sqrt(-2.0 * log(clamp(clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), 0.000001, 0.5)));
      let gsl_tmp_99 = pattern_mask(gsl_tmp_96 + 0.6 * gsl_tmp_97 * pattern_fadeTo(noise_gradientLattice((p - normalize(wind) * 9.81 / (8.60337 / windSpeed) * gsl_tmp_92 * time) / gsl_tmp_98 + vec3<f32>(13.0, 71.0, 5.0), noiseTex), 0.0, gsl_tmp_98, noiseTex), gsl_tmp_97 * (gsl_tmp_121 - (2.515517 + 0.802853 * gsl_tmp_121 + 0.010328 * gsl_tmp_121 * gsl_tmp_121) / (1.0 + 1.432788 * gsl_tmp_121 + 0.189269 * gsl_tmp_121 * gsl_tmp_121 + 0.001308 * gsl_tmp_121 * gsl_tmp_121 * gsl_tmp_121)), 0.3 * gsl_tmp_97, noiseTex);
      let gsl_simpleFull = material_blend(mat4x4<f32>(vec4<f32>(sqrt(0.003 + 0.00512 * windSpeed), 0.0, 1.34, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), mat4x4<f32>(vec4<f32>(0.7, 0.0, 1.33, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), gsl_tmp_99, noiseTex);
      gsl_simpleValue_3 = mat4x4<f32>(mix(gsl_simpleValue_3[0], gsl_simpleFull[0], gsl_simpleDetail), mix(gsl_simpleValue_3[1], gsl_simpleFull[1], gsl_simpleDetail), mix(gsl_simpleValue_3[2], gsl_simpleFull[2], gsl_simpleDetail), mix(gsl_simpleValue_3[3], gsl_simpleFull[3], gsl_simpleDetail));
    }
    let seaMat = gsl_simpleValue_3;
    let gsl_m = material_withTransmission(seaMat, 0.6, 24.0, noiseTex); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0);
  }
  if (gsl_materialIdx == 2u) {
    var gsl_simpleValue_4 = mat4x4<f32>(vec4<f32>(0.5268227, 0.0, 1.33, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    if (gsl_simpleDetail > 0.0) {
      let gsl_tmp_17 = gcl_closure_gsl_anon(p, noiseTex);
      let gsl_tmp_24 = gsl_tmp_17 * 1.2;
      let gsl_tmp_25 = time / 4.0;
      let gsl_tmp_26 = fract(gsl_tmp_25);
      let gsl_tmp_27 = floor(gsl_tmp_25);
      let gsl_tmp_28 = floor(gsl_tmp_25 + 0.5);
      let gsl_tmp_29 = pattern_flowMix(noise_gradientLattice((p - gsl_tmp_24 * 4.0 * gsl_tmp_26 + vec3<f32>(gsl_tmp_27 * 37.3, gsl_tmp_27 * 11.9, gsl_tmp_27 * 23.1)) / 3.0 + vec3<f32>(7.0, 3.0, 11.0), noiseTex), noise_gradientLattice((p - gsl_tmp_24 * 4.0 * fract(gsl_tmp_25 + 0.5) + vec3<f32>(gsl_tmp_28 * 37.3 + 17.7, gsl_tmp_28 * 11.9 + 5.3, gsl_tmp_28 * 23.1 + 29.9)) / 3.0 + vec3<f32>(7.0, 3.0, 11.0), noiseTex), 1.0 - abs(1.0 - 2.0 * gsl_tmp_26), noiseTex);
      let gsl_tmp_30 = pattern_mask(gsl_tmp_29, 0.35, 0.15, noiseTex);
      let gsl_tmp_32 = 0.02 + 0.13 * (1.0 - gsl_tmp_30);
      let gsl_tmp_19 = gsl_tmp_17 * 2.0;
      let gsl_tmp_20 = time / 1.5;
      let gsl_tmp_21 = fract(gsl_tmp_20);
      let gsl_tmp_22 = floor(gsl_tmp_20);
      let gsl_tmp_23 = floor(gsl_tmp_20 + 0.5);
      let gsl_tmp_18 = max(length(gsl_tmp_17), 0.01);
      let gsl_tmp_31 = 6.2831855 * gsl_tmp_18 * gsl_tmp_18 / 9.81 * 2.0;
      let gsl_simpleFull_2 = material_withDisplacement(material_make(sqrt(texture_reliefRoughness(gsl_tmp_32 * gsl_tmp_32, 0.3 * (1.0 - gsl_tmp_30), 0.3, noiseTex)), 0.0, 1.33, noiseTex), 0.04 * (1.0 - gsl_tmp_30) * pattern_flowMix(animated_riverRipple(p - gsl_tmp_19 * 1.5 * gsl_tmp_21 + vec3<f32>(gsl_tmp_22 * 37.3, gsl_tmp_22 * 11.9, gsl_tmp_22 * 23.1), 0.3, noiseTex), animated_riverRipple(p - gsl_tmp_19 * 1.5 * fract(gsl_tmp_20 + 0.5) + vec3<f32>(gsl_tmp_23 * 37.3 + 17.7, gsl_tmp_23 * 11.9 + 5.3, gsl_tmp_23 * 23.1 + 29.9), 0.3, noiseTex), 1.0 - abs(1.0 - 2.0 * gsl_tmp_21), noiseTex) * (1.0 - pattern_mask(gsl_pw, 0.1125, 0.0375, noiseTex)) + 0.2 * gsl_tmp_29 * gsl_tmp_30 + 0.06 * gsl_tmp_31 * pattern_mask(gsl_tmp_18, 2.0, 0.5, noiseTex) * pattern_mask(noise_gradientLattice(p / (3.0 * gsl_tmp_31) + vec3<f32>(13.0, 5.0, 29.0), noiseTex), 0.0, 0.3, noiseTex) * sin(6.2831855 * dot(p, gsl_tmp_17 / gsl_tmp_18) / gsl_tmp_31), noiseTex);
      gsl_simpleValue_4 = mat4x4<f32>(mix(gsl_simpleValue_4[0], gsl_simpleFull_2[0], gsl_simpleDetail), mix(gsl_simpleValue_4[1], gsl_simpleFull_2[1], gsl_simpleDetail), mix(gsl_simpleValue_4[2], gsl_simpleFull_2[2], gsl_simpleDetail), mix(gsl_simpleValue_4[3], gsl_simpleFull_2[3], gsl_simpleDetail));
    }
    let riverMat = gsl_simpleValue_4;
    let gsl_m = riverMat; return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0);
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

const gsl_foldK = array<vec3<f32>, 8>(vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(1.0, 1.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), vec3<f32>(1.0, 0.0, 1.0), vec3<f32>(0.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0));

fn gsl_heights(p: vec3<f32>, time: f32, gsl_param_11_27: f32, gsl_param_12_31: f32, gsl_param_16_27: f32, gsl_param_19_26: f32, noiseTex: texture_3d<f32>) -> array<vec2<f32>, 2> {
  let windSpeed = gsl_param_11_27;
  let gsl_tmp_100 = mat4x4<f32>(vec4<f32>(sqrt(0.003 + 0.00512 * windSpeed), 0.0, 1.34, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
  let gsl_tmp_92 = 0.1 * windSpeed * windSpeed * 8.60337 / windSpeed * 8.60337 / windSpeed / 61.638046;
  let windAngle = gsl_param_12_31;
  let wind = vec3<f32>(cos(windAngle * 3.1415927 / 180.0), sin(windAngle * 3.1415927 / 180.0), 0.0);
  let choppiness = gsl_param_16_27;
  let gsl_tmp_93 = 0.0 + 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.5625 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.7225 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.9025 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.1025 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.44 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 1.96 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 2.89 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81 + 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 4.41 * 8.60337 / windSpeed * 8.60337 / windSpeed / 9.81;
  let gsl_tmp_94 = clamp(choppiness, 0.0, 1.0) / max(gsl_tmp_93, 1.0);
  let gsl_tmp_95 = vec3<f32>(0.0, 0.0, 0.0) + (normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917) * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.75 * 8.60337 / windSpeed * 0.75 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917, p) - 0.75 * 8.60337 / windSpeed * time + 0.0) + (normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396) * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.85 * 8.60337 / windSpeed * 0.85 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396, p) - 0.85 * 8.60337 / windSpeed * time + 2.1) + (normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022) * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(0.95 * 8.60337 / windSpeed * 0.95 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022, p) - 0.95 * 8.60337 / windSpeed * time + 4.4) + (normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414) * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.05 * 8.60337 / windSpeed * 1.05 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414, p) - 1.05 * 8.60337 / windSpeed * time + 1.3) + (normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552) * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.2 * 8.60337 / windSpeed * 1.2 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552, p) - 1.2 * 8.60337 / windSpeed * time + 5.2) + (normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726) * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.4 * 8.60337 / windSpeed * 1.4 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726, p) - 1.4 * 8.60337 / windSpeed * time + 3.3) + (normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767) * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(1.7 * 8.60337 / windSpeed * 1.7 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767, p) - 1.7 * 8.60337 / windSpeed * time + 0.7) + (normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804) * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * gsl_tmp_94 * sin(2.1 * 8.60337 / windSpeed * 2.1 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804, p) - 2.1 * 8.60337 / windSpeed * time + 2.9);
  let gsl_tmp_96 = 0.0 + 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.75 * 8.60337 / windSpeed * 0.75 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.99875027 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.04997917, p + gsl_tmp_95) - 0.75 * 8.60337 / windSpeed * time + 0.0) + 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.85 * 8.60337 / windSpeed * 0.85 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9689124 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.24740396, p + gsl_tmp_95) - 0.85 * 8.60337 / windSpeed * time + 2.1) + 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(0.95 * 8.60337 / windSpeed * 0.95 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9553365 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.29552022, p + gsl_tmp_95) - 0.95 * 8.60337 / windSpeed * time + 4.4) + 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.05 * 8.60337 / windSpeed * 1.05 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.9950042 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.099833414, p + gsl_tmp_95) - 1.05 * 8.60337 / windSpeed * time + 1.3) + 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.2 * 8.60337 / windSpeed * 1.2 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.90044713 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.43496552, p + gsl_tmp_95) - 1.2 * 8.60337 / windSpeed * time + 5.2) + 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.4 * 8.60337 / windSpeed * 1.4 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.8525245 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.52268726, p + gsl_tmp_95) - 1.4 * 8.60337 / windSpeed * time + 3.3) + 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(1.7 * 8.60337 / windSpeed * 1.7 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.7648422 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * 0.64421767, p + gsl_tmp_95) - 1.7 * 8.60337 / windSpeed * time + 0.7) + 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92 * cos(2.1 * 8.60337 / windSpeed * 2.1 * 8.60337 / windSpeed / 9.81 / gsl_tmp_92 * dot(normalize(wind) * 0.65998316 + normalize(cross(vec3<f32>(0.0, 0.0, 1.0), normalize(wind))) * -0.7512804, p + gsl_tmp_95) - 2.1 * 8.60337 / windSpeed * time + 2.9);
  let gsl_tmp_97 = sqrt(0.0 + 0.5 * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.1124366 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.17901805 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.2083856 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.23366776 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.2449585 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.22878098 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.18190278 / (8.60337 / windSpeed * 8.60337 / windSpeed) + 0.5 * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed) * 0.11966067 / (8.60337 / windSpeed * 8.60337 / windSpeed)) * gsl_tmp_92;
  let gsl_tmp_98 = 3.0819025 / (8.60337 / windSpeed * 8.60337 / windSpeed) * gsl_tmp_92;
  let gsl_tmp_121 = sqrt(-2.0 * log(clamp(clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), 0.000001, 0.5)));
  let gsl_tmp_99 = pattern_mask(gsl_tmp_96 + 0.6 * gsl_tmp_97 * pattern_fadeTo(noise_gradientLattice((p - normalize(wind) * 9.81 / (8.60337 / windSpeed) * gsl_tmp_92 * time) / gsl_tmp_98 + vec3<f32>(13.0, 71.0, 5.0), noiseTex), 0.0, gsl_tmp_98, noiseTex), gsl_tmp_97 * (gsl_tmp_121 - (2.515517 + 0.802853 * gsl_tmp_121 + 0.010328 * gsl_tmp_121 * gsl_tmp_121) / (1.0 + 1.432788 * gsl_tmp_121 + 0.189269 * gsl_tmp_121 * gsl_tmp_121 + 0.001308 * gsl_tmp_121 * gsl_tmp_121 * gsl_tmp_121)), 0.3 * gsl_tmp_97, noiseTex);
  var gsl_simpleValue_5 = mat4x4<f32>(gsl_tmp_100[0] + (vec4<f32>(0.7, 0.0, 1.33, 0.0) - gsl_tmp_100[0]) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), gsl_tmp_100[1] + (vec4<f32>(0.0, 0.0, 0.0, 0.0) - gsl_tmp_100[1]) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), gsl_tmp_100[2] + (vec4<f32>(0.0, 0.0, 0.0, 0.0) - gsl_tmp_100[2]) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5), gsl_tmp_100[3] + (vec4<f32>(0.0, 0.0, 0.0, 0.0) - gsl_tmp_100[3]) * 0.58 * clamp(0.00000384 * pow(windSpeed, 3.41), 0.000001, 0.5));
  if (gsl_simpleDetail > 0.0) {
    let gsl_simpleFull_3 = material_blend(mat4x4<f32>(vec4<f32>(sqrt(0.003 + 0.00512 * windSpeed), 0.0, 1.34, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), mat4x4<f32>(vec4<f32>(0.7, 0.0, 1.33, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), gsl_tmp_99, noiseTex);
    gsl_simpleValue_5 = mat4x4<f32>(mix(gsl_simpleValue_5[0], gsl_simpleFull_3[0], gsl_simpleDetail), mix(gsl_simpleValue_5[1], gsl_simpleFull_3[1], gsl_simpleDetail), mix(gsl_simpleValue_5[2], gsl_simpleFull_3[2], gsl_simpleDetail), mix(gsl_simpleValue_5[3], gsl_simpleFull_3[3], gsl_simpleDetail));
  }
  let seaMat = gsl_simpleValue_5;
  let gsl_tmp_17 = gcl_closure_gsl_anon(p, noiseTex);
  let gsl_tmp_24 = gsl_tmp_17 * 1.2;
  let gsl_tmp_25 = time / 4.0;
  let gsl_tmp_26 = fract(gsl_tmp_25);
  let gsl_tmp_27 = floor(gsl_tmp_25);
  let gsl_tmp_28 = floor(gsl_tmp_25 + 0.5);
  let gsl_tmp_29 = pattern_flowMix(noise_gradientLattice((p - gsl_tmp_24 * 4.0 * gsl_tmp_26 + vec3<f32>(gsl_tmp_27 * 37.3, gsl_tmp_27 * 11.9, gsl_tmp_27 * 23.1)) / 3.0 + vec3<f32>(7.0, 3.0, 11.0), noiseTex), noise_gradientLattice((p - gsl_tmp_24 * 4.0 * fract(gsl_tmp_25 + 0.5) + vec3<f32>(gsl_tmp_28 * 37.3 + 17.7, gsl_tmp_28 * 11.9 + 5.3, gsl_tmp_28 * 23.1 + 29.9)) / 3.0 + vec3<f32>(7.0, 3.0, 11.0), noiseTex), 1.0 - abs(1.0 - 2.0 * gsl_tmp_26), noiseTex);
  let gsl_tmp_30 = pattern_mask(gsl_tmp_29, 0.35, 0.15, noiseTex);
  let gsl_tmp_32 = 0.02 + 0.13 * (1.0 - gsl_tmp_30);
  let gsl_tmp_19 = gsl_tmp_17 * 2.0;
  let gsl_tmp_20 = time / 1.5;
  let gsl_tmp_21 = fract(gsl_tmp_20);
  let gsl_tmp_22 = floor(gsl_tmp_20);
  let gsl_tmp_23 = floor(gsl_tmp_20 + 0.5);
  let gsl_tmp_18 = max(length(gsl_tmp_17), 0.01);
  let gsl_tmp_31 = 6.2831855 * gsl_tmp_18 * gsl_tmp_18 / 9.81 * 2.0;
  var gsl_simpleValue_6 = mat4x4<f32>(vec4<f32>(0.5268227, 0.0, 1.33, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
  if (gsl_simpleDetail > 0.0) {
    let gsl_simpleFull_4 = material_withDisplacement(material_make(sqrt(texture_reliefRoughness(gsl_tmp_32 * gsl_tmp_32, 0.3 * (1.0 - gsl_tmp_30), 0.3, noiseTex)), 0.0, 1.33, noiseTex), 0.04 * (1.0 - gsl_tmp_30) * pattern_flowMix(animated_riverRipple(p - gsl_tmp_19 * 1.5 * gsl_tmp_21 + vec3<f32>(gsl_tmp_22 * 37.3, gsl_tmp_22 * 11.9, gsl_tmp_22 * 23.1), 0.3, noiseTex), animated_riverRipple(p - gsl_tmp_19 * 1.5 * fract(gsl_tmp_20 + 0.5) + vec3<f32>(gsl_tmp_23 * 37.3 + 17.7, gsl_tmp_23 * 11.9 + 5.3, gsl_tmp_23 * 23.1 + 29.9), 0.3, noiseTex), 1.0 - abs(1.0 - 2.0 * gsl_tmp_21), noiseTex) * (1.0 - pattern_mask(gsl_pw, 0.1125, 0.0375, noiseTex)) + 0.2 * gsl_tmp_29 * gsl_tmp_30 + 0.06 * gsl_tmp_31 * pattern_mask(gsl_tmp_18, 2.0, 0.5, noiseTex) * pattern_mask(noise_gradientLattice(p / (3.0 * gsl_tmp_31) + vec3<f32>(13.0, 5.0, 29.0), noiseTex), 0.0, 0.3, noiseTex) * sin(6.2831855 * dot(p, gsl_tmp_17 / gsl_tmp_18) / gsl_tmp_31), noiseTex);
    gsl_simpleValue_6 = mat4x4<f32>(mix(gsl_simpleValue_6[0], gsl_simpleFull_4[0], gsl_simpleDetail), mix(gsl_simpleValue_6[1], gsl_simpleFull_4[1], gsl_simpleDetail), mix(gsl_simpleValue_6[2], gsl_simpleFull_4[2], gsl_simpleDetail), mix(gsl_simpleValue_6[3], gsl_simpleFull_4[3], gsl_simpleDetail));
  }
  let riverMat = gsl_simpleValue_6;
  let gsl_v0 = material_withTransmission(seaMat, 0.6, 24.0, noiseTex)[2];
  let gsl_v1 = riverMat[2];
  return array<vec2<f32>, 2>(vec2<f32>(gsl_v0.z, gsl_v0.w), vec2<f32>(gsl_v1.z, gsl_v1.w));
}

fn gsl_sdShapeDisplaced(p: vec3<f32>, time: f32, gsl_dispK: f32, gsl_buildK: f32, gsl_param_11_27: f32, gsl_param_12_31: f32, gsl_param_16_27: f32, gsl_param_19_26: f32, noiseTex: texture_3d<f32>) -> gsl_shape {
  let gsl_d = gsl_shapeParts(p, time, gsl_param_11_27, gsl_param_12_31, gsl_param_16_27, gsl_param_19_26, noiseTex);
  let gsl_h = gsl_heights(p, time, gsl_param_11_27, gsl_param_12_31, gsl_param_16_27, gsl_param_19_26, noiseTex);
  let gsl_s1 = gsl_shape(gsl_d[0] - (gsl_h[0].x - gsl_h[0].y) * gsl_dispK - gsl_h[0].y * gsl_buildK, 1u);
  let gsl_s2 = gsl_shape(gsl_d[1] - (gsl_h[1].x - gsl_h[1].y) * gsl_dispK - gsl_h[1].y * gsl_buildK, 2u);
  return gsl_min(gsl_s1, gsl_s2);
}

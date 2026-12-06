fn gsl_floored(a: f32, n: f32) -> f32 {
  return a - n * floor(a / n);
}

fn material_roughnessFromGloss(gloss: f32, noiseTex: texture_3d<f32>) -> f32 {
  let g = clamp(gloss, 0.5, 90.0);
  return clamp(0.647 - 0.1243 * log(g) + 0.008 * log(1.0 - g / 91.5), 0.045, 1.0);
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

fn domain_axisAt__lift1(p: vec3<f32>, origin: vec3<f32>, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let d = p - origin;
  return vec3<f32>(dot(d, gsl_lift1), dot(d, gsl_lift2), dot(d, gsl_lift3));
}

fn color_linearToSrgbChannel(l: f32, noiseTex: texture_3d<f32>) -> f32 {
  return select(1.055 * pow(l, 0.41666666) - 0.055, l * 12.92, l <= 0.0031308);
}

fn color_gammaEncode(c: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(color_linearToSrgbChannel(c.x, noiseTex), color_linearToSrgbChannel(c.y, noiseTex), color_linearToSrgbChannel(c.z, noiseTex));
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

fn material_roughness(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let surface = m[0];
  return surface.x;
}

fn material_relief(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let volume = m[2];
  return volume.z - volume.w;
}

fn material_build(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let volume = m[2];
  return volume.w;
}

fn material_withRoughness(m: mat4x4<f32>, rough: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let surface = m[0];
  return mat4x4<f32>(vec4<f32>(rough, surface.y, surface.z, surface.w), m[1], m[2], m[3]);
}

fn material_lay(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let grooves = m[3];
  return grooves.xyz;
}

fn material_anisotropy(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let grooves = m[3];
  return grooves.w;
}

fn material_reliefDepth(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let surface = m[0];
  return surface.w;
}

fn material_withBuild(m: mat4x4<f32>, thickness: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let volume = m[2];
  return material_withDisplacement(mat4x4<f32>(m[0], m[1], vec4<f32>(volume.x, volume.y, volume.z, thickness), m[3]), volume.z - volume.w + thickness, noiseTex);
}

fn material_withReliefDepth(m: mat4x4<f32>, depth: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let surface = m[0];
  return mat4x4<f32>(vec4<f32>(surface.x, surface.y, surface.z, depth), m[1], m[2], m[3]);
}

fn builtin_differenceSharp(gsl_var_target: f32, tool: f32, noiseTex: texture_3d<f32>) -> f32 {
  return max(gsl_var_target, -tool);
}

fn gsl_remap(p: vec3<f32>, vector_zero: vec3<f32>, material_bulk_wood_whiteOakNumber: f32, vector_dirX: vec3<f32>, material_bulk_wood_defaultLook: vec3<f32>, material_bulk_wood_noStain: mat2x4<f32>, material_bulk_wood_unfinished: mat2x4<f32>, material_bulk_wood_whiteOakData: array<vec4<f32>, 12>, material_bulk_wood_stainUptake: array<vec4<f32>, 49>, material_bulk_wood_knotStyleData: array<vec4<f32>, 49>, noiseTex: texture_3d<f32>) -> vec4<f32> {
  let gsl_tmp_2 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0);
  let gsl_tmp_1 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_4 = select(0.0, gsl_tmp_2.x, gsl_tmp_1.x + 0.0 > 0.0);
  let gsl_tmp_5 = select(0.0, gsl_tmp_2.y, gsl_tmp_1.y + 0.0 > 0.0);
  let gsl_tmp_6 = select(0.0, gsl_tmp_2.z, gsl_tmp_1.z + 0.0 > 0.0);
  let gsl_tmp_3 = 0.0 + max(gsl_tmp_1.x + 0.0, 0.0) * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * max(gsl_tmp_1.z + 0.0, 0.0);
  let gsl_tmp_8 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0);
  let gsl_tmp_7 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_10 = select(0.0, gsl_tmp_8.x, gsl_tmp_7.x + 0.0 > 0.0);
  let gsl_tmp_11 = select(0.0, gsl_tmp_8.y, gsl_tmp_7.y + 0.0 > 0.0);
  let gsl_tmp_12 = select(0.0, gsl_tmp_8.z, gsl_tmp_7.z + 0.0 > 0.0);
  let gsl_tmp_9 = 0.0 + max(gsl_tmp_7.x + 0.0, 0.0) * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * max(gsl_tmp_7.z + 0.0, 0.0);
  let gsl_tmp_14 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0);
  let gsl_tmp_13 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_16 = select(0.0, gsl_tmp_14.x, gsl_tmp_13.x + 0.0 > 0.0);
  let gsl_tmp_17 = select(0.0, gsl_tmp_14.y, gsl_tmp_13.y + 0.0 > 0.0);
  let gsl_tmp_18 = select(0.0, gsl_tmp_14.z, gsl_tmp_13.z + 0.0 > 0.0);
  let gsl_tmp_15 = 0.0 + max(gsl_tmp_13.x + 0.0, 0.0) * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * max(gsl_tmp_13.z + 0.0, 0.0);
  let gsl_result_3 = wood_species__lift1__lift1(p, material_bulk_wood_whiteOakNumber, vec3<f32>(0.0, -25.0, -18.0), vector_dirX, material_bulk_wood_defaultLook, 0.0, 200.0, vec3<f32>(select(0.0, select(gsl_tmp_2.z, select(gsl_tmp_2.y, gsl_tmp_2.x, gsl_tmp_1.x > gsl_tmp_1.y), max(gsl_tmp_1.x, gsl_tmp_1.y) > gsl_tmp_1.z), max(max(gsl_tmp_1.x, gsl_tmp_1.y), gsl_tmp_1.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_4 * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.x + 0.0, 0.0) * gsl_tmp_4 + gsl_tmp_5 * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * gsl_tmp_5 + gsl_tmp_6 * max(gsl_tmp_1.z + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * gsl_tmp_6, gsl_tmp_3 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_8.z, select(gsl_tmp_8.y, gsl_tmp_8.x, gsl_tmp_7.x > gsl_tmp_7.y), max(gsl_tmp_7.x, gsl_tmp_7.y) > gsl_tmp_7.z), max(max(gsl_tmp_7.x, gsl_tmp_7.y), gsl_tmp_7.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_10 * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.x + 0.0, 0.0) * gsl_tmp_10 + gsl_tmp_11 * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * gsl_tmp_11 + gsl_tmp_12 * max(gsl_tmp_7.z + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * gsl_tmp_12, gsl_tmp_9 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_14.z, select(gsl_tmp_14.y, gsl_tmp_14.x, gsl_tmp_13.x > gsl_tmp_13.y), max(gsl_tmp_13.x, gsl_tmp_13.y) > gsl_tmp_13.z), max(max(gsl_tmp_13.x, gsl_tmp_13.y), gsl_tmp_13.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_16 * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.x + 0.0, 0.0) * gsl_tmp_16 + gsl_tmp_17 * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * gsl_tmp_17 + gsl_tmp_18 * max(gsl_tmp_13.z + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * gsl_tmp_18, gsl_tmp_15 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) > 0.0))))), mat3x4<f32>(vec4<f32>(2.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData[0], material_bulk_wood_whiteOakData[1], material_bulk_wood_whiteOakData[2], material_bulk_wood_whiteOakData[3], material_bulk_wood_whiteOakData[4], material_bulk_wood_whiteOakData[5], material_bulk_wood_whiteOakData[6], material_bulk_wood_whiteOakData[7], material_bulk_wood_whiteOakData[9], material_bulk_wood_whiteOakData[10], material_bulk_wood_stainUptake[0], material_bulk_wood_knotStyleData[0], vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), 1.0, 1.0, vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.3436103, 0.2281885, 0.13498056), vec3<f32>(0.27598056, 0.18306366, 0.10839698), vec3<f32>(0.16422884, 0.076245, 0.029197857), vec3<f32>(0.09752997, 0.06510197, 0.03831073), vec3<f32>(0.40779507, 0.27921206, 0.18137838), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 0.0), 0.3, noiseTex);
  let oakMat = gsl_result_3.v_1;
  let in1 = pattern_mask(p.x, -60.0, 0.05, noiseTex);
  let coat1Mat = material_blend(oakMat, coating_levelled__lift1(oakMat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in1, noiseTex);
  let in2 = pattern_mask(p.x, -40.0, 0.05, noiseTex);
  let coat2Mat = material_blend(coat1Mat, coating_levelled__lift1(coat1Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in2, noiseTex);
  let in3 = pattern_mask(p.x, -20.0, 0.05, noiseTex);
  let coat3Mat = material_blend(coat2Mat, coating_levelled__lift1(coat2Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in3, noiseTex);
  let in4 = pattern_mask(p.x, 0.0, 0.05, noiseTex);
  let coat4Mat = material_blend(coat3Mat, coating_levelled__lift1(coat3Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in4, noiseTex);
  let side = pattern_mask(-p.y, 0.0, 0.05, noiseTex);
  let coat5Mat = material_blend(coat4Mat, coating_levelled__lift1(coat4Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), side, noiseTex);
  return vec4<f32>(coat5Mat[2].z - coat5Mat[2].w - (coat4Mat[2].z - coat4Mat[2].w), coat5Mat[2].w - coat4Mat[2].w, coat4Mat[2].w, coat4Mat[2].z);
}

fn gsl_remap_2(p: vec3<f32>, vector_zero: vec3<f32>, material_bulk_wood_whiteOakNumber: f32, vector_dirX: vec3<f32>, material_bulk_wood_defaultLook: vec3<f32>, material_bulk_wood_noStain: mat2x4<f32>, material_bulk_wood_unfinished: mat2x4<f32>, material_bulk_wood_whiteOakData: array<vec4<f32>, 12>, material_bulk_wood_stainUptake: array<vec4<f32>, 49>, material_bulk_wood_knotStyleData: array<vec4<f32>, 49>, noiseTex: texture_3d<f32>) -> vec4<f32> {
  let gsl_tmp_2 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0);
  let gsl_tmp_1 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_4 = select(0.0, gsl_tmp_2.x, gsl_tmp_1.x + 0.0 > 0.0);
  let gsl_tmp_5 = select(0.0, gsl_tmp_2.y, gsl_tmp_1.y + 0.0 > 0.0);
  let gsl_tmp_6 = select(0.0, gsl_tmp_2.z, gsl_tmp_1.z + 0.0 > 0.0);
  let gsl_tmp_3 = 0.0 + max(gsl_tmp_1.x + 0.0, 0.0) * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * max(gsl_tmp_1.z + 0.0, 0.0);
  let gsl_tmp_8 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0);
  let gsl_tmp_7 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_10 = select(0.0, gsl_tmp_8.x, gsl_tmp_7.x + 0.0 > 0.0);
  let gsl_tmp_11 = select(0.0, gsl_tmp_8.y, gsl_tmp_7.y + 0.0 > 0.0);
  let gsl_tmp_12 = select(0.0, gsl_tmp_8.z, gsl_tmp_7.z + 0.0 > 0.0);
  let gsl_tmp_9 = 0.0 + max(gsl_tmp_7.x + 0.0, 0.0) * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * max(gsl_tmp_7.z + 0.0, 0.0);
  let gsl_tmp_14 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0);
  let gsl_tmp_13 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_16 = select(0.0, gsl_tmp_14.x, gsl_tmp_13.x + 0.0 > 0.0);
  let gsl_tmp_17 = select(0.0, gsl_tmp_14.y, gsl_tmp_13.y + 0.0 > 0.0);
  let gsl_tmp_18 = select(0.0, gsl_tmp_14.z, gsl_tmp_13.z + 0.0 > 0.0);
  let gsl_tmp_15 = 0.0 + max(gsl_tmp_13.x + 0.0, 0.0) * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * max(gsl_tmp_13.z + 0.0, 0.0);
  let gsl_result_3 = wood_species__lift1__lift1(p, material_bulk_wood_whiteOakNumber, vec3<f32>(0.0, -25.0, -18.0), vector_dirX, material_bulk_wood_defaultLook, 0.0, 200.0, vec3<f32>(select(0.0, select(gsl_tmp_2.z, select(gsl_tmp_2.y, gsl_tmp_2.x, gsl_tmp_1.x > gsl_tmp_1.y), max(gsl_tmp_1.x, gsl_tmp_1.y) > gsl_tmp_1.z), max(max(gsl_tmp_1.x, gsl_tmp_1.y), gsl_tmp_1.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_4 * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.x + 0.0, 0.0) * gsl_tmp_4 + gsl_tmp_5 * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * gsl_tmp_5 + gsl_tmp_6 * max(gsl_tmp_1.z + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * gsl_tmp_6, gsl_tmp_3 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_8.z, select(gsl_tmp_8.y, gsl_tmp_8.x, gsl_tmp_7.x > gsl_tmp_7.y), max(gsl_tmp_7.x, gsl_tmp_7.y) > gsl_tmp_7.z), max(max(gsl_tmp_7.x, gsl_tmp_7.y), gsl_tmp_7.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_10 * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.x + 0.0, 0.0) * gsl_tmp_10 + gsl_tmp_11 * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * gsl_tmp_11 + gsl_tmp_12 * max(gsl_tmp_7.z + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * gsl_tmp_12, gsl_tmp_9 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_14.z, select(gsl_tmp_14.y, gsl_tmp_14.x, gsl_tmp_13.x > gsl_tmp_13.y), max(gsl_tmp_13.x, gsl_tmp_13.y) > gsl_tmp_13.z), max(max(gsl_tmp_13.x, gsl_tmp_13.y), gsl_tmp_13.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_16 * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.x + 0.0, 0.0) * gsl_tmp_16 + gsl_tmp_17 * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * gsl_tmp_17 + gsl_tmp_18 * max(gsl_tmp_13.z + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * gsl_tmp_18, gsl_tmp_15 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) > 0.0))))), mat3x4<f32>(vec4<f32>(2.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData[0], material_bulk_wood_whiteOakData[1], material_bulk_wood_whiteOakData[2], material_bulk_wood_whiteOakData[3], material_bulk_wood_whiteOakData[4], material_bulk_wood_whiteOakData[5], material_bulk_wood_whiteOakData[6], material_bulk_wood_whiteOakData[7], material_bulk_wood_whiteOakData[9], material_bulk_wood_whiteOakData[10], material_bulk_wood_stainUptake[0], material_bulk_wood_knotStyleData[0], vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), 1.0, 1.0, vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.3436103, 0.2281885, 0.13498056), vec3<f32>(0.27598056, 0.18306366, 0.10839698), vec3<f32>(0.16422884, 0.076245, 0.029197857), vec3<f32>(0.09752997, 0.06510197, 0.03831073), vec3<f32>(0.40779507, 0.27921206, 0.18137838), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 0.0), 0.3, noiseTex);
  let oakMat = gsl_result_3.v_1;
  let in1 = pattern_mask(p.x, -60.0, 0.05, noiseTex);
  let coat1Mat = material_blend(oakMat, coating_levelled__lift1(oakMat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in1, noiseTex);
  let in2 = pattern_mask(p.x, -40.0, 0.05, noiseTex);
  let coat2Mat = material_blend(coat1Mat, coating_levelled__lift1(coat1Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in2, noiseTex);
  let in3 = pattern_mask(p.x, -20.0, 0.05, noiseTex);
  let coat3Mat = material_blend(coat2Mat, coating_levelled__lift1(coat2Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in3, noiseTex);
  return vec4<f32>(coat3Mat[2].w, coat3Mat[2].z, coat2Mat[2].w, coat2Mat[2].z);
}

fn gsl_remap_3(p: vec3<f32>, vector_zero: vec3<f32>, material_bulk_wood_whiteOakNumber: f32, vector_dirX: vec3<f32>, material_bulk_wood_defaultLook: vec3<f32>, material_bulk_wood_noStain: mat2x4<f32>, material_bulk_wood_unfinished: mat2x4<f32>, material_bulk_wood_whiteOakData: array<vec4<f32>, 12>, material_bulk_wood_stainUptake: array<vec4<f32>, 49>, material_bulk_wood_knotStyleData: array<vec4<f32>, 49>, noiseTex: texture_3d<f32>) -> vec4<f32> {
  let gsl_tmp_2 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0);
  let gsl_tmp_1 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_4 = select(0.0, gsl_tmp_2.x, gsl_tmp_1.x + 0.0 > 0.0);
  let gsl_tmp_5 = select(0.0, gsl_tmp_2.y, gsl_tmp_1.y + 0.0 > 0.0);
  let gsl_tmp_6 = select(0.0, gsl_tmp_2.z, gsl_tmp_1.z + 0.0 > 0.0);
  let gsl_tmp_3 = 0.0 + max(gsl_tmp_1.x + 0.0, 0.0) * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * max(gsl_tmp_1.z + 0.0, 0.0);
  let gsl_tmp_8 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0);
  let gsl_tmp_7 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_10 = select(0.0, gsl_tmp_8.x, gsl_tmp_7.x + 0.0 > 0.0);
  let gsl_tmp_11 = select(0.0, gsl_tmp_8.y, gsl_tmp_7.y + 0.0 > 0.0);
  let gsl_tmp_12 = select(0.0, gsl_tmp_8.z, gsl_tmp_7.z + 0.0 > 0.0);
  let gsl_tmp_9 = 0.0 + max(gsl_tmp_7.x + 0.0, 0.0) * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * max(gsl_tmp_7.z + 0.0, 0.0);
  let gsl_tmp_14 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0);
  let gsl_tmp_13 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
  let gsl_tmp_16 = select(0.0, gsl_tmp_14.x, gsl_tmp_13.x + 0.0 > 0.0);
  let gsl_tmp_17 = select(0.0, gsl_tmp_14.y, gsl_tmp_13.y + 0.0 > 0.0);
  let gsl_tmp_18 = select(0.0, gsl_tmp_14.z, gsl_tmp_13.z + 0.0 > 0.0);
  let gsl_tmp_15 = 0.0 + max(gsl_tmp_13.x + 0.0, 0.0) * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * max(gsl_tmp_13.z + 0.0, 0.0);
  let gsl_result_3 = wood_species__lift1__lift1(p, material_bulk_wood_whiteOakNumber, vec3<f32>(0.0, -25.0, -18.0), vector_dirX, material_bulk_wood_defaultLook, 0.0, 200.0, vec3<f32>(select(0.0, select(gsl_tmp_2.z, select(gsl_tmp_2.y, gsl_tmp_2.x, gsl_tmp_1.x > gsl_tmp_1.y), max(gsl_tmp_1.x, gsl_tmp_1.y) > gsl_tmp_1.z), max(max(gsl_tmp_1.x, gsl_tmp_1.y), gsl_tmp_1.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_4 * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.x + 0.0, 0.0) * gsl_tmp_4 + gsl_tmp_5 * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * gsl_tmp_5 + gsl_tmp_6 * max(gsl_tmp_1.z + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * gsl_tmp_6, gsl_tmp_3 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_8.z, select(gsl_tmp_8.y, gsl_tmp_8.x, gsl_tmp_7.x > gsl_tmp_7.y), max(gsl_tmp_7.x, gsl_tmp_7.y) > gsl_tmp_7.z), max(max(gsl_tmp_7.x, gsl_tmp_7.y), gsl_tmp_7.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_10 * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.x + 0.0, 0.0) * gsl_tmp_10 + gsl_tmp_11 * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * gsl_tmp_11 + gsl_tmp_12 * max(gsl_tmp_7.z + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * gsl_tmp_12, gsl_tmp_9 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_14.z, select(gsl_tmp_14.y, gsl_tmp_14.x, gsl_tmp_13.x > gsl_tmp_13.y), max(gsl_tmp_13.x, gsl_tmp_13.y) > gsl_tmp_13.z), max(max(gsl_tmp_13.x, gsl_tmp_13.y), gsl_tmp_13.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_16 * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.x + 0.0, 0.0) * gsl_tmp_16 + gsl_tmp_17 * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * gsl_tmp_17 + gsl_tmp_18 * max(gsl_tmp_13.z + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * gsl_tmp_18, gsl_tmp_15 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) > 0.0))))), mat3x4<f32>(vec4<f32>(2.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData[0], material_bulk_wood_whiteOakData[1], material_bulk_wood_whiteOakData[2], material_bulk_wood_whiteOakData[3], material_bulk_wood_whiteOakData[4], material_bulk_wood_whiteOakData[5], material_bulk_wood_whiteOakData[6], material_bulk_wood_whiteOakData[7], material_bulk_wood_whiteOakData[9], material_bulk_wood_whiteOakData[10], material_bulk_wood_stainUptake[0], material_bulk_wood_knotStyleData[0], vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), 1.0, 1.0, vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.3436103, 0.2281885, 0.13498056), vec3<f32>(0.27598056, 0.18306366, 0.10839698), vec3<f32>(0.16422884, 0.076245, 0.029197857), vec3<f32>(0.09752997, 0.06510197, 0.03831073), vec3<f32>(0.40779507, 0.27921206, 0.18137838), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 0.0), 0.3, noiseTex);
  let oakMat = gsl_result_3.v_1;
  let in1 = pattern_mask(p.x, -60.0, 0.05, noiseTex);
  let coat1Mat = material_blend(oakMat, coating_levelled__lift1(oakMat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in1, noiseTex);
  return vec4<f32>(coat1Mat[2].w, coat1Mat[2].z, oakMat[2].w, oakMat[2].z);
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

fn builtin_axis__lift1(p: vec3<f32>, origin: vec3<f32>, gsl_lift1: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let offset = p - origin;
  let along = dot(offset, gsl_lift1);
  let perp = offset - gsl_lift1 * along;
  return length(perp);
}

fn color_mixOklab__lift1(a: vec3<f32>, t: f32, gsl_lift1: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let la = color_rgb2oklab(a, noiseTex);
  return color_oklab2rgb(la + (gsl_lift1 - la) * t, noiseTex);
}

fn material_blend(a: mat4x4<f32>, b: mat4x4<f32>, t: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return mat4x4<f32>(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t);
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

fn wood_speciesSurfaceRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.3, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.3, 0.2, 0.0, 0.0), vec4<f32>(0.25, 0.15, 0.0, 0.0), vec4<f32>(0.35, 0.6, 120.0, 0.0), vec4<f32>(0.45, 0.8, 0.0, 0.3), vec4<f32>(0.5, 0.8, 450.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.45, 0.4, 0.0, 0.0), vec4<f32>(0.4, 0.2, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.4, 0.2, 0.0, 0.0), vec4<f32>(0.45, 0.6, 250.0, 0.0), vec4<f32>(0.45, 0.8, 300.0, 0.0), vec4<f32>(0.45, 0.4, 0.0, 0.0), vec4<f32>(0.45, 0.25, 0.0, 0.0), vec4<f32>(0.45, 0.25, 0.0, 0.0), vec4<f32>(0.4, 0.3, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.45, 0.4, 0.0, 0.0), vec4<f32>(0.45, 0.35, 0.0, 0.0), vec4<f32>(0.35, 0.25, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.45, 0.3, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), vec4<f32>(0.4, 0.25, 0.0, 0.0), vec4<f32>(0.45, 0.3, 0.0, 0.0), vec4<f32>(0.45, 0.8, 550.0, 0.2), vec4<f32>(0.5, 0.8, 350.0, 0.0), vec4<f32>(0.4, 0.5, 150.0, 0.0), vec4<f32>(0.35, 0.2, 0.0, 0.0), noiseTex);
}

fn wood_speciesBandRow(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 1.5), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.25, 0.3, 0.6, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.7), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.4), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 4.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.25, 0.3, 0.5, 0.5), vec4<f32>(0.25, 0.3, 0.5, 0.5), vec4<f32>(0.25, 0.25, 0.4, 0.5), vec4<f32>(0.05, 0.4, 0.7, 0.5), vec4<f32>(0.05, 0.4, 0.7, 4.0), vec4<f32>(0.05, 0.4, 0.7, 0.5), vec4<f32>(0.3, 0.35, 0.5, 0.3), vec4<f32>(0.0, 0.0, 0.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.3), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 6.0), vec4<f32>(0.0, 0.0, 0.0, 2.0), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 3.0), noiseTex);
}

fn wood_speciesKnotStyle(number: f32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  return wood_pickSpecies(number, vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.3, 0.5), vec4<f32>(6.0, 2.0, 0.4, 0.0), vec4<f32>(6.0, 0.0, 0.7, 0.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(6.0, 0.0, 0.4, 1.0), vec4<f32>(6.0, 0.0, 0.4, 0.5), vec4<f32>(4.0, 0.0, 0.55, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.31, 0.0), vec4<f32>(4.0, 0.0, 0.4, 1.0), vec4<f32>(4.0, 0.0, 0.5, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), noiseTex);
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
  let gsl_tmp_20 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 0.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 0.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_25 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_20.y - 0.5)) * spacing);
  let gsl_tmp_23 = (0.0 + 0.6 * gsl_tmp_20.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_24 = vec2<f32>(cos(gsl_tmp_23), sin(gsl_tmp_23));
  let gsl_tmp_26 = max(dot(gsl_tmp_25.xy, gsl_tmp_24), 0.0);
  let gsl_tmp_27 = length(gsl_tmp_25.xy - gsl_tmp_24 * gsl_tmp_26);
  let gsl_tmp_21 = 1.0 + 0.6 * gsl_tmp_20.z * gsl_tmp_20.z;
  let gsl_tmp_22 = style.z * (0.34 + 1.2 * (min(gsl_tmp_21, 1.0) - 0.45));
  let gsl_tmp_28 = gsl_tmp_22 / (1.0 + gsl_tmp_26 / 60.0);
  let gsl_tmp_29 = (gsl_tmp_25.z - gsl_tmp_22 * 60.0 * log(1.0 + gsl_tmp_26 / 60.0)) / sqrt(1.0 + gsl_tmp_28 * gsl_tmp_28);
  let gsl_tmp_30 = sqrt(gsl_tmp_27 * gsl_tmp_27 + gsl_tmp_29 * gsl_tmp_29);
  let gsl_tmp_31 = select(1000.0, min(1000.0, (gsl_tmp_30 + 4.0 * max(gsl_tmp_30 - 12.5 * gsl_tmp_21, 0.0)) / (ringWidth * branchRate)), 0.0 < style.x);
  let gsl_tmp_32 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 7.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 7.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_37 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_32.y - 0.5)) * spacing);
  let gsl_tmp_35 = (1.0 + 0.6 * gsl_tmp_32.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_36 = vec2<f32>(cos(gsl_tmp_35), sin(gsl_tmp_35));
  let gsl_tmp_38 = max(dot(gsl_tmp_37.xy, gsl_tmp_36), 0.0);
  let gsl_tmp_39 = length(gsl_tmp_37.xy - gsl_tmp_36 * gsl_tmp_38);
  let gsl_tmp_33 = 0.45 + 0.4 * gsl_tmp_32.z;
  let gsl_tmp_34 = style.z * (0.34 + 1.2 * (min(gsl_tmp_33, 1.0) - 0.45));
  let gsl_tmp_40 = gsl_tmp_34 / (1.0 + gsl_tmp_38 / 60.0);
  let gsl_tmp_41 = (gsl_tmp_37.z - gsl_tmp_34 * 60.0 * log(1.0 + gsl_tmp_38 / 60.0)) / sqrt(1.0 + gsl_tmp_40 * gsl_tmp_40);
  let gsl_tmp_42 = sqrt(gsl_tmp_39 * gsl_tmp_39 + gsl_tmp_41 * gsl_tmp_41);
  let gsl_tmp_43 = select(gsl_tmp_31, min(gsl_tmp_31, (gsl_tmp_42 + 4.0 * max(gsl_tmp_42 - 12.5 * gsl_tmp_33, 0.0)) / (ringWidth * branchRate)), 1.0 < style.x);
  let gsl_tmp_44 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 14.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 14.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_49 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_44.y - 0.5)) * spacing);
  let gsl_tmp_47 = (2.0 + 0.6 * gsl_tmp_44.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_48 = vec2<f32>(cos(gsl_tmp_47), sin(gsl_tmp_47));
  let gsl_tmp_50 = max(dot(gsl_tmp_49.xy, gsl_tmp_48), 0.0);
  let gsl_tmp_51 = length(gsl_tmp_49.xy - gsl_tmp_48 * gsl_tmp_50);
  let gsl_tmp_45 = 0.45 + 0.4 * gsl_tmp_44.z;
  let gsl_tmp_46 = style.z * (0.34 + 1.2 * (min(gsl_tmp_45, 1.0) - 0.45));
  let gsl_tmp_52 = gsl_tmp_46 / (1.0 + gsl_tmp_50 / 60.0);
  let gsl_tmp_53 = (gsl_tmp_49.z - gsl_tmp_46 * 60.0 * log(1.0 + gsl_tmp_50 / 60.0)) / sqrt(1.0 + gsl_tmp_52 * gsl_tmp_52);
  let gsl_tmp_54 = sqrt(gsl_tmp_51 * gsl_tmp_51 + gsl_tmp_53 * gsl_tmp_53);
  let gsl_tmp_55 = select(gsl_tmp_43, min(gsl_tmp_43, (gsl_tmp_54 + 4.0 * max(gsl_tmp_54 - 12.5 * gsl_tmp_45, 0.0)) / (ringWidth * branchRate)), 2.0 < style.x);
  let gsl_tmp_56 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 21.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 21.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_61 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_56.y - 0.5)) * spacing);
  let gsl_tmp_59 = (3.0 + 0.6 * gsl_tmp_56.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_60 = vec2<f32>(cos(gsl_tmp_59), sin(gsl_tmp_59));
  let gsl_tmp_62 = max(dot(gsl_tmp_61.xy, gsl_tmp_60), 0.0);
  let gsl_tmp_63 = length(gsl_tmp_61.xy - gsl_tmp_60 * gsl_tmp_62);
  let gsl_tmp_57 = 0.45 + 0.4 * gsl_tmp_56.z;
  let gsl_tmp_58 = style.z * (0.34 + 1.2 * (min(gsl_tmp_57, 1.0) - 0.45));
  let gsl_tmp_64 = gsl_tmp_58 / (1.0 + gsl_tmp_62 / 60.0);
  let gsl_tmp_65 = (gsl_tmp_61.z - gsl_tmp_58 * 60.0 * log(1.0 + gsl_tmp_62 / 60.0)) / sqrt(1.0 + gsl_tmp_64 * gsl_tmp_64);
  let gsl_tmp_66 = sqrt(gsl_tmp_63 * gsl_tmp_63 + gsl_tmp_65 * gsl_tmp_65);
  let gsl_tmp_67 = select(gsl_tmp_55, min(gsl_tmp_55, (gsl_tmp_66 + 4.0 * max(gsl_tmp_66 - 12.5 * gsl_tmp_57, 0.0)) / (ringWidth * branchRate)), 3.0 < style.x);
  let gsl_tmp_68 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 28.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 28.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_73 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_68.y - 0.5)) * spacing);
  let gsl_tmp_71 = (4.0 + 0.6 * gsl_tmp_68.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_72 = vec2<f32>(cos(gsl_tmp_71), sin(gsl_tmp_71));
  let gsl_tmp_74 = max(dot(gsl_tmp_73.xy, gsl_tmp_72), 0.0);
  let gsl_tmp_75 = length(gsl_tmp_73.xy - gsl_tmp_72 * gsl_tmp_74);
  let gsl_tmp_69 = 0.45 + 0.4 * gsl_tmp_68.z;
  let gsl_tmp_70 = style.z * (0.34 + 1.2 * (min(gsl_tmp_69, 1.0) - 0.45));
  let gsl_tmp_76 = gsl_tmp_70 / (1.0 + gsl_tmp_74 / 60.0);
  let gsl_tmp_77 = (gsl_tmp_73.z - gsl_tmp_70 * 60.0 * log(1.0 + gsl_tmp_74 / 60.0)) / sqrt(1.0 + gsl_tmp_76 * gsl_tmp_76);
  let gsl_tmp_78 = sqrt(gsl_tmp_75 * gsl_tmp_75 + gsl_tmp_77 * gsl_tmp_77);
  let gsl_tmp_79 = select(gsl_tmp_67, min(gsl_tmp_67, (gsl_tmp_78 + 4.0 * max(gsl_tmp_78 - 12.5 * gsl_tmp_69, 0.0)) / (ringWidth * branchRate)), 4.0 < style.x);
  let gsl_tmp_80 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 35.0 + seed, 2.0 * whorl + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 35.0 + seed, 2.0 * whorl + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_85 = local - vec3<f32>(0.0, 0.0, (whorl + style.w * (gsl_tmp_80.y - 0.5)) * spacing);
  let gsl_tmp_83 = (5.0 + 0.6 * gsl_tmp_80.x) * 6.2831855 / max(style.x, 1.0);
  let gsl_tmp_84 = vec2<f32>(cos(gsl_tmp_83), sin(gsl_tmp_83));
  let gsl_tmp_86 = max(dot(gsl_tmp_85.xy, gsl_tmp_84), 0.0);
  let gsl_tmp_87 = length(gsl_tmp_85.xy - gsl_tmp_84 * gsl_tmp_86);
  let gsl_tmp_81 = 0.45 + 0.4 * gsl_tmp_80.z;
  let gsl_tmp_82 = style.z * (0.34 + 1.2 * (min(gsl_tmp_81, 1.0) - 0.45));
  let gsl_tmp_88 = gsl_tmp_82 / (1.0 + gsl_tmp_86 / 60.0);
  let gsl_tmp_89 = (gsl_tmp_85.z - gsl_tmp_82 * 60.0 * log(1.0 + gsl_tmp_86 / 60.0)) / sqrt(1.0 + gsl_tmp_88 * gsl_tmp_88);
  let gsl_tmp_90 = sqrt(gsl_tmp_87 * gsl_tmp_87 + gsl_tmp_89 * gsl_tmp_89);
  return select(gsl_tmp_79, min(gsl_tmp_79, (gsl_tmp_90 + 4.0 * max(gsl_tmp_90 - 12.5 * gsl_tmp_81, 0.0)) / (ringWidth * branchRate)), 5.0 < style.x);
}

fn wood_interTime(local: vec3<f32>, whorl: f32, ringWidth: f32, spacing: f32, branchRate: f32, seed: f32, count: f32, noiseTex: texture_3d<f32>) -> f32 {
  let gsl_tmp_91 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 101.0 + seed, 3.0 * whorl + 5.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 101.0 + seed, 3.0 * whorl + 5.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_93 = local - vec3<f32>(0.0, 0.0, (whorl + 0.2 + 0.6 * gsl_tmp_91.y) * spacing);
  let gsl_tmp_92 = vec2<f32>(cos(6.2831855 * gsl_tmp_91.x), sin(6.2831855 * gsl_tmp_91.x));
  let gsl_tmp_94 = max(dot(gsl_tmp_93.xy, gsl_tmp_92), 0.0);
  let gsl_tmp_95 = length(gsl_tmp_93.xy - gsl_tmp_92 * gsl_tmp_94);
  let gsl_tmp_96 = (gsl_tmp_93.z - 0.1 * gsl_tmp_94) / 1.005;
  let gsl_tmp_97 = sqrt(gsl_tmp_95 * gsl_tmp_95 + gsl_tmp_96 * gsl_tmp_96);
  let gsl_tmp_98 = select(1000.0, min(1000.0, (gsl_tmp_97 + 4.0 * max(gsl_tmp_97 - 3.5 - 2.0 * gsl_tmp_91.z, 0.0)) / (ringWidth * branchRate)), 0.0 < count);
  let gsl_tmp_99 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(whorl, whorl + 114.0 + seed, 3.0 * whorl + 5.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(whorl, whorl + 114.0 + seed, 3.0 * whorl + 5.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_101 = local - vec3<f32>(0.0, 0.0, (whorl + 0.2 + 0.6 * gsl_tmp_99.y) * spacing);
  let gsl_tmp_100 = vec2<f32>(cos(6.2831855 * gsl_tmp_99.x), sin(6.2831855 * gsl_tmp_99.x));
  let gsl_tmp_102 = max(dot(gsl_tmp_101.xy, gsl_tmp_100), 0.0);
  let gsl_tmp_103 = length(gsl_tmp_101.xy - gsl_tmp_100 * gsl_tmp_102);
  let gsl_tmp_104 = (gsl_tmp_101.z - 0.1 * gsl_tmp_102) / 1.005;
  let gsl_tmp_105 = sqrt(gsl_tmp_103 * gsl_tmp_103 + gsl_tmp_104 * gsl_tmp_104);
  return select(gsl_tmp_98, min(gsl_tmp_98, (gsl_tmp_105 + 4.0 * max(gsl_tmp_105 - 3.5 - 2.0 * gsl_tmp_99.z, 0.0)) / (ringWidth * branchRate)), 1.0 < count);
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
  let gsl_tmp_106 = poreBase + vec2<f32>(0.0, 0.0);
  let gsl_tmp_107 = local.z / (poreCellSize * 8.0) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_106.x, gsl_tmp_106.y, gsl_tmp_106.x - gsl_tmp_106.y + 6007.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_106.x, gsl_tmp_106.y, gsl_tmp_106.x - gsl_tmp_106.y + 6007.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let gsl_tmp_108 = floor(gsl_tmp_107);
  let gsl_tmp_109 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_106.x, gsl_tmp_106.y, gsl_tmp_108))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_106.x, gsl_tmp_106.y, gsl_tmp_108)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let sizeShare = wood_poreSizeShare(progress, ringPorosity, poreZone, noiseTex);
  let size = sizeShare.x;
  let poreShare = sizeShare.y;
  let gsl_tmp_110 = select(10.0, min(10.0, length(vec2<f32>(length(poreQ - (gsl_tmp_106 + gsl_tmp_109.xy)), max(abs(gsl_tmp_107 - gsl_tmp_108 - 0.5) - 0.2 - 0.25 * gsl_tmp_109.x, 0.0) * 8.0)) / size), gsl_tmp_109.z < poreShare);
  let gsl_tmp_111 = poreBase + vec2<f32>(1.0, 0.0);
  let gsl_tmp_112 = local.z / (poreCellSize * 8.0) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_111.x, gsl_tmp_111.y, gsl_tmp_111.x - gsl_tmp_111.y + 6007.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_111.x, gsl_tmp_111.y, gsl_tmp_111.x - gsl_tmp_111.y + 6007.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let gsl_tmp_113 = floor(gsl_tmp_112);
  let gsl_tmp_114 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_111.x, gsl_tmp_111.y, gsl_tmp_113))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_111.x, gsl_tmp_111.y, gsl_tmp_113)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_115 = select(gsl_tmp_110, min(gsl_tmp_110, length(vec2<f32>(length(poreQ - (gsl_tmp_111 + gsl_tmp_114.xy)), max(abs(gsl_tmp_112 - gsl_tmp_113 - 0.5) - 0.2 - 0.25 * gsl_tmp_114.x, 0.0) * 8.0)) / size), gsl_tmp_114.z < poreShare);
  let gsl_tmp_116 = poreBase + vec2<f32>(0.0, 1.0);
  let gsl_tmp_117 = local.z / (poreCellSize * 8.0) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_116.x, gsl_tmp_116.y, gsl_tmp_116.x - gsl_tmp_116.y + 6007.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_116.x, gsl_tmp_116.y, gsl_tmp_116.x - gsl_tmp_116.y + 6007.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let gsl_tmp_118 = floor(gsl_tmp_117);
  let gsl_tmp_119 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_116.x, gsl_tmp_116.y, gsl_tmp_118))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_116.x, gsl_tmp_116.y, gsl_tmp_118)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let gsl_tmp_120 = select(gsl_tmp_115, min(gsl_tmp_115, length(vec2<f32>(length(poreQ - (gsl_tmp_116 + gsl_tmp_119.xy)), max(abs(gsl_tmp_117 - gsl_tmp_118 - 0.5) - 0.2 - 0.25 * gsl_tmp_119.x, 0.0) * 8.0)) / size), gsl_tmp_119.z < poreShare);
  let gsl_tmp_121 = poreBase + vec2<f32>(1.0, 1.0);
  let gsl_tmp_122 = local.z / (poreCellSize * 8.0) + fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_121.x, gsl_tmp_121.y, gsl_tmp_121.x - gsl_tmp_121.y + 6007.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_121.x, gsl_tmp_121.y, gsl_tmp_121.x - gsl_tmp_121.y + 6007.0)) / 64.0)) & vec3<i32>(63), 0).rgb).y;
  let gsl_tmp_123 = floor(gsl_tmp_122);
  let gsl_tmp_124 = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(gsl_tmp_121.x, gsl_tmp_121.y, gsl_tmp_123))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(gsl_tmp_121.x, gsl_tmp_121.y, gsl_tmp_123)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let nearestPore = select(gsl_tmp_120, min(gsl_tmp_120, length(vec2<f32>(length(poreQ - (gsl_tmp_121 + gsl_tmp_124.xy)), max(abs(gsl_tmp_122 - gsl_tmp_123 - 0.5) - 0.2 - 0.25 * gsl_tmp_124.x, 0.0) * 8.0)) / size), gsl_tmp_124.z < poreShare);
  return vec2<f32>(nearestPore, size);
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

fn wood_gritSize(grit: f32, noiseTex: texture_3d<f32>) -> f32 {
  return 16.0 / max(grit, 24.0);
}

fn wood_sandingPoint(local: vec3<f32>, grit: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(local.x, local.y, local.z / 40.0) / (1.6 * wood_gritSize(grit, noiseTex));
}

fn wood_fibrePoint(local: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return vec3<f32>(local.x / 0.15, local.y / 0.15, local.z / 2.0);
}

fn wood_sandedHeight(scratches: f32, grit: f32, noiseTex: texture_3d<f32>) -> f32 {
  let d = wood_gritSize(grit, noiseTex);
  let groove = max(1.0 - abs(scratches) / 0.15, 0.0);
  return -0.12 * d * groove * groove * pattern_fadeDetail(d, noiseTex);
}

fn wood_sawnPitch(noisiness: f32, noiseTex: texture_3d<f32>) -> f32 {
  return 2.0 + 2.0 * noisiness;
}

fn wood_sawnHeight(s: f32, noisiness: f32, wander: f32, washboard: f32, fibres: f32, noiseTex: texture_3d<f32>) -> f32 {
  let depth = 0.18 + 0.62 * noisiness;
  let pitch = wood_sawnPitch(noisiness, noiseTex);
  let q = s / pitch + 2.0 * noisiness * wander;
  let k = floor(q);
  let uneven = 1.0 + (fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(k, k + 29.0, 2.0 * k + 3.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(k, k + 29.0, 2.0 * k + 3.0)) / 64.0)) & vec3<i32>(63), 0).rgb).x - 0.5) * (0.4 + 1.2 * noisiness);
  let t = q - k;
  let marks = depth * uneven * (abs(2.0 * t - 1.0) - 1.0) * pattern_fadeDetail(pitch, noiseTex);
  let flutter = (0.1 + 0.4 * noisiness) * washboard;
  let fuzz = (0.02 + 0.08 * noisiness) * fibres * (1.0 - pattern_mask(gsl_pw, 0.05625, 0.01875, noiseTex));
  let slope = 2.0 * depth * (1.2 + 0.6 * noisiness) / pitch;
  return (marks + flutter + fuzz) / sqrt(1.0 + slope * slope);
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

fn wood_torchedHeight(progress: f32, ringWidth: f32, depth: f32, acrossCrack: f32, alongCrack: f32, noiseTex: texture_3d<f32>) -> f32 {
  let wear = 0.3 * min(depth, 2.0);
  let slope = wear / (0.12 * ringWidth);
  let block = 3.0 + 3.0 * depth;
  let cracks = (1.0 - pattern_mask(min(abs(acrossCrack), abs(alongCrack)), 0.05, 0.025, noiseTex)) * pattern_mask(depth, 1.0, 0.4, noiseTex) * pattern_fadeDetail(0.1 * block, noiseTex);
  return wear / sqrt(1.0 + slope * slope) * (wood_wornProfile(progress, noiseTex) - 0.5) - 0.4 * depth * cracks;
}

fn wood_prepHeight(p: vec3<f32>, prep: mat3x4<f32>, normal: vec3<f32>, local: vec3<f32>, progress: f32, ringWidth: f32, build: f32, noiseTex: texture_3d<f32>) -> f32 {
  let head = prep[0];
  let size = head.y;
  let cracks = wood_crackPoints(local, size, noiseTex);
  let crackAcross = cracks[0];
  let kind = head.x;
  let firstAt = select(select(select(select(crackAcross.xyz, p / 12.0 + 29.0, kind < 4.5), p / 40.0, kind < 3.5), wood_fibrePoint(local, noiseTex), kind < 2.5), wood_sandingPoint(local, size, noiseTex), kind < 1.5);
  let first = noise_gradientLattice(firstAt, noiseTex);
  let sanding = select(0.0, wood_sandedHeight(first, size, noiseTex) * material_filmKeeps(wood_gritSize(size, noiseTex), build, noiseTex), kind < 1.5);
  let feed = prep[1];
  let along = feed.xyz / max(length(feed.xyz), 0.000001);
  let s = dot(p, along);
  let amount = head.z;
  let crackAlong = cracks[1];
  let secondAt = select(crackAlong.xyz, p / 30.0, kind < 4.5);
  let second = noise_gradientLattice(secondAt, noiseTex);
  let third = noise_gradientLattice(p / 40.0 + 13.0, noiseTex);
  let sawing = select(0.0, select(0.0, wood_sawnHeight(s, amount, second, third, first, noiseTex) * material_filmKeeps(wood_sawnPitch(amount, noiseTex), build, noiseTex), kind < 2.5), kind > 1.5);
  let blade = prep[2];
  let rise = blade.xyz - along * dot(blade.xyz, along);
  let aboveCentre = blade.w + dot(p, rise / max(length(rise), 0.000001));
  let ripping = select(0.0, select(0.0, wood_tableSawnHeight(s, aboveCentre, amount, first, noiseTex) * material_filmKeeps(1.2, build, noiseTex), kind < 3.5), kind > 2.5);
  let planing = select(0.0, select(0.0, wood_planedHeight(s, size, first, noiseTex) * material_filmKeeps(size, build, noiseTex), kind < 4.5), kind > 3.5);
  let n = normal / max(length(normal), 0.000001);
  let inSurface = pattern_mask(length(feed.xyz - n * dot(feed.xyz, n)) / max(length(feed.xyz), 0.000001), 0.5, 0.2, noiseTex);
  let burning = select(0.0, wood_torchedHeight(progress, ringWidth, size, first, second, noiseTex) * material_filmKeeps(0.3 * size, build, noiseTex), kind > 4.5);
  return sanding + (sawing + ripping + planing) * inSurface + burning;
}

fn wood_woodChecks(local: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let fissure = abs(noise_gradientLattice(vec3<f32>(local.x / 6.0, local.y / 6.0, local.z / 60.0), noiseTex));
  let patchy = pattern_mask(noise_gradientLattice(vec3<f32>(local.x / 30.0 + 17.0, local.y / 30.0, local.z / 150.0), noiseTex), 0.25, 0.08, noiseTex);
  return (1.0 - pattern_mask(fissure, 0.08, 0.025, noiseTex)) * patchy;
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

fn wood_prepSlopes(prep: mat3x4<f32>, normal: vec3<f32>, grainIn: f32, ringWidth: f32, build: f32, standIn: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let head = prep[0];
  let size = head.y;
  let feed = prep[1];
  let n = normal / max(length(normal), 0.000001);
  let inSurface = pattern_mask(length(feed.xyz - n * dot(feed.xyz, n)) / max(length(feed.xyz), 0.000001), 0.5, 0.2, noiseTex);
  let planeKeeps = material_filmKeeps(size, build, noiseTex) * inSurface;
  let planing = 0.000119 * size * size * planeKeeps * planeKeeps * wood_hiddenShare(max(size, 0.05), standIn, noiseTex);
  let kind = head.x;
  let amount = head.z;
  let ripKeeps = material_filmKeeps(1.2, build, noiseTex) * inSurface;
  let ripping = 6.85 * amount * amount * ripKeeps * ripKeeps * wood_hiddenShare(1.2, standIn, noiseTex);
  let depth = 0.18 + 0.62 * amount;
  let pitch = wood_sawnPitch(amount, noiseTex);
  let spread = 0.4 + 1.2 * amount;
  let sawKeeps = material_filmKeeps(pitch, build, noiseTex) * inSurface;
  let steep = 2.0 * depth * (1.2 + 0.6 * amount) / pitch;
  let sawScale = sawKeeps * sawKeeps / (1.0 + steep * steep);
  let marks = 8.0 * depth / pitch * depth / pitch * (1.0 + spread * spread / 12.0) * sawScale * wood_hiddenShare(pitch, standIn, noiseTex);
  let alongFeed = select(select(select(select(0.0, planing, kind < 4.5), ripping, kind < 3.5), marks, kind < 2.5), 0.0, kind < 1.5);
  let wear = 0.3 * min(size, 2.0);
  let wearSlope = wear / (0.12 * ringWidth);
  let burnKeeps = material_filmKeeps(0.3 * size, build, noiseTex);
  let ringWear = 9.47 * wear * wear / (1.0 + wearSlope * wearSlope) / (ringWidth * ringWidth) * burnKeeps * burnKeeps * wood_hiddenShare(ringWidth, standIn, noiseTex);
  let fuzz = 22.2 * (0.02 + 0.08 * amount) * (0.02 + 0.08 * amount) * sawScale * wood_hiddenShare(0.15, standIn, noiseTex);
  let grit = wood_gritSize(size, noiseTex);
  let sandKeeps = material_filmKeeps(grit, build, noiseTex);
  let sanding = sandKeeps * sandKeeps * wood_hiddenShare(grit, standIn, noiseTex);
  let acrossGrain = select(select(select(0.0, grainIn * ringWear, kind > 4.5), fuzz, kind < 2.5), 0.106 * grainIn * sanding, kind < 1.5);
  let crackDepth = 0.4 * size * pattern_mask(size, 1.0, 0.4, noiseTex);
  let block = 3.0 + 3.0 * size;
  let cracking = 118.0 * crackDepth / block * crackDepth / block * burnKeeps * burnKeeps * wood_hiddenShare(0.1 * block, standIn, noiseTex);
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

fn wood_speciesMaterial(p: vec3<f32>, number: f32, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, normal: vec3<f32>, prep: mat3x4<f32>, topcoat: mat2x4<f32>, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let coatLook = topcoat[0];
  let coatSheen = material_roughnessFromGloss(coatLook.w, noiseTex);
  let prepHead = prep[0];
  let coatFilm = topcoat[1];
  let kind = coatFilm.x;
  let charred = select(0.0, select(0.0, min(prepHead.y, 1.0), prepHead.x > 4.5), kind < 0.5);
  let sheen = coatSheen + (0.85 - coatSheen) * charred;
  let grainDir = normalize(axisDirection);
  let feed = prep[1];
  let unit = normal / max(length(normal), 0.000001);
  let grainIn = 1.0 - dot(grainDir, unit) * dot(grainDir, unit);
  let rings = wood_speciesRings(number, noiseTex);
  let build = coatFilm.y;
  let early = wood_speciesEarlywood(number, noiseTex);
  let poreSize = early.w;
  let stand = wood_hiddenSlopeFinish(sheen, normal, grainDir, feed.xyz, wood_prepSlopes(prep, normal, grainIn, rings.x, build, 1.0, noiseTex) + wood_poreSlopes__spec2(poreSize, vec2<f32>(1.0, 1.0), grainIn, build, noiseTex), noiseTex);
  let local = domain_axisAt(p, axisOrigin, axisDirection, noiseTex);
  let surface = wood_speciesSurfaceRow(number, noiseTex);
  let knots = select(knotSpacing, surface.z, knotSpacing < 0.0);
  let knotStyle = wood_speciesKnotStyle(number, noiseTex);
  let gsl_result = wood_ringAt(select(wood_stemGrowthAt(p, axisOrigin, axisDirection, rings.x, noiseTex), wood_knottedGrowthAt(p, axisOrigin, axisDirection, rings.x, knots, knotStyle, noiseTex), knots > 0.0).x, 3.0, noiseTex);
  let progress = gsl_result.v_2;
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
    let poreMatte = select(select(0.0, 0.5, kind < 1.5), 1.0, kind < 0.5);
    let poreRough = sheen + (0.9 - sheen) * poreRelief.y * poreMatte;
    let relief = poreRelief.x * material_filmKeeps(max(poreSize, 0.01), build, noiseTex) + wood_prepHeight(p, prep, normal, local, progress, rings.x, build, noiseTex);
    let finished = select(vec2<f32>(poreRough, relief), wood_weatheredSurfaceAt(local, progress, rings.x, surface.y, poreRough, look.z, relief, noiseTex), look.z > 0.0);
    let sizeShare = wood_poreSizeShare(progress, late.w, wood_poreZoneShare(bands.z, rings.x, noiseTex), noiseTex);
    let slopes = wood_prepSlopes(prep, normal, grainIn, rings.x, build, 0.0, noiseTex) + wood_poreSlopes__spec1(poreSize, sizeShare, grainIn, build, noiseTex);
    let gsl_simpleFull = material_withDisplacement(wood_hiddenSlopeFinish(finished.x, normal, grainDir, feed.xyz, slopes, noiseTex), finished.y, noiseTex);
    gsl_simpleValue = mat4x4<f32>(mix(gsl_simpleValue[0], gsl_simpleFull[0], gsl_simpleDetail), mix(gsl_simpleValue[1], gsl_simpleFull[1], gsl_simpleDetail), mix(gsl_simpleValue[2], gsl_simpleFull[2], gsl_simpleDetail), mix(gsl_simpleValue[3], gsl_simpleFull[3], gsl_simpleDetail));
  }
  let surfaceMat = gsl_simpleValue;
  return surfaceMat;
}

fn wood_finishedColor__lift1__lift1(stainGain: vec3<f32>, uptake: f32, wetting: f32, coatTint: vec3<f32>, gsl_lift3: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let c = gsl_lift3 * vec3<f32>(pow(stainGain.x, uptake), pow(stainGain.y, uptake), pow(stainGain.z, uptake));
  let wet = min(vec3<f32>(pow(c.x, 1.403), pow(c.y, 1.403), pow(c.z, 1.403)) * 1.042, vec3<f32>(1.0, 1.0, 1.0));
  return color_gammaEncode(min((c + (wet - c) * wetting) * coatTint, vec3<f32>(1.0, 1.0, 1.0)), noiseTex);
}

fn gsl_wood_stemGrowthAt__lift1_remap(p: vec3<f32>, axisOrigin: vec3<f32>, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, ringWidth: f32, noiseTex: texture_3d<f32>) -> f32 {
  return noise_gradientLattice(p / 60.0, noiseTex) + 0.5 * noise_gradientLattice(p / 30.0, noiseTex);
}

fn gsl_wood_stemGrowthAt__lift1_remap_2(p: vec3<f32>, axisOrigin: vec3<f32>, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, ringWidth: f32, noiseTex: texture_3d<f32>) -> f32 {
  return noise_gradientLattice(p / 25.0, noiseTex);
}

fn wood_stemGrowthAt__lift1(p: vec3<f32>, axisOrigin: vec3<f32>, ringWidth: f32, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let local = domain_axisAt__lift1(p, axisOrigin, gsl_lift1, gsl_lift2, gsl_lift3, noiseTex);
  let radius = length(local.xy);
  let around = local.xy / max(radius, 0.001) * 40.0;
  let wobble = gsl_wood_stemGrowthAt__lift1_remap(vec3<f32>(around.x, around.y, local.z * 0.25), axisOrigin, gsl_lift1, gsl_lift2, gsl_lift3, ringWidth, noiseTex);
  let drift = gsl_wood_stemGrowthAt__lift1_remap_2(vec3<f32>(local.x, local.y, local.z * 0.2), axisOrigin, gsl_lift1, gsl_lift2, gsl_lift3, ringWidth, noiseTex);
  return vec2<f32>(radius * (1.0 + 0.08 * wobble) / ringWidth + 0.3 * drift, 0.0);
}

fn wood_knottedGrowthAt__lift1(p: vec3<f32>, axisOrigin: vec3<f32>, ringWidth: f32, knotSpacing: f32, knotStyle: vec4<f32>, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: vec3<f32>, gsl_lift6: vec3<f32>, noiseTex: texture_3d<f32>) -> vec2<f32> {
  let stemTime = wood_stemGrowthAt__lift1(p, axisOrigin, ringWidth, gsl_lift1, gsl_lift2, gsl_lift3, noiseTex).x;
  let branchTime = wood_knotTime(domain_axisAt__lift1(p, axisOrigin, gsl_lift4, gsl_lift5, gsl_lift6, noiseTex), ringWidth, max(knotSpacing, 1.0), 0.45, 7.0, knotStyle, noiseTex);
  return vec2<f32>(wood_powerSmoothMin(max(stemTime, 0.001), branchTime, 4.0, noiseTex), pattern_mask(stemTime - branchTime * 1.15, 0.0, 0.6, noiseTex));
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

fn wood_resinCanal(local: vec3<f32>, share: f32, noiseTex: texture_3d<f32>) -> f32 {
  let q = local.xy / 1.2 + 0.382;
  let cell = floor(q);
  let h = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(cell.x, cell.y, cell.x - cell.y + 9173.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(cell.x, cell.y, cell.x - cell.y + 9173.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let run = floor(local.z / 30.0 + h.z);
  let held = select(0.0, 1.0, fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(cell.x, cell.y, run))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(cell.x, cell.y, run)) / 64.0)) & vec3<i32>(63), 0).rgb).x < share);
  let across = length(q - cell - 0.2 - h.xy * 0.6) * 1.2;
  return held * (1.0 - pattern_mask(across, 0.06, 0.02, noiseTex)) * (1.0 - pattern_mask(gsl_pw, 0.045, 0.015, noiseTex));
}

fn wood_solidWood__lift1__lift1(p: vec3<f32>, axisOrigin: vec3<f32>, ringWidth: f32, latewoodFraction: f32, latewoodSoftness: f32, earlyColor: vec3<f32>, lateColor: vec3<f32>, poreSize: f32, ringPorosity: f32, poreColor: vec3<f32>, rayStrength: f32, raySize: f32, knotSpacing: f32, knotStyle: vec4<f32>, knotColor: vec3<f32>, heartRings: f32, sapColor: vec3<f32>, resinCanals: f32, streak: f32, streakColor: vec3<f32>, ringVariation: f32, bandStrength: f32, bandSpacing: f32, sapTransition: f32, lineColor: vec3<f32>, lineStrength: f32, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, gsl_lift4: vec3<f32>, gsl_lift5: vec3<f32>, gsl_lift6: vec3<f32>, gsl_lift7: vec3<f32>, gsl_lift8: vec3<f32>, gsl_lift9: vec3<f32>, gsl_lift10: vec3<f32>, gsl_lift11: vec3<f32>, gsl_lift12: vec3<f32>, gsl_lift13: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let earlyLab = color_rgb2oklab(earlyColor, noiseTex);
  let grown = select(wood_stemGrowthAt__lift1(p, axisOrigin, ringWidth, gsl_lift10, gsl_lift11, gsl_lift12, noiseTex), wood_knottedGrowthAt__lift1(p, axisOrigin, ringWidth, knotSpacing, knotStyle, gsl_lift4, gsl_lift5, gsl_lift6, gsl_lift7, gsl_lift8, gsl_lift9, noiseTex), knotSpacing > 0.0);
  let gsl_result_2 = wood_ringAt(grown.x, 3.0, noiseTex);
  let progress = gsl_result_2.v_2;
  let ringIndex = gsl_result_2.v_1;
  let ringHash = fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(ringIndex, ringIndex + 11.0, 3.0 * ringIndex + 41.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(ringIndex, ringIndex + 11.0, 3.0 * ringIndex + 41.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
  let ringShift = (ringHash.x - 0.5) * 0.3 * ringVariation;
  let ringContrast = 1.0 + (ringHash.y - 0.5) * 2.0 * ringVariation;
  let latewood = pattern_mask(progress, 1.0 - latewoodFraction + ringShift, latewoodSoftness, noiseTex) * ringContrast;
  let ringTint = (fract(textureLoad(noiseTex, vec3<i32>(floor(vec3<f32>(ringIndex, ringIndex + 5.0, 2.0 * ringIndex + 29.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((vec3<f32>(ringIndex, ringIndex + 5.0, 2.0 * ringIndex + 29.0)) / 64.0)) & vec3<i32>(63), 0).rgb).x - 0.5) * 0.08;
  let local = domain_axisAt__lift1(p, axisOrigin, gsl_lift1, gsl_lift2, gsl_lift3, noiseTex);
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
  let poreScale = wood_poreSizeShare(progress, ringPorosity, gsl_lift13, noiseTex).x;
  var gsl_detailValue_2 = select(0.0, 0.05 * poreScale * poreScale, poreSize > 0.0);
  if (max(gsl_pw, gsl_detailPw) < 0.5 * (0.56 * poreCellSize)) { let gsl_detailOuterPw_2 = gsl_pw; gsl_pw = max(gsl_pw, gsl_detailPw);
    let poreHere = wood_poreDistanceAt(local, progress, poreSize, ringPorosity, gsl_lift13, noiseTex);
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

fn wood_weatheredColor__lift1(p: vec3<f32>, axisOrigin: vec3<f32>, freshColor: vec3<f32>, amount: f32, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let freshLab = color_rgb2oklab(freshColor, noiseTex);
  let checks = wood_woodChecks(domain_axisAt__lift1(p, axisOrigin, gsl_lift1, gsl_lift2, gsl_lift3, noiseTex), noiseTex) * amount;
  return color_oklab2rgb(freshLab + (vec3<f32>(0.6675783, 0.0015017033, 0.01586319) - freshLab) * 0.375 * amount - vec3<f32>(0.25 * checks, 0.0, 0.0), noiseTex);
}

fn wood_colorFromRowsFinished__lift1__lift1(p: vec3<f32>, rings: vec4<f32>, early: vec4<f32>, late: vec4<f32>, pore: vec4<f32>, knot: vec4<f32>, sap: vec4<f32>, streak: vec4<f32>, surface: vec4<f32>, bands: vec4<f32>, boundary: vec4<f32>, uptake: vec4<f32>, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, knotStyle: vec4<f32>, barkRadius: f32, normal: vec3<f32>, stain: mat2x4<f32>, topcoat: mat2x4<f32>, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>, gsl_lift3: vec3<f32>, gsl_lift6: f32, gsl_lift7: f32, gsl_lift8: vec3<f32>, gsl_lift9: vec3<f32>, gsl_lift14: vec3<f32>, gsl_lift15: vec3<f32>, gsl_lift16: vec3<f32>, gsl_lift17: vec3<f32>, gsl_lift18: vec3<f32>, gsl_lift19: vec3<f32>, gsl_lift20: vec3<f32>, gsl_lift21: vec3<f32>, gsl_lift22: vec3<f32>, gsl_lift23: vec3<f32>, gsl_lift24: vec3<f32>, gsl_lift25: vec3<f32>, gsl_lift26: vec3<f32>, gsl_lift27: vec3<f32>, gsl_lift28: vec3<f32>, gsl_lift29: vec3<f32>, gsl_lift30: vec3<f32>, gsl_lift31: vec3<f32>, gsl_lift32: vec3<f32>, gsl_lift33: vec3<f32>, gsl_lift34: vec3<f32>, gsl_lift35: vec3<f32>, gsl_lift36: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let stainLook = stain[0];
  let n = normal / max(length(normal), 0.000001);
  let endGrain = dot(n, axisDirection) / gsl_lift6;
  let local = domain_axisAt__lift1(p, axisOrigin, gsl_lift1, gsl_lift2, gsl_lift3, noiseTex);
  let blotch = pattern_mask(noise_gradientLattice(vec3<f32>(local.x / 6.0, local.y / 6.0, local.z / 40.0), noiseTex), 0.1, 0.25, noiseTex);
  let taken = stainLook.w * (1.0 + 1.5 * endGrain * endGrain) * (1.0 + 0.6 * uptake.w * blotch * (1.0 - endGrain * endGrain)) * gsl_lift7;
  let earlyTaken = taken * uptake.x;
  let coatFilm = topcoat[1];
  let wetting = coatFilm.z;
  let stand = wood_woodStandIn(wood_finishedColor__lift1__lift1(gsl_lift8, earlyTaken, wetting, gsl_lift9, gsl_lift29, noiseTex), wood_finishedColor__lift1__lift1(gsl_lift8, taken * uptake.y, wetting, gsl_lift9, gsl_lift30, noiseTex), rings.y, look.z, noiseTex);
  var gsl_simpleValue = stand;
  if (gsl_simpleDetail > 0.0) {
    let stainKind = stain[1];
    let pigment = stainKind.x;
    let poreTaken = taken * select(uptake.x, uptake.z, pigment > 0.5);
    let knots = select(knotSpacing, surface.z, knotSpacing < 0.0);
    let heartRings = barkRadius / rings.x - sap.w + select(1000000.0, 0.0, barkRadius > 0.0);
    let fresh = wood_solidWood__lift1__lift1(p, axisOrigin, rings.x, rings.y, rings.z, wood_finishedColor__lift1__lift1(gsl_lift8, earlyTaken, wetting, gsl_lift9, gsl_lift29, noiseTex), wood_finishedColor__lift1__lift1(gsl_lift8, taken * uptake.y, wetting, gsl_lift9, gsl_lift30, noiseTex), early.w, late.w, wood_finishedColor__lift1__lift1(gsl_lift8, poreTaken, wetting, gsl_lift9, gsl_lift31, noiseTex), pore.w, knot.w, knots, knotStyle, wood_finishedColor__lift1__lift1(gsl_lift8, earlyTaken, wetting, gsl_lift9, gsl_lift32, noiseTex), heartRings, wood_finishedColor__lift1__lift1(gsl_lift8, earlyTaken, wetting, gsl_lift9, gsl_lift33, noiseTex), surface.w, streak.w, wood_finishedColor__lift1__lift1(gsl_lift8, earlyTaken, wetting, gsl_lift9, gsl_lift34, noiseTex), rings.w, bands.x, bands.y, bands.w, wood_finishedColor__lift1__lift1(gsl_lift8, earlyTaken, wetting, gsl_lift9, gsl_lift35, noiseTex), boundary.w, gsl_lift14, gsl_lift15, gsl_lift16, gsl_lift17, gsl_lift18, gsl_lift19, gsl_lift20, gsl_lift21, gsl_lift22, gsl_lift23, gsl_lift24, gsl_lift25, gsl_lift36, noiseTex);
    gsl_simpleValue = mix(gsl_simpleValue, select(fresh, wood_weatheredColor__lift1(p, axisOrigin, fresh, look.z, gsl_lift26, gsl_lift27, gsl_lift28, noiseTex), look.z > 0.0), gsl_simpleDetail);
  }
  let wood = gsl_simpleValue;
  return wood;
}

fn wood_speciesColor__lift1__lift1(p: vec3<f32>, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, barkRadius: f32, normal: vec3<f32>, stain: mat2x4<f32>, topcoat: mat2x4<f32>, gsl_lift1: vec4<f32>, gsl_lift2: vec4<f32>, gsl_lift3: vec4<f32>, gsl_lift4: vec4<f32>, gsl_lift5: vec4<f32>, gsl_lift6: vec4<f32>, gsl_lift7: vec4<f32>, gsl_lift8: vec4<f32>, gsl_lift10: vec4<f32>, gsl_lift11: vec4<f32>, gsl_lift13: vec4<f32>, gsl_lift14: vec4<f32>, gsl_lift15: vec3<f32>, gsl_lift16: vec3<f32>, gsl_lift17: vec3<f32>, gsl_lift20: f32, gsl_lift21: f32, gsl_lift22: vec3<f32>, gsl_lift23: vec3<f32>, gsl_lift28: vec3<f32>, gsl_lift29: vec3<f32>, gsl_lift30: vec3<f32>, gsl_lift31: vec3<f32>, gsl_lift32: vec3<f32>, gsl_lift33: vec3<f32>, gsl_lift34: vec3<f32>, gsl_lift35: vec3<f32>, gsl_lift36: vec3<f32>, gsl_lift37: vec3<f32>, gsl_lift38: vec3<f32>, gsl_lift39: vec3<f32>, gsl_lift40: vec3<f32>, gsl_lift41: vec3<f32>, gsl_lift42: vec3<f32>, gsl_lift43: vec3<f32>, gsl_lift44: vec3<f32>, gsl_lift45: vec3<f32>, gsl_lift46: vec3<f32>, gsl_lift47: vec3<f32>, gsl_lift48: vec3<f32>, gsl_lift49: vec3<f32>, gsl_lift50: f32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  return wood_colorFromRowsFinished__lift1__lift1(p, gsl_lift1, gsl_lift2, gsl_lift3, gsl_lift4, gsl_lift5, gsl_lift6, gsl_lift7, gsl_lift8, gsl_lift10, gsl_lift11, gsl_lift13, axisOrigin, axisDirection, look, knotSpacing, gsl_lift14, barkRadius, normal, stain, topcoat, gsl_lift15, gsl_lift16, gsl_lift17, gsl_lift20, gsl_lift21, gsl_lift22, gsl_lift23, gsl_lift28, gsl_lift29, gsl_lift30, gsl_lift31, gsl_lift32, gsl_lift33, gsl_lift34, gsl_lift35, gsl_lift36, gsl_lift37, gsl_lift38, gsl_lift39, gsl_lift40, gsl_lift41, gsl_lift42, gsl_lift43, gsl_lift44, gsl_lift45, gsl_lift46, gsl_lift47, gsl_lift48, gsl_lift49, gsl_lift50, noiseTex);
}

fn wood_species__lift1__lift1(p: vec3<f32>, number: f32, axisOrigin: vec3<f32>, axisDirection: vec3<f32>, look: vec3<f32>, knotSpacing: f32, barkRadius: f32, normal: vec3<f32>, prep: mat3x4<f32>, stain: mat2x4<f32>, topcoat: mat2x4<f32>, gsl_lift1: vec4<f32>, gsl_lift2: vec4<f32>, gsl_lift3: vec4<f32>, gsl_lift4: vec4<f32>, gsl_lift5: vec4<f32>, gsl_lift6: vec4<f32>, gsl_lift7: vec4<f32>, gsl_lift8: vec4<f32>, gsl_lift10: vec4<f32>, gsl_lift11: vec4<f32>, gsl_lift13: vec4<f32>, gsl_lift14: vec4<f32>, gsl_lift15: vec3<f32>, gsl_lift16: vec3<f32>, gsl_lift17: vec3<f32>, gsl_lift20: f32, gsl_lift21: f32, gsl_lift22: vec3<f32>, gsl_lift23: vec3<f32>, gsl_lift28: vec3<f32>, gsl_lift29: vec3<f32>, gsl_lift30: vec3<f32>, gsl_lift31: vec3<f32>, gsl_lift32: vec3<f32>, gsl_lift33: vec3<f32>, gsl_lift34: vec3<f32>, gsl_lift35: vec3<f32>, gsl_lift36: vec3<f32>, gsl_lift37: vec3<f32>, gsl_lift38: vec3<f32>, gsl_lift39: vec3<f32>, gsl_lift40: vec3<f32>, gsl_lift41: vec3<f32>, gsl_lift42: vec3<f32>, gsl_lift43: vec3<f32>, gsl_lift44: vec3<f32>, gsl_lift45: vec3<f32>, gsl_lift46: vec3<f32>, gsl_lift47: vec3<f32>, gsl_lift48: vec3<f32>, gsl_lift49: vec3<f32>, gsl_lift50: f32, noiseTex: texture_3d<f32>) -> gsl_struct_2 {
  var gsl_result : gsl_struct_2;
  gsl_result.v_1 = wood_speciesMaterial(p, number, axisOrigin, axisDirection, look, knotSpacing, normal, prep, topcoat, noiseTex);
  gsl_result.v_2 = wood_speciesColor__lift1__lift1(p, axisOrigin, axisDirection, look, knotSpacing, barkRadius, normal, stain, topcoat, gsl_lift1, gsl_lift2, gsl_lift3, gsl_lift4, gsl_lift5, gsl_lift6, gsl_lift7, gsl_lift8, gsl_lift10, gsl_lift11, gsl_lift13, gsl_lift14, gsl_lift15, gsl_lift16, gsl_lift17, gsl_lift20, gsl_lift21, gsl_lift22, gsl_lift23, gsl_lift28, gsl_lift29, gsl_lift30, gsl_lift31, gsl_lift32, gsl_lift33, gsl_lift34, gsl_lift35, gsl_lift36, gsl_lift37, gsl_lift38, gsl_lift39, gsl_lift40, gsl_lift41, gsl_lift42, gsl_lift43, gsl_lift44, gsl_lift45, gsl_lift46, gsl_lift47, gsl_lift48, gsl_lift49, gsl_lift50, noiseTex);
  return gsl_result;
}

fn coating_levelled__lift1(baseMaterial: mat4x4<f32>, build: f32, gsl_lift1: f32, gsl_lift2: f32, gsl_lift3: f32, gsl_lift4: f32, gsl_lift5: mat4x4<f32>, gsl_lift6: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let baseRough = material_roughness(baseMaterial, noiseTex);
  let baseAlpha = baseRough * baseRough;
  let alpha = sqrt(gsl_lift1 + gsl_lift2 * gsl_lift2 * baseAlpha * baseAlpha);
  let lobe = material_withRoughness(gsl_lift5, sqrt(alpha), noiseTex);
  let relief = gsl_lift3 + material_relief(baseMaterial, noiseTex) * gsl_lift2;
  let surface = material_withDisplacement(material_withLay(lobe, material_lay(baseMaterial, noiseTex), material_anisotropy(baseMaterial, noiseTex) * gsl_lift2, noiseTex), relief, noiseTex);
  let stacked = material_build(baseMaterial, noiseTex) + gsl_lift4 + build;
  let depth = gsl_lift6 + material_reliefDepth(baseMaterial, noiseTex) * gsl_lift2;
  return material_withReliefDepth(material_withBuild(surface, stacked, noiseTex), depth, noiseTex);
}

fn gsl_shapeParts(p: vec3<f32>, time: f32, noiseTex: texture_3d<f32>) -> array<f32, 1> {
  gsl_partNear = vec3<f32>(1e10, 1e10, 1e10);
  let gsl_partLo_2 = vec3<f32>(-100.0, -20.0, -20.0);
  let gsl_partHi_2 = vec3<f32>(100.0, 20.0, 20.0);
  let gsl_partBox_2 = gsl_boxDistance(p, gsl_partLo_2, gsl_partHi_2);
  var gsl_part_2 = gsl_partBox_2;
  let vector_zero = vec3<f32>(0.0, 0.0, 0.0);
  let oakBlank = builtin_gcl_closure_boxCentered__lift1(p, vector_zero, vec3<f32>(100.0, 20.0, 20.0), noiseTex);
  let oak = oakBlank;
  let coat1 = oak;
  let coat2 = coat1;
  let coat3 = coat2;
  let coat4 = coat3;
  let cutout = builtin_axis__lift1(p, vec3<f32>(50.0, 0.0, 68.94153), vec3<f32>(0.0, 1.0, 0.0), noiseTex) - 51.74153;
  let cut = builtin_differenceSharp(coat4, cutout, noiseTex);
  let coat5 = cut;
  let chamferCut = 26.870058 - (p.z - p.y) / 1.4142135;
  if (gsl_vanishView.w <= 0.0 || gsl_partBox_2 <= gsl_vanishView.w) {
    let gsl_partVanish_2 = gsl_vanish(gsl_partLo_2, gsl_partHi_2);
    gsl_part_2 = 1e10;
    if (gsl_partVanish_2.x > 0.0) { gsl_part_2 = builtin_differenceSharp(coat5, chamferCut, noiseTex) + gsl_partVanish_2.y; }
    if (abs(gsl_part_2) < gsl_partNear.x) { gsl_partNear = vec3<f32>(abs(gsl_part_2), gsl_partVanish_2.zw); }
  }
  let stick = gsl_part_2;
  return array<f32, 1>(stick);
}

fn sdShape(p: vec3<f32>, time: f32, noiseTex: texture_3d<f32>) -> gsl_shape {
  let gsl_d = gsl_shapeParts(p, time, noiseTex);
  let gsl_s1 = gsl_shape(gsl_d[0], 1u);
  return gsl_s1;
}
fn gsl_colorField(p: vec3<f32>, time: f32, gsl_colorIdx: u32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  if (gsl_colorIdx == 1u) {
    let material_bulk_wood_whiteOakNumber = 0.0;
    let vector_dirX = vec3<f32>(1.0, 0.0, 0.0);
    let material_bulk_wood_defaultLook = vec3<f32>(0.0, 0.0, 0.0);
    let gsl_tmp_2 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0);
    let gsl_tmp_1 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
    let gsl_tmp_4 = select(0.0, gsl_tmp_2.x, gsl_tmp_1.x + 0.0 > 0.0);
    let gsl_tmp_5 = select(0.0, gsl_tmp_2.y, gsl_tmp_1.y + 0.0 > 0.0);
    let gsl_tmp_6 = select(0.0, gsl_tmp_2.z, gsl_tmp_1.z + 0.0 > 0.0);
    let gsl_tmp_3 = 0.0 + max(gsl_tmp_1.x + 0.0, 0.0) * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * max(gsl_tmp_1.z + 0.0, 0.0);
    let gsl_tmp_8 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0);
    let gsl_tmp_7 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
    let gsl_tmp_10 = select(0.0, gsl_tmp_8.x, gsl_tmp_7.x + 0.0 > 0.0);
    let gsl_tmp_11 = select(0.0, gsl_tmp_8.y, gsl_tmp_7.y + 0.0 > 0.0);
    let gsl_tmp_12 = select(0.0, gsl_tmp_8.z, gsl_tmp_7.z + 0.0 > 0.0);
    let gsl_tmp_9 = 0.0 + max(gsl_tmp_7.x + 0.0, 0.0) * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * max(gsl_tmp_7.z + 0.0, 0.0);
    let gsl_tmp_14 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0);
    let gsl_tmp_13 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
    let gsl_tmp_16 = select(0.0, gsl_tmp_14.x, gsl_tmp_13.x + 0.0 > 0.0);
    let gsl_tmp_17 = select(0.0, gsl_tmp_14.y, gsl_tmp_13.y + 0.0 > 0.0);
    let gsl_tmp_18 = select(0.0, gsl_tmp_14.z, gsl_tmp_13.z + 0.0 > 0.0);
    let gsl_tmp_15 = 0.0 + max(gsl_tmp_13.x + 0.0, 0.0) * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * max(gsl_tmp_13.z + 0.0, 0.0);
    let material_bulk_wood_noStain = mat2x4<f32>(vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    let material_bulk_wood_unfinished = mat2x4<f32>(vec4<f32>(1.0, 1.0, 1.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    let material_bulk_wood_whiteOakData = array<vec4<f32>, 12>(vec4<f32>(1.5, 0.6, 0.3, 0.09), vec4<f32>(0.621, 0.515, 0.403, 0.5), vec4<f32>(0.562, 0.465, 0.363, 1.0), vec4<f32>(0.442, 0.306, 0.187, 1.0), vec4<f32>(0.345, 0.283, 0.216, 1.0), vec4<f32>(0.671, 0.565, 0.463, 20.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.704, 0.592, 0.211, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0));
    let material_bulk_wood_stainUptake = array<vec4<f32>, 49>(vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.8, 0.8, 1.6, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.6), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(0.8, 0.8, 1.04, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.3), vec4<f32>(0.63, 0.57, 1.5, 0.1), vec4<f32>(0.4, 0.4, 0.52, 0.1), vec4<f32>(0.3, 0.3, 0.39, 0.1), vec4<f32>(1.3, 0.5, 1.0, 0.2), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.6), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.7), vec4<f32>(1.0, 1.0, 1.3, 0.4), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.99, 0.81, 2.7, 0.1), vec4<f32>(0.525, 0.475, 1.25, 0.1), vec4<f32>(0.6, 0.6, 1.2, 0.1), vec4<f32>(1.0, 1.0, 2.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.66, 0.54, 1.8, 0.1), vec4<f32>(0.8, 0.8, 1.04, 0.5), vec4<f32>(0.6, 0.6, 0.78, 0.1), vec4<f32>(0.8, 0.8, 1.6, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.1), vec4<f32>(1.3, 0.5, 1.0, 0.6), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.04, 0.4, 0.8, 0.2), vec4<f32>(1.0, 1.0, 1.3, 0.2));
    let material_bulk_wood_knotStyleData = array<vec4<f32>, 49>(vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.3, 0.5), vec4<f32>(6.0, 2.0, 0.4, 0.0), vec4<f32>(6.0, 0.0, 0.7, 0.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(6.0, 0.0, 0.4, 1.0), vec4<f32>(6.0, 0.0, 0.4, 0.5), vec4<f32>(4.0, 0.0, 0.55, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.31, 0.0), vec4<f32>(4.0, 0.0, 0.4, 1.0), vec4<f32>(4.0, 0.0, 0.5, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0));
    let gsl_result_3 = wood_species__lift1__lift1(p, material_bulk_wood_whiteOakNumber, vec3<f32>(0.0, -25.0, -18.0), vector_dirX, material_bulk_wood_defaultLook, 0.0, 200.0, vec3<f32>(select(0.0, select(gsl_tmp_2.z, select(gsl_tmp_2.y, gsl_tmp_2.x, gsl_tmp_1.x > gsl_tmp_1.y), max(gsl_tmp_1.x, gsl_tmp_1.y) > gsl_tmp_1.z), max(max(gsl_tmp_1.x, gsl_tmp_1.y), gsl_tmp_1.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_4 * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.x + 0.0, 0.0) * gsl_tmp_4 + gsl_tmp_5 * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * gsl_tmp_5 + gsl_tmp_6 * max(gsl_tmp_1.z + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * gsl_tmp_6, gsl_tmp_3 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_8.z, select(gsl_tmp_8.y, gsl_tmp_8.x, gsl_tmp_7.x > gsl_tmp_7.y), max(gsl_tmp_7.x, gsl_tmp_7.y) > gsl_tmp_7.z), max(max(gsl_tmp_7.x, gsl_tmp_7.y), gsl_tmp_7.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_10 * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.x + 0.0, 0.0) * gsl_tmp_10 + gsl_tmp_11 * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * gsl_tmp_11 + gsl_tmp_12 * max(gsl_tmp_7.z + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * gsl_tmp_12, gsl_tmp_9 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_14.z, select(gsl_tmp_14.y, gsl_tmp_14.x, gsl_tmp_13.x > gsl_tmp_13.y), max(gsl_tmp_13.x, gsl_tmp_13.y) > gsl_tmp_13.z), max(max(gsl_tmp_13.x, gsl_tmp_13.y), gsl_tmp_13.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_16 * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.x + 0.0, 0.0) * gsl_tmp_16 + gsl_tmp_17 * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * gsl_tmp_17 + gsl_tmp_18 * max(gsl_tmp_13.z + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * gsl_tmp_18, gsl_tmp_15 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) > 0.0))))), mat3x4<f32>(vec4<f32>(2.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData[0], material_bulk_wood_whiteOakData[1], material_bulk_wood_whiteOakData[2], material_bulk_wood_whiteOakData[3], material_bulk_wood_whiteOakData[4], material_bulk_wood_whiteOakData[5], material_bulk_wood_whiteOakData[6], material_bulk_wood_whiteOakData[7], material_bulk_wood_whiteOakData[9], material_bulk_wood_whiteOakData[10], material_bulk_wood_stainUptake[0], material_bulk_wood_knotStyleData[0], vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), 1.0, 1.0, vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.3436103, 0.2281885, 0.13498056), vec3<f32>(0.27598056, 0.18306366, 0.10839698), vec3<f32>(0.16422884, 0.076245, 0.029197857), vec3<f32>(0.09752997, 0.06510197, 0.03831073), vec3<f32>(0.40779507, 0.27921206, 0.18137838), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 0.0), 0.3, noiseTex);
    let oakCol = gsl_result_3.v_2;
    let in1 = pattern_mask(p.x, -60.0, 0.05, noiseTex);
    let coat1Col = color_mixOklab__lift1(oakCol, in1, vec3<f32>(0.55373025, 0.17202756, 0.09273036), noiseTex);
    let in2 = pattern_mask(p.x, -40.0, 0.05, noiseTex);
    let coat2Col = color_mixOklab__lift1(coat1Col, in2, vec3<f32>(0.80564964, 0.008019308, 0.15596503), noiseTex);
    let in3 = pattern_mask(p.x, -20.0, 0.05, noiseTex);
    let coat3Col = color_mixOklab__lift1(coat2Col, in3, vec3<f32>(0.57738805, -0.11428787, 0.054182958), noiseTex);
    let in4 = pattern_mask(p.x, 0.0, 0.05, noiseTex);
    let coat4Col = color_mixOklab__lift1(coat3Col, in4, vec3<f32>(0.476434, -0.022654433, -0.15391178), noiseTex);
    let side = pattern_mask(-p.y, 0.0, 0.05, noiseTex);
    let coat5Col = color_mixOklab__lift1(coat4Col, side, vec3<f32>(0.46999806, 0.096198514, -0.106830716), noiseTex);
    let gsl__surfgrad__oakBlank = vec3<f32>(select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))));
    let vector_zero = vec3<f32>(0.0, 0.0, 0.0);
    let oakBlank = builtin_gcl_closure_boxCentered__lift1(p, vector_zero, vec3<f32>(100.0, 20.0, 20.0), noiseTex);
    let gsl__surf__oakBlank = p - gsl__surfgrad__oakBlank * oakBlank / max(dot(gsl__surfgrad__oakBlank, gsl__surfgrad__oakBlank), 0.000000000001);
    let gsl__surfread__oakBlank_2 = gsl_remap_3(gsl__surf__oakBlank, vector_zero, material_bulk_wood_whiteOakNumber, vector_dirX, material_bulk_wood_defaultLook, material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData, material_bulk_wood_stainUptake, material_bulk_wood_knotStyleData, noiseTex);
    let gsl__top__coat1 = gsl__surfread__oakBlank_2.y;
    let gsl__top__oak = gsl__surfread__oakBlank_2.w;
    let gsl__inc__coat1 = gsl__top__coat1 - gsl__top__oak;
    let gsl__topbuild__oak = gsl__surfread__oakBlank_2.z;
    let gsl__disp__oak = oakBlank - gsl_buildScaleK * gsl__topbuild__oak - gsl_dispScaleK * (gsl__top__oak - gsl__topbuild__oak);
    let gsl__under__coat1 = gsl__disp__oak;
    let gsl__surfread__oakBlank_1 = gsl_remap_2(gsl__surf__oakBlank, vector_zero, material_bulk_wood_whiteOakNumber, vector_dirX, material_bulk_wood_defaultLook, material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData, material_bulk_wood_stainUptake, material_bulk_wood_knotStyleData, noiseTex);
    let gsl__top__coat2 = gsl__surfread__oakBlank_1.w;
    let gsl__inc__coat2 = gsl__top__coat2 - gsl__top__coat1;
    let gsl__topbuild__coat1 = gsl__surfread__oakBlank_2.x;
    let gsl__disp__coat1 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat1 - gsl_dispScaleK * (gsl__top__coat1 - gsl__topbuild__coat1);
    let gsl__under__coat2 = gsl__disp__coat1;
    let gsl__top__coat3 = gsl__surfread__oakBlank_1.y;
    let gsl__inc__coat3 = gsl__top__coat3 - gsl__top__coat2;
    let gsl__topbuild__coat2 = gsl__surfread__oakBlank_1.z;
    let gsl__disp__coat2 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat2 - gsl_dispScaleK * (gsl__top__coat2 - gsl__topbuild__coat2);
    let gsl__under__coat3 = gsl__disp__coat2;
    let gsl__surfread__oakBlank_0 = gsl_remap(gsl__surf__oakBlank, vector_zero, material_bulk_wood_whiteOakNumber, vector_dirX, material_bulk_wood_defaultLook, material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData, material_bulk_wood_stainUptake, material_bulk_wood_knotStyleData, noiseTex);
    let gsl__top__coat4 = gsl__surfread__oakBlank_0.w;
    let gsl__inc__coat4 = gsl__top__coat4 - gsl__top__coat3;
    let gsl__topbuild__coat3 = gsl__surfread__oakBlank_1.x;
    let gsl__disp__coat3 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat3 - gsl_dispScaleK * (gsl__top__coat3 - gsl__topbuild__coat3);
    let gsl__under__coat4 = gsl__disp__coat3;
    let gsl__incbuild__coat5 = gsl__surfread__oakBlank_0.y;
    let gsl__topbuild__coat4 = gsl__surfread__oakBlank_0.z;
    let gsl__disp__coat4 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat4 - gsl_dispScaleK * (gsl__top__coat4 - gsl__topbuild__coat4);
    let cutout = builtin_axis__lift1(p, vec3<f32>(50.0, 0.0, 68.94153), vec3<f32>(0.0, 1.0, 0.0), noiseTex) - 51.74153;
    let gsl__disp__cut = builtin_differenceSharp(gsl__disp__coat4, cutout, noiseTex);
    let gsl__under__coat5 = gsl__disp__cut;
    let gsl__inc__coat5 = gsl__incbuild__coat5 + clamp(1.0 - (gsl__under__coat5 - gsl__disp__coat4) / 0.05, 0.0, 1.0) * gsl__surfread__oakBlank_0.x;
    return vec4<f32>(select(coat5Col, select(coat4Col, select(coat3Col, select(coat2Col, select(coat1Col, oakCol, select(0.0, 1.0, gsl__inc__coat1 <= 0.002 || gsl__under__coat1 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat2 <= 0.002 || gsl__under__coat2 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat3 <= 0.002 || gsl__under__coat3 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat4 <= 0.002 || gsl__under__coat4 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat5 <= 0.002 || gsl__under__coat5 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), 1.0);
  }
  return vec4<f32>(0.0, 0.0, 0.0, 0.0);
}
fn gsl_materialField(p: vec3<f32>, time: f32, gsl_materialIdx: u32, noiseTex: texture_3d<f32>) -> gsl_material {
  if (gsl_materialIdx == 1u) {
    let material_bulk_wood_whiteOakNumber = 0.0;
    let vector_dirX = vec3<f32>(1.0, 0.0, 0.0);
    let material_bulk_wood_defaultLook = vec3<f32>(0.0, 0.0, 0.0);
    let gsl_tmp_2 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0);
    let gsl_tmp_1 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
    let gsl_tmp_4 = select(0.0, gsl_tmp_2.x, gsl_tmp_1.x + 0.0 > 0.0);
    let gsl_tmp_5 = select(0.0, gsl_tmp_2.y, gsl_tmp_1.y + 0.0 > 0.0);
    let gsl_tmp_6 = select(0.0, gsl_tmp_2.z, gsl_tmp_1.z + 0.0 > 0.0);
    let gsl_tmp_3 = 0.0 + max(gsl_tmp_1.x + 0.0, 0.0) * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * max(gsl_tmp_1.z + 0.0, 0.0);
    let gsl_tmp_8 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0);
    let gsl_tmp_7 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
    let gsl_tmp_10 = select(0.0, gsl_tmp_8.x, gsl_tmp_7.x + 0.0 > 0.0);
    let gsl_tmp_11 = select(0.0, gsl_tmp_8.y, gsl_tmp_7.y + 0.0 > 0.0);
    let gsl_tmp_12 = select(0.0, gsl_tmp_8.z, gsl_tmp_7.z + 0.0 > 0.0);
    let gsl_tmp_9 = 0.0 + max(gsl_tmp_7.x + 0.0, 0.0) * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * max(gsl_tmp_7.z + 0.0, 0.0);
    let gsl_tmp_14 = sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0);
    let gsl_tmp_13 = abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0);
    let gsl_tmp_16 = select(0.0, gsl_tmp_14.x, gsl_tmp_13.x + 0.0 > 0.0);
    let gsl_tmp_17 = select(0.0, gsl_tmp_14.y, gsl_tmp_13.y + 0.0 > 0.0);
    let gsl_tmp_18 = select(0.0, gsl_tmp_14.z, gsl_tmp_13.z + 0.0 > 0.0);
    let gsl_tmp_15 = 0.0 + max(gsl_tmp_13.x + 0.0, 0.0) * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * max(gsl_tmp_13.z + 0.0, 0.0);
    let material_bulk_wood_noStain = mat2x4<f32>(vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    let material_bulk_wood_unfinished = mat2x4<f32>(vec4<f32>(1.0, 1.0, 1.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    let material_bulk_wood_whiteOakData = array<vec4<f32>, 12>(vec4<f32>(1.5, 0.6, 0.3, 0.09), vec4<f32>(0.621, 0.515, 0.403, 0.5), vec4<f32>(0.562, 0.465, 0.363, 1.0), vec4<f32>(0.442, 0.306, 0.187, 1.0), vec4<f32>(0.345, 0.283, 0.216, 1.0), vec4<f32>(0.671, 0.565, 0.463, 20.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.704, 0.592, 0.211, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0));
    let material_bulk_wood_stainUptake = array<vec4<f32>, 49>(vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.8, 0.8, 1.6, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.6), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(0.8, 0.8, 1.04, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.3), vec4<f32>(0.63, 0.57, 1.5, 0.1), vec4<f32>(0.4, 0.4, 0.52, 0.1), vec4<f32>(0.3, 0.3, 0.39, 0.1), vec4<f32>(1.3, 0.5, 1.0, 0.2), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.6), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.7), vec4<f32>(1.0, 1.0, 1.3, 0.4), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.99, 0.81, 2.7, 0.1), vec4<f32>(0.525, 0.475, 1.25, 0.1), vec4<f32>(0.6, 0.6, 1.2, 0.1), vec4<f32>(1.0, 1.0, 2.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.66, 0.54, 1.8, 0.1), vec4<f32>(0.8, 0.8, 1.04, 0.5), vec4<f32>(0.6, 0.6, 0.78, 0.1), vec4<f32>(0.8, 0.8, 1.6, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.1), vec4<f32>(1.3, 0.5, 1.0, 0.6), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.04, 0.4, 0.8, 0.2), vec4<f32>(1.0, 1.0, 1.3, 0.2));
    let material_bulk_wood_knotStyleData = array<vec4<f32>, 49>(vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.3, 0.5), vec4<f32>(6.0, 2.0, 0.4, 0.0), vec4<f32>(6.0, 0.0, 0.7, 0.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(6.0, 0.0, 0.4, 1.0), vec4<f32>(6.0, 0.0, 0.4, 0.5), vec4<f32>(4.0, 0.0, 0.55, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.31, 0.0), vec4<f32>(4.0, 0.0, 0.4, 1.0), vec4<f32>(4.0, 0.0, 0.5, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0));
    let gsl_result_3 = wood_species__lift1__lift1(p, material_bulk_wood_whiteOakNumber, vec3<f32>(0.0, -25.0, -18.0), vector_dirX, material_bulk_wood_defaultLook, 0.0, 200.0, vec3<f32>(select(0.0, select(gsl_tmp_2.z, select(gsl_tmp_2.y, gsl_tmp_2.x, gsl_tmp_1.x > gsl_tmp_1.y), max(gsl_tmp_1.x, gsl_tmp_1.y) > gsl_tmp_1.z), max(max(gsl_tmp_1.x, gsl_tmp_1.y), gsl_tmp_1.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_4 * max(gsl_tmp_1.x + 0.0, 0.0) + max(gsl_tmp_1.x + 0.0, 0.0) * gsl_tmp_4 + gsl_tmp_5 * max(gsl_tmp_1.y + 0.0, 0.0) + max(gsl_tmp_1.y + 0.0, 0.0) * gsl_tmp_5 + gsl_tmp_6 * max(gsl_tmp_1.z + 0.0, 0.0) + max(gsl_tmp_1.z + 0.0, 0.0) * gsl_tmp_6, gsl_tmp_3 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_3, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_8.z, select(gsl_tmp_8.y, gsl_tmp_8.x, gsl_tmp_7.x > gsl_tmp_7.y), max(gsl_tmp_7.x, gsl_tmp_7.y) > gsl_tmp_7.z), max(max(gsl_tmp_7.x, gsl_tmp_7.y), gsl_tmp_7.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_10 * max(gsl_tmp_7.x + 0.0, 0.0) + max(gsl_tmp_7.x + 0.0, 0.0) * gsl_tmp_10 + gsl_tmp_11 * max(gsl_tmp_7.y + 0.0, 0.0) + max(gsl_tmp_7.y + 0.0, 0.0) * gsl_tmp_11 + gsl_tmp_12 * max(gsl_tmp_7.z + 0.0, 0.0) + max(gsl_tmp_7.z + 0.0, 0.0) * gsl_tmp_12, gsl_tmp_9 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_9, 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select(gsl_tmp_14.z, select(gsl_tmp_14.y, gsl_tmp_14.x, gsl_tmp_13.x > gsl_tmp_13.y), max(gsl_tmp_13.x, gsl_tmp_13.y) > gsl_tmp_13.z), max(max(gsl_tmp_13.x, gsl_tmp_13.y), gsl_tmp_13.z) < 0.000000000000000000000000000001) + select(0.0, gsl_tmp_16 * max(gsl_tmp_13.x + 0.0, 0.0) + max(gsl_tmp_13.x + 0.0, 0.0) * gsl_tmp_16 + gsl_tmp_17 * max(gsl_tmp_13.y + 0.0, 0.0) + max(gsl_tmp_13.y + 0.0, 0.0) * gsl_tmp_17 + gsl_tmp_18 * max(gsl_tmp_13.z + 0.0, 0.0) + max(gsl_tmp_13.z + 0.0, 0.0) * gsl_tmp_18, gsl_tmp_15 > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(gsl_tmp_15, 0.000000000000000000000000000001)) > 0.0))))), mat3x4<f32>(vec4<f32>(2.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData[0], material_bulk_wood_whiteOakData[1], material_bulk_wood_whiteOakData[2], material_bulk_wood_whiteOakData[3], material_bulk_wood_whiteOakData[4], material_bulk_wood_whiteOakData[5], material_bulk_wood_whiteOakData[6], material_bulk_wood_whiteOakData[7], material_bulk_wood_whiteOakData[9], material_bulk_wood_whiteOakData[10], material_bulk_wood_stainUptake[0], material_bulk_wood_knotStyleData[0], vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), 1.0, 1.0, vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, -0.0, -1.0), vec3<f32>(-0.0, 1.0, -0.0), vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.3436103, 0.2281885, 0.13498056), vec3<f32>(0.27598056, 0.18306366, 0.10839698), vec3<f32>(0.16422884, 0.076245, 0.029197857), vec3<f32>(0.09752997, 0.06510197, 0.03831073), vec3<f32>(0.40779507, 0.27921206, 0.18137838), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 0.0), 0.3, noiseTex);
    let oakMat = gsl_result_3.v_1;
    let in1 = pattern_mask(p.x, -60.0, 0.05, noiseTex);
    let coat1Mat = material_blend(oakMat, coating_levelled__lift1(oakMat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in1, noiseTex);
    let in2 = pattern_mask(p.x, -40.0, 0.05, noiseTex);
    let coat2Mat = material_blend(coat1Mat, coating_levelled__lift1(coat1Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in2, noiseTex);
    let in3 = pattern_mask(p.x, -20.0, 0.05, noiseTex);
    let coat3Mat = material_blend(coat2Mat, coating_levelled__lift1(coat2Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in3, noiseTex);
    let in4 = pattern_mask(p.x, 0.0, 0.05, noiseTex);
    let coat4Mat = material_blend(coat3Mat, coating_levelled__lift1(coat3Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), in4, noiseTex);
    let side = pattern_mask(-p.y, 0.0, 0.05, noiseTex);
    let coat5Mat = material_blend(coat4Mat, coating_levelled__lift1(coat4Mat, 0.1, 0.000087194894, 0.8309867, 0.0, 0.0, mat4x4<f32>(vec4<f32>(0.0966324, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.0, noiseTex), side, noiseTex);
    let gsl__surfgrad__oakBlank = vec3<f32>(select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))));
    let vector_zero = vec3<f32>(0.0, 0.0, 0.0);
    let oakBlank = builtin_gcl_closure_boxCentered__lift1(p, vector_zero, vec3<f32>(100.0, 20.0, 20.0), noiseTex);
    let gsl__surf__oakBlank = p - gsl__surfgrad__oakBlank * oakBlank / max(dot(gsl__surfgrad__oakBlank, gsl__surfgrad__oakBlank), 0.000000000001);
    let gsl__surfread__oakBlank_2 = gsl_remap_3(gsl__surf__oakBlank, vector_zero, material_bulk_wood_whiteOakNumber, vector_dirX, material_bulk_wood_defaultLook, material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData, material_bulk_wood_stainUptake, material_bulk_wood_knotStyleData, noiseTex);
    let gsl__top__coat1 = gsl__surfread__oakBlank_2.y;
    let gsl__top__oak = gsl__surfread__oakBlank_2.w;
    let gsl__inc__coat1 = gsl__top__coat1 - gsl__top__oak;
    let gsl__topbuild__oak = gsl__surfread__oakBlank_2.z;
    let gsl__disp__oak = oakBlank - gsl_buildScaleK * gsl__topbuild__oak - gsl_dispScaleK * (gsl__top__oak - gsl__topbuild__oak);
    let gsl__under__coat1 = gsl__disp__oak;
    let gsl__surfread__oakBlank_1 = gsl_remap_2(gsl__surf__oakBlank, vector_zero, material_bulk_wood_whiteOakNumber, vector_dirX, material_bulk_wood_defaultLook, material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData, material_bulk_wood_stainUptake, material_bulk_wood_knotStyleData, noiseTex);
    let gsl__top__coat2 = gsl__surfread__oakBlank_1.w;
    let gsl__inc__coat2 = gsl__top__coat2 - gsl__top__coat1;
    let gsl__topbuild__coat1 = gsl__surfread__oakBlank_2.x;
    let gsl__disp__coat1 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat1 - gsl_dispScaleK * (gsl__top__coat1 - gsl__topbuild__coat1);
    let gsl__under__coat2 = gsl__disp__coat1;
    let gsl__top__coat3 = gsl__surfread__oakBlank_1.y;
    let gsl__inc__coat3 = gsl__top__coat3 - gsl__top__coat2;
    let gsl__topbuild__coat2 = gsl__surfread__oakBlank_1.z;
    let gsl__disp__coat2 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat2 - gsl_dispScaleK * (gsl__top__coat2 - gsl__topbuild__coat2);
    let gsl__under__coat3 = gsl__disp__coat2;
    let gsl__surfread__oakBlank_0 = gsl_remap(gsl__surf__oakBlank, vector_zero, material_bulk_wood_whiteOakNumber, vector_dirX, material_bulk_wood_defaultLook, material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData, material_bulk_wood_stainUptake, material_bulk_wood_knotStyleData, noiseTex);
    let gsl__top__coat4 = gsl__surfread__oakBlank_0.w;
    let gsl__inc__coat4 = gsl__top__coat4 - gsl__top__coat3;
    let gsl__topbuild__coat3 = gsl__surfread__oakBlank_1.x;
    let gsl__disp__coat3 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat3 - gsl_dispScaleK * (gsl__top__coat3 - gsl__topbuild__coat3);
    let gsl__under__coat4 = gsl__disp__coat3;
    let gsl__incbuild__coat5 = gsl__surfread__oakBlank_0.y;
    let gsl__topbuild__coat4 = gsl__surfread__oakBlank_0.z;
    let gsl__disp__coat4 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat4 - gsl_dispScaleK * (gsl__top__coat4 - gsl__topbuild__coat4);
    let cutout = builtin_axis__lift1(p, vec3<f32>(50.0, 0.0, 68.94153), vec3<f32>(0.0, 1.0, 0.0), noiseTex) - 51.74153;
    let gsl__disp__cut = builtin_differenceSharp(gsl__disp__coat4, cutout, noiseTex);
    let gsl__under__coat5 = gsl__disp__cut;
    let gsl__inc__coat5 = gsl__incbuild__coat5 + clamp(1.0 - (gsl__under__coat5 - gsl__disp__coat4) / 0.05, 0.0, 1.0) * gsl__surfread__oakBlank_0.x;
    let gsl_m = mat4x4<f32>(select(coat5Mat[0], select(coat4Mat[0], select(coat3Mat[0], select(coat2Mat[0], select(coat1Mat[0], oakMat[0], select(0.0, 1.0, gsl__inc__coat1 <= 0.002 || gsl__under__coat1 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat2 <= 0.002 || gsl__under__coat2 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat3 <= 0.002 || gsl__under__coat3 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat4 <= 0.002 || gsl__under__coat4 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat5 <= 0.002 || gsl__under__coat5 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(coat5Mat[1], select(coat4Mat[1], select(coat3Mat[1], select(coat2Mat[1], select(coat1Mat[1], oakMat[1], select(0.0, 1.0, gsl__inc__coat1 <= 0.002 || gsl__under__coat1 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat2 <= 0.002 || gsl__under__coat2 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat3 <= 0.002 || gsl__under__coat3 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat4 <= 0.002 || gsl__under__coat4 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat5 <= 0.002 || gsl__under__coat5 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(coat5Mat[2], select(coat4Mat[2], select(coat3Mat[2], select(coat2Mat[2], select(coat1Mat[2], oakMat[2], select(0.0, 1.0, gsl__inc__coat1 <= 0.002 || gsl__under__coat1 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat2 <= 0.002 || gsl__under__coat2 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat3 <= 0.002 || gsl__under__coat3 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat4 <= 0.002 || gsl__under__coat4 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat5 <= 0.002 || gsl__under__coat5 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(coat5Mat[3], select(coat4Mat[3], select(coat3Mat[3], select(coat2Mat[3], select(coat1Mat[3], oakMat[3], select(0.0, 1.0, gsl__inc__coat1 <= 0.002 || gsl__under__coat1 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat2 <= 0.002 || gsl__under__coat2 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat3 <= 0.002 || gsl__under__coat3 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat4 <= 0.002 || gsl__under__coat4 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5), select(0.0, 1.0, gsl__inc__coat5 <= 0.002 || gsl__under__coat5 < select(-max(0.01, 2.0 * gsl_pw), 0.001, gsl_buildScaleK + gsl_dispScaleK > 0.0)) > 0.5)); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0);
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

var<private> gsl_dispScaleK: f32 = 0.0;

var<private> gsl_buildScaleK: f32 = 0.0;

fn gsl_displacedParts(p: vec3<f32>, time: f32, noiseTex: texture_3d<f32>) -> array<f32, 1> {
  let gsl_partLo = vec3<f32>(-100.0, -20.0, -20.0);
  let gsl_partHi = vec3<f32>(100.0, 20.0, 20.0);
  let gsl_partBox = gsl_boxDistance(p, gsl_partLo, gsl_partHi);
  var gsl_part = gsl_partBox;
  let vector_zero = vec3<f32>(0.0, 0.0, 0.0);
  let oakBlank = builtin_gcl_closure_boxCentered__lift1(p, vector_zero, vec3<f32>(100.0, 20.0, 20.0), noiseTex);
  let gsl__surfgrad__oakBlank = vec3<f32>(select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(1.0, 0.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 1.0, 0.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))), select(0.0, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, select((sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y) > (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z), max(max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y), (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z) < 0.000000000000000000000000000001) + select(0.0, select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).x, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).y, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0 > 0.0) + select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * select(0.0, (sign(p - vec3<f32>(0.0, 0.0, 0.0)) * vec3<f32>(0.0, 0.0, 1.0)).z, (abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0 > 0.0), 0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) > 0.000000000000000000000000000001) / (2.0 * (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) + 1.0 - select(0.0, 1.0, (sqrt(max(0.0 + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).x + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).y + 0.0, 0.0) + max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0) * max((abs(p - vec3<f32>(0.0, 0.0, 0.0)) - vec3<f32>(100.0, 20.0, 20.0)).z + 0.0, 0.0), 0.000000000000000000000000000001)) > 0.0)))));
  let gsl__surf__oakBlank = p - gsl__surfgrad__oakBlank * oakBlank / max(dot(gsl__surfgrad__oakBlank, gsl__surfgrad__oakBlank), 0.000000000001);
  let material_bulk_wood_whiteOakNumber = 0.0;
  let vector_dirX = vec3<f32>(1.0, 0.0, 0.0);
  let material_bulk_wood_defaultLook = vec3<f32>(0.0, 0.0, 0.0);
  let material_bulk_wood_noStain = mat2x4<f32>(vec4<f32>(1.0, 1.0, 1.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
  let material_bulk_wood_unfinished = mat2x4<f32>(vec4<f32>(1.0, 1.0, 1.0, 3.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
  let material_bulk_wood_whiteOakData = array<vec4<f32>, 12>(vec4<f32>(1.5, 0.6, 0.3, 0.09), vec4<f32>(0.621, 0.515, 0.403, 0.5), vec4<f32>(0.562, 0.465, 0.363, 1.0), vec4<f32>(0.442, 0.306, 0.187, 1.0), vec4<f32>(0.345, 0.283, 0.216, 1.0), vec4<f32>(0.671, 0.565, 0.463, 20.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.5, 0.4, 0.0, 0.0), vec4<f32>(0.704, 0.592, 0.211, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.5), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 0.0));
  let material_bulk_wood_stainUptake = array<vec4<f32>, 49>(vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.8, 0.8, 1.6, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.6), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(0.8, 0.8, 1.04, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.3), vec4<f32>(0.63, 0.57, 1.5, 0.1), vec4<f32>(0.4, 0.4, 0.52, 0.1), vec4<f32>(0.3, 0.3, 0.39, 0.1), vec4<f32>(1.3, 0.5, 1.0, 0.2), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.6), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.7), vec4<f32>(1.0, 1.0, 1.3, 0.4), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.0, 1.0, 1.3, 0.5), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.05, 0.95, 2.5, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.99, 0.81, 2.7, 0.1), vec4<f32>(0.525, 0.475, 1.25, 0.1), vec4<f32>(0.6, 0.6, 1.2, 0.1), vec4<f32>(1.0, 1.0, 2.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(1.1, 0.9, 3.0, 0.1), vec4<f32>(0.66, 0.54, 1.8, 0.1), vec4<f32>(0.8, 0.8, 1.04, 0.5), vec4<f32>(0.6, 0.6, 0.78, 0.1), vec4<f32>(0.8, 0.8, 1.6, 0.1), vec4<f32>(1.0, 1.0, 1.3, 0.1), vec4<f32>(1.3, 0.5, 1.0, 0.6), vec4<f32>(1.3, 0.5, 1.0, 0.3), vec4<f32>(1.04, 0.4, 0.8, 0.2), vec4<f32>(1.0, 1.0, 1.3, 0.2));
  let material_bulk_wood_knotStyleData = array<vec4<f32>, 49>(vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.3, 0.5), vec4<f32>(6.0, 2.0, 0.4, 0.0), vec4<f32>(6.0, 0.0, 0.7, 0.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(6.0, 0.0, 0.4, 1.0), vec4<f32>(6.0, 0.0, 0.4, 0.5), vec4<f32>(4.0, 0.0, 0.55, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0), vec4<f32>(5.0, 2.0, 0.31, 0.0), vec4<f32>(4.0, 0.0, 0.4, 1.0), vec4<f32>(4.0, 0.0, 0.5, 1.0), vec4<f32>(2.0, 0.0, 0.7, 1.0));
  let gsl__surfread__oakBlank_0 = gsl_remap(gsl__surf__oakBlank, vector_zero, material_bulk_wood_whiteOakNumber, vector_dirX, material_bulk_wood_defaultLook, material_bulk_wood_noStain, material_bulk_wood_unfinished, material_bulk_wood_whiteOakData, material_bulk_wood_stainUptake, material_bulk_wood_knotStyleData, noiseTex);
  let gsl__topbuild__coat4 = gsl__surfread__oakBlank_0.z;
  let gsl__top__coat4 = gsl__surfread__oakBlank_0.w;
  let gsl__disp__coat4 = oakBlank - gsl_buildScaleK * gsl__topbuild__coat4 - gsl_dispScaleK * (gsl__top__coat4 - gsl__topbuild__coat4);
  let cutout = builtin_axis__lift1(p, vec3<f32>(50.0, 0.0, 68.94153), vec3<f32>(0.0, 1.0, 0.0), noiseTex) - 51.74153;
  let gsl__disp__cut = builtin_differenceSharp(gsl__disp__coat4, cutout, noiseTex);
  let gsl__under__coat5 = gsl__disp__cut;
  let gsl__incbuild__coat5 = gsl__surfread__oakBlank_0.y;
  let gsl__inc__coat5 = gsl__incbuild__coat5 + clamp(1.0 - (gsl__under__coat5 - gsl__disp__coat4) / 0.05, 0.0, 1.0) * gsl__surfread__oakBlank_0.x;
  let gsl__disp__coat5 = gsl__under__coat5 - gsl_buildScaleK * gsl__incbuild__coat5 - gsl_dispScaleK * (gsl__inc__coat5 - gsl__incbuild__coat5);
  let chamferCut = 26.870058 - (p.z - p.y) / 1.4142135;
  if (gsl_vanishView.w <= 0.0 || gsl_partBox <= gsl_vanishView.w) {
    let gsl_partVanish = gsl_vanish(gsl_partLo, gsl_partHi);
    gsl_part = 1e10;
    if (gsl_partVanish.x > 0.0) { gsl_part = builtin_differenceSharp(gsl__disp__coat5, chamferCut, noiseTex) + gsl_partVanish.y; }
    if (abs(gsl_part) < gsl_partNear.x) { gsl_partNear = vec3<f32>(abs(gsl_part), gsl_partVanish.zw); }
  }
  let gsl__disp__stick = gsl_part;
  return array<f32, 1>(gsl__disp__stick);
}

fn gsl_sdShapeDisplaced(p: vec3<f32>, time: f32, gsl_dispK: f32, gsl_buildK: f32, noiseTex: texture_3d<f32>) -> gsl_shape {
  gsl_dispScaleK = gsl_dispK;
  gsl_buildScaleK = gsl_buildK;
  let gsl_dd = gsl_displacedParts(p, time, noiseTex);
  let gsl_s1 = gsl_shape(gsl_dd[0], 1u);
  return gsl_s1;
}

struct gsl_struct {
  v_1 : f32,
  v_2 : f32,
}
struct gsl_struct_2 {
  v_1 : mat4x4<f32>,
  v_2 : vec3<f32>,
}

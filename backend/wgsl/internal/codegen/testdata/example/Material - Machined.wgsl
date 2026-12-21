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

fn texture_reliefRoughness(roughness: f32, slope: f32, size: f32, noiseTex: texture_3d<f32>) -> f32 {
  return sqrt(roughness * roughness + (1.0 - pattern_fadeDetail(size, noiseTex) * gsl_dispDrawn) * slope * slope);
}

fn material_withRoughness(m: mat4x4<f32>, rough: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let surface = m[0];
  return mat4x4<f32>(vec4<f32>(rough, surface.y, surface.z, surface.w), m[1], m[2], m[3]);
}

fn material_withLay(m: mat4x4<f32>, direction: vec3<f32>, anisotropy: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return mat4x4<f32>(m[0], m[1], m[2], vec4<f32>(direction.x, direction.y, direction.z, anisotropy));
}

fn material_displacement(m: mat4x4<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let volume = m[2];
  return volume.z;
}

fn material_withDisplacement(m: mat4x4<f32>, height: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let volume = m[2];
  return mat4x4<f32>(m[0], m[1], vec4<f32>(volume.x, volume.y, height, volume.w), m[3]);
}

fn material_addDisplacement(m: mat4x4<f32>, height: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return material_withDisplacement(m, material_displacement(m, noiseTex) + height, noiseTex);
}

fn material_withReliefDepth(m: mat4x4<f32>, depth: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let surface = m[0];
  return mat4x4<f32>(vec4<f32>(surface.x, surface.y, surface.z, depth), m[1], m[2], m[3]);
}

fn builtin_intersectSharp(fields: array<f32, 6>, noiseTex: texture_3d<f32>) -> f32 {
  return max(max(max(max(max(fields[0], fields[1]), fields[2]), fields[3]), fields[4]), fields[5]);
}

fn builtin_intersectChamferEdges(fields: array<f32, 6>, offset: f32, noiseTex: texture_3d<f32>) -> f32 {
  return builtin_intersectSharp(array<f32, 6>(builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[0] + fields[0] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[1] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[2] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[3] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[4] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[5] + offset) / 1.4142135, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[1] + fields[0] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[1] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[2] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[1] + fields[3] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[1] + fields[4] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[1] + fields[5] + offset) / 1.4142135, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[2] + fields[0] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[1] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[2] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[3] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[2] + fields[4] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[2] + fields[5] + offset) / 1.4142135, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[3] + fields[0] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[1] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[2] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[3] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[4] + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields[3] + fields[5] + offset) / 1.4142135, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[4] + fields[0] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[1] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[2] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[3] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[4] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[5] + offset) / 1.4142135, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[5] + fields[0] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[1] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[2] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[3] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[4] + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[5] + offset) / 1.4142135, 0.0 > 0.0)), noiseTex)), noiseTex);
}

fn builtin_intersectChamferVertices(fields: array<f32, 6>, offset: f32, noiseTex: texture_3d<f32>) -> f32 {
  return builtin_intersectSharp(array<f32, 6>(builtin_intersectSharp(array<f32, 6>(builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[0] + fields[0] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[0] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[0] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[0] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[0] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[0] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[0] + fields[1] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[1] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[1] + fields[2] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[1] + fields[3] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[1] + fields[4] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[1] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[0] + fields[2] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[2] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[2] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[2] + fields[3] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[2] + fields[4] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[2] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[0] + fields[3] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[3] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[3] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[3] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[3] + fields[4] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[0] + fields[3] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[0] + fields[4] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[4] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[4] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[4] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[4] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[4] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[0] + fields[5] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[5] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[5] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[5] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[5] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[0] + fields[5] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex)), noiseTex), builtin_intersectSharp(array<f32, 6>(builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[1] + fields[0] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[0] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[0] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[0] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[0] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[0] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[1] + fields[1] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[1] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[1] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[1] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[1] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[1] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[1] + fields[2] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[2] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[2] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[2] + fields[3] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[1] + fields[2] + fields[4] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[1] + fields[2] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[1] + fields[3] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[3] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[3] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[3] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[3] + fields[4] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[1] + fields[3] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[1] + fields[4] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[4] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[4] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[4] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[4] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[4] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[1] + fields[5] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[5] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[5] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[5] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[5] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[1] + fields[5] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex)), noiseTex), builtin_intersectSharp(array<f32, 6>(builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[2] + fields[0] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[0] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[0] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[0] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[0] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[0] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[2] + fields[1] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[1] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[1] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[1] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[1] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[1] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[2] + fields[2] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[2] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[2] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[2] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[2] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[2] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[2] + fields[3] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[3] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[3] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[3] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[3] + fields[4] + offset) / 1.7320508, 1.0 > 0.0), select(-100000.0, (fields[2] + fields[3] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[2] + fields[4] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[4] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[4] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[4] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[4] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[4] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[2] + fields[5] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[5] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[5] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[5] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[5] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[2] + fields[5] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex)), noiseTex), builtin_intersectSharp(array<f32, 6>(builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[3] + fields[0] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[0] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[0] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[0] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[0] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[0] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[3] + fields[1] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[1] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[1] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[1] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[1] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[1] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[3] + fields[2] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[2] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[2] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[2] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[2] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[2] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[3] + fields[3] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[3] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[3] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[3] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[3] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[3] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[3] + fields[4] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[4] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[4] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[4] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[4] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[4] + fields[5] + offset) / 1.7320508, 1.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[3] + fields[5] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[5] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[5] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[5] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[5] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[3] + fields[5] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex)), noiseTex), builtin_intersectSharp(array<f32, 6>(builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[4] + fields[0] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[0] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[0] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[0] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[0] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[0] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[4] + fields[1] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[1] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[1] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[1] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[1] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[1] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[4] + fields[2] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[2] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[2] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[2] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[2] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[2] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[4] + fields[3] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[3] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[3] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[3] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[3] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[3] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[4] + fields[4] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[4] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[4] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[4] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[4] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[4] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[4] + fields[5] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[5] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[5] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[5] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[5] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[4] + fields[5] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex)), noiseTex), builtin_intersectSharp(array<f32, 6>(builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[5] + fields[0] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[0] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[0] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[0] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[0] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[0] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[5] + fields[1] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[1] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[1] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[1] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[1] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[1] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[5] + fields[2] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[2] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[2] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[2] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[2] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[2] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[5] + fields[3] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[3] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[3] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[3] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[3] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[3] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[5] + fields[4] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[4] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[4] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[4] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[4] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[4] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex), builtin_intersectSharp(array<f32, 6>(select(-100000.0, (fields[5] + fields[5] + fields[0] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[5] + fields[1] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[5] + fields[2] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[5] + fields[3] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[5] + fields[4] + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields[5] + fields[5] + fields[5] + offset) / 1.7320508, 0.0 > 0.0)), noiseTex)), noiseTex)), noiseTex);
}

fn builtin_intersectChamfer__lift1(fields: array<f32, 6>, gsl_lift1: f32, gsl_lift2: f32, noiseTex: texture_3d<f32>) -> f32 {
  return max(max(builtin_intersectSharp(fields, noiseTex), builtin_intersectChamferEdges(fields, gsl_lift1, noiseTex)), builtin_intersectChamferVertices(fields, gsl_lift2, noiseTex));
}

fn noise_cellularF1F2CellLattice(q: vec3<f32>, noiseTex: texture_3d<f32>) -> gsl_struct {
  var gsl_result : gsl_struct;
  gsl_result.v_1 = gsl_cellularScan(q, 1, noiseTex).f1;
  gsl_result.v_2 = gsl_cellularScan(q, 1, noiseTex).f2;
  gsl_result.v_3 = gsl_cellularScan(q, 1, noiseTex).nearCell;
  return gsl_result;
}

fn noise_cellularCell(p: vec3<f32>, size: f32, noiseTex: texture_3d<f32>) -> gsl_struct {
  let gsl_result = noise_cellularF1F2CellLattice(p / size, noiseTex);
  let f1 = gsl_result.v_1;
  let f2 = gsl_result.v_2;
  let cell = gsl_result.v_3;
  var gsl_result_2 : gsl_struct;
  gsl_result_2.v_1 = f1 * size;
  gsl_result_2.v_2 = f2 * size;
  gsl_result_2.v_3 = cell;
  return gsl_result_2;
}

fn pattern_fadeTo(gsl_var_value: f32, mean: f32, size: f32, noiseTex: texture_3d<f32>) -> f32 {
  return mean + (gsl_var_value - mean) * pattern_fadeDetail(size, noiseTex);
}

fn builtin_sphere(p: vec3<f32>, radius: f32, noiseTex: texture_3d<f32>) -> f32 {
  return length(p) - radius;
}

fn builtin_axis__lift1(p: vec3<f32>, origin: vec3<f32>, gsl_lift1: vec3<f32>, noiseTex: texture_3d<f32>) -> f32 {
  let offset = p - origin;
  let along = dot(offset, gsl_lift1);
  let perp = offset - gsl_lift1 * along;
  return length(perp);
}

fn material_blend(a: mat4x4<f32>, b: mat4x4<f32>, t: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  return mat4x4<f32>(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t);
}

fn texture_grainShade(p: vec3<f32>, size: f32, spread: f32, noiseTex: texture_3d<f32>) -> f32 {
  var gsl_detailValue = 1.0;
  if (max(gsl_pw, gsl_detailPw) < 0.5 * (size)) { let gsl_detailOuterPw = gsl_pw; gsl_pw = max(gsl_pw, gsl_detailPw);
    let gsl_result_2 = noise_cellularCell(p, size, noiseTex);
    let cell = gsl_result_2.v_3;
    let pick = fract(textureLoad(noiseTex, vec3<i32>(floor(cell + vec3<f32>(47.0, 13.0, 29.0))) & vec3<i32>(63), 0).rgb + textureLoad(noiseTex, vec3<i32>(floor((cell + vec3<f32>(47.0, 13.0, 29.0)) / 64.0)) & vec3<i32>(63), 0).rgb);
    gsl_detailValue = pattern_fadeTo(1.0 + spread * (2.0 * pick.x - 1.0), 1.0, size, noiseTex);
    gsl_pw = gsl_detailOuterPw;
  }
  let shade = gsl_detailValue;
  return shade;
}

fn machined_layFinish(baseMaterial: mat4x4<f32>, direction: vec3<f32>, along: f32, across: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let alpha = sqrt(along * across);
  let squeeze = clamp(along / across, 0.1, 1.0);
  let stretch = (1.0 - squeeze) / 0.9;
  let unit = select(vec3<f32>(0.0, 0.0, 0.0), direction / max(length(direction), 0.000001), stretch > 0.0);
  return material_withLay(material_withRoughness(baseMaterial, sqrt(alpha), noiseTex), unit, stretch, noiseTex);
}

fn machined_nosePitch__lift1(s: f32, spacing: f32, radius: f32, gsl_lift1: f32, noiseTex: texture_3d<f32>) -> f32 {
  let x = (s - 0.5) * spacing;
  return sqrt(max(radius * radius - x * x, 0.0)) - gsl_lift1;
}

fn machined_layFinish__lift1(direction: vec3<f32>, gsl_lift1: f32, gsl_lift2: mat4x4<f32>, gsl_lift3: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  let unit = select(vec3<f32>(0.0, 0.0, 0.0), direction / max(length(direction), 0.000001), gsl_lift1 > 0.0);
  return material_withLay(gsl_lift2, unit, gsl_lift3, noiseTex);
}

fn machined_grooveFinish__lift1(baseMaterial: mat4x4<f32>, direction: vec3<f32>, s: f32, spacing: f32, radius: f32, gsl_lift1: f32, gsl_lift2: f32, gsl_lift3: f32, gsl_lift4: mat4x4<f32>, gsl_lift5: f32, noiseTex: texture_3d<f32>) -> mat4x4<f32> {
  var gsl_simpleValue = material_withReliefDepth(material_addDisplacement(machined_layFinish__lift1(direction, gsl_lift3, gsl_lift4, gsl_lift5, noiseTex), -spacing * spacing / (12.0 * radius), noiseTex), gsl_lift2, noiseTex);
  if (gsl_simpleDetail > 0.0) {
    let slope = 0.408 * spacing / radius;
    let across = texture_reliefRoughness(0.02, slope, spacing, noiseTex);
    let fade = pattern_fadeDetail(spacing, noiseTex);
    let gsl_simpleFull = material_withReliefDepth(material_addDisplacement(machined_layFinish(baseMaterial, direction, 0.02, across, noiseTex), -machined_nosePitch__lift1(s, spacing, radius, gsl_lift1, noiseTex) * fade, noiseTex), gsl_lift2, noiseTex);
    gsl_simpleValue = mat4x4<f32>(mix(gsl_simpleValue[0], gsl_simpleFull[0], gsl_simpleDetail), mix(gsl_simpleValue[1], gsl_simpleFull[1], gsl_simpleDetail), mix(gsl_simpleValue[2], gsl_simpleFull[2], gsl_simpleDetail), mix(gsl_simpleValue[3], gsl_simpleFull[3], gsl_simpleDetail));
  }
  let finish = gsl_simpleValue;
  return finish;
}

fn machined_knurlTooth(u: f32, noiseTex: texture_3d<f32>) -> f32 {
  return -abs(fract(u) - 0.5);
}

fn gsl_shapeParts(p: vec3<f32>, time: f32, noiseTex: texture_3d<f32>) -> array<f32, 7> {
  gsl_partNear = vec3<f32>(1e10, 1e10, 1e10);
  let barSide = builtin_axis__lift1(p, vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), noiseTex) - 10.0;
  let barEnds = max(p.x - 5.0, -p.x - 85.0);
  let barChamfer = (barSide + barEnds + 0.5) / 1.4142135;
  let bar = max(max(barSide, barEnds), barChamfer);
  let gsl_partLo_2 = vec3<f32>(-40.0, -30.0, -8.0);
  let gsl_partHi_2 = vec3<f32>(0.0, -5.0, 8.0);
  let gsl_partBox_2 = gsl_boxDistance(p, gsl_partLo_2, gsl_partHi_2);
  var gsl_part_2 = gsl_partBox_2;
  let slabX = max(p.x - 0.0, -40.0 - p.x);
  let slabY = max(p.y - -5.0, -30.0 - p.y);
  let slabZ = max(p.z - 8.0, -8.0 - p.z);
  let edgesX = (slabY + slabZ + 0.5) / 1.4142135;
  let edgesY = (slabX + slabZ + 0.5) / 1.4142135;
  let edgesZ = (slabX + slabY + 0.5) / 1.4142135;
  let corners = (slabX + slabY + slabZ + 0.5) / 1.7320508;
  if (gsl_vanishView.w <= 0.0 || gsl_partBox_2 <= gsl_vanishView.w) {
    let gsl_partVanish_2 = gsl_vanish(gsl_partLo_2, gsl_partHi_2);
    gsl_part_2 = 1e10;
    if (gsl_partVanish_2.x > 0.0) { gsl_part_2 = max(max(max(max(max(max(slabX, slabY), slabZ), edgesX), edgesY), edgesZ), corners) + gsl_partVanish_2.y; }
    if (abs(gsl_part_2) < gsl_partNear.x) { gsl_partNear = vec3<f32>(abs(gsl_part_2), gsl_partVanish_2.zw); }
  }
  let block = gsl_part_2;
  let gsl_partLo_3 = vec3<f32>(10.0, -30.0, -3.0);
  let gsl_partHi_3 = vec3<f32>(30.0, -5.0, 3.0);
  let gsl_partBox_3 = gsl_boxDistance(p, gsl_partLo_3, gsl_partHi_3);
  var gsl_part_3 = gsl_partBox_3;
  if (gsl_vanishView.w <= 0.0 || gsl_partBox_3 <= gsl_vanishView.w) {
    let gsl_partVanish_3 = gsl_vanish(gsl_partLo_3, gsl_partHi_3);
    gsl_part_3 = 1e10;
    if (gsl_partVanish_3.x > 0.0) { gsl_part_3 = builtin_intersectChamfer__lift1(array<f32, 6>(p.x - 30.0, 10.0 - p.x, p.y - -5.0, -30.0 - p.y, p.z - 3.0, -3.0 - p.z), 0.3, 0.3, noiseTex) + gsl_partVanish_3.y; }
    if (abs(gsl_part_3) < gsl_partNear.x) { gsl_partNear = vec3<f32>(abs(gsl_part_3), gsl_partVanish_3.zw); }
  }
  let groundPlate = gsl_part_3;
  let gsl_partLo_4 = vec3<f32>(35.0, -30.0, -3.0);
  let gsl_partHi_4 = vec3<f32>(55.0, -5.0, 3.0);
  let gsl_partBox_4 = gsl_boxDistance(p, gsl_partLo_4, gsl_partHi_4);
  var gsl_part_4 = gsl_partBox_4;
  if (gsl_vanishView.w <= 0.0 || gsl_partBox_4 <= gsl_vanishView.w) {
    let gsl_partVanish_4 = gsl_vanish(gsl_partLo_4, gsl_partHi_4);
    gsl_part_4 = 1e10;
    if (gsl_partVanish_4.x > 0.0) { gsl_part_4 = builtin_intersectChamfer__lift1(array<f32, 6>(p.x - 55.0, 35.0 - p.x, p.y - -5.0, -30.0 - p.y, p.z - 3.0, -3.0 - p.z), 0.3, 0.3, noiseTex) + gsl_partVanish_4.y; }
    if (abs(gsl_part_4) < gsl_partNear.x) { gsl_partNear = vec3<f32>(abs(gsl_part_4), gsl_partVanish_4.zw); }
  }
  let brushedPlate = gsl_part_4;
  let beads = builtin_sphere(p - vec3<f32>(20.0, 25.0, 0.0), 8.0, noiseTex);
  let sand = builtin_sphere(p - vec3<f32>(45.0, 25.0, 0.0), 8.0, noiseTex);
  let knobBlank = builtin_axis__lift1(p, vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), noiseTex) - 8.0;
  let gsl_tmp_6 = p - vec3<f32>(0.0, 50.0, 0.0);
  let gsl_tmp_7 = gsl_tmp_6 - vec3<f32>(0.0, 0.0, 1.0) * dot(gsl_tmp_6, vec3<f32>(0.0, 0.0, 1.0));
  let gsl_tmp_9 = (atan2(dot(gsl_tmp_7, vec3<f32>(-0.70710737, -0.7071062, 0.0)), dot(gsl_tmp_7, vec3<f32>(-0.7071062, 0.70710737, 0.0))) / 6.2831855 + 0.5) * 50.0;
  let gsl_tmp_10 = dot(gsl_tmp_6, vec3<f32>(0.0, 0.0, 1.0)) / 1.0;
  let gsl_tmp_11 = machined_knurlTooth(gsl_tmp_9 + 0.57735 * gsl_tmp_10, noiseTex);
  let gsl_tmp_12 = machined_knurlTooth(gsl_tmp_9 - 0.57735 * gsl_tmp_10, noiseTex);
  let knurlHeight = min(gsl_tmp_11, gsl_tmp_12) * 1.0 + 0.25 + 0.0;
  let runOut = clamp((10.5 - abs(p.z)) / 0.5, 0.0, 1.0);
  let knobSide = (knobBlank - knurlHeight * runOut) / 3.2;
  let knobEnds = abs(p.z) - 12.0;
  let knobChamfer = (knobBlank + knobEnds + 0.5) / 1.4142135;
  let knob = max(max(knobSide, knobEnds), knobChamfer);
  return array<f32, 7>(bar, block, groundPlate, brushedPlate, beads, sand, knob);
}

fn sdShape(p: vec3<f32>, time: f32, noiseTex: texture_3d<f32>) -> gsl_shape {
  let gsl_d = gsl_shapeParts(p, time, noiseTex);
  let gsl_s1 = gsl_shape(gsl_d[0], 1u);
  let gsl_s2 = gsl_shape(gsl_d[1], 2u);
  let gsl_s3 = gsl_shape(gsl_d[2], 3u);
  let gsl_s4 = gsl_shape(gsl_d[3], 4u);
  let gsl_s5 = gsl_shape(gsl_d[4], 5u);
  let gsl_s6 = gsl_shape(gsl_d[5], 6u);
  let gsl_s7 = gsl_shape(gsl_d[6], 7u);
  return gsl_min(gsl_min(gsl_min(gsl_min(gsl_min(gsl_min(gsl_s1, gsl_s2), gsl_s3), gsl_s4), gsl_s5), gsl_s6), gsl_s7);
}
fn gsl_colorField(p: vec3<f32>, time: f32, gsl_colorIdx: u32, noiseTex: texture_3d<f32>) -> vec4<f32> {
  if (gsl_colorIdx == 1u) {
    let barSide = builtin_axis__lift1(p, vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), noiseTex) - 10.0;
    let barEnds = max(p.x - 5.0, -p.x - 85.0);
    let gsl_tmp_13 = (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0;
    let gsl_tmp_14 = (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0;
    let barChamferMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0)) / 0.05), 0.05, 0.4, 0.399218, 0.00078201445, 1.0, mat4x4<f32>(vec4<f32>(0.18193479, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.7054583, noiseTex);
    let endMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(length(p - vec3<f32>(-40.0, 25.0, 0.0) - vec3<f32>(1.0, 0.0, 0.0) * dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0))) / 0.2), 0.2, 0.8, 0.7937254, 0.0062746066, 1.0, mat4x4<f32>(vec4<f32>(0.21352836, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8973173, noiseTex);
    let sideMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0)) / 0.2), 0.2, 0.8, 0.7937254, 0.0062746066, 1.0, mat4x4<f32>(vec4<f32>(0.21352836, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8973173, noiseTex);
    let gsl__incbuild__barChamfer = barChamferMat[2].w - clamp((endMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[2], sideMat[2], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)).w;
    let gsl__inc__barChamfer = barChamferMat[2].z - clamp((endMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[2], sideMat[2], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)).z;
    let gsl__under__barSide = builtin_axis__lift1(p, vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), noiseTex) - 10.0;
    let gsl__incbuild__barSide = sideMat[2].w;
    let gsl__inc__barSide = sideMat[2].z;
    let gsl__disp__barSide = gsl__under__barSide - gsl_buildScaleK * gsl__incbuild__barSide - gsl_dispScaleK * (gsl__inc__barSide - gsl__incbuild__barSide);
    let gsl__under__barEnds = max(p.x - 5.0, -p.x - 85.0);
    let gsl__incbuild__barEnds = endMat[2].w;
    let gsl__inc__barEnds = endMat[2].z;
    let gsl__disp__barEnds = gsl__under__barEnds - gsl_buildScaleK * gsl__incbuild__barEnds - gsl_dispScaleK * (gsl__inc__barEnds - gsl__incbuild__barEnds);
    let gsl__under__barChamfer = (gsl__disp__barSide + gsl__disp__barEnds + 0.5) / 1.4142135;
    let barChamfer = (barSide + barEnds + 0.5) / 1.4142135;
    return vec4<f32>(clamp(select(vec3<f32>(0.77, 0.78, 0.78), clamp((vec3<f32>(0.77, 0.78, 0.78) * gsl_tmp_13 + vec3<f32>(0.77, 0.78, 0.78) * gsl_tmp_14 + select(vec3<f32>(0.77, 0.78, 0.78), vec3<f32>(0.77, 0.78, 0.78), barSide < barEnds) * max(1.0 - (gsl_tmp_13 + gsl_tmp_14), 0.0)) / max(gsl_tmp_13 + gsl_tmp_14, 1.0), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0)), select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__barChamfer + gsl_dispScaleK * (gsl__inc__barChamfer - gsl__incbuild__barChamfer) > 0.002 && gsl__under__barChamfer < 0.001) > 0.5) * select(1.0, select(0.0, 0.0, barSide > barEnds), max(barSide, barEnds) > barChamfer) + vec3<f32>(0.77, 0.78, 0.78) * select(0.0, select(1.0, 0.0, barSide > barEnds), max(barSide, barEnds) > barChamfer) + vec3<f32>(0.77, 0.78, 0.78) * select(0.0, select(0.0, 1.0, barSide > barEnds), max(barSide, barEnds) > barChamfer), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0)), 1.0);
  }
  if (gsl_colorIdx == 2u) {
    let slabX = max(p.x - 0.0, -40.0 - p.x);
    let slabY = max(p.y - -5.0, -30.0 - p.y);
    let slabZ = max(p.z - 8.0, -8.0 - p.z);
    let gsl_tmp_15 = (1.7320508 - (slabX + slabY + slabZ + 0.5) * 0.0) / 3.0;
    let gsl_tmp_16 = (1.7320508 - (slabX + slabY + slabZ + 0.5) * 0.0) / 3.0;
    let gsl_tmp_17 = (1.7320508 - (slabX + slabY + slabZ + 0.5) * 0.0) / 3.0;
    let gsl_tmp_18 = clamp((vec3<f32>(0.9621, 0.9654, 0.9658) * gsl_tmp_15 + vec3<f32>(0.9621, 0.9654, 0.9658) * gsl_tmp_16 + vec3<f32>(0.9621, 0.9654, 0.9658) * gsl_tmp_17 + select(select(vec3<f32>(0.9621, 0.9654, 0.9658), vec3<f32>(0.9621, 0.9654, 0.9658), slabY < slabX), vec3<f32>(0.9621, 0.9654, 0.9658), slabZ < min(slabX, slabY)) * max(1.0 - (gsl_tmp_15 + gsl_tmp_16 + gsl_tmp_17), 0.0)) / max(gsl_tmp_15 + gsl_tmp_16 + gsl_tmp_17, 1.0), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0));
    let edgesY = (slabX + slabZ + 0.5) / 1.4142135;
    let edgesZ = (slabX + slabY + 0.5) / 1.4142135;
    let corners = (slabX + slabY + slabZ + 0.5) / 1.7320508;
    let edgesX = (slabY + slabZ + 0.5) / 1.4142135;
    let gsl_tmp_20 = min(min(min(min(corners, edgesX), edgesY), edgesZ), slabX);
    let gsl_tmp_19 = select(select(1.0, select(1.0, 1.0, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(1.0, 1.0, slabZ > edgesX), select(1.0, 1.0, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners));
    return vec4<f32>(clamp((vec3<f32>(select(select(gsl_tmp_18.x, select(0.9621, 0.9621, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.9621, 0.9621, slabZ > edgesX), select(0.9621, 0.9621, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners)), select(select(gsl_tmp_18.y, select(0.9654, 0.9654, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.9654, 0.9654, slabZ > edgesX), select(0.9654, 0.9654, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners)), select(select(gsl_tmp_18.z, select(0.9658, 0.9658, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.9658, 0.9658, slabZ > edgesX), select(0.9658, 0.9658, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners))) + select(select(select(select(select(select(gsl_tmp_18, vec3<f32>(0.9621, 0.9654, 0.9658), edgesX < corners), vec3<f32>(0.9621, 0.9654, 0.9658), edgesY < min(corners, edgesX)), vec3<f32>(0.9621, 0.9654, 0.9658), edgesZ < min(min(corners, edgesX), edgesY)), vec3<f32>(0.9621, 0.9654, 0.9658), slabX < min(min(min(corners, edgesX), edgesY), edgesZ)), vec3<f32>(0.9621, 0.9654, 0.9658), slabY < gsl_tmp_20), vec3<f32>(0.9621, 0.9654, 0.9658), slabZ < min(gsl_tmp_20, slabY)) * max(1.0 - gsl_tmp_19, 0.0)) / max(gsl_tmp_19, 1.0), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0)), 1.0);
  }
  if (gsl_colorIdx == 3u) { return vec4<f32>(vec3<f32>(0.77, 0.78, 0.78), 1.0); }
  if (gsl_colorIdx == 4u) { return vec4<f32>(vec3<f32>(0.8373, 0.8204, 0.7966), 1.0); }
  if (gsl_colorIdx == 5u) { return vec4<f32>(vec3<f32>(0.9621, 0.9654, 0.9658), 1.0); }
  if (gsl_colorIdx == 6u) { return vec4<f32>(vec3<f32>(0.9621, 0.9654, 0.9658), 1.0); }
  if (gsl_colorIdx == 7u) {
    let knobChamferMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(0.0, 0.0, 1.0), p - vec3<f32>(0.0, 50.0, 0.0)), fract(dot(p - vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0)) / 0.05), 0.05, 0.4, 0.399218, 0.00078201445, 1.0, mat4x4<f32>(vec4<f32>(0.18193479, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.7054583, noiseTex);
    let knobEndMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(0.0, 0.0, 1.0), p - vec3<f32>(0.0, 50.0, 0.0)), fract(length(p - vec3<f32>(0.0, 50.0, 0.0) - vec3<f32>(0.0, 0.0, 1.0) * dot(p - vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0))) / 0.15), 0.15, 0.8, 0.7964766, 0.003523384, 1.0, mat4x4<f32>(vec4<f32>(0.19941694, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8300703, noiseTex);
    let gsl__incbuild__knobChamfer = knobChamferMat[2].w - knobEndMat[2].w;
    let gsl__inc__knobChamfer = knobChamferMat[2].z - knobEndMat[2].z;
    let knobBlank = builtin_axis__lift1(p, vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), noiseTex) - 8.0;
    let gsl__under__knobEnds = abs(p.z) - 12.0;
    let gsl__incbuild__knobEnds = knobEndMat[2].w;
    let gsl__inc__knobEnds = knobEndMat[2].z;
    let gsl__disp__knobEnds = gsl__under__knobEnds - gsl_buildScaleK * gsl__incbuild__knobEnds - gsl_dispScaleK * (gsl__inc__knobEnds - gsl__incbuild__knobEnds);
    let gsl__under__knobChamfer = (knobBlank + gsl__disp__knobEnds + 0.5) / 1.4142135;
    let gsl_tmp_6 = p - vec3<f32>(0.0, 50.0, 0.0);
    let gsl_tmp_7 = gsl_tmp_6 - vec3<f32>(0.0, 0.0, 1.0) * dot(gsl_tmp_6, vec3<f32>(0.0, 0.0, 1.0));
    let gsl_tmp_9 = (atan2(dot(gsl_tmp_7, vec3<f32>(-0.70710737, -0.7071062, 0.0)), dot(gsl_tmp_7, vec3<f32>(-0.7071062, 0.70710737, 0.0))) / 6.2831855 + 0.5) * 50.0;
    let gsl_tmp_10 = dot(gsl_tmp_6, vec3<f32>(0.0, 0.0, 1.0)) / 1.0;
    let gsl_tmp_11 = machined_knurlTooth(gsl_tmp_9 + 0.57735 * gsl_tmp_10, noiseTex);
    let gsl_tmp_12 = machined_knurlTooth(gsl_tmp_9 - 0.57735 * gsl_tmp_10, noiseTex);
    let knurlHeight = min(gsl_tmp_11, gsl_tmp_12) * 1.0 + 0.25 + 0.0;
    let runOut = clamp((10.5 - abs(p.z)) / 0.5, 0.0, 1.0);
    let knobSide = (knobBlank - knurlHeight * runOut) / 3.2;
    let knobEnds = abs(p.z) - 12.0;
    let knobChamfer = (knobBlank + knobEnds + 0.5) / 1.4142135;
    return vec4<f32>(clamp(select(vec3<f32>(0.77, 0.78, 0.78), vec3<f32>(0.77, 0.78, 0.78), select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__knobChamfer + gsl_dispScaleK * (gsl__inc__knobChamfer - gsl__incbuild__knobChamfer) > 0.002 && gsl__under__knobChamfer < 0.001) > 0.5) * select(1.0, select(0.0, 0.0, knobSide > knobEnds), max(knobSide, knobEnds) > knobChamfer) + vec3<f32>(0.77, 0.78, 0.78) * select(0.0, select(1.0, 0.0, knobSide > knobEnds), max(knobSide, knobEnds) > knobChamfer) + vec3<f32>(0.77, 0.78, 0.78) * select(0.0, select(0.0, 1.0, knobSide > knobEnds), max(knobSide, knobEnds) > knobChamfer), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0)), 1.0);
  }
  return vec4<f32>(0.0, 0.0, 0.0, 0.0);
}
fn gsl_materialField(p: vec3<f32>, time: f32, gsl_materialIdx: u32, noiseTex: texture_3d<f32>) -> gsl_material {
  if (gsl_materialIdx == 1u) {
    let barChamferMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0)) / 0.05), 0.05, 0.4, 0.399218, 0.00078201445, 1.0, mat4x4<f32>(vec4<f32>(0.18193479, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.7054583, noiseTex);
    let endMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(length(p - vec3<f32>(-40.0, 25.0, 0.0) - vec3<f32>(1.0, 0.0, 0.0) * dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0))) / 0.2), 0.2, 0.8, 0.7937254, 0.0062746066, 1.0, mat4x4<f32>(vec4<f32>(0.21352836, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8973173, noiseTex);
    let barSide = builtin_axis__lift1(p, vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), noiseTex) - 10.0;
    let barEnds = max(p.x - 5.0, -p.x - 85.0);
    let sideMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0)) / 0.2), 0.2, 0.8, 0.7937254, 0.0062746066, 1.0, mat4x4<f32>(vec4<f32>(0.21352836, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8973173, noiseTex);
    let gsl__incbuild__barChamfer = barChamferMat[2].w - clamp((endMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[2], sideMat[2], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)).w;
    let gsl__inc__barChamfer = barChamferMat[2].z - clamp((endMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[2], sideMat[2], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)).z;
    let gsl__under__barSide = builtin_axis__lift1(p, vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), noiseTex) - 10.0;
    let gsl__incbuild__barSide = sideMat[2].w;
    let gsl__inc__barSide = sideMat[2].z;
    let gsl__disp__barSide = gsl__under__barSide - gsl_buildScaleK * gsl__incbuild__barSide - gsl_dispScaleK * (gsl__inc__barSide - gsl__incbuild__barSide);
    let gsl__under__barEnds = max(p.x - 5.0, -p.x - 85.0);
    let gsl__incbuild__barEnds = endMat[2].w;
    let gsl__inc__barEnds = endMat[2].z;
    let gsl__disp__barEnds = gsl__under__barEnds - gsl_buildScaleK * gsl__incbuild__barEnds - gsl_dispScaleK * (gsl__inc__barEnds - gsl__incbuild__barEnds);
    let gsl__under__barChamfer = (gsl__disp__barSide + gsl__disp__barEnds + 0.5) / 1.4142135;
    let gsl_tmp_22 = mat4x4<f32>(select(barChamferMat[0], clamp((endMat[0] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[0] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[0], sideMat[0], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 10000.0, 10000.0)), select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__barChamfer + gsl_dispScaleK * (gsl__inc__barChamfer - gsl__incbuild__barChamfer) > 0.002 && gsl__under__barChamfer < 0.001) > 0.5), select(barChamferMat[1], clamp((endMat[1] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[1] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[1], sideMat[1], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 10000.0)), select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__barChamfer + gsl_dispScaleK * (gsl__inc__barChamfer - gsl__incbuild__barChamfer) > 0.002 && gsl__under__barChamfer < 0.001) > 0.5), select(barChamferMat[2], clamp((endMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[2], sideMat[2], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)), select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__barChamfer + gsl_dispScaleK * (gsl__inc__barChamfer - gsl__incbuild__barChamfer) > 0.002 && gsl__under__barChamfer < 0.001) > 0.5), select(barChamferMat[3], clamp((endMat[3] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[3] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[3], sideMat[3], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(-10000.0, -10000.0, -10000.0, 0.0), vec4<f32>(10000.0, 10000.0, 10000.0, 1.0)), select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__barChamfer + gsl_dispScaleK * (gsl__inc__barChamfer - gsl__incbuild__barChamfer) > 0.002 && gsl__under__barChamfer < 0.001) > 0.5));
    let barChamfer = (barSide + barEnds + 0.5) / 1.4142135;
    let gsl_tmp_21 = select(1.0, select(0.0, 0.0, barSide > barEnds), max(barSide, barEnds) > barChamfer);
    let gsl_tmp_23 = select(0.0, select(1.0, 0.0, barSide > barEnds), max(barSide, barEnds) > barChamfer);
    let gsl_tmp_24 = select(0.0, select(0.0, 1.0, barSide > barEnds), max(barSide, barEnds) > barChamfer);
    let gsl_m = mat4x4<f32>(clamp(gsl_tmp_22[0] * gsl_tmp_21 + endMat[0] * gsl_tmp_23 + sideMat[0] * gsl_tmp_24, vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 10000.0, 10000.0)), clamp(gsl_tmp_22[1] * gsl_tmp_21 + endMat[1] * gsl_tmp_23 + sideMat[1] * gsl_tmp_24, vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 10000.0)), clamp(gsl_tmp_22[2] * gsl_tmp_21 + endMat[2] * gsl_tmp_23 + sideMat[2] * gsl_tmp_24, vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)), clamp(gsl_tmp_22[3] * gsl_tmp_21 + endMat[3] * gsl_tmp_23 + sideMat[3] * gsl_tmp_24, vec4<f32>(-10000.0, -10000.0, -10000.0, 0.0), vec4<f32>(10000.0, 10000.0, 10000.0, 1.0))); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0);
  }
  if (gsl_materialIdx == 2u) {
    let slabX = max(p.x - 0.0, -40.0 - p.x);
    let slabY = max(p.y - -5.0, -30.0 - p.y);
    let slabZ = max(p.z - 8.0, -8.0 - p.z);
    let gsl_tmp_26 = (1.7320508 - (slabX + slabY + slabZ + 0.5) * 0.0) / 3.0;
    let gsl_tmp_27 = (1.7320508 - (slabX + slabY + slabZ + 0.5) * 0.0) / 3.0;
    let gsl_tmp_3 = p - vec3<f32>(-20.0, -17.5, 8.0);
    let gsl_tmp_4 = clamp(dot(gsl_tmp_3, vec3<f32>(0.0, 1.0, 0.0)), -24.975, 24.975);
    let gsl_tmp_5 = sqrt(625.0 - gsl_tmp_4 * gsl_tmp_4);
    let blockMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.4, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), vec3<f32>(0.0, 1.0, 0.0) * gsl_tmp_5 - vec3<f32>(1.0, 0.0, 0.0) * gsl_tmp_4, fract((dot(gsl_tmp_3, vec3<f32>(1.0, 0.0, 0.0)) - gsl_tmp_5) / 0.3), 0.3, 0.8, 0.78581166, 0.014188318, 1.0, mat4x4<f32>(vec4<f32>(0.23569487, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.96709305, noiseTex);
    let gsl_tmp_28 = (1.7320508 - (slabX + slabY + slabZ + 0.5) * 0.0) / 3.0;
    let gsl_tmp_29 = mat4x4<f32>(clamp((vec4<f32>(0.254573, 1.0, 1.5, 0.0) * gsl_tmp_26 + vec4<f32>(0.254573, 1.0, 1.5, 0.0) * gsl_tmp_27 + blockMat[0] * gsl_tmp_28 + select(select(vec4<f32>(0.254573, 1.0, 1.5, 0.0), vec4<f32>(0.254573, 1.0, 1.5, 0.0), slabY < slabX), blockMat[0], slabZ < min(slabX, slabY)) * max(1.0 - (gsl_tmp_26 + gsl_tmp_27 + gsl_tmp_28), 0.0)) / max(gsl_tmp_26 + gsl_tmp_27 + gsl_tmp_28, 1.0), vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 10000.0, 10000.0)), clamp((vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_26 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_27 + blockMat[1] * gsl_tmp_28 + select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), slabY < slabX), blockMat[1], slabZ < min(slabX, slabY)) * max(1.0 - (gsl_tmp_26 + gsl_tmp_27 + gsl_tmp_28), 0.0)) / max(gsl_tmp_26 + gsl_tmp_27 + gsl_tmp_28, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 10000.0)), clamp((vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_26 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_27 + blockMat[2] * gsl_tmp_28 + select(select(vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), slabY < slabX), blockMat[2], slabZ < min(slabX, slabY)) * max(1.0 - (gsl_tmp_26 + gsl_tmp_27 + gsl_tmp_28), 0.0)) / max(gsl_tmp_26 + gsl_tmp_27 + gsl_tmp_28, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)), clamp((vec4<f32>(0.0, 1.0, 0.0, 1.0) * gsl_tmp_26 + vec4<f32>(1.0, 0.0, 0.0, 1.0) * gsl_tmp_27 + blockMat[3] * gsl_tmp_28 + select(select(vec4<f32>(0.0, 1.0, 0.0, 1.0), vec4<f32>(1.0, 0.0, 0.0, 1.0), slabY < slabX), blockMat[3], slabZ < min(slabX, slabY)) * max(1.0 - (gsl_tmp_26 + gsl_tmp_27 + gsl_tmp_28), 0.0)) / max(gsl_tmp_26 + gsl_tmp_27 + gsl_tmp_28, 1.0), vec4<f32>(-10000.0, -10000.0, -10000.0, 0.0), vec4<f32>(10000.0, 10000.0, 10000.0, 1.0)));
    let edgesY = (slabX + slabZ + 0.5) / 1.4142135;
    let edgesZ = (slabX + slabY + 0.5) / 1.4142135;
    let corners = (slabX + slabY + slabZ + 0.5) / 1.7320508;
    let edgesX = (slabY + slabZ + 0.5) / 1.4142135;
    let gsl_tmp_25 = select(select(1.0, select(0.0, 0.0, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.0, 0.0, slabZ > edgesX), select(0.0, 0.0, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners));
    let gsl_tmp_30 = select(select(0.0, select(0.0, 0.0, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(1.0, 0.0, slabZ > edgesX), select(0.0, 0.0, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners));
    let gsl_tmp_31 = select(select(0.0, select(0.0, 1.0, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.0, 0.0, slabZ > edgesX), select(0.0, 0.0, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners));
    let gsl_tmp_32 = select(select(0.0, select(1.0, 0.0, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.0, 0.0, slabZ > edgesX), select(0.0, 0.0, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners));
    let gsl_tmp_33 = select(select(0.0, select(0.0, 0.0, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.0, 0.0, slabZ > edgesX), select(0.0, 1.0, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners));
    let gsl_tmp_34 = select(select(0.0, select(0.0, 0.0, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.0, 0.0, slabZ > edgesX), select(1.0, 0.0, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners));
    let gsl_tmp_35 = select(select(0.0, select(0.0, 0.0, edgesY > edgesZ), max(edgesY, edgesZ) > corners), select(select(0.0, 1.0, slabZ > edgesX), select(0.0, 0.0, slabX > slabY), max(slabX, slabY) > max(slabZ, edgesX)), max(max(slabX, slabY), max(slabZ, edgesX)) > max(max(edgesY, edgesZ), corners));
    let gsl_tmp_37 = min(min(min(min(corners, edgesX), edgesY), edgesZ), slabX);
    let gsl_tmp_36 = gsl_tmp_25 + gsl_tmp_30 + gsl_tmp_31 + gsl_tmp_32 + gsl_tmp_33 + gsl_tmp_34 + gsl_tmp_35;
    let gsl_tmp_39 = min(min(min(min(corners, edgesX), edgesY), edgesZ), slabX);
    let gsl_tmp_38 = gsl_tmp_25 + gsl_tmp_30 + gsl_tmp_31 + gsl_tmp_32 + gsl_tmp_33 + gsl_tmp_34 + gsl_tmp_35;
    let gsl_tmp_41 = min(min(min(min(corners, edgesX), edgesY), edgesZ), slabX);
    let gsl_tmp_40 = gsl_tmp_25 + gsl_tmp_30 + gsl_tmp_31 + gsl_tmp_32 + gsl_tmp_33 + gsl_tmp_34 + gsl_tmp_35;
    let gsl_tmp_43 = min(min(min(min(corners, edgesX), edgesY), edgesZ), slabX);
    let gsl_tmp_42 = gsl_tmp_25 + gsl_tmp_30 + gsl_tmp_31 + gsl_tmp_32 + gsl_tmp_33 + gsl_tmp_34 + gsl_tmp_35;
    let gsl_m = mat4x4<f32>(clamp((gsl_tmp_29[0] * gsl_tmp_25 + vec4<f32>(0.254573, 1.0, 1.5, 0.0) * gsl_tmp_30 + vec4<f32>(0.254573, 1.0, 1.5, 0.0) * gsl_tmp_31 + vec4<f32>(0.254573, 1.0, 1.5, 0.0) * gsl_tmp_32 + vec4<f32>(0.254573, 1.0, 1.5, 0.0) * gsl_tmp_33 + vec4<f32>(0.254573, 1.0, 1.5, 0.0) * gsl_tmp_34 + blockMat[0] * gsl_tmp_35 + select(select(select(select(select(select(gsl_tmp_29[0], vec4<f32>(0.254573, 1.0, 1.5, 0.0), edgesX < corners), vec4<f32>(0.254573, 1.0, 1.5, 0.0), edgesY < min(corners, edgesX)), vec4<f32>(0.254573, 1.0, 1.5, 0.0), edgesZ < min(min(corners, edgesX), edgesY)), vec4<f32>(0.254573, 1.0, 1.5, 0.0), slabX < min(min(min(corners, edgesX), edgesY), edgesZ)), vec4<f32>(0.254573, 1.0, 1.5, 0.0), slabY < gsl_tmp_37), blockMat[0], slabZ < min(gsl_tmp_37, slabY)) * max(1.0 - gsl_tmp_36, 0.0)) / max(gsl_tmp_36, 1.0), vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 10000.0, 10000.0)), clamp((gsl_tmp_29[1] * gsl_tmp_25 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_30 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_31 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_32 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_33 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_34 + blockMat[1] * gsl_tmp_35 + select(select(select(select(select(select(gsl_tmp_29[1], vec4<f32>(0.0, 0.0, 0.0, 0.0), edgesX < corners), vec4<f32>(0.0, 0.0, 0.0, 0.0), edgesY < min(corners, edgesX)), vec4<f32>(0.0, 0.0, 0.0, 0.0), edgesZ < min(min(corners, edgesX), edgesY)), vec4<f32>(0.0, 0.0, 0.0, 0.0), slabX < min(min(min(corners, edgesX), edgesY), edgesZ)), vec4<f32>(0.0, 0.0, 0.0, 0.0), slabY < gsl_tmp_39), blockMat[1], slabZ < min(gsl_tmp_39, slabY)) * max(1.0 - gsl_tmp_38, 0.0)) / max(gsl_tmp_38, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 10000.0)), clamp((gsl_tmp_29[2] * gsl_tmp_25 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_30 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_31 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_32 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_33 + vec4<f32>(0.0, 0.0, 0.0, 0.0) * gsl_tmp_34 + blockMat[2] * gsl_tmp_35 + select(select(select(select(select(select(gsl_tmp_29[2], vec4<f32>(0.0, 0.0, 0.0, 0.0), edgesX < corners), vec4<f32>(0.0, 0.0, 0.0, 0.0), edgesY < min(corners, edgesX)), vec4<f32>(0.0, 0.0, 0.0, 0.0), edgesZ < min(min(corners, edgesX), edgesY)), vec4<f32>(0.0, 0.0, 0.0, 0.0), slabX < min(min(min(corners, edgesX), edgesY), edgesZ)), vec4<f32>(0.0, 0.0, 0.0, 0.0), slabY < gsl_tmp_41), blockMat[2], slabZ < min(gsl_tmp_41, slabY)) * max(1.0 - gsl_tmp_40, 0.0)) / max(gsl_tmp_40, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)), clamp((gsl_tmp_29[3] * gsl_tmp_25 + vec4<f32>(1.0, 0.0, 0.0, 1.0) * gsl_tmp_30 + vec4<f32>(0.0, 1.0, 0.0, 1.0) * gsl_tmp_31 + vec4<f32>(0.0, 0.0, 1.0, 1.0) * gsl_tmp_32 + vec4<f32>(0.0, 1.0, 0.0, 1.0) * gsl_tmp_33 + vec4<f32>(1.0, 0.0, 0.0, 1.0) * gsl_tmp_34 + blockMat[3] * gsl_tmp_35 + select(select(select(select(select(select(gsl_tmp_29[3], vec4<f32>(1.0, 0.0, 0.0, 1.0), edgesX < corners), vec4<f32>(0.0, 1.0, 0.0, 1.0), edgesY < min(corners, edgesX)), vec4<f32>(0.0, 0.0, 1.0, 1.0), edgesZ < min(min(corners, edgesX), edgesY)), vec4<f32>(0.0, 1.0, 0.0, 1.0), slabX < min(min(min(corners, edgesX), edgesY), edgesZ)), vec4<f32>(1.0, 0.0, 0.0, 1.0), slabY < gsl_tmp_43), blockMat[3], slabZ < min(gsl_tmp_43, slabY)) * max(1.0 - gsl_tmp_42, 0.0)) / max(gsl_tmp_42, 1.0), vec4<f32>(-10000.0, -10000.0, -10000.0, 0.0), vec4<f32>(10000.0, 10000.0, 10000.0, 1.0))); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0);
  }
  if (gsl_materialIdx == 3u) { let gsl_m = mat4x4<f32>(vec4<f32>(0.21657367, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 1.0, 0.0, 0.90909094)); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0); }
  if (gsl_materialIdx == 4u) { let gsl_m = mat4x4<f32>(vec4<f32>(0.30800703, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 0.0, 0.0, 1.0)); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0); }
  if (gsl_materialIdx == 5u) { let gsl_m = mat4x4<f32>(vec4<f32>(0.5732115, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0); }
  if (gsl_materialIdx == 6u) { let gsl_m = mat4x4<f32>(vec4<f32>(0.80178374, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0); }
  if (gsl_materialIdx == 7u) {
    let knobChamferMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(0.0, 0.0, 1.0), p - vec3<f32>(0.0, 50.0, 0.0)), fract(dot(p - vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0)) / 0.05), 0.05, 0.4, 0.399218, 0.00078201445, 1.0, mat4x4<f32>(vec4<f32>(0.18193479, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.7054583, noiseTex);
    let knobEndMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(0.0, 0.0, 1.0), p - vec3<f32>(0.0, 50.0, 0.0)), fract(length(p - vec3<f32>(0.0, 50.0, 0.0) - vec3<f32>(0.0, 0.0, 1.0) * dot(p - vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0))) / 0.15), 0.15, 0.8, 0.7964766, 0.003523384, 1.0, mat4x4<f32>(vec4<f32>(0.19941694, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8300703, noiseTex);
    let gsl__incbuild__knobChamfer = knobChamferMat[2].w - knobEndMat[2].w;
    let gsl__inc__knobChamfer = knobChamferMat[2].z - knobEndMat[2].z;
    let knobBlank = builtin_axis__lift1(p, vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), noiseTex) - 8.0;
    let gsl__under__knobEnds = abs(p.z) - 12.0;
    let gsl__incbuild__knobEnds = knobEndMat[2].w;
    let gsl__inc__knobEnds = knobEndMat[2].z;
    let gsl__disp__knobEnds = gsl__under__knobEnds - gsl_buildScaleK * gsl__incbuild__knobEnds - gsl_dispScaleK * (gsl__inc__knobEnds - gsl__incbuild__knobEnds);
    let gsl__under__knobChamfer = (knobBlank + gsl__disp__knobEnds + 0.5) / 1.4142135;
    let gsl_tmp_45 = mat4x4<f32>(select(knobChamferMat[0], knobEndMat[0], select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__knobChamfer + gsl_dispScaleK * (gsl__inc__knobChamfer - gsl__incbuild__knobChamfer) > 0.002 && gsl__under__knobChamfer < 0.001) > 0.5), select(knobChamferMat[1], knobEndMat[1], select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__knobChamfer + gsl_dispScaleK * (gsl__inc__knobChamfer - gsl__incbuild__knobChamfer) > 0.002 && gsl__under__knobChamfer < 0.001) > 0.5), select(knobChamferMat[2], knobEndMat[2], select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__knobChamfer + gsl_dispScaleK * (gsl__inc__knobChamfer - gsl__incbuild__knobChamfer) > 0.002 && gsl__under__knobChamfer < 0.001) > 0.5), select(knobChamferMat[3], knobEndMat[3], select(0.0, 1.0, gsl_buildScaleK * gsl__incbuild__knobChamfer + gsl_dispScaleK * (gsl__inc__knobChamfer - gsl__incbuild__knobChamfer) > 0.002 && gsl__under__knobChamfer < 0.001) > 0.5));
    let gsl_tmp_6 = p - vec3<f32>(0.0, 50.0, 0.0);
    let gsl_tmp_7 = gsl_tmp_6 - vec3<f32>(0.0, 0.0, 1.0) * dot(gsl_tmp_6, vec3<f32>(0.0, 0.0, 1.0));
    let gsl_tmp_9 = (atan2(dot(gsl_tmp_7, vec3<f32>(-0.70710737, -0.7071062, 0.0)), dot(gsl_tmp_7, vec3<f32>(-0.7071062, 0.70710737, 0.0))) / 6.2831855 + 0.5) * 50.0;
    let gsl_tmp_10 = dot(gsl_tmp_6, vec3<f32>(0.0, 0.0, 1.0)) / 1.0;
    let gsl_tmp_11 = machined_knurlTooth(gsl_tmp_9 + 0.57735 * gsl_tmp_10, noiseTex);
    let gsl_tmp_12 = machined_knurlTooth(gsl_tmp_9 - 0.57735 * gsl_tmp_10, noiseTex);
    let knurlHeight = min(gsl_tmp_11, gsl_tmp_12) * 1.0 + 0.25 + 0.0;
    let runOut = clamp((10.5 - abs(p.z)) / 0.5, 0.0, 1.0);
    let knobSide = (knobBlank - knurlHeight * runOut) / 3.2;
    let knobEnds = abs(p.z) - 12.0;
    let knobChamfer = (knobBlank + knobEnds + 0.5) / 1.4142135;
    let gsl_tmp_44 = select(1.0, select(0.0, 0.0, knobSide > knobEnds), max(knobSide, knobEnds) > knobChamfer);
    let gsl_tmp_46 = select(0.0, select(1.0, 0.0, knobSide > knobEnds), max(knobSide, knobEnds) > knobChamfer);
    let knobTurnedMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(0.0, 0.0, 1.0), p - vec3<f32>(0.0, 50.0, 0.0)), fract(dot(p - vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0)) / 0.15), 0.15, 0.8, 0.7964766, 0.003523384, 1.0, mat4x4<f32>(vec4<f32>(0.19941694, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8300703, noiseTex);
    let gsl_tmp_47 = select(0.0, select(0.0, 1.0, knobSide > knobEnds), max(knobSide, knobEnds) > knobChamfer);
    let gsl_m = mat4x4<f32>(clamp(gsl_tmp_45[0] * gsl_tmp_44 + knobEndMat[0] * gsl_tmp_46 + material_blend(knobTurnedMat, mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), runOut, noiseTex)[0] * gsl_tmp_47, vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 10000.0, 10000.0)), clamp(gsl_tmp_45[1] * gsl_tmp_44 + knobEndMat[1] * gsl_tmp_46 + material_blend(knobTurnedMat, mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), runOut, noiseTex)[1] * gsl_tmp_47, vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 10000.0)), clamp(gsl_tmp_45[2] * gsl_tmp_44 + knobEndMat[2] * gsl_tmp_46 + material_blend(knobTurnedMat, mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), runOut, noiseTex)[2] * gsl_tmp_47, vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)), clamp(gsl_tmp_45[3] * gsl_tmp_44 + knobEndMat[3] * gsl_tmp_46 + material_blend(knobTurnedMat, mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), runOut, noiseTex)[3] * gsl_tmp_47, vec4<f32>(-10000.0, -10000.0, -10000.0, 0.0), vec4<f32>(10000.0, 10000.0, 10000.0, 1.0))); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0);
  }
  return gsl_material(vec4<f32>(0.5, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0);
}
struct gsl_CellularScan {
  f1: f32,
  f2: f32,
  feature: vec3<f32>,
  farFeature: vec3<f32>,
  nearCell: vec3<f32>,
  farCell: vec3<f32>,
}

fn gsl_cellularHash(cell: vec3<f32>, oct: i32, noiseTex: texture_3d<f32>) -> vec3<f32> {
  let fine = fract(textureLoad(noiseTex, vec3<i32>(floor(cell)) & vec3<i32>(63), 0).rgb);
  if (oct <= 1) { return fine; }
  // fract(fract(a) + b) == fract(a + b): the inner fract only removes an
  // integer, so folding the supercell on top of the already-fracted fine
  // lookup is the same value noiseHash3's two-lookup form produces.
  return fract(fine + textureLoad(noiseTex, vec3<i32>(floor(cell / 64.0)) & vec3<i32>(63), 0).rgb);
}

fn gsl_cellularScan(q: vec3<f32>, oct: i32, noiseTex: texture_3d<f32>) -> gsl_CellularScan {
  let pi = floor(q);
  let pf = q - pi;
  // Seeded with an unreachable distance, squared, because the scan compares
  // squared distances and roots the two winners at the end.
  var best = 64.000000;
  var second = 64.000000;
  var bestCell = pi;
  var bestH = vec3<f32>(0.0);
  var secondCell = pi;
  var secondH = vec3<f32>(0.0);
  for (var i = 0; i < 27; i = i + 1) {
    // The same offset order cellularOffsets() lists: x fastest, then y, then z.
    let o = vec3<f32>(f32(i % 3) - 1.0, f32((i / 3) % 3) - 1.0, f32(i / 9) - 1.0);
    let h = gsl_cellularHash(pi + o, oct, noiseTex);
    let v = pf - (o + h);
    let d2 = dot(v, v);
    if (d2 < best) {
      second = best;
      secondCell = bestCell;
      secondH = bestH;
      best = d2;
      bestCell = pi + o;
      bestH = h;
    } else if (d2 < second) {
      second = d2;
      secondCell = pi + o;
      secondH = h;
    }
  }
  var out: gsl_CellularScan;
  out.f1 = sqrt(best);
  out.f2 = sqrt(second);
  // Both closest points, so both gradients are available without a second hash.
  out.feature = bestCell + bestH;
  out.farFeature = secondCell + secondH;
  out.nearCell = bestCell;
  out.farCell = secondCell;
  return out;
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

var<private> gsl_dispScaleK: f32 = 0.0;

var<private> gsl_buildScaleK: f32 = 0.0;

fn gsl_displacedParts(p: vec3<f32>, time: f32, noiseTex: texture_3d<f32>) -> array<f32, 7> {
  let gsl__under__barSide = builtin_axis__lift1(p, vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), noiseTex) - 10.0;
  let sideMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0)) / 0.2), 0.2, 0.8, 0.7937254, 0.0062746066, 1.0, mat4x4<f32>(vec4<f32>(0.21352836, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8973173, noiseTex);
  let gsl__incbuild__barSide = sideMat[2].w;
  let gsl__inc__barSide = sideMat[2].z;
  let gsl__disp__barSide = gsl__under__barSide - gsl_buildScaleK * gsl__incbuild__barSide - gsl_dispScaleK * (gsl__inc__barSide - gsl__incbuild__barSide);
  let gsl__under__barEnds = max(p.x - 5.0, -p.x - 85.0);
  let endMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(length(p - vec3<f32>(-40.0, 25.0, 0.0) - vec3<f32>(1.0, 0.0, 0.0) * dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0))) / 0.2), 0.2, 0.8, 0.7937254, 0.0062746066, 1.0, mat4x4<f32>(vec4<f32>(0.21352836, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8973173, noiseTex);
  let gsl__incbuild__barEnds = endMat[2].w;
  let gsl__inc__barEnds = endMat[2].z;
  let gsl__disp__barEnds = gsl__under__barEnds - gsl_buildScaleK * gsl__incbuild__barEnds - gsl_dispScaleK * (gsl__inc__barEnds - gsl__incbuild__barEnds);
  let gsl__under__barChamfer = (gsl__disp__barSide + gsl__disp__barEnds + 0.5) / 1.4142135;
  let barChamferMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(1.0, 0.0, 0.0), p - vec3<f32>(-40.0, 25.0, 0.0)), fract(dot(p - vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0)) / 0.05), 0.05, 0.4, 0.399218, 0.00078201445, 1.0, mat4x4<f32>(vec4<f32>(0.18193479, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.7054583, noiseTex);
  let barSide = builtin_axis__lift1(p, vec3<f32>(-40.0, 25.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), noiseTex) - 10.0;
  let barEnds = max(p.x - 5.0, -p.x - 85.0);
  let gsl__incbuild__barChamfer = barChamferMat[2].w - clamp((endMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[2], sideMat[2], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)).w;
  let gsl__inc__barChamfer = barChamferMat[2].z - clamp((endMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + sideMat[2] * (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + select(endMat[2], sideMat[2], barSide < barEnds) * max(1.0 - ((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0), 0.0)) / max((1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0 + (1.4142135 - (barSide + barEnds + 0.5) * 0.0) / 2.0, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)).z;
  let gsl__disp__barChamfer = gsl__under__barChamfer - gsl_buildScaleK * gsl__incbuild__barChamfer - gsl_dispScaleK * (gsl__inc__barChamfer - gsl__incbuild__barChamfer);
  let gsl__disp__bar = max(max(gsl__disp__barSide, gsl__disp__barEnds), gsl__disp__barChamfer);
  let gsl_partLo = vec3<f32>(-40.0, -30.0, -8.0);
  let gsl_partHi = vec3<f32>(0.0, -5.0, 8.0);
  let gsl_partBox = gsl_boxDistance(p, gsl_partLo, gsl_partHi);
  var gsl_part = gsl_partBox;
  let slabX = max(p.x - 0.0, -40.0 - p.x);
  let slabY = max(p.y - -5.0, -30.0 - p.y);
  let gsl__under__slabZ = max(p.z - 8.0, -8.0 - p.z);
  let gsl_tmp_3 = p - vec3<f32>(-20.0, -17.5, 8.0);
  let gsl_tmp_4 = clamp(dot(gsl_tmp_3, vec3<f32>(0.0, 1.0, 0.0)), -24.975, 24.975);
  let gsl_tmp_5 = sqrt(625.0 - gsl_tmp_4 * gsl_tmp_4);
  let blockMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.4, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), vec3<f32>(0.0, 1.0, 0.0) * gsl_tmp_5 - vec3<f32>(1.0, 0.0, 0.0) * gsl_tmp_4, fract((dot(gsl_tmp_3, vec3<f32>(1.0, 0.0, 0.0)) - gsl_tmp_5) / 0.3), 0.3, 0.8, 0.78581166, 0.014188318, 1.0, mat4x4<f32>(vec4<f32>(0.23569487, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.96709305, noiseTex);
  let gsl__incbuild__slabZ = blockMat[2].w;
  let gsl__inc__slabZ = blockMat[2].z;
  let gsl__disp__slabZ = gsl__under__slabZ - gsl_buildScaleK * gsl__incbuild__slabZ - gsl_dispScaleK * (gsl__inc__slabZ - gsl__incbuild__slabZ);
  let slabZ = max(p.z - 8.0, -8.0 - p.z);
  let edgesX = (slabY + slabZ + 0.5) / 1.4142135;
  let edgesY = (slabX + slabZ + 0.5) / 1.4142135;
  let edgesZ = (slabX + slabY + 0.5) / 1.4142135;
  let gsl__disp__corners = (slabX + slabY + gsl__disp__slabZ + 0.5) / 1.7320508;
  if (gsl_vanishView.w <= 0.0 || gsl_partBox <= gsl_vanishView.w) {
    let gsl_partVanish = gsl_vanish(gsl_partLo, gsl_partHi);
    gsl_part = 1e10;
    if (gsl_partVanish.x > 0.0) { gsl_part = max(max(max(max(max(max(slabX, slabY), gsl__disp__slabZ), edgesX), edgesY), edgesZ), gsl__disp__corners) + gsl_partVanish.y; }
    if (abs(gsl_part) < gsl_partNear.x) { gsl_partNear = vec3<f32>(abs(gsl_part), gsl_partVanish.zw); }
  }
  let gsl__disp__block = gsl_part;
  let knobBlank = builtin_axis__lift1(p, vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), noiseTex) - 8.0;
  let gsl_tmp_6 = p - vec3<f32>(0.0, 50.0, 0.0);
  let gsl_tmp_7 = gsl_tmp_6 - vec3<f32>(0.0, 0.0, 1.0) * dot(gsl_tmp_6, vec3<f32>(0.0, 0.0, 1.0));
  let gsl_tmp_9 = (atan2(dot(gsl_tmp_7, vec3<f32>(-0.70710737, -0.7071062, 0.0)), dot(gsl_tmp_7, vec3<f32>(-0.7071062, 0.70710737, 0.0))) / 6.2831855 + 0.5) * 50.0;
  let gsl_tmp_10 = dot(gsl_tmp_6, vec3<f32>(0.0, 0.0, 1.0)) / 1.0;
  let gsl_tmp_11 = machined_knurlTooth(gsl_tmp_9 + 0.57735 * gsl_tmp_10, noiseTex);
  let gsl_tmp_12 = machined_knurlTooth(gsl_tmp_9 - 0.57735 * gsl_tmp_10, noiseTex);
  let knurlHeight = min(gsl_tmp_11, gsl_tmp_12) * 1.0 + 0.25 + 0.0;
  let runOut = clamp((10.5 - abs(p.z)) / 0.5, 0.0, 1.0);
  let gsl__under__knobSide = (knobBlank - knurlHeight * runOut) / 3.2;
  let knobTurnedMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(0.0, 0.0, 1.0), p - vec3<f32>(0.0, 50.0, 0.0)), fract(dot(p - vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0)) / 0.15), 0.15, 0.8, 0.7964766, 0.003523384, 1.0, mat4x4<f32>(vec4<f32>(0.19941694, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8300703, noiseTex);
  let gsl__incbuild__knobSide = material_blend(knobTurnedMat, mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), runOut, noiseTex)[2].w;
  let gsl__inc__knobSide = material_blend(knobTurnedMat, mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), runOut, noiseTex)[2].z;
  let gsl__disp__knobSide = gsl__under__knobSide - gsl_buildScaleK * gsl__incbuild__knobSide - gsl_dispScaleK * (gsl__inc__knobSide - gsl__incbuild__knobSide);
  let gsl__under__knobEnds = abs(p.z) - 12.0;
  let knobEndMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(0.0, 0.0, 1.0), p - vec3<f32>(0.0, 50.0, 0.0)), fract(length(p - vec3<f32>(0.0, 50.0, 0.0) - vec3<f32>(0.0, 0.0, 1.0) * dot(p - vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0))) / 0.15), 0.15, 0.8, 0.7964766, 0.003523384, 1.0, mat4x4<f32>(vec4<f32>(0.19941694, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.8300703, noiseTex);
  let gsl__incbuild__knobEnds = knobEndMat[2].w;
  let gsl__inc__knobEnds = knobEndMat[2].z;
  let gsl__disp__knobEnds = gsl__under__knobEnds - gsl_buildScaleK * gsl__incbuild__knobEnds - gsl_dispScaleK * (gsl__inc__knobEnds - gsl__incbuild__knobEnds);
  let gsl__under__knobChamfer = (knobBlank + gsl__disp__knobEnds + 0.5) / 1.4142135;
  let knobChamferMat = machined_grooveFinish__lift1(mat4x4<f32>(vec4<f32>(0.45, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), cross(vec3<f32>(0.0, 0.0, 1.0), p - vec3<f32>(0.0, 50.0, 0.0)), fract(dot(p - vec3<f32>(0.0, 50.0, 0.0), vec3<f32>(0.0, 0.0, 1.0)) / 0.05), 0.05, 0.4, 0.399218, 0.00078201445, 1.0, mat4x4<f32>(vec4<f32>(0.18193479, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0)), 0.7054583, noiseTex);
  let gsl__incbuild__knobChamfer = knobChamferMat[2].w - knobEndMat[2].w;
  let gsl__inc__knobChamfer = knobChamferMat[2].z - knobEndMat[2].z;
  let gsl__disp__knobChamfer = gsl__under__knobChamfer - gsl_buildScaleK * gsl__incbuild__knobChamfer - gsl_dispScaleK * (gsl__inc__knobChamfer - gsl__incbuild__knobChamfer);
  let gsl__disp__knob = max(max(gsl__disp__knobSide, gsl__disp__knobEnds), gsl__disp__knobChamfer);
  return array<f32, 7>(gsl__disp__bar, gsl__disp__block, 0.0, 0.0, 0.0, 0.0, gsl__disp__knob);
}

fn gsl_sdShapeDisplaced(p: vec3<f32>, time: f32, gsl_dispK: f32, gsl_buildK: f32, noiseTex: texture_3d<f32>) -> gsl_shape {
  gsl_dispScaleK = gsl_dispK;
  gsl_buildScaleK = gsl_buildK;
  let gsl_d = gsl_shapeParts(p, time, noiseTex);
  let gsl_dd = gsl_displacedParts(p, time, noiseTex);
  let gsl_s1 = gsl_shape(gsl_dd[0], 1u);
  let gsl_s2 = gsl_shape(gsl_dd[1], 2u);
  let gsl_s3 = gsl_shape(gsl_d[2], 3u);
  let gsl_s4 = gsl_shape(gsl_d[3], 4u);
  let gsl_s5 = gsl_shape(gsl_d[4], 5u);
  let gsl_s6 = gsl_shape(gsl_d[5], 6u);
  let gsl_s7 = gsl_shape(gsl_dd[6], 7u);
  return gsl_min(gsl_min(gsl_min(gsl_min(gsl_min(gsl_min(gsl_s1, gsl_s2), gsl_s3), gsl_s4), gsl_s5), gsl_s6), gsl_s7);
}

struct gsl_struct {
  v_1 : f32,
  v_2 : f32,
  v_3 : vec3<f32>,
}

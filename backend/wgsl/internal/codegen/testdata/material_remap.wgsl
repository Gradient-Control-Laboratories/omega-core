fn gsl_remap(p: vec3<f32>) -> f32 {
  let ball = length(p) - 1.0;
  return ball;
}

fn gsl_remap_2(p: vec3<f32>, material_chrome: mat4x4<f32>) -> vec4<f32> {
  return material_chrome[0];
}

fn gsl_remap_3(p: vec3<f32>, material_chrome: mat4x4<f32>) -> vec4<f32> {
  return material_chrome[1];
}

fn gsl_remap_4(p: vec3<f32>, material_chrome: mat4x4<f32>) -> vec4<f32> {
  return material_chrome[2];
}

fn builtin_unionSharp(fields: vec2<f32>) -> f32 {
  return min(fields.x, fields.y);
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let moved = gsl_remap(p - vec3<f32>(2.0, 0.0, 0.0));
  let box = length(p) - 1.0;
  let gsl_s1 = gsl_shape(builtin_unionSharp(vec2<f32>(moved, box)), 1u);
  return gsl_s1;
}

fn gsl_materialField(p: vec3<f32>, time: f32, gsl_materialIdx: u32) -> gsl_material {
  if (gsl_materialIdx == 1u) {
    let material_matte = mat4x4<f32>(vec4<f32>(1.0, 0.0, 1.45, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    let moved = gsl_remap(p - vec3<f32>(2.0, 0.0, 0.0));
    let box = length(p) - 1.0;
    let material_chrome = mat4x4<f32>(vec4<f32>(0.04, 1.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    let gsl_tmp_1 = mat4x4<f32>(clamp(gsl_remap_2(p - vec3<f32>(2.0, 0.0, 0.0), material_chrome) * 1.0, vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 10000.0, 10000.0)), clamp(gsl_remap_3(p - vec3<f32>(2.0, 0.0, 0.0), material_chrome) * 1.0, vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 10000.0)), clamp(gsl_remap_4(p - vec3<f32>(2.0, 0.0, 0.0), material_chrome) * 1.0, vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)), vec4<f32>(0.0, 0.0, 0.0, 0.0));
    let gsl_tmp_2 = select(1.0, 0.0, moved < box) + select(0.0, 1.0, moved < box);
    let gsl_tmp_3 = select(1.0, 0.0, moved < box) + select(0.0, 1.0, moved < box);
    let gsl_tmp_4 = select(1.0, 0.0, moved < box) + select(0.0, 1.0, moved < box);
    let gsl_m = mat4x4<f32>(clamp((material_matte[0] * select(1.0, 0.0, moved < box) + gsl_tmp_1[0] * select(0.0, 1.0, moved < box) + select(material_matte[0], gsl_tmp_1[0], moved < box) * max(1.0 - gsl_tmp_2, 0.0)) / max(gsl_tmp_2, 1.0), vec4<f32>(0.0, 0.0, 1.0, 0.0), vec4<f32>(1.0, 1.0, 10000.0, 10000.0)), clamp((material_matte[1] * select(1.0, 0.0, moved < box) + gsl_tmp_1[1] * select(0.0, 1.0, moved < box) + select(material_matte[1], gsl_tmp_1[1], moved < box) * max(1.0 - gsl_tmp_3, 0.0)) / max(gsl_tmp_3, 1.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(1.0, 1.0, 1.0, 10000.0)), clamp((material_matte[2] * select(1.0, 0.0, moved < box) + gsl_tmp_1[2] * select(0.0, 1.0, moved < box) + select(material_matte[2], gsl_tmp_1[2], moved < box) * max(1.0 - gsl_tmp_4, 0.0)) / max(gsl_tmp_4, 1.0), vec4<f32>(0.0, 0.0, -10000.0, 0.0), vec4<f32>(1.0, 10000.0, 10000.0, 10000.0)), vec4<f32>(0.0, 0.0, 0.0, 0.0)); return gsl_material(gsl_m[0], gsl_m[1], gsl_m[2], gsl_m[3], 1.0);
  }
  return gsl_material(vec4<f32>(0.5, 0.0, 1.5, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), vec4<f32>(0.0, 0.0, 0.0, 0.0), 0.0);
}

fn builtin_intersectSharp(fields: vec2<f32>) -> f32 {
  return max(fields.x, fields.y);
}

fn builtin_intersectExponential(fields: vec2<f32>, width: f32) -> f32 {
  let peak = builtin_intersectSharp(fields);
  let scale = width / 2.0;
  let total = 0.0 + exp((fields.x - peak) / scale) + exp((fields.y - peak) / scale);
  return peak + scale * log(total);
}

fn builtin_unionExponential(fields: vec2<f32>, width: f32) -> f32 {
  let negated = vec2<f32>(-fields.x, -fields.y);
  return -builtin_intersectExponential(negated, width);
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let ball = length(p) - 1.0;
  let box = length(p - vec3<f32>(1.5, 0.0, 0.0)) - 1.0;
  let gsl_s1 = gsl_shape(builtin_unionExponential(vec2<f32>(ball, box), 0.5), 1u);
  return gsl_s1;
}

fn gsl_colorField(p: vec3<f32>, time: f32, gsl_colorIdx: u32) -> vec4<f32> {
  if (gsl_colorIdx == 1u) {
    let ball = length(p) - 1.0;
    let box = length(p - vec3<f32>(1.5, 0.0, 0.0)) - 1.0;
    let gsl_tmp_1 = select(-0.0, -1.0, -ball > -box);
    let gsl_tmp_2 = exp((-ball - max(-ball, -box)) / 0.25);
    let gsl_tmp_3 = exp((-box - max(-ball, -box)) / 0.25);
    let gsl_tmp_4 = -(gsl_tmp_1 + 0.25 * (gsl_tmp_2 * (-1.0 - gsl_tmp_1) * 0.25 / 0.0625 + gsl_tmp_3 * (-0.0 - gsl_tmp_1) * 0.25 / 0.0625) / (0.0 + gsl_tmp_2 + gsl_tmp_3));
    let gsl_tmp_5 = select(-1.0, -0.0, -ball > -box);
    let gsl_tmp_6 = exp((-ball - max(-ball, -box)) / 0.25);
    let gsl_tmp_7 = exp((-box - max(-ball, -box)) / 0.25);
    let gsl_tmp_8 = -(gsl_tmp_5 + 0.25 * (gsl_tmp_6 * (-0.0 - gsl_tmp_5) * 0.25 / 0.0625 + gsl_tmp_7 * (-1.0 - gsl_tmp_5) * 0.25 / 0.0625) / (0.0 + gsl_tmp_6 + gsl_tmp_7));
    return vec4<f32>(clamp((vec3<f32>(1.0, 0.0, 0.0) * gsl_tmp_4 + vec3<f32>(0.0, 0.0, 1.0) * gsl_tmp_8 + select(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), box < ball) * max(1.0 - (gsl_tmp_4 + gsl_tmp_8), 0.0)) / max(gsl_tmp_4 + gsl_tmp_8, 1.0), vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0)), 1.0);
  }
  return vec4<f32>(0.0, 0.0, 0.0, 0.0);
}

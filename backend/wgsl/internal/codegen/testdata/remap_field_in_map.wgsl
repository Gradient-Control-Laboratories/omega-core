fn gsl_remap(p: vec3<f32>) -> f32 {
  let side = max(abs(p.x) - 2.0, abs(p.y) - 0.5);
  return side;
}

fn builtin_unionSharp(fields: vec4<f32>) -> f32 {
  return min(min(min(fields.x, fields.y), fields.z), fields.w);
}

fn domain_rotateXY__lift1(v: vec3<f32>, gsl_lift1: f32, gsl_lift2: f32) -> vec3<f32> {
  return vec3<f32>(v.x * gsl_lift1 + v.y * gsl_lift2, -v.x * gsl_lift2 + v.y * gsl_lift1, v.z);
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let sides = vec4<f32>(gsl_remap(domain_rotateXY__lift1(p, 0.5, -0.8660254)), gsl_remap(domain_rotateXY__lift1(p, -0.5, -0.8660254)), gsl_remap(domain_rotateXY__lift1(p, 0.5, 0.8660254)), gsl_remap(domain_rotateXY__lift1(p, -0.5, 0.8660254)));
  let gsl_s1 = gsl_shape(builtin_unionSharp(sides), 1u);
  return gsl_s1;
}

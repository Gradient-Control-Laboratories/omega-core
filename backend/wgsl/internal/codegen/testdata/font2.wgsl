fn builtin_sphere(p: vec3<f32>, radius: f32) -> f32 {
  return length(p) - radius;
}

fn builtin_intersectSharp(fields: vec3<f32>) -> f32 {
  return max(max(fields.x, fields.y), fields.z);
}

fn builtin_intersectRound(fields: vec3<f32>, radius: f32) -> f32 {
  let sharp = builtin_intersectSharp(fields);
  let sumOfSquares = 0.0 + max(fields.x + radius, 0.0) * max(fields.x + radius, 0.0) + max(fields.y + radius, 0.0) * max(fields.y + radius, 0.0) + max(fields.z + radius, 0.0) * max(fields.z + radius, 0.0);
  return min(sharp, 0.000000000000000000000000000001 - radius) + sqrt(max(sumOfSquares, 0.000000000000000000000000000001));
}

fn builtin_gcl_closure_intersectRound(fields: vec3<f32>) -> f32 {
  return builtin_intersectRound(fields, 0.0);
}

fn builtin_gcl_closure_boxCentered__lift1(p: vec3<f32>, center: f32, gsl_lift1: vec3<f32>) -> f32 {
  let d = abs(p - center) - gsl_lift1;
  let solid = builtin_gcl_closure_intersectRound(vec3<f32>(d.x, d.y, d.z));
  return solid;
}

fn builtin_boxCentered__lift1(p: vec3<f32>, center: f32, gsl_lift1: vec3<f32>) -> f32 {
  return builtin_gcl_closure_boxCentered__lift1(p, center, gsl_lift1);
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let timeCycle = abs(sin(time * 2.0) - 1.0);
  let gsl_s1 = gsl_shape(1.48055, 1u);
  let gsl_s2 = gsl_shape(builtin_sphere(vec3<f32>(p.x + 0.5, p.y, p.z), 0.8), 2u);
  let gsl_s3 = gsl_shape(builtin_boxCentered__lift1(vec3<f32>(p.x, p.y - 0.5 * timeCycle, p.z - 0.5), 0.0, vec3<f32>(0.5, 1.0, 1.5)), 3u);
  return gsl_min(gsl_min(gsl_s1, gsl_s2), gsl_s3);
}

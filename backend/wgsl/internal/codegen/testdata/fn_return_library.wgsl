fn builtin_intersectSharp(fields: vec3<f32>) -> f32 {
  return max(max(fields.x, fields.y), fields.z);
}

fn builtin_intersectRound(fields: vec3<f32>, radius: f32) -> f32 {
  let sharp = builtin_intersectSharp(fields);
  let sumOfSquares = 0.0 + max(fields.x + radius, 0.0) * max(fields.x + radius, 0.0) + max(fields.y + radius, 0.0) * max(fields.y + radius, 0.0) + max(fields.z + radius, 0.0) * max(fields.z + radius, 0.0);
  return min(sharp, 0.000000000000000000000000000001 - radius) + sqrt(max(sumOfSquares, 0.000000000000000000000000000001));
}

fn builtin_gcl_closure_intersectRound(fields: vec3<f32>) -> f32 {
  return builtin_intersectRound(fields, 0.2);
}

fn builtin_gcl_closure_boxCentered__lift1(p: vec3<f32>, center: vec3<f32>, gsl_lift1: vec3<f32>) -> f32 {
  let d = abs(p - center) - gsl_lift1;
  let solid = builtin_gcl_closure_intersectRound(vec3<f32>(d.x, d.y, d.z));
  return solid;
}

fn builtin_intersectSharp_2(fields: vec2<f32>) -> f32 {
  return max(fields.x, fields.y);
}

fn builtin_intersectRound_2(fields: vec2<f32>, radius: f32) -> f32 {
  let sharp = builtin_intersectSharp_2(fields);
  let sumOfSquares = 0.0 + max(fields.x + radius, 0.0) * max(fields.x + radius, 0.0) + max(fields.y + radius, 0.0) * max(fields.y + radius, 0.0);
  return min(sharp, 0.000000000000000000000000000001 - radius) + sqrt(max(sumOfSquares, 0.000000000000000000000000000001));
}

fn builtin_gcl_closure_intersectRound_3(fields: vec2<f32>) -> f32 {
  return builtin_intersectRound_2(fields, 0.1);
}

fn builtin_gcl_closure_cylinderCapped__lift1(p: vec3<f32>, pointA: vec3<f32>, radius: f32, gsl_lift1: vec3<f32>, gsl_lift2: f32, gsl_lift3: f32, gsl_lift4: f32) -> f32 {
  let pa = p - pointA;
  let paba = dot(pa, gsl_lift1);
  let t = clamp(paba / gsl_lift2, 0.0, 1.0);
  let radialDistance = length(pa - gsl_lift1 * t) - radius;
  let axialDistance = (abs(paba - gsl_lift3) - gsl_lift3) / gsl_lift4;
  let form = builtin_gcl_closure_intersectRound_3(vec2<f32>(radialDistance, axialDistance));
  return form;
}

fn builtin_unionSharp(fields: vec3<f32>) -> f32 {
  return min(min(fields.x, fields.y), fields.z);
}

fn builtin_gcl_closure_intersectRound_2(fields: vec3<f32>) -> f32 {
  return builtin_intersectRound(fields, 0.0);
}

fn builtin_gcl_closure_boxCentered_2__lift1(p: vec3<f32>, center: vec3<f32>, gsl_lift1: vec3<f32>) -> f32 {
  let d = abs(p - center) - gsl_lift1;
  let solid = builtin_gcl_closure_intersectRound_2(vec3<f32>(d.x, d.y, d.z));
  return solid;
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let vector_zero = vec3<f32>(0.0, 0.0, 0.0);
  let roundBox = builtin_gcl_closure_boxCentered__lift1(p, vector_zero, vec3<f32>(1.0, 1.5, 1.0));
  let sharpBox = builtin_gcl_closure_boxCentered_2__lift1(p, vec3<f32>(4.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0));
  let rim = builtin_gcl_closure_cylinderCapped__lift1(p, vec3<f32>(0.0, 0.0, -4.0), 1.0, vec3<f32>(0.0, 0.0, 2.0), 4.0, 2.0, 2.0);
  let gsl_s1 = gsl_shape(builtin_unionSharp(vec3<f32>(roundBox, sharpBox, rim)), 1u);
  return gsl_s1;
}

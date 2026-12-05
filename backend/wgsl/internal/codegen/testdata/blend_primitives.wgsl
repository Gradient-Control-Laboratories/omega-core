fn builtin_intersectChamferEdges(fields: vec3<f32>, offset: f32) -> f32 {
  return builtin_intersectSharp(vec3<f32>(builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.x + fields.x + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields.x + fields.y + offset) / 1.4142135, 1.0 > 0.0), select(-100000.0, (fields.x + fields.z + offset) / 1.4142135, 1.0 > 0.0))), builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.y + fields.x + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields.y + fields.y + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields.y + fields.z + offset) / 1.4142135, 1.0 > 0.0))), builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.z + fields.x + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields.z + fields.y + offset) / 1.4142135, 0.0 > 0.0), select(-100000.0, (fields.z + fields.z + offset) / 1.4142135, 0.0 > 0.0)))));
}

fn builtin_intersectChamferVertices(fields: vec3<f32>, offset: f32) -> f32 {
  return builtin_intersectSharp(vec3<f32>(builtin_intersectSharp(vec3<f32>(builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.x + fields.x + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.x + fields.x + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.x + fields.x + fields.z + offset) / 1.7320508, 0.0 > 0.0))), builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.x + fields.y + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.x + fields.y + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.x + fields.y + fields.z + offset) / 1.7320508, 1.0 > 0.0))), builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.x + fields.z + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.x + fields.z + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.x + fields.z + fields.z + offset) / 1.7320508, 0.0 > 0.0))))), builtin_intersectSharp(vec3<f32>(builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.y + fields.x + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.y + fields.x + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.y + fields.x + fields.z + offset) / 1.7320508, 0.0 > 0.0))), builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.y + fields.y + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.y + fields.y + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.y + fields.y + fields.z + offset) / 1.7320508, 0.0 > 0.0))), builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.y + fields.z + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.y + fields.z + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.y + fields.z + fields.z + offset) / 1.7320508, 0.0 > 0.0))))), builtin_intersectSharp(vec3<f32>(builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.z + fields.x + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.z + fields.x + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.z + fields.x + fields.z + offset) / 1.7320508, 0.0 > 0.0))), builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.z + fields.y + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.z + fields.y + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.z + fields.y + fields.z + offset) / 1.7320508, 0.0 > 0.0))), builtin_intersectSharp(vec3<f32>(select(-100000.0, (fields.z + fields.z + fields.x + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.z + fields.z + fields.y + offset) / 1.7320508, 0.0 > 0.0), select(-100000.0, (fields.z + fields.z + fields.z + offset) / 1.7320508, 0.0 > 0.0)))))));
}

fn builtin_intersectChamfer__lift1(fields: vec3<f32>, gsl_lift1: f32, gsl_lift2: f32) -> f32 {
  return max(max(builtin_intersectSharp(fields), builtin_intersectChamferEdges(fields, gsl_lift1)), builtin_intersectChamferVertices(fields, gsl_lift2));
}

fn builtin_gcl_closure_intersectChamfer(fields: vec3<f32>) -> f32 {
  return builtin_intersectChamfer__lift1(fields, 0.2, 0.2);
}

fn builtin_gcl_closure_boxCentered_3__lift1(p: vec3<f32>, center: vec3<f32>, gsl_lift1: vec3<f32>) -> f32 {
  let d = abs(p - center) - gsl_lift1;
  let solid = builtin_gcl_closure_intersectChamfer(vec3<f32>(d.x, d.y, d.z));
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
  return builtin_intersectRound_2(fields, 0.3);
}

fn builtin_gcl_closure_rectangleXYCentered__lift1(p: vec3<f32>, center: vec2<f32>, gsl_lift1: vec2<f32>) -> f32 {
  let d = abs(p.xy - center) - gsl_lift1;
  return builtin_gcl_closure_intersectRound_3(vec2<f32>(d.x, d.y));
}

fn builtin_gcl_closure_intersectRound_7(fields: vec2<f32>) -> f32 {
  return builtin_intersectRound_2(fields, 0.15);
}

fn builtin_gcl_closure_cylinderCapped__lift1(p: vec3<f32>, pointA: vec3<f32>, radius: f32, gsl_lift1: vec3<f32>, gsl_lift2: f32, gsl_lift3: f32, gsl_lift4: f32) -> f32 {
  let pa = p - pointA;
  let paba = dot(pa, gsl_lift1);
  let t = clamp(paba / gsl_lift2, 0.0, 1.0);
  let radialDistance = length(pa - gsl_lift1 * t) - radius;
  let axialDistance = (abs(paba - gsl_lift3) - gsl_lift3) / gsl_lift4;
  let form = builtin_gcl_closure_intersectRound_7(vec2<f32>(radialDistance, axialDistance));
  return form;
}

fn builtin_unionSharp(fields: array<f32, 8>) -> f32 {
  return min(min(min(min(min(min(min(fields[0], fields[1]), fields[2]), fields[3]), fields[4]), fields[5]), fields[6]), fields[7]);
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
  return builtin_intersectRound(fields, 0.2);
}

fn builtin_gcl_closure_boxCentered__lift1(p: vec3<f32>, center: vec3<f32>, gsl_lift1: vec3<f32>) -> f32 {
  let d = abs(p - center) - gsl_lift1;
  let solid = builtin_gcl_closure_intersectRound(vec3<f32>(d.x, d.y, d.z));
  return solid;
}

fn builtin_gcl_closure_intersectRound_2(fields: vec3<f32>) -> f32 {
  return builtin_intersectRound(fields, 0.0);
}

fn builtin_gcl_closure_boxCentered_2__lift1(p: vec3<f32>, center: vec3<f32>, gsl_lift1: vec3<f32>) -> f32 {
  let d = abs(p - center) - gsl_lift1;
  let solid = builtin_gcl_closure_intersectRound_2(vec3<f32>(d.x, d.y, d.z));
  return solid;
}

fn builtin_gcl_closure_intersectRound_4(fields: vec2<f32>) -> f32 {
  return builtin_intersectRound_2(fields, 0.0);
}

fn builtin_gcl_closure_rectangleXYCentered_2__lift1(p: vec3<f32>, center: vec2<f32>, gsl_lift1: vec2<f32>) -> f32 {
  let d = abs(p.xy - center) - gsl_lift1;
  return builtin_gcl_closure_intersectRound_4(vec2<f32>(d.x, d.y));
}

fn builtin_gcl_closure_intersectRound_5(fields: vec2<f32>) -> f32 {
  return builtin_intersectRound_2(fields, 0.3);
}

fn builtin_gcl_closure_rectangleXYCentered_3__lift1(p: vec3<f32>, center: vec2<f32>, gsl_lift1: vec2<f32>) -> f32 {
  let d = abs(p.xy - center) - gsl_lift1;
  return builtin_gcl_closure_intersectRound_5(vec2<f32>(d.x, d.y));
}

fn builtin_gcl_closure_intersectRound_6(fields: vec2<f32>) -> f32 {
  return builtin_intersectRound_2(fields, 0.0);
}

fn builtin_gcl_closure_rectangleXYCentered_4__lift1(p: vec3<f32>, center: vec2<f32>, gsl_lift1: vec2<f32>) -> f32 {
  let d = abs(p.xy - center) - gsl_lift1;
  return builtin_gcl_closure_intersectRound_6(vec2<f32>(d.x, d.y));
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let b1 = builtin_gcl_closure_boxCentered__lift1(p, vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0));
  let b2 = builtin_gcl_closure_boxCentered_2__lift1(p, vec3<f32>(4.0, 1.0, 1.0), vec3<f32>(1.0, 1.0, 1.0));
  let b3 = builtin_gcl_closure_boxCentered_3__lift1(p, vec3<f32>(8.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0));
  let r1 = builtin_gcl_closure_rectangleXYCentered__lift1(p, vec2<f32>(0.0, 5.0), vec2<f32>(1.0, 1.5));
  let r2 = builtin_gcl_closure_rectangleXYCentered_2__lift1(p, vec2<f32>(5.0, 5.0), vec2<f32>(1.0, 1.5));
  let r3 = builtin_gcl_closure_rectangleXYCentered_3__lift1(p, vec2<f32>(9.0, 5.5), vec2<f32>(1.0, 1.5));
  let r4 = builtin_gcl_closure_rectangleXYCentered_4__lift1(p, vec2<f32>(13.0, 5.5), vec2<f32>(1.0, 1.5));
  let c1 = builtin_gcl_closure_cylinderCapped__lift1(p, vec3<f32>(0.0, 0.0, -6.0), 1.0, vec3<f32>(0.0, 0.0, 3.0), 9.0, 4.5, 3.0);
  let gsl_s1 = gsl_shape(builtin_unionSharp(array<f32, 8>(b1, b2, b3, r1, r2, r3, r4, c1)), 1u);
  return gsl_s1;
}

fn pkg1_boxCentered__lift1(p: vec3<f32>, center: vec3<f32>, gsl_lift1: vec3<f32>) -> f32 {
  let d = abs(p - center) - gsl_lift1;
  return max(max(d.x, d.y), d.z);
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let s = pkg1_boxCentered__lift1(p, vec3<f32>(3.14159, 4.0, 5.0), vec3<f32>(3.0, 3.5, 4.0));
  let t = pkg1_boxCentered__lift1(p, vec3<f32>(1.0, 2.0, 3.0), vec3<f32>(0.5, 1.0, 2.570795));
  let gsl_s1 = gsl_shape(s, 1u);
  let gsl_s2 = gsl_shape(t, 2u);
  return gsl_min(gsl_s1, gsl_s2);
}

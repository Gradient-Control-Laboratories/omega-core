fn gsl_remap(p: vec3<f32>) -> f32 {
  let gsl_tmp_9 = abs(p.y);
  let gsl_tmp_10 = gsl_tmp_9 * 0.83909965;
  let gsl_tmp_11 = 8.0 + gsl_tmp_9 * 0.17632698 - gsl_tmp_10;
  let gsl_tmp_17 = max(-p.x, p.x - gsl_tmp_11);
  let gsl_tmp_12 = clamp(p.x / gsl_tmp_11, 0.0001, 0.9999);
  let gsl_tmp_14 = camberY(gsl_tmp_12) * gsl_tmp_11;
  let gsl_tmp_13 = nacaHalfT(gsl_tmp_12) * gsl_tmp_11;
  let gsl_tmp_15 = cos(atan(camberDY(gsl_tmp_12)));
  let gsl_tmp_16 = max(p.z - (gsl_tmp_14 + gsl_tmp_13 * gsl_tmp_15), gsl_tmp_14 - gsl_tmp_13 * gsl_tmp_15 - p.z);
  let gsl_tmp_18 = max(gsl_tmp_17, gsl_tmp_16);
  return select(length(vec2<f32>(max(gsl_tmp_17, 0.0), max(gsl_tmp_16, 0.0))), gsl_tmp_18, gsl_tmp_18 < 0.0);
}

fn nacaHalfT(xn: f32) -> f32 {
  return 0.6 * (0.2969 * sqrt(abs(xn)) - 0.126 * xn - 0.3516 * xn * xn + 0.2843 * xn * xn * xn - 0.1015 * xn * xn * xn * xn);
}

fn camberY(xn: f32) -> f32 {
  let aft = 0.11111111 * (0.2 + 0.8 * xn - xn * xn);
  let fore = 0.25 * (0.8 * xn - xn * xn);
  return select(aft, fore, xn <= 0.4);
}

fn camberDY(xn: f32) -> f32 {
  let aft = 0.22222222 * (0.4 - xn);
  let fore = 0.5 * (0.4 - xn);
  return select(aft, fore, xn <= 0.4);
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let gsl_tmp_9 = abs(p.y);
  let gsl_tmp_10 = gsl_tmp_9 * 0.83909965;
  let gsl_s1 = gsl_shape(max(gsl_remap(vec3<f32>(p.x - gsl_tmp_10, p.y, p.z)), max(-gsl_tmp_9, gsl_tmp_9 - 6.0)), 1u);
  return gsl_s1;
}

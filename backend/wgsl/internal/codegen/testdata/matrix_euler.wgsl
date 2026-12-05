fn vector_multiplyVector(m: mat4x4<f32>, dir: vec3<f32>) -> vec3<f32> {
  let h = m * vec4<f32>(dir.x, dir.y, dir.z, 0.0);
  return vec3<f32>(h.x, h.y, h.z);
}

fn domain_rotateYZ__lift1(v: vec3<f32>, gsl_lift1: f32, gsl_lift2: f32) -> vec3<f32> {
  return vec3<f32>(v.x, v.y * gsl_lift1 + v.z * gsl_lift2, -v.y * gsl_lift2 + v.z * gsl_lift1);
}

fn domain_rotateZX__lift1(v: vec3<f32>, gsl_lift1: f32, gsl_lift2: f32) -> vec3<f32> {
  return vec3<f32>(v.x * gsl_lift1 - v.z * gsl_lift2, v.y, v.z * gsl_lift1 + v.x * gsl_lift2);
}

fn domain_rotateXY__lift1(v: vec3<f32>, gsl_lift1: f32, gsl_lift2: f32) -> vec3<f32> {
  return vec3<f32>(v.x * gsl_lift1 + v.y * gsl_lift2, -v.x * gsl_lift2 + v.y * gsl_lift1, v.z);
}

fn domain_eulerAngles__lift1(v: vec3<f32>, gsl_lift1: f32, gsl_lift2: f32, gsl_lift3: f32, gsl_lift4: f32, gsl_lift5: f32, gsl_lift6: f32) -> vec3<f32> {
  return domain_rotateXY__lift1(domain_rotateZX__lift1(domain_rotateYZ__lift1(v, gsl_lift1, gsl_lift2), gsl_lift3, gsl_lift4), gsl_lift5, gsl_lift6);
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let viaMatrix = vector_multiplyVector(mat4x4<f32>(vec4<f32>(0.34692946, -0.681633, -0.64421767, 0.0), vec4<f32>(0.76504755, 0.6030044, -0.22602633, 0.0), vec4<f32>(0.5425331, -0.414442, 0.73068166, 0.0), vec4<f32>(0.0, 0.0, 0.0, 1.0)), p);
  let viaEuler = domain_eulerAngles__lift1(p, 0.9553365, 0.29552022, 0.7648422, -0.64421767, 0.45359612, 0.89120734);
  let diff = viaMatrix - viaEuler;
  let gsl_s1 = gsl_shape(1e30 + length(diff), 1u);
  return gsl_s1;
}

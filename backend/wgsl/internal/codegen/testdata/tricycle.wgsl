fn torus(p: vec3<f32>, majorRadius: f32, minorRadius: f32) -> f32 {
  let q = vec2<f32>(length(p.xy) - majorRadius, p.z);
  return length(q) - minorRadius;
}

fn capsule__lift1(p: vec3<f32>, a: vec3<f32>, r: f32, gsl_lift1: vec3<f32>, gsl_lift2: f32) -> f32 {
  let pa = p - a;
  let h = clamp(dot(pa, gsl_lift1) / gsl_lift2, 0.0, 1.0);
  return length(pa - gsl_lift1 * h) - r;
}

fn box(p: vec3<f32>, c1: vec3<f32>, c2: vec3<f32>) -> f32 {
  return max(max(max(max(max(c1.x - p.x, p.x - c2.x), c1.y - p.y), p.y - c2.y), c1.z - p.z), p.z - c2.z);
}

fn centeredBoxSDF__lift1(p: vec3<f32>, gsl_lift1: vec3<f32>, gsl_lift2: vec3<f32>) -> f32 {
  return box(p, gsl_lift1, gsl_lift2);
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let frontWheel = torus(vec3<f32>(p.z, p.y - 1.5, p.x), 0.9, 0.1);
  let rearWheelL = torus(vec3<f32>(p.z, p.y - -1.2, p.x - 1.0), 0.9, 0.1);
  let rearWheelR = torus(vec3<f32>(p.z, p.y - -1.2, p.x + 1.0), 0.9, 0.1);
  let allWheels = min(min(frontWheel, rearWheelL), rearWheelR);
  let backbone = capsule__lift1(p, vec3<f32>(0.0, -1.2, 0.9), 0.08, vec3<f32>(0.0, 2.7, 0.0), 7.29);
  let topTube = capsule__lift1(p, vec3<f32>(0.0, 1.5, 0.9), 0.08, vec3<f32>(0.0, -2.0, 1.2), 5.44);
  let seatTube = capsule__lift1(p, vec3<f32>(0.0, -1.2, 0.9), 0.08, vec3<f32>(0.0, 0.7, 1.2), 1.93);
  let rearAxle = capsule__lift1(p, vec3<f32>(1.0, -1.2, 0.9), 0.08, vec3<f32>(-2.0, 0.0, 0.0), 4.0);
  let frontFork = capsule__lift1(p, vec3<f32>(0.0, 1.5, 0.9), 0.08, vec3<f32>(0.0, 0.0, 1.7), 2.89);
  let allFrame = min(min(min(min(backbone, topTube), seatTube), rearAxle), frontFork);
  let handlebarTube = capsule__lift1(p, vec3<f32>(-0.45, 1.5, 2.6), 0.08, vec3<f32>(0.9, 0.0, 0.0), 0.81);
  let seat = centeredBoxSDF__lift1(p - vec3<f32>(0.0, -0.65, 2.1), vec3<f32>(-0.3, -0.35, -0.075), vec3<f32>(0.3, 0.35, 0.075));
  let crank = capsule__lift1(p, vec3<f32>(-0.4, 1.5, 0.9), 0.056, vec3<f32>(0.8, 0.0, 0.0), 0.64);
  let pedalL = centeredBoxSDF__lift1(p - vec3<f32>(-0.4, 1.5, 0.9), vec3<f32>(-0.15, -0.075, -0.025), vec3<f32>(0.15, 0.075, 0.025));
  let pedalR = centeredBoxSDF__lift1(p - vec3<f32>(0.4, 1.5, 0.9), vec3<f32>(-0.15, -0.075, -0.025), vec3<f32>(0.15, 0.075, 0.025));
  let allPedals = min(min(crank, pedalL), pedalR);
  let tricycle = min(min(min(min(allWheels, allFrame), handlebarTube), seat), allPedals);
  let gsl_s1 = gsl_shape(tricycle, 1u);
  return gsl_s1;
}

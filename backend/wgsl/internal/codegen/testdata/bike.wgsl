fn torusY(p: vec3<f32>, pos: vec3<f32>, R: f32, r: f32) -> f32 {
  let q = p - pos;
  let t = vec2<f32>(length(q.xz) - R, q.y);
  return length(t) - r;
}

fn capsuleSDF__lift1(p: vec3<f32>, a: vec3<f32>, r: f32, gsl_lift1: vec3<f32>, gsl_lift2: f32) -> f32 {
  let pa = p - a;
  let h = clamp(dot(pa, gsl_lift1) / gsl_lift2, 0.0, 1.0);
  return length(pa - gsl_lift1 * h) - r;
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let seatTube = capsuleSDF__lift1(p, vec3<f32>(-0.2, 0.0, 0.25), 0.025, vec3<f32>(-0.05, 0.0, 0.45), 0.205);
  let downTube = capsuleSDF__lift1(p, vec3<f32>(-0.2, 0.0, 0.25), 0.03, vec3<f32>(0.5, 0.0, 0.4), 0.41);
  let topTube = capsuleSDF__lift1(p, vec3<f32>(-0.25, 0.0, 0.7), 0.025, vec3<f32>(0.6, 0.0, 0.05), 0.3625);
  let headTube = capsuleSDF__lift1(p, vec3<f32>(0.3, 0.0, 0.65), 0.035, vec3<f32>(0.05, 0.0, 0.1), 0.0125);
  let mainFrame = min(seatTube, min(downTube, min(topTube, headTube)));
  let chainStay_l = capsuleSDF__lift1(p, vec3<f32>(-0.5, -0.065, 0.35), 0.025, vec3<f32>(0.3, -0.015, -0.1), 0.100225);
  let chainStay_r = capsuleSDF__lift1(p, vec3<f32>(-0.5, 0.065, 0.35), 0.025, vec3<f32>(0.3, 0.015, -0.1), 0.100225);
  let chainStays = min(chainStay_l, chainStay_r);
  let seatStay_l = capsuleSDF__lift1(p, vec3<f32>(-0.5, -0.065, 0.35), 0.02, vec3<f32>(0.25, 0.065, 0.35), 0.189225);
  let seatStay_r = capsuleSDF__lift1(p, vec3<f32>(-0.5, 0.065, 0.35), 0.02, vec3<f32>(0.25, -0.065, 0.35), 0.189225);
  let seatStays = min(seatStay_l, seatStay_r);
  let rearFrame = min(chainStays, seatStays);
  let seat = capsuleSDF__lift1(p, vec3<f32>(-0.33, 0.0, 0.85), 0.04, vec3<f32>(0.2, 0.0, 0.0), 0.04);
  let seatPost = capsuleSDF__lift1(p, vec3<f32>(-0.25, 0.0, 0.7), 0.025, vec3<f32>(0.02, 0.0, 0.15), 0.0229);
  let seatAssembly = min(seat, seatPost);
  let fork_l = capsuleSDF__lift1(p, vec3<f32>(0.5, -0.065, 0.35), 0.025, vec3<f32>(-0.2, 0.065, 0.3), 0.134225);
  let fork_r = capsuleSDF__lift1(p, vec3<f32>(0.5, 0.065, 0.35), 0.025, vec3<f32>(-0.2, -0.065, 0.3), 0.134225);
  let fork = min(fork_l, fork_r);
  let frame = min(min(min(mainFrame, rearFrame), seatAssembly), fork);
  let stem = capsuleSDF__lift1(p, vec3<f32>(0.35, 0.0, 0.75), 0.025, vec3<f32>(0.1, 0.0, 0.05), 0.0125);
  let handlebars = capsuleSDF__lift1(p, vec3<f32>(0.45, -0.2, 0.8), 0.0225, vec3<f32>(0.0, 0.4, 0.0), 0.16);
  let handlebarAssembly = min(stem, handlebars);
  let rearWheel = torusY(p, vec3<f32>(-0.5, 0.0, 0.35), 0.35, 0.03);
  let frontWheel = torusY(p, vec3<f32>(0.5, 0.0, 0.35), 0.35, 0.03);
  let wheels = min(rearWheel, frontWheel);
  let gsl_s1 = gsl_shape(frame, 1u);
  let gsl_s2 = gsl_shape(handlebarAssembly, 2u);
  let gsl_s3 = gsl_shape(wheels, 3u);
  return gsl_min(gsl_min(gsl_s1, gsl_s2), gsl_s3);
}

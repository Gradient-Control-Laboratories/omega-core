fn rotationalGeodesic__lift1(p: vec3<f32>, count: f32, halfShift: f32, gsl_lift1: vec2<f32>, gsl_lift2: f32) -> f32 {
  let r = length(p.xy);
  let theta = atan2(p.y, p.x);
  let sectorWidth = 6.2831855 / count;
  let halfSector = sectorWidth / 2.0;
  let thetaAdjusted = theta - halfShift * halfSector;
  let thetaShifted = thetaAdjusted + halfSector;
  let thetaNorm = thetaShifted - floor(thetaShifted / sectorWidth) * sectorWidth;
  let thetaFolded = thetaNorm - halfSector;
  let thetaFinal = abs(thetaFolded);
  let px = r * cos(thetaFinal);
  let py = r * sin(thetaFinal);
  let geodesicDisc = length(vec2<f32>(px, py) - gsl_lift1) - gsl_lift2;
  let insideDisc = length(p.xy) - 1.0;
  return max(max(geodesicDisc, insideDisc), abs(p.z) - 0.05);
}

fn poincareTiling__lift1(p: vec3<f32>, n: f32, gsl_lift1: vec2<f32>, gsl_lift2: f32, gsl_lift3: vec2<f32>, gsl_lift4: f32, gsl_lift5: vec2<f32>, gsl_lift6: f32, gsl_lift7: vec2<f32>, gsl_lift8: f32, gsl_lift9: vec2<f32>, gsl_lift10: f32, gsl_lift11: vec2<f32>, gsl_lift12: f32, gsl_lift13: vec2<f32>, gsl_lift14: f32, gsl_lift15: vec2<f32>, gsl_lift16: f32) -> gsl_struct {
  let unitCircle = length(p.xy) - 1.0;
  let slab = abs(p.z) - 0.05;
  let circleResult = max(unitCircle, slab);
  let g1 = rotationalGeodesic__lift1(p, n, 0.0, gsl_lift1, gsl_lift2);
  let g2 = rotationalGeodesic__lift1(p, 2.0 * n, 1.0, gsl_lift3, gsl_lift4);
  let g3 = rotationalGeodesic__lift1(p, 4.0 * n, 1.0, gsl_lift5, gsl_lift6);
  let g4 = rotationalGeodesic__lift1(p, 8.0 * n, 1.0, gsl_lift7, gsl_lift8);
  let g5 = rotationalGeodesic__lift1(p, 16.0 * n, 1.0, gsl_lift9, gsl_lift10);
  let g6 = rotationalGeodesic__lift1(p, 32.0 * n, 1.0, gsl_lift11, gsl_lift12);
  let g7 = rotationalGeodesic__lift1(p, 64.0 * n, 1.0, gsl_lift13, gsl_lift14);
  let g8 = rotationalGeodesic__lift1(p, 128.0 * n, 1.0, gsl_lift15, gsl_lift16);
  var gsl_result : gsl_struct;
  gsl_result.v_1 = circleResult;
  gsl_result.v_2 = g1;
  gsl_result.v_3 = g2;
  gsl_result.v_4 = g3;
  gsl_result.v_5 = g4;
  gsl_result.v_6 = g5;
  gsl_result.v_7 = g6;
  gsl_result.v_8 = g7;
  gsl_result.v_9 = g8;
  return gsl_result;
}

fn sdShape(p: vec3<f32>, time: f32) -> gsl_shape {
  let t = sin(time) * 4.0;
  let nr = 2.0 * p.x + t * p.y;
  let dr = -t * p.y + 2.0;
  let ni = 2.0 * p.y - t * p.x - t;
  let di = t * p.x + t;
  let denom2 = dr * dr + di * di;
  let wx = (nr * dr + ni * di) / denom2;
  let wy = (ni * dr - nr * di) / denom2;
  let gsl_result = poincareTiling__lift1(vec3<f32>(wx, wy, p.z), 3.0, vec2<f32>(2.0, 0.0), 1.7320508, vec2<f32>(1.1547005, 0.0), 0.57735026, vec2<f32>(1.0352762, 0.0), 0.2679492, vec2<f32>(1.008629, 0.0), 0.1316525, vec2<f32>(1.0021456, 0.0), 0.065543465, vec2<f32>(1.0005357, 0.0), 0.03273661, vec2<f32>(1.0001339, 0.0), 0.016363923, vec2<f32>(1.0000335, 0.0), 0.008181414);
  let t0 = gsl_result.v_1;
  let t1 = gsl_result.v_2;
  let t2 = gsl_result.v_3;
  let t3 = gsl_result.v_4;
  let t4 = gsl_result.v_5;
  let t5 = gsl_result.v_6;
  let t6 = gsl_result.v_7;
  let t7 = gsl_result.v_8;
  let t8 = gsl_result.v_9;
  let gsl_s1 = gsl_shape(t0, 1u);
  let gsl_s2 = gsl_shape(t1, 2u);
  let gsl_s3 = gsl_shape(t2, 3u);
  let gsl_s4 = gsl_shape(t3, 4u);
  let gsl_s5 = gsl_shape(t4, 5u);
  let gsl_s6 = gsl_shape(t5, 6u);
  let gsl_s7 = gsl_shape(t6, 7u);
  let gsl_s8 = gsl_shape(t7, 8u);
  let gsl_s9 = gsl_shape(t8, 9u);
  return gsl_min(gsl_min(gsl_min(gsl_min(gsl_min(gsl_min(gsl_min(gsl_min(gsl_s1, gsl_s2), gsl_s3), gsl_s4), gsl_s5), gsl_s6), gsl_s7), gsl_s8), gsl_s9);
}

struct gsl_struct {
  v_1 : f32,
  v_2 : f32,
  v_3 : f32,
  v_4 : f32,
  v_5 : f32,
  v_6 : f32,
  v_7 : f32,
  v_8 : f32,
  v_9 : f32,
}

// The standard frame with ONE call to the field.
//
// The GPU compiler inlines sdShape at every call written out, so a large
// program compiles once per call site. The standard frame (gsl-render-graph.js)
// writes six, and through gsl_calcNormal, gsl_sdDisplaced and the glass march
// a frame holds seven to ten copies of the field: 51 s to compile for 512 cap
// screws in Chrome, against 4 s for one copy.
//
// oneCallFrameWGSL is that frame's body, from its marches to its returns, as
// one loop that asks the field one point at a time. A turn runs one step of
// the phase the frame is in. A step that needs the field sets q, how the
// answer is displaced (dq) and the phase that reads it, and the turn ends by
// evaluating the field at q, once, into r (plain) and rd (displaced). Every
// expression, and the order the field is asked in, is the stock frame's: the
// same picture, within the compiler's rounding.
//
// It is built only when buildRenderGraph is asked for it (oneCall), because it
// is a trade and no property of a program's text was found that predicts which
// way it goes. Compiling gains most where the distance field is most of the
// program, a document of many parts: 18 times for 2,000 cap screws, 5 for the
// CoreXY printer, but 1.2 to 2 for most of the examples, whose material and
// colour fields keep their own call sites. Drawing costs the loop's own
// bookkeeping: the same or less on those two, 10 to 20% more on most examples
// of 32 KB or more, and up to twice as much where the field is cheap (the
// glass example, shaft/bearings).
//
// Change a march, the shading or the glass here and in the stock frame
// (gsl-render-graph.js, gsl-glass.js) together.

// The phases. A phase marked "reads" runs only on the turn after a field call.
const P = Object.freeze({
  START: 0,
  FRONT_NEXT: 1,
  FRONT_SAMPLE: 2,   // reads
  FRONT_TAP: 3,      // reads
  BACK_START: 4,
  BACK_NEXT: 5,
  BACK_SAMPLE: 6,    // reads
  HITS: 7,
  NORMAL_TAP: 8,     // reads
  FRONT_NORMAL: 9,
  AO_NEXT: 10,
  AO_TAP: 11,        // reads
  FRONT_SHADE: 12,
  BACK_NORMAL: 13,
  BACK_SHADE: 14,
  GLASS_SAMPLE: 15,
  GLASS_BOUNCE: 16,
  GLASS_MARCH_NEXT: 17,
  GLASS_MARCH_SAMPLE: 18,   // reads
  GLASS_MARCH_TAP: 19,      // reads
  GLASS_MARCH_END: 20,
  GLASS_NORMAL: 21,
  GLASS_DONE: 22,
});

// oneCallFrameWGSL returns the body of gsl_wgslFragment after its epsilons and
// step budget, in place of the stock marches and shading.
//   parts            the program guards parts (the vanish margin)
//   displaceActive   the material field displaces the surface
//   nearMargin       how close a march starts paying for displacement
//   hasColorField, hasMaterialField, hasGradField   what the program authors
//   fieldColorWGSL   an app's field overlay on the front colour, or ""
//   colorArgs        "c1, c2, ..."
//   extraArgsWGSL    sdShape's arguments beyond (p, time)
//   materialAt, atScreenPw, texturePw, colorStmt, setHitState   the stock
//                    frame's own helpers, so both frames write these alike
// The caller passes the result through injectExtraArgs with the rest of the
// fragment, so the field calls here are written without the extra arguments.
export function oneCallFrameWGSL({ parts, displaceActive, nearMargin, hasColorField, hasMaterialField, hasGradField,
                                   fieldColorWGSL = "", colorArgs, extraArgsWGSL, materialAt, atScreenPw, texturePw,
                                   colorStmt, setHitState }) {
  const u = (n) => `${n}u`;
  // What a normal or occlusion tap reads: the displaced field, as
  // gsl_sdDisplaced gives it, or the field itself.
  const nearValue = displaceActive ? "gsl_clipShape(q, rd).distance" : "r.distance";
  const dqNear = displaceActive ? "1u" : "0u";
  const colorInto = (name, pos, sd) =>
    hasColorField
      ? `${atScreenPw(name, `let ${name} = gsl_colorField(${pos}, time, ${sd}.shapeIndex);`)}
                        hitColor = select(gsl_shapeColor(${sd}.shapeIndex, ${colorArgs}), ${name}.rgb, ${name}.a > 0.5);`
      : `hitColor = gsl_shapeColor(${sd}.shapeIndex, ${colorArgs});`;
  // The normal at pos, as gsl_calcNormal finds it: the analytic gradient where
  // the program gives one, or six taps (NORMAL_TAP), then the phase ready.
  const startNormal = (pos, idx, eps, ready) => `${hasGradField ? `var haveNormal = false;
                        ${displaceActive ? "if (gsl_dispScale == 0.0) {" : "{"}
                            let gg = gsl_gradField(${pos}, time, ${idx}${extraArgsWGSL});
                            if (gg.w > 0.5 && dot(gg.xyz, gg.xyz) > 0.0) { normalOut = normalize(gg.xyz); haveNormal = true; }
                        }
                        if (haveNormal) {
                            phase = ${u(ready)};
                        } else {` : "{"}
                            nEps = max(${eps}, 1e-6);
                            nSum = vec3<f32>(0.0);
                            nBase = ${pos};
                            nReady = ${u(ready)};
                            k = 0u;
                            var o = vec3<f32>(0.0);
                            o[0] = nEps;
                            q = nBase + o;
                            dq = ${dqNear};
                            need = true;
                            phase = ${u(P.NORMAL_TAP)};
                        }`;
  const frontReturn = `let sLinDepth = dot(hitPos - rayOrigin, camFwd) / nearFar.y;
                        let belowPlane = fieldActive > 0.5 && dot(fieldNormal, hitPos) < fieldHeight;
                        return vec4<f32>(litColor, f32(hitSd.shapeIndex) + select(0.0, 0.5, belowPlane) + clamp(sLinDepth, 0.0, 0.498));`;
  const shadeFront = `litColor = gsl_shadeSurface(hitPos, localNormal, viewDirWorld, hitColor, hitMat, aoFactor,
                                                    select(1.0, renderKnobs.z, facingAway), zUpToView, skyCol, groundCol, shadingKnobs);
                        ${frontReturn}`;

  const glassVars = hasMaterialField ? `
            // The glass path's state (gsl_shadeGlass and gsl_marchSecondary).
            var gMaxBounces = 0u;
            var gMaxSteps = 0u;
            var gConeScale = 0.0;
            var gLocal = vec3<f32>(0.0);
            var gRough0 = 0.0;
            var gIor0 = 1.0;
            var gEnter0 = vec3<f32>(0.0);
            var gCamDist0 = 0.0;
            var gSeed = vec2<f32>(0.0);
            var gSamples = 1u;
            var gDispWas = 0.0;
            var gRelief = 0.0;
            var gRadiance = vec3<f32>(0.0);
            var gBgWeight = vec3<f32>(0.0);
            var gs = 0u;
            var gb = 0u;
            var gThroughput = vec3<f32>(0.0);
            var gDir = vec3<f32>(0.0);
            var gOrigin = vec3<f32>(0.0);
            var gCamDist = 0.0;
            var gIor = 1.0;
            var gHit: gsl_secondaryHit;
            var gExit = 0.0;
            var gMarginWas = 0.0;
            var gSurfOff = 0.0;
            var mt = 0.0;
            var mPrevT = 0.0;
            var mPrevSd: gsl_shape;
            var mPrevGradMag = 1.0;
            var mi = 0u;
            var mp = vec3<f32>(0.0);
            var msd: gsl_shape;
            var mge = 0.0;
            var mg = vec3<f32>(0.0);` : "";

  const glassStart = hasMaterialField ? `if (hitMat.volume.x > 0.0 && !facingAway) {
                            let maxSamples = u32(clamp(glassKnobs.x, 1.0, 16.0));
                            gConeScale = max(glassKnobs.y, 0.0);
                            gMaxBounces = u32(clamp(glassKnobs.z, 1.0, 8.0));
                            gMaxSteps = u32(clamp(glassKnobs.w, 8.0, 1024.0));
                            gLocal = gsl_shadeLinear(hitPos, localNormal, viewDirWorld, hitColor, hitMat, aoFactor,
                                                     zUpToView, skyCol, groundCol, shadingKnobs);
                            let T0 = clamp(hitMat.volume.x, 0.0, 1.0);
                            gRough0 = clamp(hitMat.surface.x, 0.0, 1.0) * gConeScale;
                            gIor0 = max(hitMat.surface.z, 1.0);
                            let NoV0 = max(dot(localNormal, viewDirWorld), 1e-4);
                            gEnter0 = T0 * gsl_transmitWeight(NoV0, hitMat, hitColor);
                            gCamDist0 = length(hitPos - camPosZUp);
                            gSeed = uv * 1024.0;
                            gSamples = select(1u, maxSamples, gRough0 > 0.02);
                            gDispWas = gsl_dispScale;
                            let roughInterface = hitMat.surface.x > 0.02;
                            gRelief = select(0.0, abs(hitMat.volume.z) * gDispWas, roughInterface);
                            if (roughInterface) { gsl_dispScale = 0.0; }
                            gRadiance = vec3<f32>(0.0);
                            gBgWeight = vec3<f32>(0.0);
                            gs = 0u;
                            phase = ${u(P.GLASS_SAMPLE)};
                        } else {
                            ${shadeFront}
                        }` : shadeFront;

  const glassPhases = hasMaterialField ? `
                    case ${u(P.GLASS_SAMPLE)}: {
                        // gsl_shadeGlass's sample loop: the next refracted ray.
                        if (gs >= 16u || gs >= gSamples) {
                            phase = ${u(P.GLASS_DONE)};
                        } else {
                            gThroughput = gEnter0;
                            let n0j = gsl_ggxNormal(localNormal, gRough0, gsl_hash2(gSeed, f32(gs)));
                            let n0 = select(localNormal, n0j, dot(viewDirWorld, n0j) > 0.0);
                            gDir = refract(-viewDirWorld, n0, 1.0 / gIor0);
                            if (dot(gDir, gDir) < 1e-6) { gDir = reflect(-viewDirWorld, n0); }
                            gOrigin = hitPos - localNormal * (gsl_surfaceOffset(gCamDist0, pixelScale, camOrtho) + gRelief);
                            gCamDist = gCamDist0;
                            gIor = gIor0;
                            gb = 0u;
                            phase = ${u(P.GLASS_BOUNCE)};
                        }
                    }
                    case ${u(P.GLASS_BOUNCE)}: {
                        // Its bounce loop: the next march (gsl_marchSecondary's setup).
                        if (gb >= 8u) {
                            gs = gs + 1u;
                            phase = ${u(P.GLASS_SAMPLE)};
                        } else if (gb >= gMaxBounces) {
                            gBgWeight = gBgWeight + gThroughput;
                            gs = gs + 1u;
                            phase = ${u(P.GLASS_SAMPLE)};
                        } else {
                            let pw = pixelScale * mix(max(gCamDist, 1.0), 1.0, camOrtho);
                            let mStart = max(baseStepEps, pw * 0.5);
                            gHit.hit = 0.0;
                            gHit.t = mStart;
                            let mInvRd = 1.0 / gDir;
                            let mT1 = (vec3<f32>(-worldExtent) - gOrigin) * mInvRd;
                            let mT2 = (vec3<f32>(worldExtent) - gOrigin) * mInvRd;
                            let mTMax = max(mT1, mT2);
                            gExit = min(min(mTMax.x, mTMax.y), mTMax.z);
                            if (gExit <= mStart) {
                                phase = ${u(P.GLASS_MARCH_END)};
                            } else {
                                ${parts ? `gMarginWas = gsl_vanishView.w;
                                gsl_vanishView.w = ${displaceActive ? "4.0 + " : ""}max(baseHitEps * 8.0, pixelScale * mix(max(gCamDist + gExit, 1.0), 1.0, camOrtho) * 4.0);` : ""}
                                mt = mStart;
                                mPrevT = mt;
                                mPrevSd = gsl_shape(0.0, 0u);
                                mPrevGradMag = 1.0;
                                mi = 0u;
                                phase = ${u(P.GLASS_MARCH_NEXT)};
                            }
                        }
                    }
                    case ${u(P.GLASS_MARCH_NEXT)}: {
                        if (mi >= 1024u || mi >= gMaxSteps || mt > gExit) {
                            ${parts ? "gsl_vanishView.w = gMarginWas;" : ""}
                            phase = ${u(P.GLASS_MARCH_END)};
                        } else {
                            mp = gOrigin + gDir * mt;
                            q = mp;
                            dq = ${displaceActive ? "2u" : "0u"};
                            need = true;
                            phase = ${u(P.GLASS_MARCH_SAMPLE)};
                        }
                    }
                    case ${u(P.GLASS_MARCH_SAMPLE)}: {
                        msd = rd;
                        let pixelWorld = pixelScale * mix(max(gCamDist + mt, 1.0), 1.0, camOrtho);
                        let hitEps = max(baseHitEps, pixelWorld * 0.5);
                        if (abs(msd.distance) < hitEps) {
                            gHit.pos = mp;
                            gHit.sd = msd;
                            gHit.t = mt;
                            gHit.hit = 1.0;
                            ${parts ? "gsl_vanishView.w = gMarginWas;" : ""}
                            phase = ${u(P.GLASS_MARCH_END)};
                        } else {
                            let crossed = msd.shapeIndex == mPrevSd.shapeIndex
                                && (msd.distance < 0.0) != (mPrevSd.distance < 0.0)
                                && mt > mPrevT
                                && abs(mPrevSd.distance) + abs(msd.distance) <= jumpSlack * mPrevGradMag * (mt - mPrevT);
                            if (crossed) {
                                mt = (mPrevT + mt) * 0.5;
                                mi = mi + 1u;
                                phase = ${u(P.GLASS_MARCH_NEXT)};
                            } else {
                                mge = max(baseGradEps, pixelWorld * 0.025);
                                mg = vec3<f32>(0.0);
                                k = 0u;
                                q = mp + kTaps[0] * mge;
                                dq = ${displaceActive ? "3u" : "0u"};
                                need = true;
                                phase = ${u(P.GLASS_MARCH_TAP)};
                            }
                        }
                    }
                    case ${u(P.GLASS_MARCH_TAP)}: {
                        mg = mg + kTaps[k] * rd.distance;
                        k = k + 1u;
                        if (k < 4u) {
                            q = mp + kTaps[k] * mge;
                            dq = ${displaceActive ? "3u" : "0u"};
                            need = true;
                        } else {
                            let gradMag = max(length(mg) / (4.0 * mge), 1.0);
                            mPrevT = mt;
                            mPrevSd = msd;
                            mPrevGradMag = gradMag;
                            mt = mt + abs(msd.distance) / gradMag * fudge;
                            mi = mi + 1u;
                            phase = ${u(P.GLASS_MARCH_NEXT)};
                        }
                    }
                    case ${u(P.GLASS_MARCH_END)}: {
                        // Back in the bounce loop, with the march's hit.
                        if (gHit.hit < 0.5) {
                            gBgWeight = gBgWeight + gThroughput;
                            gs = gs + 1u;
                            phase = ${u(P.GLASS_SAMPLE)};
                        } else {
                            gCamDist = gCamDist + gHit.t;
                            gSurfOff = gsl_surfaceOffset(gCamDist, pixelScale, camOrtho);
                            let normalEps = max(baseGradEps, pixelScale * mix(max(gCamDist, 1.0), 1.0, camOrtho) * 0.05);
                            ${startNormal("gHit.pos", "gHit.sd.shapeIndex", "normalEps", P.GLASS_NORMAL)}
                        }
                    }
                    case ${u(P.GLASS_NORMAL)}: {
                        let nRaw = normalOut;
                        ${colorStmt("hColor", "gHit.pos", "gHit.sd")}
                        let hMat = ${materialAt("gHit.pos", "gHit.sd")};
                        let hT = clamp(hMat.volume.x, 0.0, 1.0);
                        let hRough = clamp(hMat.surface.x, 0.0, 1.0) * gConeScale;
                        let hIor = max(hMat.surface.z, 1.0);
                        let xi = gsl_hash2(gSeed + vec2<f32>(f32(gb) + 1.0, 0.0), f32(gs));
                        var endSample = false;
                        if (dot(gDir, nRaw) > 0.0) {
                            // Leaving a solid: absorb along the path just travelled.
                            gThroughput = gThroughput * gsl_absorb(hColor, gHit.t, hMat.volume.y);
                            let nIn = -nRaw;
                            let nj = gsl_ggxNormal(nIn, hRough, xi);
                            let n = select(nIn, nj, dot(gDir, nj) < 0.0);
                            let NoV = max(-dot(n, gDir), 1e-4);
                            gThroughput = gThroughput * gsl_transmitWeight(NoV, hMat, hColor);
                            var out = refract(gDir, n, gIor);
                            if (dot(out, out) < 1e-6) {
                                out = reflect(gDir, n);
                            } else {
                                gIor = 1.0;
                            }
                            gDir = out;
                            gOrigin = gHit.pos + nRaw * select(-gSurfOff, gSurfOff, dot(out, nRaw) > 0.0);
                        } else {
                            // Meeting a surface from outside: its own light, then on through it.
                            let hView = -gDir;
                            gRadiance = gRadiance + gThroughput * gsl_shadeLinear(gHit.pos, nRaw, hView, hColor, hMat, 1.0,
                                                                                  zUpToView, skyCol, groundCol, shadingKnobs);
                            if (hT <= 0.0) {
                                endSample = true;
                            } else {
                                let nj = gsl_ggxNormal(nRaw, hRough, xi);
                                let n = select(nRaw, nj, dot(hView, nj) > 0.0);
                                let NoV = max(dot(n, hView), 1e-4);
                                gThroughput = gThroughput * hT * gsl_transmitWeight(NoV, hMat, hColor);
                                var into = refract(gDir, n, gIor / hIor);
                                if (dot(into, into) < 1e-6) {
                                    into = reflect(gDir, n);
                                } else {
                                    gIor = hIor;
                                }
                                gDir = into;
                                gOrigin = gHit.pos + nRaw * select(-gSurfOff, gSurfOff, dot(into, nRaw) > 0.0);
                            }
                        }
                        if (endSample) {
                            gs = gs + 1u;
                            phase = ${u(P.GLASS_SAMPLE)};
                        } else {
                            gb = gb + 1u;
                            phase = ${u(P.GLASS_BOUNCE)};
                        }
                    }
                    case ${u(P.GLASS_DONE)}: {
                        gsl_dispScale = gDispWas;
                        // The scene is tone mapped; the background is already display-referred.
                        let inv = 1.0 / f32(gSamples);
                        litColor = gsl_tonemapPbrNeutral(gLocal + gRadiance * inv) + gBgWeight * inv * bgColor;
                        ${frontReturn}
                    }` : "";

  return `var t = max(tStart, 0.0);
            var prev_t = t;
            var hitPos = vec3<f32>(0.0);
            var hitSd : gsl_shape;
            var backHitPos = vec3<f32>(0.0);
            var backHitSd : gsl_shape;
            var backT = 1e7;

            // One call to the field (gsl-one-call.js): the marches, the normals,
            // the occlusion taps and the glass path below are the stock frame's,
            // taken a step at a time.
            let fudge = 0.8;
            // How much steeper than the gradient last measured the field may be
            // between two samples and still cross zero there (see crossed).
            let jumpSlack = 4.0;
            let k0 = vec3( 1.0, -1.0, -1.0);
            let k1 = vec3(-1.0, -1.0,  1.0);
            let k2 = vec3(-1.0,  1.0, -1.0);
            let k3 = vec3( 1.0,  1.0,  1.0);
            let kTaps = array<vec3<f32>, 4>(k0, k1, k2, k3);
            var prevSd: gsl_shape;
            var prevGradMag = 1.0;
            var backPrev_t = 0.0;
            var fi = 0u;                   // the front march's step
            var bi = 0u;                   // the backface march's
            var p = vec3<f32>(0.0);        // the front march's sample point
            var sd: gsl_shape;             // and its sample
            var ge = 0.0;
            var g = vec3<f32>(0.0);
            var k = 0u;
            var bp = vec3<f32>(0.0);
            var nSum = vec3<f32>(0.0);     // a normal's taps
            var nEps = 0.0;
            var nBase = vec3<f32>(0.0);
            var nReady = 0u;               // the phase its normal goes to
            var normalOut = vec3<f32>(0.0);
            var localNormal = vec3<f32>(0.0);
            var facingAway = false;
            var hitColor = vec3<f32>(0.0);
            var hitMat: gsl_material;
            var ao = 0.0;
            var aoScale = 2.0;
            var aoStep = 0;
            var aoH = 0.0;
            var aoBase = vec3<f32>(0.0);
            var aoFlip = false;
            var aoReady = 0u;
            var litColor = vec3<f32>(0.0);
            var viewDirWorld = vec3<f32>(0.0);
            var aoFactor = 0.0;
            var axisHitT = 1e6;
            var axisHitIdx = 0u;${glassVars}

            var phase = 0u;
            var q = vec3<f32>(0.0);        // where the field is asked next
            var dq = 0u;                   // displace the answer: 0 no, 1 yes, 2 when near, 3 as the last sample was
            var nearKept = false;
            var setPw = false;             // set gsl_pw to pwNext between the field and its displacement
            var pwNext = 0.0;
            var r: gsl_shape;              // the field at q
            var rd: gsl_shape;             // and displaced as dq asked
            // Every step either asks, returns, or moves a counter the stock
            // loops bound, so the frame is done long before this.
            for (var turn = 0u; turn < 1000000u; turn = turn + 1u) {
                var need = false;
                switch phase {
                    case ${u(P.START)}: {
                        if (boxHit) {
                            ${parts ? `// While it marches, a part far from the ray reads as its box
                            // (vanish.go); see the stock frame.
                            gsl_vanishView.w = ${displaceActive ? `${nearMargin} + ` : ""}max(baseHitEps * 8.0, pixelScale * mix(max(tExit, 1.0), 1.0, camOrtho) * 4.0);` : ""}
                            phase = ${u(P.FRONT_NEXT)};
                        } else {
                            phase = ${u(P.HITS)};
                        }
                    }
                    case ${u(P.FRONT_NEXT)}: {
                        if (fi >= 1024u || fi >= maxMarchSteps || t > tExit) {
                            phase = ${u(P.BACK_START)};
                        } else {
                            p = rayOrigin + rayDir * t;
                            q = p;
                            dq = ${displaceActive ? "2u" : "0u"};
                            // With marchFade on, detail fades by the pixel footprint
                            // here too, not only where the surface is shaded.
                            setPw = surfaceKnobs.y != 0.0;
                            pwNext = gsl_pwScale * pixelScale * mix(max(t, 1.0), 1.0, camOrtho);
                            need = true;
                            phase = ${u(P.FRONT_SAMPLE)};
                        }
                    }
                    case ${u(P.FRONT_SAMPLE)}: {
                        sd = rd;
                        let pixelWorld = pixelScale * mix(max(t, 1.0), 1.0, camOrtho);
                        let hitEps = max(baseHitEps, pixelWorld * 0.5);
                        if (abs(sd.distance) < hitEps) {
                            hitPos = p;
                            hitSd = sd;
                            phase = ${u(P.BACK_START)};
                        } else {
                            let crossed = sd.shapeIndex == prevSd.shapeIndex
                                && (sd.distance < 0.0) != (prevSd.distance < 0.0)
                                && t > prev_t
                                && abs(prevSd.distance) + abs(sd.distance) <= jumpSlack * prevGradMag * (t - prev_t);
                            if (crossed) {
                                t = (prev_t + t) * 0.5;
                                fi = fi + 1u;
                                phase = ${u(P.FRONT_NEXT)};
                            } else {
                                ge = max(max(baseGradEps, pixelWorld * 0.025), length(p) * 4e-7);
                                g = vec3<f32>(0.0);
                                k = 0u;
                                q = p + kTaps[0] * ge;
                                dq = ${displaceActive ? "3u" : "0u"};
                                need = true;
                                phase = ${u(P.FRONT_TAP)};
                            }
                        }
                    }
                    case ${u(P.FRONT_TAP)}: {
                        g = g + kTaps[k] * rd.distance;
                        k = k + 1u;
                        if (k < 4u) {
                            q = p + kTaps[k] * ge;
                            dq = ${displaceActive ? "3u" : "0u"};
                            need = true;
                        } else {
                            let gradMag = max(length(g) / (4.0 * ge), 1.0);
                            prev_t = t;
                            prevSd = sd;
                            prevGradMag = gradMag;
                            t = t + abs(sd.distance) / gradMag * fudge;
                            fi = fi + 1u;
                            phase = ${u(P.FRONT_NEXT)};
                        }
                    }
                    case ${u(P.BACK_START)}: {
                        // Backface march: find where the ray exits a shape.
                        let frontPixelWorld = pixelScale * mix(max(t, 1.0), 1.0, camOrtho);
                        backT = t + max(baseStepEps, frontPixelWorld * 0.5);
                        backPrev_t = backT;
                        phase = ${u(P.BACK_NEXT)};
                    }
                    case ${u(P.BACK_NEXT)}: {
                        if (bi >= 1024u || bi >= maxMarchSteps || backT > tExit) {
                            phase = ${u(P.HITS)};
                        } else {
                            bp = rayOrigin + rayDir * backT;
                            q = bp;
                            dq = ${displaceActive ? "2u" : "0u"};
                            need = true;
                            phase = ${u(P.BACK_SAMPLE)};
                        }
                    }
                    case ${u(P.BACK_SAMPLE)}: {
                        let bsd = rd;
                        let backPixelWorld = pixelScale * mix(max(backT, 1.0), 1.0, camOrtho);
                        let backHitEps = max(baseHitEps, backPixelWorld * 0.5);
                        if (abs(bsd.distance) < backHitEps) {
                            backHitPos = bp;
                            backHitSd = bsd;
                            phase = ${u(P.HITS)};
                        } else {
                            if (bsd.distance > 0.0) {
                                backT = (backPrev_t + backT) * 0.5;
                            } else {
                                backPrev_t = backT;
                                backT += max(abs(bsd.distance) * fudge, max(baseStepEps, backPixelWorld * 0.5));
                            }
                            bi = bi + 1u;
                            phase = ${u(P.BACK_NEXT)};
                        }
                    }
                    case ${u(P.HITS)}: {
                        ${parts ? "gsl_vanishView.w = 0.0;" : ""}
                        // Axis lines, as the stock frame draws them.
                        let ro = vec3(rayOrigin.x, rayOrigin.y, rayOrigin.z);
                        let rd3 = vec3(rayDir.x, rayDir.y, rayDir.z);
                        for (var ax = 0; ax < 3; ax = ax + 1) {
                            let ro2 = vec2(ro[(ax + 1) % 3], ro[(ax + 2) % 3]);
                            let rd2 = vec2(rd3[(ax + 1) % 3], rd3[(ax + 2) % 3]);
                            let denom = dot(rd2, rd2);
                            if (denom > 1e-8) {
                                let tc = -dot(ro2, rd2) / denom;
                                if (tc > 0.0) {
                                    let worldDist = length(ro2 + tc * rd2);
                                    let screenDist = worldDist / (pixelScale * mix(tc, 1.0, camOrtho));
                                    if (screenDist < 1.0 && tc < axisHitT) {
                                        axisHitT = tc;
                                        axisHitIdx = u32(ax) + 1u;
                                    }
                                }
                            }
                        }
                        let shapeHit = hitSd.shapeIndex > 0u && gsl_isShapeVisible(hitSd.shapeIndex);
                        let backHit = backHitSd.shapeIndex > 0u && gsl_isShapeVisible(backHitSd.shapeIndex);
                        let axisHit = axisHitIdx > 0u;
                        let shapeInFront = shapeHit && (!axisHit || t <= axisHitT);
                        let backInFront = backHit && !shapeHit && (!axisHit || backT <= axisHitT);
                        if (!shapeHit && !backHit && !axisHit) { discard; }
                        if (shapeInFront) {
                            gsl_pw = ${texturePw("gsl_pwScale * pixelScale * mix(max(t, 1.0), 1.0, camOrtho)")};${setHitState}
                            let normalEps = max(baseGradEps, pixelScale * mix(max(t, 1.0), 1.0, camOrtho) * 0.05);
                            ${startNormal("hitPos", "hitSd.shapeIndex", "normalEps", P.FRONT_NORMAL)}
                        } else if (backInFront) {
                            gsl_pw = ${texturePw("gsl_pwScale * pixelScale * mix(max(backT, 1.0), 1.0, camOrtho)")};${setHitState}
                            let normalEps = max(baseGradEps, pixelScale * mix(max(backT, 1.0), 1.0, camOrtho) * 0.05);
                            ${startNormal("backHitPos", "backHitSd.shapeIndex", "normalEps", P.BACK_NORMAL)}
                        } else if (axisHit) {
                            var axisColor = vec3<f32>(0.259, 0.020, 0.024); // X red
                            if (axisHitIdx == 2u) { axisColor = vec3(0.008, 0.220, 0.024); } // Y green
                            if (axisHitIdx == 3u) { axisColor = vec3(0.020, 0.176, 0.490); } // Z blue
                            let axisPos = rayOrigin + rayDir * axisHitT;
                            let aLinDepth = dot(axisPos - rayOrigin, camFwd) / nearFar.y;
                            return vec4<f32>(axisColor, clamp(aLinDepth, 0.001, 0.999));
                        } else {
                            return vec4<f32>(0.0, 0.0, 0.0, 0.0);
                        }
                    }
                    case ${u(P.NORMAL_TAP)}: {
                        // gsl_calcNormal's taps: n.x = d(p + e x) - d(p - e x), and so on.
                        let d = ${nearValue};
                        nSum[k / 2u] = nSum[k / 2u] + select(d, -d, (k & 1u) == 1u);
                        k = k + 1u;
                        if (k < 6u) {
                            var o = vec3<f32>(0.0);
                            o[k / 2u] = select(nEps, -nEps, (k & 1u) == 1u);
                            q = nBase + o;
                            dq = ${dqNear};
                            need = true;
                        } else {
                            normalOut = normalize(nSum);
                            phase = nReady;
                        }
                    }
                    case ${u(P.FRONT_NORMAL)}: {
                        let rawNormal = normalOut;
                        facingAway = dot(rayDir, rawNormal) > 0.0;
                        localNormal = select(rawNormal, -rawNormal, facingAway);
                        ${colorInto("gsl_cf", "hitPos", "hitSd")}${fieldColorWGSL}
                        hitMat = ${materialAt("hitPos", "hitSd")};
                        ao = 0.0;
                        aoScale = 2.0;
                        aoStep = 0;
                        aoBase = hitPos;
                        aoFlip = facingAway;
                        aoReady = ${u(P.FRONT_SHADE)};
                        phase = ${u(P.AO_NEXT)};
                    }
                    case ${u(P.AO_NEXT)}: {
                        if (aoStep < aoTaps) {
                            aoH = 0.01 + 0.12 * f32(aoStep) / 4.0;
                            q = aoBase + localNormal * aoH;
                            dq = ${dqNear};
                            need = true;
                            phase = ${u(P.AO_TAP)};
                        } else {
                            phase = aoReady;
                        }
                    }
                    case ${u(P.AO_TAP)}: {
                        let aoSd = ${nearValue};
                        let d = max(0.0, select(aoSd, -aoSd, aoFlip));
                        ao = ao + (aoH - d) * aoScale;
                        aoScale = aoScale * 0.95;
                        aoStep = aoStep + 1;
                        phase = ${u(P.AO_NEXT)};
                    }
                    case ${u(P.FRONT_SHADE)}: {
                        aoFactor = clamp(1.0 - 3.0 * ao, 0.0, 1.0);
                        viewDirWorld = normalize(camPosZUp - hitPos);
                        ${glassStart}
                    }
                    case ${u(P.BACK_NORMAL)}: {
                        localNormal = -normalOut;
                        ${colorInto("gsl_cf", "backHitPos", "backHitSd")}
                        hitMat = ${materialAt("backHitPos", "backHitSd")};
                        ao = 0.0;
                        aoScale = 2.0;
                        aoStep = 0;
                        aoBase = backHitPos;
                        aoFlip = true;
                        aoReady = ${u(P.BACK_SHADE)};
                        phase = ${u(P.AO_NEXT)};
                    }
                    case ${u(P.BACK_SHADE)}: {
                        aoFactor = clamp(1.0 - 3.0 * ao, 0.0, 1.0);
                        viewDirWorld = normalize(camPosZUp - backHitPos);
                        litColor = gsl_shadeSurface(backHitPos, localNormal, viewDirWorld, hitColor, hitMat, aoFactor,
                                                    renderKnobs.z, zUpToView, skyCol, groundCol, shadingKnobs);
                        let sLinDepth = dot(backHitPos - rayOrigin, camFwd) / nearFar.y;
                        let belowPlane = fieldActive > 0.5 && dot(fieldNormal, backHitPos) < fieldHeight;
                        return vec4<f32>(litColor, f32(backHitSd.shapeIndex) + select(0.0, 0.5, belowPlane) + clamp(sLinDepth, 0.0, 0.498));
                    }${glassPhases}
                    default: {
                        return vec4<f32>(0.0, 0.0, 0.0, 0.0);
                    }
                }
                if (need) {
                    // The frame's one call to the field.
                    r = sdShape(q, time);
                    if (setPw) { gsl_pw = pwNext; setPw = false; }
                    rd = r;${displaceActive ? `
                    if (dq == 2u) { nearKept = gsl_dispScale != 0.0 && abs(r.distance) < ${nearMargin}; }
                    if (dq == 1u || (dq >= 2u && nearKept)) { rd = gsl_displaceSample(q, r, time${extraArgsWGSL}); }` : ""}
                }
            }

            return vec4<f32>(0.0, 0.0, 0.0, 0.0);`;
}

//go:build cgo

package eval_test

import "testing"

// nestedDerivativeDoc holds functions that take a .dp of a parameter, and the
// same fields written out at the top level, where no function is involved.
const nestedDerivativeDoc = `
unit(v) { return v / length(v.dp); }
rate(v) { return v.dtime * v; }
foot(d, v) { return remap(v, p - d * d.dp); }
steepness(v) { u = unit(v); return length(u.dp); }
bend(v) { return length(v.dp).dp; }
moved(v) { return remap(v * v, [p.y, p.x * 2, p.z + 1]).dp; }
unitFoot(d, v) { return unit(foot(d, v)); }
both(a, b) { return unit(a + b), unit(a - b); }

ell = p.x * p.x / 9 + p.y * p.y / 4 + p.z * p.z / 4 - 1;
tilt = 0.6 * p.x + 0.8 * p.z;
wave = sin(p.x + 2 * time) + p.y;
skew = sin(p.x) + p.y * p.z * 0.3;

unitEll = ell / length(ell.dp);
unitTwice = unitEll / length(unitEll.dp);
unitSkew = skew / length(skew.dp);
atFoot = remap(ell, p - unitSkew * unitSkew.dp);
turned = remap(ell * ell, [p.y, p.x * 2, p.z + 1]);
sum = ell + tilt;
difference = ell - tilt;
plus, minus = both(ell, tilt);
`

// TestNestedDerivative: a derivative of a call to a function that itself takes
// a derivative is the derivative of what the call computes. The function's
// v.dp used to be read as zero, with no error, or the call failed to compile.
func TestNestedDerivative(t *testing.T) {
	for _, tc := range []struct{ name, got, want string }{
		{"call", "unit(ell).dp", "unitEll.dp"},
		{"library call", "normalizeField(ell).dp", "unitEll.dp"},
		{"call of a call", "unit(unit(ell)).dp", "unitTwice.dp"},
		{"under a remap", "remap(unit(ell), p * 1.5).dp", "remap(unitEll, p * 1.5).dp"},
		{"two returns, first", "plus.dp", "(sum / length(sum.dp)).dp"},
		{"two returns, second", "minus.dp", "(difference / length(difference.dp)).dp"},
		{"time inside, space outside", "rate(wave).dp", "(wave.dtime * wave).dp"},
		{"space inside, time outside", "unit(wave).dtime", "(wave / length(wave.dp)).dtime"},
		{"foot", "unit(foot(unitSkew, ell)).dp", "(atFoot / length(atFoot.dp)).dp"},
		// The derivative is taken inside a function, of its own parameter.
		{"call in a body", "steepness(ell)", "length(unitEll.dp)"},
		{"second derivative in a body", "bend(ell)", "length(ell.dp).dp"},
		{"parameter under a remap in a body", "moved(ell)", "turned.dp"},
		{"foot in a body", "unitFoot(unitSkew, ell)", "atFoot / length(atFoot.dp)"},
		{"foot in a body, differentiated", "unitFoot(unitSkew, ell).dp", "(atFoot / length(atFoot.dp)).dp"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			doc := nestedDerivativeDoc + "got = " + tc.got + ";\nwant = " + tc.want +
				";\nerror = length(got - want);\nsize = length(want);\nreturn ell;\n"
			for _, point := range [][3]float64{{3, 1, 0.5}, {-1.2, 0.7, 1.9}, {0.4, -2.1, 0.8}} {
				v := evalScalars(t, doc, []string{"error", "size"}, point)
				assertNear(t, "error", v[0], 0)
				if v[1] < 1e-3 {
					t.Errorf("at %v the value compared is zero, which proves nothing", point)
				}
			}
		})
	}
}

// TestNestedDerivativeOfBlends: the .dp of the library's blends that normalize
// their result is the gradient of their value, taken here by differences.
func TestNestedDerivativeOfBlends(t *testing.T) {
	for _, call := range []string{
		"edgeDistance(ball, tilt, 2)",
		"intersectRoundExact(ball, tilt, 0.5)",
		"intersectChamferNormalized(ball, tilt, 0.3)",
	} {
		t.Run(call, func(t *testing.T) {
			doc := "ball = length(p) - 2;\ntilt = 0.6 * p.x + 0.8 * p.z;\nf = " + call + ";\ng = f.dp;\nreturn ball;\n"
			const h = 0.01
			at := [3]float64{3, 1, 0.5}
			g := evalScalars(t, doc, []string{"g.x", "g.y", "g.z"}, at)
			for k := range at {
				hi, lo := at, at
				hi[k] += h
				lo[k] -= h
				slope := (evalScalars(t, doc, []string{"f"}, hi)[0] - evalScalars(t, doc, []string{"f"}, lo)[0]) / (2 * h)
				if d := g[k] - slope; d > 2e-3 || d < -2e-3 {
					t.Errorf("component %d: .dp = %v, differences = %v", k, g[k], slope)
				}
			}
		})
	}
}

//go:build cgo

package eval

import (
	"fmt"
	"math"
	"testing"
)

// shaft.fillet(radial, axial): an elliptic fillet at the shoulder of shaft_blends_test.go (a diameter of 20 from 0 to
// 20, then 40 from 20 to 40, its corner at (10, 20) in the half-section). The fillet stands `radial` off the small
// diameter and runs `axial` along it, so its arc is the quarter ellipse about (10 + radial, 20 - axial). The two
// fields are exact and orthogonal there, so outside the field is the distance to that ellipse.

const (
	ellipticRadial = 1.0
	ellipticAxial  = 3.5
)

// shoulderEllipse is the fillet's arc from the small diameter's side round to the large one's face, in chords short
// enough that the polygon stands within 1e-7 of the ellipse.
func shoulderEllipse(radial, axial float64) [][2]float64 {
	cx, cz := blendSmallR+radial, blendJointZ-axial
	const n = 4000
	out := make([][2]float64, 0, n+1)
	for i := 0; i <= n; i++ {
		phi := math.Pi - (math.Pi/2)*float64(i)/n
		out = append(out, [2]float64{cx + radial*math.Cos(phi), cz + axial*math.Sin(phi)})
	}
	return out
}

var ellipticEntry = fmt.Sprintf("shaft.fillet(%v, %v)", ellipticRadial, ellipticAxial)

// A step up: the small diameter first. Outside, the field is the distance to the ellipse.
func TestShaftEllipticFillet_StepUpIsTheEllipse(t *testing.T) {
	checkBlendIsExact(t, "elliptic step up", ellipticEntry, shoulderEllipse(ellipticRadial, ellipticAxial))
}

// checkMirroredShoulder compares doc, a shoulder mirrored about z = 20 (the large diameter from 0 to 20, the small
// one from 20 to 40), with the step-up reference read at the mirrored point.
func checkMirroredShoulder(t *testing.T, label, doc string) {
	t.Helper()
	ref := meridianReference(shoulderMeridian(shoulderEllipse(ellipticRadial, ellipticAxial)))
	pts := aroundCorner(7, 16, 16, 26, 0.0625)
	got := evalStdShaft(t, doc, pts)
	outside, miss, wrongSign, worst := 0, 0, 0, 0.0
	for i, q := range pts {
		want := ref([3]float64{q[0], q[1], 2*blendJointZ - q[2]})
		if math.Abs(want) > 1e-3 && (got[i] < 0) != (want < 0) {
			if wrongSign++; wrongSign <= 3 {
				t.Errorf("%s at %v: field %v, distance %v: wrong side", label, q, got[i], want)
			}
		}
		if want <= 0 {
			continue
		}
		outside++
		d := math.Abs(got[i] - want)
		worst = math.Max(worst, d)
		if d > 1e-4 {
			if miss++; miss <= 3 {
				t.Errorf("%s at %v: field %v, distance %v", label, q, got[i], want)
			}
		}
	}
	t.Logf("%s: %d points outside, worst miss %.2g mm; %d on the wrong side", label, outside, worst, wrongSign)
}

// A step down: the large diameter first. The fold orients the fillet by the segments' reaches, so the same entry
// still stands `radial` off the small diameter and runs `axial` along it.
func TestShaftEllipticFillet_StepDownIsTheEllipse(t *testing.T) {
	doc := fmt.Sprintf(`@scene(100)
solid = shaft.body([shaft.diameter(40.0, 0.0, 20.0), %s, shaft.diameter(20.0, 20.0, 40.0)]);
return solid;
`, ellipticEntry)
	checkMirroredShoulder(t, "elliptic step down", doc)
}

// The envelope's fold blends its joints the same way.
func TestShaftEllipticFillet_EnvelopeIsTheEllipse(t *testing.T) {
	doc := fmt.Sprintf(`@scene(100)
solid = shaft.envelope([shaft.diameter(40.0, 0.0, 20.0), %s, shaft.diameter(20.0, 20.0, 40.0)]);
return solid;
`, ellipticEntry)
	checkMirroredShoulder(t, "elliptic envelope step down", doc)
}

// Equal reaches are shaft.fillet(radius): the same field everywhere around the corner, inside too.
func TestShaftEllipticFillet_EqualReachesAreRound(t *testing.T) {
	pts := aroundCorner(7, 16, 14, 24, 0.125)
	elliptic := evalStdShaft(t, shoulderDoc(fmt.Sprintf("shaft.fillet(%v, %v)", blendSize, blendSize)), pts)
	round := evalStdShaft(t, shoulderDoc(fmt.Sprintf("shaft.fillet(%v)", blendSize)), pts)
	for i, q := range pts {
		if !(math.Abs(elliptic[i]-round[i]) <= shaftTolerance*math.Max(1, math.Abs(round[i]))) {
			t.Errorf("at %v: shaft.fillet(%v, %v) gives %v, shaft.fillet(%v) %v", q, blendSize, blendSize, elliptic[i], blendSize, round[i])
		}
	}
}

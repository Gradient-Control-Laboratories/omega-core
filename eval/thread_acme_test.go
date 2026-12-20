//go:build cgo

package eval

import (
	"context"
	"math"
	"math/rand"
	"strconv"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
)

// acmeSamples evaluates expr of doc at points.
func acmeSamples(t *testing.T, doc, expr string, points [][3]float64) []float64 {
	t.Helper()
	e := New(source.NewLocalManager("testpkg", "../stdlib"), nil)
	groups, err := e.EvalGsl(context.Background(), nil, doc, "", []string{expr}, points)
	if err != nil {
		t.Fatalf("eval %q: %v", expr, err)
	}
	out := make([]float64, len(points))
	for i := range points {
		out[i] = float64(groups[0].Samples[0][i].Value)
	}
	return out
}

// TestAcme_Sizes checks the sizes and diameters against ASME B1.5's own, in inches, as
// Machinery's Handbook prints Tables 2b and 2c: the threads per inch, the nut's least
// minor diameter, the screw's greatest, and the pitch diameter.
func TestAcme_Sizes(t *testing.T) {
	for _, row := range [][5]float64{
		{0.25, 16, 0.1875, 0.1775, 0.2188}, {0.375, 12, 0.2917, 0.2817, 0.3333}, {0.5, 10, 0.4, 0.38, 0.45},
		{0.75, 6, 0.5833, 0.5633, 0.6667}, {1, 5, 0.8, 0.78, 0.9}, {1.5, 4, 1.25, 1.23, 1.375}, {2.5, 3, 2.1667, 2.1467, 2.3333},
		{5, 2, 4.5, 4.48, 4.75}, {0.8, 0, 0, 0, 0},
	} {
		doc := "d = " + strconv.FormatFloat(row[0], 'f', 4, 64) + ";\nP = thread.acmePitch(d);\ndims = [P / 25.4, thread.acmeMinorDia(d * 25.4, P) / 25.4, " +
			"thread.acmeRootDia(d * 25.4, P) / 25.4];\npd = thread.acmePitchDia(d * 25.4, P) / 25.4;\nreturn p.x;\n"
		if got := acmeSamples(t, doc, "dims.x", [][3]float64{{}})[0]; row[1] == 0 {
			if got != 0 {
				t.Errorf("a diameter with no Acme thread has pitch %g in", got)
			}
			continue
		} else if math.Abs(got-1/row[1]) > 1e-6 {
			t.Errorf("%g in has pitch %g in, want 1/%g", row[0], got, row[1])
		}
		for expr, want := range map[string]float64{"dims.y": row[2], "dims.z": row[3], "pd": row[4]} {
			if got := acmeSamples(t, doc, expr, [][3]float64{{}})[0]; math.Abs(got-want) > 1e-4 {
				t.Errorf("%g in: %s is %.4f, want %.4f", row[0], expr, got, want)
			}
		}
	}
}

// TestAcme_Profile walks the form of a 1 inch, 5 per inch thread: its flats, its flanks,
// and the clearance its nut leaves at both crests.
func TestAcme_Profile(t *testing.T) {
	const P, R, c = 5.08, 12.7, 0.254
	const doc = "screw = thread.acmeMale(25.4, 5.08);\nnut = thread.acmeFemale(25.4, 5.08);\nreturn screw;\n"
	crestHalf := 0.3707 * P / 2
	zero := map[string][][3]float64{
		"screw": {
			{R, 0, 0}, {R, 0, crestHalf * 0.98}, {-R, 0, P / 2}, // the crest, and half a turn on
			{R - P/4, 0, P / 4},          // the flank at the pitch diameter
			{R - P/2 - c, 0, P / 2},      // the root, cut past the nut's crest
			{R - P/2 - c, 0, P/2 - 0.85}, // and flat there
		},
		"nut": {{R + c, 0, 0}, {R - P/4, 0, P / 4}, {R - P/2, 0, P / 2}, {R - P/2, 0, P/2 + crestHalf*0.95}},
	}
	for expr, points := range zero {
		for i, v := range acmeSamples(t, doc, expr, points) {
			if math.Abs(v) > 2e-3 {
				t.Errorf("%s at %v is %.4f, want 0", expr, points[i], v)
			}
		}
	}

	// The screw is inside the nut's void all the way round, touching on the flanks alone.
	var points [][3]float64
	for i := range 40 {
		for j := range 40 {
			a, r := float64(j)*0.37, R-P/2-1+float64(i)*(P/2+2)/39
			points = append(points, [3]float64{r * math.Cos(a), r * math.Sin(a), float64(i+j) * 0.173})
		}
	}
	screw, nut := acmeSamples(t, doc, "screw", points), acmeSamples(t, doc, "nut", points)
	for i := range points {
		if screw[i] < -1e-3 && nut[i] > 1e-3 {
			t.Errorf("at %v the screw is %.4f and the nut's void %.4f: they overlap", points[i], screw[i], nut[i])
		}
	}
}

// TestAcme_IsADistance: no two points differ by more than the distance between them, and
// the field is the distance where that is plain.
func TestAcme_IsADistance(t *testing.T) {
	const doc = "screw = thread.acmeMale(25.4, 5.08);\nnut = thread.acmeFemale(25.4, 5.08);\nsmall = thread.acmeMale(6.35, 1.5875);\nreturn screw;\n"
	rng := rand.New(rand.NewSource(3))
	for expr, span := range map[string][2]float64{"screw": {7, 15}, "nut": {7, 15}, "small": {1.2, 4.5}} {
		const step = 0.02
		var points [][3]float64
		for range 6000 {
			r, a := span[0]+(span[1]-span[0])*rng.Float64(), rng.Float64()*2*math.Pi
			at := [3]float64{r * math.Cos(a), r * math.Sin(a), rng.Float64() * 12}
			v := [3]float64{rng.NormFloat64(), rng.NormFloat64(), rng.NormFloat64()}
			n := math.Sqrt(v[0]*v[0] + v[1]*v[1] + v[2]*v[2])
			points = append(points, at, [3]float64{at[0] + v[0]/n*step, at[1] + v[1]/n*step, at[2] + v[2]/n*step})
		}
		values := acmeSamples(t, doc, expr, points)
		worst := 0.0
		for i := 0; i < len(values); i += 2 {
			worst = max(worst, math.Abs(values[i+1]-values[i])/step)
		}
		if worst > 1.001 || worst < 0.99 {
			t.Errorf("%s runs %.4f times as fast as a distance", expr, worst)
		}
	}
	if v := acmeSamples(t, doc, "screw", [][3]float64{{13.7, 0, 0}})[0]; math.Abs(v-1) > 5e-3 {
		t.Errorf("1 mm off the crest reads %.4f", v)
	}
}

// TestAcme_Segment holds shaft.acme to the thread it is cut from, its ends to what they
// are named, and its envelope to its major diameter.
func TestAcme_Segment(t *testing.T) {
	const doc = `
screw = shaft.body([shaft.acme(25.4, 5.08, 0, 60, shaft.chamferEnd(3), shaft.threadRunout(5)), shaft.diameter(25.4, 60, 90)]);
plain = shaft.body([shaft.acme(25.4, 5.08, 0, 60)]);
envelope = shaft.envelope([shaft.acme(25.4, 5.08, 0, 60)]);
apart = abs(plain - max(thread.acmeMale(25.4, 5.08), -p.z, p.z - 60));
return screw;
`
	for _, tt := range []struct {
		expr string
		at   [3]float64
		want float64
	}{
		{"apart", [3]float64{12, 1, 30}, 0}, {"apart", [3]float64{10.5, 2, 31.3}, 0},
		{"plain", [3]float64{12.7, 0, 30.48}, 0}, {"envelope", [3]float64{12.7, 0, 33}, 0},
		{"screw", [3]float64{9.7, 0, 0}, 0},                          // the chamfer's small end
		{"screw", [3]float64{12.7, 0, 60.96 + 5.08}, 0},              // past the runout, the plain shank
		{"screw", [3]float64{12.7 - 1.4, 0, 60.96 + 2.54 - 1.5}, -1}, // in the runout, a groove no deeper than its line
	} {
		got := acmeSamples(t, doc, tt.expr, [][3]float64{tt.at})[0]
		if tt.want == 0 && math.Abs(got) > 3e-3 || tt.want < 0 && got >= 0 {
			t.Errorf("%s at %v is %.4f, want %g", tt.expr, tt.at, got, tt.want)
		}
	}
}

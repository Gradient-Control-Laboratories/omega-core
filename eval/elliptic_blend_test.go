//go:build cgo

package eval

import (
	"fmt"
	"math"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
)

// intersectElliptic, unionElliptic and differenceElliptic, checked on two perpendicular half-planes, where the
// filleted corner's exact distance is known: a quadrant with its corner cut by a quarter ellipse. The expectations
// come from brute force on that ellipse, not from the library's own quadricDistance.

// exactEllipticCorner is the signed distance to the quadrant x, y <= 0 whose corner is cut by the quarter ellipse
// about (-w1, -w2) with semi-axes w1 along x and w2 along y: the fillet meets the face x = 0 at w2 from the edge and
// the face y = 0 at w1 from it, so it is intersectElliptic(x, y, w2, w1).
func exactEllipticCorner(w1, w2, x, y float64) float64 {
	d := math.Min(math.Hypot(x, math.Max(y+w2, 0)), math.Hypot(y, math.Max(x+w1, 0)))
	const n = 4000
	px, py := 0.0, -w2 // the arc starts on the face x = 0
	for k := 1; k <= n; k++ {
		t := 0.5 * math.Pi * float64(k) / n
		cx, cy := -w1*(1-math.Cos(t)), -w2*(1-math.Sin(t))
		vx, vy := cx-px, cy-py
		s := math.Max(0, math.Min(1, ((x-px)*vx+(y-py)*vy)/(vx*vx+vy*vy)))
		d = math.Min(d, math.Hypot(x-px-s*vx, y-py-s*vy))
		px, py = cx, cy
	}
	in := x <= 0 && y <= 0
	if x > -w1 && y > -w2 {
		u, v := (x+w1)/w1, (y+w2)/w2
		in = in && u*u+v*v <= 1
	}
	if in {
		return -d
	}
	return d
}

// ellipticGrid is a grid over z = 0 around the corner, offset off the axes.
func ellipticGrid(w1, w2 float64) [][3]float64 {
	big := math.Max(w1, w2)
	var pts [][3]float64
	const n = 60
	for i := 0; i <= n; i++ {
		for j := 0; j <= n; j++ {
			pts = append(pts, [3]float64{-2.5*big + 3.5*big*float64(i)/n + 0.0137, -2.5*big + 3.5*big*float64(j)/n + 0.0291, 0})
		}
	}
	return pts
}

// Everywhere, inside and out, the field is the exact distance to the filleted corner, and the union's to its
// complement's mirror; the brute-force reference is good to about 1e-7.
func TestEllipticIsExact(t *testing.T) {
	for _, w := range [][2]float64{{3, 4.5}, {3, 10.5}, {10.5, 3}, {1, 3.5}} {
		w1, w2 := w[0], w[1]
		pts := ellipticGrid(w1, w2)
		for _, c := range []struct {
			expr string
			sign float64
		}{
			{fmt.Sprintf("intersectElliptic(p.x, p.y, %g, %g)", w2, w1), 1},
			{fmt.Sprintf("unionElliptic(-p.x, -p.y, %g, %g)", w2, w1), -1},
		} {
			got := evalChamferField(t, "@scene(60)\nf = "+c.expr+";\nreturn f;\n", "f", pts)
			worst := 0.0
			for i, q := range pts {
				d := c.sign * exactEllipticCorner(w1, w2, q[0], q[1])
				e := math.Abs(got[i] - d)
				worst = math.Max(worst, e)
				if !(e <= 2e-5*math.Max(1, math.Abs(d))) { // a NaN fails too
					t.Errorf("%s at (%.3f, %.3f): %.7f, want %.7f", c.expr, q[0], q[1], got[i], d)
				}
			}
			t.Logf("%s: worst error %.2e", c.expr, worst)
		}
	}
}

// Unit gradient everywhere off the surface's medial axis: a sample's gradient is within 1e-3 of length 1.
func TestEllipticUnitGradient(t *testing.T) {
	const w1, w2 = 3.0, 10.5
	pts := ellipticGrid(w1, w2)
	e := New(&source.MockManager{}, nil)
	groups, err := e.EvalGsl(t.Context(), nil, fmt.Sprintf("@scene(60)\nf = unionElliptic(p.x, p.y, %g, %g);\nreturn f;\n", w2, w1), "", []string{"f"}, pts)
	if err != nil {
		t.Fatal(err)
	}
	bad := 0
	for i, s := range groups[0].Samples[0] {
		g := math.Hypot(float64(s.Dx), float64(s.Dy))
		if !(math.Abs(g-1) <= 1e-3) {
			if bad++; bad <= 3 {
				t.Errorf("at %v: |grad f| = %v", pts[i], g)
			}
		}
	}
	if bad > len(pts)/200 { // a sample straddling the medial axis may read a mixed gradient
		t.Errorf("%d of %d samples off unit gradient", bad, len(pts))
	}
}

// Equal reaches are the round operators' fillet: the same field, not only the same surface.
func TestEllipticEqualReachesAreRound(t *testing.T) {
	const r = 3
	pts := ellipticGrid(r, r)
	for _, pair := range [][2]string{
		{"intersectElliptic(p.x, p.y, 3, 3)", "intersectRound(p.x, p.y, 3)"},
		{"unionElliptic(p.x, p.y, 3, 3)", "unionRound(p.x, p.y, 3)"},
		{"differenceElliptic(p.x, p.y, 3, 3)", "differenceRound(p.x, p.y, 3)"},
	} {
		elliptic := evalChamferField(t, "@scene(60)\nf = "+pair[0]+";\nreturn f;\n", "f", pts)
		round := evalChamferField(t, "@scene(60)\nf = "+pair[1]+";\nreturn f;\n", "f", pts)
		for i, q := range pts {
			if !(math.Abs(elliptic[i]-round[i]) <= 2e-5*math.Max(1, math.Abs(round[i]))) {
				t.Errorf("%s at (%.3f, %.3f): %.7f, %s gives %.7f", pair[0], q[0], q[1], elliptic[i], pair[1], round[i])
			}
		}
	}
}

// The union and difference fillets sit where the reaches say, each reach measured along its own face from the edge:
// unionElliptic(x, y, ra, rb) is the material x <= 0 or y <= 0 with the ellipse about (rb, ra) filling the corner,
// meeting the first face x = 0 at y = ra and the second y = 0 at x = rb. differenceElliptic(x, y, rt, rc) keeps
// x <= 0 and y >= 0 with the ellipse about (-rc, rt) cut from the corner, meeting the target's face x = 0 at y = rt
// and the cut y = 0 at x = -rc.
func TestEllipticUnionAndDifferencePlacement(t *testing.T) {
	const r1, r2 = 2.0, 7.0
	mid := math.Sqrt2 / 2
	cases := []struct {
		expr string
		at   [3]float64
	}{
		{"unionElliptic(p.x, p.y, 2, 7)", [3]float64{0, r1, 0}},
		{"unionElliptic(p.x, p.y, 2, 7)", [3]float64{r2, 0, 0}},
		{"unionElliptic(p.x, p.y, 2, 7)", [3]float64{r2 * (1 - mid), r1 * (1 - mid), 0}},
		{"differenceElliptic(p.x, p.y, 2, 7)", [3]float64{0, r1, 0}},
		{"differenceElliptic(p.x, p.y, 2, 7)", [3]float64{-r2, 0, 0}},
		{"differenceElliptic(p.x, p.y, 2, 7)", [3]float64{-r2 * (1 - mid), r1 * (1 - mid), 0}},
	}
	for _, c := range cases {
		got := evalChamferField(t, "@scene(60)\nf = "+c.expr+";\nreturn f;\n", "f", [][3]float64{c.at})[0]
		if !(math.Abs(got) <= 2e-5) {
			t.Errorf("%s at %v: %.7f, want 0 (on the fillet's tangency or arc)", c.expr, c.at, got)
		}
	}
}

// The interval bounds over cells across the surface contain every value the field takes at the cell centre.
func TestEllipticIntervalBoundsSound(t *testing.T) {
	const w1, w2, cell = 3.0, 10.5, 0.5
	doc := fmt.Sprintf("@scene(60)\nf = intersectElliptic(p.x, p.y, %g, %g);\nreturn f;\n", w2, w1)
	half, diagonal := cell/2, cell*math.Sqrt(3)
	var centres [][3]float64
	var boxes [][6]float32
	for x := -2 * w2; x <= w2; x += cell {
		for y := -2 * w2; y <= w2; y += cell {
			c := [3]float64{x + half, y + half, 0}
			if math.Abs(exactEllipticCorner(w1, w2, c[0], c[1])) > diagonal {
				continue
			}
			centres = append(centres, c)
			boxes = append(boxes, [6]float32{float32(c[0] - half), float32(c[1] - half), -float32(half),
				float32(c[0] + half), float32(c[1] + half), float32(half)})
		}
	}
	values := evalChamferField(t, doc, "f", centres)
	if err := startQuery(t.Context()); err != nil {
		t.Fatal(err)
	}
	e := New(&source.MockManager{}, nil)
	prog, err := e.prepareQuery(t.Context(), nil, doc, "", []string{"f"})
	if err != nil {
		endQuery()
		t.Fatal(err)
	}
	results, err := EvalInterval(prog, boxes)
	endQuery()
	if err != nil {
		t.Fatal(err)
	}
	for i, c := range centres {
		lo, hi := float64(results[0][i].Lower), float64(results[0][i].Upper)
		if !(values[i] >= lo-1e-4 && values[i] <= hi+1e-4) {
			t.Errorf("cell at (%.2f, %.2f): value %.5f outside its bounds [%g, %g]", c[0], c[1], values[i], lo, hi)
		}
	}
}

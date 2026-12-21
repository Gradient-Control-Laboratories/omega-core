//go:build cgo

package eval

import (
	"math"
	"testing"
)

// The elliptic combiners' .box, read from their sides as the round ones' are: an intersection is inside every
// side's box, a difference inside its target's, and a union inside its sides' union grown by the longer reach,
// since the fillet adds material only where a side is no farther than that reach.
func TestBoundingBoxElliptic(t *testing.T) {
	code := `
a = sphere([1, 2, 3], 0.5);
b = box([0, 0, 0], [1, 2, 3]);
return a;
`
	cases := []struct {
		expr string
		want [6]float64
	}{
		{"intersectElliptic(a, b, 0.2, 0.4)", [6]float64{0.5, 1.5, 2.5, 1, 2, 3}},
		{"differenceElliptic(b, a, 0.2, 0.4)", [6]float64{0, 0, 0, 1, 2, 3}},
		{"unionElliptic(a, b, 0.3, 0.1)", [6]float64{-0.3, -0.3, -0.3, 1.8, 2.8, 3.8}},
		{"unionElliptic(a, b, 0.1, 0.3)", [6]float64{-0.3, -0.3, -0.3, 1.8, 2.8, 3.8}},
	}
	e := newBoxEvaluator()
	exprs := make([]string, len(cases))
	for i, c := range cases {
		exprs[i] = c.expr
	}
	got := boxEval(t, e, code, exprs)
	for i, c := range cases {
		for k := 0; k < 6; k++ {
			if d := got[i][k] - c.want[k]; math.Abs(d) > 2e-5*math.Max(1, math.Abs(c.want[k])) {
				t.Errorf("%s.box = %v, want %v", c.expr, got[i], c.want)
				break
			}
		}
	}
}

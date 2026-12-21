package eval

import (
	"math"
	"testing"
)

// transform.affine(shape, m, inverse) has the box transform.affine(shape, m)
// has: the inverse only saves inverting m.
func TestBoundingBoxAffineWithInverse(t *testing.T) {
	code := `
b = box([0, 0, 0], [1, 2, 3]);
return b;
`
	cases := []struct {
		expr string
		want [6]float64
	}{
		{"transform.affine(b, matrix.translation([1, 2, 3]), matrix.translation([-1, -2, -3]))", [6]float64{1, 2, 3, 2, 4, 6}},
		{"transform.affine(b, matrix.scaling([2, 1, 3]), matrix.scaling([0.5, 1, 1 / 3]))", [6]float64{0, 0, 0, 2, 2, 9}},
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

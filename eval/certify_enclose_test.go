//go:build cgo

package eval

import (
	"context"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
)

// A certificate is about the numbers in the document, not their float32
// roundings (#312): the constants, the box, the slider limits, and what each
// operation drops. Each claim is `gap >= threshold`.
func TestCertifyBoundsAreExact(t *testing.T) {
	const slider = "@range(-2000,2000) u=0.0; "
	for _, tc := range []struct {
		name, code string
		x          [2]float64
		params     map[string][2]float64
		threshold  float64
		want       string
	}{
		// The offset is under half a float32 step of 1024.
		{"constant, slider", slider + "gap=1024.0+u-1024.00003;", [2]float64{0, 1}, map[string][2]float64{"u": {0, 1}}, 0, "disproven"},
		{"constant, space", "gap=1024.0+p.x-1024.00003;", [2]float64{0, 0.001}, nil, 0, "disproven"},
		// The search stops short of a sliver this thin, so the bound is what counts.
		{"box edge", "gap=p.x-1024.0;", [2]float64{1023.99997, 1025}, nil, 0, "indeterminate"},
		{"box edge, with a slider", slider + "gap=p.x+u-1024.0;", [2]float64{1023.99997, 1025}, map[string][2]float64{"u": {0, 1}}, 0, "indeterminate"},
		{"slider limit", slider + "gap=u-1024.0;", [2]float64{0, 1}, map[string][2]float64{"u": {1023.99997, 1025}}, 0, "disproven"},
		// Every number is a float32; the sum is not.
		{"dropped by a sum, slider", slider + "gap=1024.0+u-1024.0;", [2]float64{0, 1}, map[string][2]float64{"u": {-0.0000152587890625, 1}}, 0, "disproven"},
		{"dropped by a sum, space", "gap=1024.0+p.x-1024.0;", [2]float64{-0.0000152587890625, 0.001}, nil, 0, "disproven"},

		// Contact at a decimal is still contact.
		{"touching, slider", slider + "gap=u-0.1;", [2]float64{0, 1}, map[string][2]float64{"u": {0.1, 1}}, 0, "proven"},
		{"touching, space", "gap=p.x-0.1;", [2]float64{0.1, 1}, nil, 0, "proven"},
		{"touching a decimal threshold", "gap=p.x;", [2]float64{0.1, 1}, nil, 0.1, "proven"},
		// A modulus that is not a float32 still has a tight remainder.
		{"remainder, slider", slider + "gap=u%0.3;", [2]float64{0, 1}, map[string][2]float64{"u": {0.65, 0.85}}, 0.04, "proven"},
		{"remainder, space", "gap=p.x%0.3;", [2]float64{0.65, 0.85}, nil, 0.04, "proven"},
		{"remainder too small", "gap=p.x%0.3;", [2]float64{0.61, 0.85}, nil, 0.04, "disproven"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			e := New(&source.MockManager{}, nil)
			region := [6]float64{tc.x[0], 0, 0, tc.x[1], 1, 1}
			r, err := e.CertifyParams(context.Background(), nil, tc.code+" return gap;", "", "gap", region, tc.threshold, 0, tc.params)
			if err != nil {
				t.Fatal(err)
			}
			got := "indeterminate"
			if r.Proven {
				got = "proven"
			} else if r.Disproven {
				got = "disproven"
			}
			if got != tc.want || (tc.want != "proven" && r.RegionLower >= tc.threshold) {
				t.Errorf("%s %s in %d evaluations over [%g, %g]; want %s",
					got, r.Reason, r.Evals, r.RegionLower, r.RegionUpper, tc.want)
			}

		})
	}
}

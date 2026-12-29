//go:build cgo

package eval

import (
	"context"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
)

// A sliding face starts at 1024 and moves one unit. The fixed face is
// less than half a float32 step away (#312). Both endpoints belong to
// the query, even if subdivision cannot resolve such a small gap.
func TestCertifySliderOffsets(t *testing.T) {
	e := New(&source.MockManager{}, nil)
	e.SetCertifyBudget(128)
	region := [6]float64{0, 0, 0, 1, 1, 1}
	decimal := 1024.00003
	const delta = 1.0 / 32768 // 2^-15, exact in binary64
	for _, tc := range []struct {
		name, expr string
		slider     [2]float64
		lo, hi     float64
	}{
		{"decimal", "1024.0 + u - 1024.00003", [2]float64{0, 1}, 1024 - decimal, 1025 - decimal},
		{"dyadic", "1024.0 + u - 1024.000030517578125", [2]float64{0, 1}, -delta, 1 - delta},
		{"reverse", "1024.000030517578125 - (1024.0 + u)", [2]float64{0, 1}, delta - 1, delta},
		{"lower endpoint", "u - 1024.0", [2]float64{1024 - delta, 1025}, -delta, 1},
		{"upper endpoint", "1024.0 - u", [2]float64{1023, 1024 + delta}, -delta, 1},
		{"touching", "1024.0 + u - 1024.0", [2]float64{0, 1}, 0, 1},
		{"clear", "1024.0 + u - 1023.75", [2]float64{0, 1}, 0.25, 1.25},
		{"overlap", "1024.0 + u - 1025.25", [2]float64{0, 1}, -1.25, -0.25},
	} {
		t.Run(tc.name, func(t *testing.T) {
			params := map[string][2]float64{"u": tc.slider}
			code := "@range(0,1025) u=0.0; gap=" + tc.expr + "; return gap;"
			r, err := e.CertifyParams(context.Background(), nil, code, "", "gap", region, 0, 0, params)
			if err != nil {
				t.Fatal(err)
			}
			if !(r.RegionLower <= tc.lo && r.RegionUpper >= tc.hi) {
				t.Errorf("bounds [%g,%g] exclude an endpoint of [%g,%g]", r.RegionLower, r.RegionUpper, tc.lo, tc.hi)
			}
			if r.Proven != (tc.lo >= 0) || (tc.hi < 0 && !r.Disproven) {
				t.Errorf("unexpected verdict for [%g,%g]: %+v", tc.lo, tc.hi, r)
			}
		})
	}
}

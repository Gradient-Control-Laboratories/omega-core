//go:build cgo

package eval

import (
	"fmt"
	"math"
	"math/rand/v2"
	"testing"
)

// neckDistance is the exact rounded union of two balls of radius R at ±h on x, rounded by r, at
// a point inside the offset balls of radius R + r about them: r less the distance to the part of
// either offset sphere outside the other offset ball. In the meridian (x, ρ) a sphere's nearest
// point is its radial foot, or, where that lies inside the other ball, the circle where the two
// offset spheres meet, at x = 0, ρ = √((R + r)² - h²).
func neckDistance(h, bigR, r float64, x, rho float64) float64 {
	o := bigR + r
	rim := math.Sqrt(o*o - h*h)
	part := func(cx float64) float64 {
		dx, l := x-cx, math.Hypot(x-cx, rho)
		// The foot (cx + o·dx/l, o·ρ/l) lies outside the other ball where it is on this ball's side.
		if l > 0 && (cx+o*dx/l)*cx >= 0 {
			return math.Abs(l - o)
		}
		return math.Hypot(x, rho-rim)
	}
	return r - math.Min(part(-h), part(h))
}

// A thin neck of an exact rounded union is right across the plane where the two fields are
// equal. edgeVerdict once bounded |p - c| sin(φ/2) by 1.5 times the sharp intersection, which
// faces curving away from p exceed on a thin neck; sharp has its least value on that plane, so
// a band of the neck around it read as empty, whatever the steps. Eight steps here, as four do not
// converge to 1e-3 by the time the neck pinches off.
func TestUnionRoundExact_ThinNeck(t *testing.T) {
	const bigR, r = 20.0, 28.0
	rng := rand.New(rand.NewPCG(7, 8))
	for _, h := range []float64{30, 34.86, 37, 38.5} { // the neck pinches off at h = 38.99
		for _, form := range []struct {
			fields int
			src    string
		}{
			{2, "return unionRoundExactSteps(a, b, %[1]g, 8);"},
			{3, "c = length(p - [0, -200, 0]) - %[2]g;\nreturn unionRoundExactSteps(a, b, c, %[1]g, 8);"},
		} {
			src := fmt.Sprintf("a = length(p - [%g, 0, 0]) - %g;\nb = length(p - [%g, 0, 0]) - %g;\n", -h, bigR, h, bigR) +
				fmt.Sprintf(form.src, r, bigR) + "\n"
			const n = 400
			xs, ys, zs, want := make([]float32, n), make([]float32, n), make([]float32, n), make([]float64, n)
			o := bigR + r
			rim := math.Sqrt(o*o - h*h)
			for i := range n {
				x := (rng.Float64()*2 - 1) * 0.3 // across the plane of equal fields
				if i%4 == 0 {
					x = 0
				}
				rho := rng.Float64() * (rim - 1) // inside the offset balls
				th := rng.Float64() * 2 * math.Pi
				xs[i], ys[i], zs[i] = float32(x), float32(rho*math.Cos(th)), float32(rho*math.Sin(th))
				want[i] = neckDistance(h, bigR, r, float64(xs[i]), math.Hypot(float64(ys[i]), float64(zs[i])))
			}
			got := evalRound(t, assembleRound(t, src), xs, ys, zs)
			worst, at := 0.0, 0
			for i := range got {
				if e := math.Abs(got[i] - want[i]); e > worst || math.IsNaN(e) {
					worst, at = e, i
				}
			}
			if worst > 1e-3 {
				t.Errorf("h %g, %d fields: worst error %.3g at (%.4f, %.4f, %.4f): got %.4f, want %.4f",
					h, form.fields, worst, xs[at], ys[at], zs[at], got[at], want[at])
			}
		}
	}
}

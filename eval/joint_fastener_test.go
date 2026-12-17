//go:build cgo

package eval

import (
	"context"
	"math"
	"slices"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
)

// jointFastenerDoc has one of each: an M12 bolt through, an M6 cap screw square to a
// tilted face, and an M6 flat head, each drawn at about its size.
const jointFastenerDoc = `
steelMat, steelColor = metal.steel();
deck = p.z;
top = p.z - 12;
through = joint.boltThrough(joint.cylindrical([0, 0, 100], -vector.dirZ, 11.4, fastener.fitMedium), joint.hexHead, top, deck + 45);
tilted = 0.6 * p.x + 0.8 * p.z;
capped = joint.screwInto(joint.cylindrical([70, 5, 40], [-0.6, 0, -0.8], 5.7, fastener.fitMedium), joint.socketHead, tilted - 57, tilted - 50);
flat = joint.screwInto(joint.cylindrical([-40, 0, 0], -vector.dirZ, 6.2, fastener.fitMedium), joint.flatHead, top, deck);
sizes = [joint.size(through), joint.size(capped), joint.size(flat)];
grips = [joint.grip(through), joint.grip(capped), joint.grip(flat)];
lengths = [joint.nominalLength(through), joint.nominalLength(capped), joint.nominalLength(flat)];
bolt = joint.screw(through, steelMat);
ring = joint.washer(through, steelMat);
hexNut = joint.nut(through, steelMat);
cap = joint.screw(capped, steelMat);
csk = joint.screw(flat, steelMat);
boltHole = joint.clearanceHole(through);
capHole = joint.clearanceHole(capped);
capTap = joint.tappedHole(capped);
cskHole = joint.clearanceHole(flat);
cskTap = joint.tappedHole(flat);
turned = joint.screw(through, steelMat, p - [0, 30, 0]);
small = catalog.nearest(2.7);
large = catalog.nearest(500);
half = catalog.nearest(7);
return bolt;
`

func TestJointFastener_FromDatumAndFaces(t *testing.T) {
	e := New(source.NewLocalManager("testpkg", "../stdlib"), nil)
	// sample evaluates exprs together at points, as [expr][point].
	sample := func(exprs []string, points [][3]float64) [][]float64 {
		t.Helper()
		groups, err := e.EvalGsl(context.Background(), nil, jointFastenerDoc, "", exprs, points)
		if err != nil {
			t.Fatal(err)
		}
		out := make([][]float64, len(exprs))
		for i := range exprs {
			for j := range points {
				out[i] = append(out[i], float64(groups[i].Samples[0][j].Value))
			}
		}
		return out
	}
	numbers := []string{"sizes.x", "sizes.y", "sizes.z", "grips.x", "grips.y", "grips.z", "lengths.x", "lengths.y", "lengths.z", "small", "large", "half"}
	values := sample(numbers, [][3]float64{{}})
	for i, want := range []float64{12, 6, 6, 57, 7, 12, 80, 16, 25, 2.5, 64, 8} {
		if got := values[i][0]; math.Abs(got-want) > 1e-4 {
			t.Errorf("%s is %g, want %g", numbers[i], got, want)
		}
	}
	// On the tilted screw's axis, s past its seat along the shank.
	along := func(s, off float64) [3]float64 {
		const x0, z0 = 70 - 0.6*(0.6*70+0.8*40-57), 40 - 0.8*(0.6*70+0.8*40-57)
		return [3]float64{x0 - 0.6*s + 0.8*off, 5, z0 - 0.8*s - 0.6*off}
	}
	tests := []struct {
		expr string
		p    [3]float64
		want float64 // 0 on the surface, else the sign
	}{
		{"bolt", [3]float64{6, 0, 0}, 0}, {"bolt", [3]float64{7, 0, 12}, 0}, {"bolt", [3]float64{0, 0, -68}, 0}, // shank, seat, end
		{"ring", [3]float64{9, 0, -45}, 0}, {"ring", [3]float64{9, 0, -47.5}, 0}, {"hexNut", [3]float64{8, 0, -47.5}, 0}, {"hexNut", [3]float64{7.5, 0, -58.3}, 0},
		{"boltHole", [3]float64{6.75, 0, -20}, 0}, {"boltHole", [3]float64{0, 0, 60}, -1}, {"boltHole", [3]float64{0, 0, -100}, 1}, // open above, and ended below
		{"cap", along(0, 4), 0}, {"cap", along(16, 0), 0}, {"cap", along(8, 3), 0}, {"capHole", along(5, 3.3), 0}, {"capHole", along(-2, 5.5), 0},
		{"capTap", along(12, 2.4587), 0}, {"capTap", along(18, 0), -1}, {"capTap", along(24, 0), 1},
		{"csk", [3]float64{-43, 0, -5}, 0}, {"csk", [3]float64{-40, 0, -13}, 0}, {"cskHole", [3]float64{-40 - 6.72, 0, 12}, 0}, {"cskTap", [3]float64{-40 + 2.4587, 0, -5}, 0},
		{"turned", [3]float64{6, 30, 0}, 0},
	}
	exprs := []string{"bolt", "ring", "hexNut", "boltHole", "cap", "capHole", "capTap", "csk", "cskHole", "cskTap", "turned"}
	var points [][3]float64
	for _, tt := range tests {
		points = append(points, tt.p)
	}
	fields := sample(exprs, points)
	for i, tt := range tests {
		if got := fields[slices.Index(exprs, tt.expr)][i]; tt.want == 0 && math.Abs(got) > 2e-3 || tt.want*got < 0 {
			t.Errorf("%s at %v is %.4f, want %g", tt.expr, tt.p, got, tt.want)
		}
	}
}

package assembler_test

import "testing"

// transform.affine(shape, m, inverse) is transform.affine(shape, m) when
// inverse is m's inverse, for a pose that turns, moves and scales unevenly.
func TestAffineWithInverseMatchesAffine(t *testing.T) {
	m := "matrix.multiply(matrix.translation([1, -2, 0.5]), matrix.multiply(matrix.rotation([0, 0, 0], [0.2, 0.3, 1], 0.7), matrix.scaling([1.5, 0.8, 1.2])))"
	inv := "matrix.multiply(matrix.scaling([1 / 1.5, 1 / 0.8, 1 / 1.2]), matrix.multiply(matrix.rotation([0, 0, 0], [0.2, 0.3, 1], -0.7), matrix.translation([-1, 2, -0.5])))"
	shape := "box([-1, -0.5, -0.25], [1, 0.5, 0.25])"
	if d := differenceAt(t, "transform.affine("+shape+", "+m+", "+inv+")", "transform.affine("+shape+", "+m+")", samplePoints); d > 1e-6 {
		t.Errorf("affine with its inverse differs from affine by %g", d)
	}
}

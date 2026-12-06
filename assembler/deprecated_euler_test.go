package assembler_test

import (
	"math"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
)

// placementOf assembles `return mesh(0, <expr>);` and returns the 16 values the
// placement folds to.
func placementOf(t *testing.T, expr string) []float64 {
	t.Helper()
	res, err := assembler.Assemble([]string{"return mesh(0, " + expr + ");\n"}, assembler.ExtractMeshPlan("leaf-"))
	if err != nil {
		t.Fatalf("%s: assemble failed: %v", expr, err)
	}
	decls := res.MeshPlan.MeshDecls()
	if len(decls) != 1 || len(decls[0].Matrix) != 16 {
		t.Fatalf("%s: did not fold to one 16-value placement: %+v", expr, decls)
	}
	return decls[0].Matrix
}

func samePlacement(t *testing.T, oldExpr, newExpr string) {
	t.Helper()
	old := placementOf(t, oldExpr)
	replacement := placementOf(t, newExpr)
	for i := range old {
		if math.Abs(old[i]-replacement[i]) > 1e-9 {
			t.Fatalf("%s and %s differ at [%d]: %v vs %v\n old: %v\n new: %v",
				oldExpr, newExpr, i, old[i], replacement[i], old, replacement)
		}
	}
}

// The euler constructors of matrix are deprecated in favour of products of
// matrix.rotation, which turns counterclockwise where they turn clockwise.
// Each deprecation names its replacement; these hold the two to the same
// placement, and show that the replacement folds for mesh(index, M) as the
// closed forms were written to.
func TestDeprecatedEulerReplacementsAreTheSamePlacement(t *testing.T) {
	// R(e) in the old convention: X first, then Y, then Z, each clockwise.
	euler := "matrix.multiply(matrix.rotation(vector.zero, vector.dirZ, -1.1), " +
		"matrix.multiply(matrix.rotation(vector.zero, vector.dirY, 0.7), " +
		"matrix.rotation(vector.zero, vector.dirX, -0.3)))"

	samePlacement(t, "matrix.rotationEuler([0.3, -0.7, 1.1])", euler)
	samePlacement(t, "matrix.compose([2, -5, 7], [0.3, -0.7, 1.1])",
		"matrix.multiply(matrix.translation([2, -5, 7]), "+euler+")")
	samePlacement(t, "matrix.compose([2, -5, 7], [0.3, -0.7, 1.1], [1.5, 0.5, 2])",
		"matrix.multiply(matrix.translation([2, -5, 7]), matrix.multiply("+euler+", matrix.scaling([1.5, 0.5, 2])))")
	samePlacement(t, "matrix.rotation(0.5, [0.3, -0.7, 1.1])",
		"matrix.multiply(matrix.rotation(vector.zero, vector.dirZ, -0.5), "+euler+")")
}

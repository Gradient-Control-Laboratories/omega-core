package wgsl_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/wgsl"
)

// TestParameterLiftLeavesNoCatalogInTheShader: a bolted joint, two bearings
// and two bushes look their dimensions up in catalog tables, inside functions
// that read p and are called more than once, so the tables are evaluated at
// every point. With the lift each call passes the looked-up numbers and no
// table is left in the shader, nor any helper that would compute one.
func TestParameterLiftLeavesNoCatalogInTheShader(t *testing.T) {
	src := `
plate = boxCentered([0.0, 0.0, 5.0], [80.0, 40.0, 10.0]);
base = boxCentered([0.0, 0.0, -10.0], [80.0, 40.0, 20.0]);
boltA = joint.cylindrical([-25.0, 0.0, 10.0], vector.dirZ, 6.0, fastener.fitMedium);
screwA, plateA, baseA = joint.insert(boltA, joint.socketHead, plate, base, 10.0);
boltB = joint.cylindrical([25.0, 0.0, 10.0], vector.dirZ, 6.0, fastener.fitMedium);
screwB, plateB, baseB = joint.insert(boltB, joint.socketHead, plateA, baseA, 10.0);
bushes = unionSharp(bearing.bushing(20.0, 1.0, 20.0, 30.0), bearing.bushing(25.0, 1.0, 13.8, 60.0));
balls = unionSharp(bearing.deepGroove(6204.0, 90.0), bearing.deepGroove(6203.0, 110.0));
return plateB, baseB, unionSharp(screwA, screwB), bushes, balls;
`
	render := func(opts ...assembler.Option) string {
		t.Helper()
		res, err := assembler.Assemble([]string{src}, opts...)
		if err != nil {
			t.Fatalf("Assemble failed: %v", err)
		}
		out, err := wgsl.Render(src, res.Program)
		if err != nil {
			t.Fatalf("wgsl.Render failed: %v", err)
		}
		return out.WGSL
	}
	plain := render()
	if !strings.Contains(plain, "catalog_onRow(") {
		t.Skip("the shader holds no catalog table without the lift, which then has nothing to show here")
	}
	lifted := render(assembler.WithParameterLift())
	for _, table := range []string{
		"bearing_bore(", "bearing_outerDia(", "bearing_width(", "bearing_bushingOuterDia(", "bearing_bushingChamfer(",
		"catalog_shcsHeadDia(", "catalog_shcsSocket(", "catalog_counterbore(", "catalog_clearance(",
	} {
		if strings.Contains(lifted, table) {
			t.Errorf("the lifted shader still holds %s...)", table)
		}
	}
	// The thread pitch and the screw length are also read by the properties
	// the joint's kernel keeps on its locals, which hold their two lookups in
	// the program. The shader declares those and calls neither.
	for _, lookup := range []string{"thread_metricPitch(", "joint_boltedLength("} {
		if n := strings.Count(lifted, lookup); n > 1 {
			t.Errorf("%s...) is called %d times in the lifted shader; only its declaration may remain", lookup, n-1)
		}
	}
	if strings.Contains(lifted, "_k1(") {
		t.Errorf("a helper is left in the lifted shader; each should have folded to a number at its call")
	}
	if len(lifted) >= len(plain) {
		t.Errorf("the lifted shader is %d bytes, the plain one %d; the tables alone are more than the kernels add", len(lifted), len(plain))
	}
}

// TestParameterLiftRendersAFunctionOfEitherVectorSize: a lattice cell takes a
// scalar or a vec3 and its columns repeat in two dimensions, so the library's
// repeat is called with a vec2 and with a vec3. A helper cut from it carries
// neither's type to the call it is inlined at (lift.clearTypes); with the
// vec2 left on it, the octet's three-component constant failed to build.
func TestParameterLiftRendersAFunctionOfEitherVectorSize(t *testing.T) {
	src := `
octet = max(lattice.solidify(beam.octet([12.0, 12.0, 12.0]), 0.6), boxCentered([0.0, 0.0, 0.0], [28.0, 28.0, 28.0]));
column = max(lattice.solidify(beam.columnTriangular(12.0), 0.6), boxCentered([40.0, 0.0, 0.0], [28.0, 28.0, 28.0]));
return octet, column;
`
	res, err := assembler.Assemble([]string{src}, assembler.WithParameterLift())
	if err != nil {
		t.Fatalf("Assemble failed: %v", err)
	}
	if _, err := wgsl.Render(src, res.Program); err != nil {
		t.Fatalf("wgsl.Render failed: %v", err)
	}
}

// TestParameterLiftFoldsAHelperGivenALibraryConstant: a cone pointed down
// -vector.dirZ, as the fastener library points its countersinks. The lift
// hands the cone's kernel its unit direction from a helper, and the helper is
// given -vector.dirZ. The WGSL backend takes a variable of another package
// for a parameter of the shader, so given that expression the helper was a
// function of its own, normalizing at every sample. Given the value the
// assembler found, it folds.
func TestParameterLiftFoldsAHelperGivenALibraryConstant(t *testing.T) {
	src := `
c = cone([0.0, 0.0, 20.0], -vector.dirZ, 0.4);
d = cone([0.0, 9.0, 20.0], -vector.dirZ, 0.3);
return c, d;
`
	res, err := assembler.Assemble([]string{src}, assembler.WithParameterLift())
	if err != nil {
		t.Fatalf("Assemble failed: %v", err)
	}
	out, err := wgsl.Render(src, res.Program)
	if err != nil {
		t.Fatalf("wgsl.Render failed: %v", err)
	}
	if !strings.Contains(out.WGSL, "cone__lift") {
		t.Fatalf("the cones are not lifted, so this shader does not test the case:\n%s", out.WGSL)
	}
	if strings.Contains(out.WGSL, "__lift1_k") || strings.Contains(out.WGSL, "normalize(") {
		t.Errorf("a helper is left to normalize the direction at every sample:\n%s", out.WGSL)
	}
}

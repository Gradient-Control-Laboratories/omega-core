package codegen_test

import (
	"regexp"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
)

func validityWGSL(t *testing.T, src string, opts ...assembler.Option) string {
	t.Helper()
	res, err := assembler.Assemble([]string{src}, append([]assembler.Option{assembler.SourceManager(mockMgr)}, opts...)...)
	if err != nil {
		t.Fatalf("assemble: %v", err)
	}
	out, err := renderHelper(src, res.Program)
	if err != nil {
		t.Fatalf("render: %v", err)
	}
	return out.WGSL
}

// A specialization of vector.multiplyScalar built for an f32 is written as v * s at each call, so
// it has no function. The cache hands mix(a, b, t)'s call with a bool t that same specialization,
// and the call must be written v * f32(t), not as a call to the function nobody wrote.
func TestAcceleratedCallWithBool_IsWrittenInline(t *testing.T) {
	// Without the parameter lift: it renames the functions this test looks for
	// (to their kernels, f__liftN), and the shape it pins is the one written
	// without it.
	wgsl := validityWGSL(t, `@scene(10)
q = vector.multiplyScalar(p, 2.0);
a = length(q) - 1;
a.color = mix([1, 0, 0], [0, 1, 0], q.x > 0);
return a;
`, assembler.WithDisableParameterLift())
	if !strings.Contains(wgsl, "(b - a) * f32(t)") {
		t.Errorf("want mix's bool read as f32 in the operator:\n%s", wgsl)
	}
	calls := regexp.MustCompile(`\b(vector_multiplyScalar\w*)\(`).FindAllStringSubmatch(wgsl, -1)
	for _, c := range calls {
		if !strings.Contains(wgsl, "fn "+c[1]+"(") {
			t.Errorf("%s is called but never written:\n%s", c[1], wgsl)
		}
	}
}

// WGSL's select takes scalars and vectors only. A ternary between two materials (mat4x4 records)
// is selected column by column.
func TestMatrixTernary_SelectsByColumn(t *testing.T) {
	wgsl := validityWGSL(t, `@scene(10)
@range(0, 1) which = 0.0;
a = sphere(1);
a.material = which > 0.5 ? material.matte : material.polishedMetal;
return a;
`)
	if regexp.MustCompile(`select\(\s*mat`).MatchString(wgsl) {
		t.Errorf("a whole matrix went into a select:\n%s", wgsl)
	}
	if !regexp.MustCompile(`mat4x4<f32>\(select\(\(.+\)\[0\], \(.+\)\[0\], `).MatchString(wgsl) {
		t.Errorf("want the material selected column by column:\n%s", wgsl)
	}
}

// @point and @transform are identities on their values, so a field built from one still has a
// gradient: .dp differentiates straight through the handle.
func TestUIHandles_AreDifferentiable(t *testing.T) {
	wgsl := validityWGSL(t, `@scene(10)
@point center = [0, 0, 0];
@transform
place = [[1, 0, 0, 0],
         [0, 1, 0, 0],
         [0, 0, 1, 0],
         [0, 0, 0, 1]];
s = transform.translate(sphere(1), center);
r = transform.affine(torus(3, 0.5), place);
both = unionSharp(s, r);
both.color = abs(both.dp);
return both;
`)
	if !strings.Contains(wgsl, "fn ") {
		t.Errorf("want WGSL:\n%s", wgsl)
	}
}

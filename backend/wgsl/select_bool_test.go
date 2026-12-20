package wgsl_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/wgsl"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

// A ternary takes the program's numeric type, so where both its arms are
// comparisons its value is converted to a number. Before, the select emitted a
// bool while it claimed f32, and a ternary over it (the outer arm of a nested
// one) mixed the two: select(bool, f32, bool), which WGSL refuses. The
// three-field and list exact rounds pick the edge point inside the third field
// with such a ternary (#282).
func TestSelect_BoolArmsValidate(t *testing.T) {
	cases := map[string]string{
		"nested bool ternary": `
a = p.x; b = p.y; c = p.z;
inside = a >= 0 ? b <= 0 : (b >= 0 ? c <= 0 : a <= 0);
return inside && c > 1 ? a : b;
`,
		"three-field exact round": `
a = length(p - [50, 0, 0]) - 20;
b = length(p - [-25, 25 * sqrt3, 0]) - 20;
c = length(p - [-25, -25 * sqrt3, 0]) - 20;
return unionRoundExactSteps(a, b, c, 28, 4);
`,
		"list exact round": `
a = sphere([50, 0, 0], 20);
b = sphere([-25, 25 * sqrt3, 0], 20);
c = sphere([-25, -25 * sqrt3, 0], 20);
return unionRoundExact([a, b, c], 28);
`,
	}
	for name, src := range cases {
		t.Run(name, func(t *testing.T) {
			asmRes, err := assembler.Assemble([]string{src}, assembler.SourceManager(&source.MockManager{}))
			require.NoError(t, err)
			res, err := wgsl.Render(src, asmRes.Program)
			require.NoError(t, err)
			require.NoError(t, wgsl.ValidateFragment(res.WGSL))
		})
	}
}

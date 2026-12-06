package fix_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/cmd/fix/internal/fix"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// The functions the standard library renamed and kept as deprecated forwards
// are rewritten to their new names.
func TestStdlibFixer_DeprecatedForwardsRenamed(t *testing.T) {
	tests := []struct {
		name string
		in   string
		want string
	}{
		{
			name: "every domain repeat, the longer names first",
			in: "a = remap(sphere(1), domain.patternRepeatMirror([4, 4, 4]));\n" +
				"b = remap(sphere(1), domain.patternRepeatXY([4, 4]));\n" +
				"c = remap(sphere(1), domain.patternRepeat([4, 4, 4]));\n" +
				"d = remap(sphere(1), domain.patternRectangularXY([4, 4]));\n" +
				"e = remap(sphere(1), domain.patternPolarXY(6));\n" +
				"f = remap(sphere(1), domain.patternTriangularXY(4));\n" +
				"g = remap(sphere(1), domain.patternHexagonalXY(4));\n" +
				"return min(a, b, c, d, e, f, g);\n",
			want: "a = remap(sphere(1), domain.repeatSymmetric([4, 4, 4]));\n" +
				"b = remap(sphere(1), domain.repeatXY([4, 4]));\n" +
				"c = remap(sphere(1), domain.repeat([4, 4, 4]));\n" +
				"d = remap(sphere(1), domain.repeatMirroredXY([4, 4]));\n" +
				"e = remap(sphere(1), domain.repeatPolarXY(6));\n" +
				"f = remap(sphere(1), domain.repeatTriangularXY(4));\n" +
				"g = remap(sphere(1), domain.repeatHexagonalXY(4));\n" +
				"return min(a, b, c, d, e, f, g);\n",
		},
		{
			name: "the cylinder map",
			in:   "return remap(boxCentered([0, 0, 0], [3, 3, 3]), domain.remapCylindrical(40));\n",
			want: "return remap(boxCentered([0, 0, 0], [3, 3, 3]), domain.unrollCylinderZ(40));\n",
		},
		{
			name: "domain under another import name",
			in:   "import d \"domain\";\nreturn remap(sphere(1), d.patternPolarXY(6));\n",
			want: "import d \"domain\";\nreturn remap(sphere(1), d.repeatPolarXY(6));\n",
		},
		{
			name: "noise's time axis",
			in:   "h = noise.gradientBump4(5, 2) + noise.gradient4(5, 2) * noise.gradient4LipschitzBound() * 0;\nreturn sphere(10) + h;\n",
			want: "h = noise.gradientTimeBump(5, 2) + noise.gradientTime(5, 2) * noise.gradientTimeLipschitzBound() * 0;\nreturn sphere(10) + h;\n",
		},
		{
			name: "builtin's open profiles, reached bare",
			in:   "a = openProfileXY([[0, 0], [10, 0], [10, 10]]);\nb = openProfileXY([[0, 0], [10, 0], [10, 10]], [0, 0.05]);\nc = openProfileEdgesXY([[0, 0], [10, 0], [10, 10]], [edgeLine(), edgeArc(0.05)]);\nreturn max(min(abs(a), abs(b), abs(c)) - 1, abs(p.z) - 2);\n",
			want: "a = profileOpenXY([[0, 0], [10, 0], [10, 10]]);\nb = profileOpenXY([[0, 0], [10, 0], [10, 10]], [0, 0.05]);\nc = profileOpenEdgesXY([[0, 0], [10, 0], [10, 10]], [edgeLine(), edgeArc(0.05)]);\nreturn max(min(abs(a), abs(b), abs(c)) - 1, abs(p.z) - 2);\n",
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			// What goes in warns, and what comes out assembles without a
			// deprecation: the fixer and the library agree on the names.
			assert.True(t, deprecations(t, tt.in) > 0, "the input does not warn")

			got, changed, err := fix.Apply(tt.in, []fix.Fixer{mustFixer(t, "stdlib")})
			require.NoError(t, err)
			assert.True(t, changed)
			assert.Equal(t, tt.want, got)
			assert.True(t, deprecations(t, got) == 0, "the output still warns")
		})
	}
}

// Names that only look like the renamed ones are left alone.
func TestStdlibFixer_DeprecatedForwardsLeavesOthers(t *testing.T) {
	for _, src := range []string{
		"return remap(sphere(1), domain.repeatPolarXY(6));\n",
		"return sphere(10) + noise.fbmBump4(5, 0.5, 2);\n",
		"// domain.patternPolarXY and openProfileXY, in a comment\nreturn sphere(1);\n",
		"shape.patternRepeat = 1;\nreturn sphere(1);\n",
		"other.gradient4 = 1;\nreturn sphere(1);\n",
	} {
		got, changed, err := fix.Apply(src, []fix.Fixer{mustFixer(t, "stdlib")})
		require.NoError(t, err)
		assert.False(t, changed, "changed %q to %q", src, got)
	}
}

func deprecations(t *testing.T, src string) int {
	t.Helper()
	res, err := assembler.Assemble([]string{src})
	require.NoError(t, err)
	n := 0
	for _, d := range res.Diagnostics {
		if d.Severity == program.SeverityWarning {
			n++
		}
	}
	return n
}

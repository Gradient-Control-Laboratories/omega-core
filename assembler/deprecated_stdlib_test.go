package assembler_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func stdlibDeprecations(t *testing.T, src string) []program.Diagnostic {
	t.Helper()
	res, err := assembler.Assemble([]string{src})
	assert.NoError(t, err)
	var out []program.Diagnostic
	for _, d := range res.Diagnostics {
		if d.Severity == program.SeverityWarning && strings.Contains(d.Message, "is deprecated") {
			out = append(out, d)
		}
	}
	return out
}

// The axis rotations of domain are retired in favour of transform's, which
// keep the shape's box, and of rotateAxis for a vector. A document that calls
// one still assembles, and is told at the call what to use.
func TestDomainAxisRotationsWarnDeprecated(t *testing.T) {
	cases := []struct{ call, want string }{
		{"domain.rotateXY(p, 0.5)", "domain.rotateXY is deprecated: use transform.rotateZ(shape, angle)"},
		{"domain.rotateYZ(p, 0.5)", "domain.rotateYZ is deprecated: use transform.rotateX(shape, angle)"},
		{"domain.rotateZX(p, 0.5)", "domain.rotateZX is deprecated: use transform.rotateY(shape, angle)"},
	}
	for _, tc := range cases {
		warnings := stdlibDeprecations(t, "return remap(sphere(1), "+tc.call+");\n")
		assert.True(t, len(warnings) == 1, "%s: expected one deprecation warning, got %+v", tc.call, warnings)
		if len(warnings) == 1 {
			assert.True(t, strings.HasPrefix(warnings[0].Message, tc.want),
				"%s: unexpected message %q", tc.call, warnings[0].Message)
			assert.True(t, warnings[0].LineNum == 1 && warnings[0].Column == 25,
				"%s: warning is not at the call (1:25): %d:%d", tc.call, warnings[0].LineNum, warnings[0].Column)
		}
	}
}

// domain.eulerAngles is deprecated itself, and built on the three inside the
// library. The document is told about its own call and nothing about the
// library's: one warning, not four.
func TestLibraryUseOfDeprecatedRotationsIsSilent(t *testing.T) {
	warnings := stdlibDeprecations(t, "return remap(sphere(1), domain.eulerAngles(p, [0.1, 0.2, 0.3]));\n")
	assert.True(t, len(warnings) == 1, "expected one deprecation warning, got %+v", warnings)
	if len(warnings) == 1 {
		assert.True(t, strings.HasPrefix(warnings[0].Message, "domain.eulerAngles is deprecated: use domain.rotateAxis"),
			"unexpected message %q", warnings[0].Message)
	}

	warnings = stdlibDeprecations(t, "return remap(sphere(1), domain.rotateAxis(p, vector.zero, vector.dirZ, 0.5));\n")
	assert.True(t, len(warnings) == 0, "unexpected warnings: %+v", warnings)
}

// The functions that carried only a "Deprecated" comment now say so at the
// call: the sized matrix helpers, matrix.scale and lattice.bcc.
func TestCommentDeprecatedFunctionsWarn(t *testing.T) {
	cases := []struct{ src, want string }{
		{"m = matrix.transpose3(matrix.identity(3));\nreturn sphere(1) + m[0][0] * 0;\n", "matrix.transpose3 is deprecated: use matrix.transpose(m)"},
		{"m = matrix.identity4();\nreturn sphere(1) + m[0][0] * 0;\n", "matrix.identity4 is deprecated: use matrix.identity(4)"},
		{"d = matrix.determinant2([[1, 0], [0, 1]]);\nreturn sphere(1) + d * 0;\n", "matrix.determinant2 is deprecated: use matrix.determinant(m)"},
		{"m = matrix.inverse4(matrix.identity(4));\nreturn sphere(1) + m[0][0] * 0;\n", "matrix.inverse4 is deprecated: use matrix.inverse(m)"},
		{"m = matrix.scale(2, matrix.identity(3));\nreturn sphere(1) + m[0][0] * 0;\n", "matrix.scale is deprecated: use matrix.multiplyScalar(s, m)"},
		{"return lattice.bcc(10, 1);\n", "lattice.bcc is deprecated: use beam.bcc(cellSize) - beamRadius"},
		{"return lattice.bcc(10, 1, unionSharp);\n", "lattice.bcc is deprecated: use beam.bcc(cellSize, combine) - beamRadius"},
	}
	for _, tc := range cases {
		warnings := stdlibDeprecations(t, tc.src)
		assert.True(t, len(warnings) == 1, "%q: expected one deprecation warning, got %+v", tc.src, warnings)
		if len(warnings) == 1 {
			assert.True(t, strings.HasPrefix(warnings[0].Message, tc.want), "%q: unexpected message %q", tc.src, warnings[0].Message)
		}
	}

	// Their replacements are current, and use the sized forms only inside
	// the library.
	for _, src := range []string{
		"m = matrix.inverse(matrix.transpose(matrix.identity(4)));\nreturn sphere(1) + matrix.determinant(m) * 0;\n",
		"return beam.bcc(10) - 1;\n",
	} {
		warnings := stdlibDeprecations(t, src)
		assert.True(t, len(warnings) == 0, "%q: unexpected warnings: %+v", src, warnings)
	}
}

// The euler constructors of matrix warn, each overload with its own text, and
// the constructors that replace them do not.
func TestMatrixEulerConstructorsWarnDeprecated(t *testing.T) {
	cases := []struct{ expr, want string }{
		{"matrix.rotationEuler([0.1, 0.2, 0.3])", "matrix.rotationEuler is deprecated: "},
		{"matrix.compose([1, 2, 3], [0.1, 0.2, 0.3])", "matrix.compose is deprecated: use matrix.multiply(matrix.translation(position), R)"},
		{"matrix.compose([1, 2, 3], [0.1, 0.2, 0.3], [1, 1, 1])", "matrix.compose is deprecated: use matrix.multiply(matrix.translation(position), matrix.multiply(R, matrix.scaling(scale)))"},
		{"matrix.rotation(0.5, [0.1, 0.2, 0.3])", "matrix.rotation is deprecated: "},
	}
	for _, tc := range cases {
		warnings := stdlibDeprecations(t, "return transform.affine(sphere(1), "+tc.expr+");\n")
		assert.True(t, len(warnings) == 1, "%s: expected one deprecation warning, got %+v", tc.expr, warnings)
		if len(warnings) == 1 {
			assert.True(t, strings.HasPrefix(warnings[0].Message, tc.want), "%s: unexpected message %q", tc.expr, warnings[0].Message)
		}
	}

	// The three-argument rotation is current: only the two-argument overload
	// is retired.
	warnings := stdlibDeprecations(t, "return transform.affine(sphere(1), matrix.rotation(vector.zero, vector.dirZ, 0.5));\n")
	assert.True(t, len(warnings) == 0, "unexpected warnings: %+v", warnings)

	warnings = stdlibDeprecations(t, "m = matrix.rotationEuler3([0.1, 0.2, 0.3]);\nreturn sphere(1) + m[0][0] * 0;\n")
	assert.True(t, len(warnings) == 1, "rotationEuler3: expected one deprecation warning, got %+v", warnings)
}

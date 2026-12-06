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
		{"return lattice.bcc(10, 1, unionSharp);\n", "lattice.bcc is deprecated: use beam.bcc(cellSize, blend) - beamRadius"},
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

// The repeats of domain were named pattern*, the name of the package of
// surface patterns. The old names still work and say what they are now; the
// new names, and the lattice libraries built on them, are quiet.
func TestDomainPatternNamesWarnDeprecated(t *testing.T) {
	cases := []struct{ call, want string }{
		{"domain.patternRepeat([4, 4, 4])", "domain.patternRepeat is deprecated: use domain.repeat(size)"},
		{"domain.patternRepeatXY([4, 4])", "domain.patternRepeatXY is deprecated: use domain.repeatXY(size)"},
		{"domain.patternRepeatMirror([4, 4, 4])", "domain.patternRepeatMirror is deprecated: use domain.repeatSymmetric(size)"},
		{"domain.patternRectangularXY([4, 4])", "domain.patternRectangularXY is deprecated: use domain.repeatMirroredXY(cell)"},
		{"domain.patternPolarXY(6)", "domain.patternPolarXY is deprecated: use domain.repeatPolarXY(count)"},
		{"domain.patternTriangularXY(4)", "domain.patternTriangularXY is deprecated: use domain.repeatTriangularXY(spacing)"},
		{"domain.patternHexagonalXY(4)", "domain.patternHexagonalXY is deprecated: use domain.repeatHexagonalXY(spacing)"},
	}
	for _, tc := range cases {
		warnings := stdlibDeprecations(t, "return remap(sphere(1), "+tc.call+");\n")
		assert.True(t, len(warnings) == 1, "%s: expected one deprecation warning, got %+v", tc.call, warnings)
		if len(warnings) == 1 {
			assert.True(t, warnings[0].Message == tc.want, "%s: unexpected message %q", tc.call, warnings[0].Message)
		}
	}
	for _, src := range []string{
		"return remap(sphere(1), domain.repeat([4, 4, 4]));\n",
		"return remap(sphere(1), domain.repeatSymmetric([4, 4, 4]));\n",
		"return remap(sphere(1), domain.repeatMirroredXY([4, 4]));\n",
		"return remap(sphere(1), domain.repeatPolarXY(6));\n",
		"return remap(sphere(1), domain.repeatTriangularXY(4));\n",
		"return remap(sphere(1), domain.repeatHexagonalXY(4));\n",
		"return remap(sphere(1), domain.repeatXY([4, 4]));\n",
		"return beam.octet(10) - 1;\n",
	} {
		warnings := stdlibDeprecations(t, src)
		assert.True(t, len(warnings) == 0, "%q: unexpected warnings: %+v", src, warnings)
	}
}

// The checkers are a pattern, not a domain map, and live in pattern now.
func TestDomainCheckerWarnsDeprecated(t *testing.T) {
	cases := []struct{ src, want string }{
		{"s = sphere(1);\ns.color = domain.checker(2) > 0 ? [1, 1, 1] : [0, 0, 0];\nreturn s;\n", "domain.checker is deprecated: use pattern.checker(cellSize)"},
		{"s = sphere(1);\ns.color = domain.checkerXY(2) > 0 ? [1, 1, 1] : [0, 0, 0];\nreturn s;\n", "domain.checkerXY is deprecated: use pattern.checkerXY(cellSize)"},
	}
	for _, tc := range cases {
		warnings := stdlibDeprecations(t, tc.src)
		assert.True(t, len(warnings) == 1, "%q: expected one deprecation warning, got %+v", tc.src, warnings)
		if len(warnings) == 1 {
			assert.True(t, warnings[0].Message == tc.want, "unexpected message %q", warnings[0].Message)
		}
	}
	for _, name := range []string{"pattern.checker", "pattern.checkerXY"} {
		warnings := stdlibDeprecations(t, "s = sphere(1);\ns.color = "+name+"(2) > 0 ? [1, 1, 1] : [0, 0, 0];\nreturn s;\n")
		assert.True(t, len(warnings) == 0, "%s: unexpected warnings: %+v", name, warnings)
	}
}

// A trailing digit in noise counts octaves; the three functions that used it
// for the time axis are gradientTime*, and domain's cylinder map is named for
// what it does. The old names forward and say so.
func TestNoiseTimeAndCylinderNamesWarnDeprecated(t *testing.T) {
	cases := []struct{ src, want string }{
		{"return sphere(10) + noise.gradient4(5, 2) * 0;\n", "noise.gradient4 is deprecated: use noise.gradientTime(size, timeScale)"},
		{"return sphere(10) + noise.gradientBump4(5, 2);\n", "noise.gradientBump4 is deprecated: use noise.gradientTimeBump(size, timeScale)"},
		{"return sphere(10) + noise.gradient4LipschitzBound() * 0;\n", "noise.gradient4LipschitzBound is deprecated: use noise.gradientTimeLipschitzBound()"},
		{"return remap(sphere(1), domain.remapCylindrical(40));\n", "domain.remapCylindrical is deprecated: use domain.unrollCylinderZ(circumference)"},
	}
	for _, tc := range cases {
		warnings := stdlibDeprecations(t, tc.src)
		assert.True(t, len(warnings) == 1, "%q: expected one deprecation warning, got %+v", tc.src, warnings)
		if len(warnings) == 1 {
			assert.True(t, warnings[0].Message == tc.want, "unexpected message %q", warnings[0].Message)
		}
	}
	for _, src := range []string{
		"return sphere(10) + noise.gradientTimeBump(5, 2) + noise.gradientTime(5, 2) * 0;\n",
		"return remap(sphere(1), domain.unrollCylinderZ(40));\n",
		"return sphere(10) + noise.fbmBump4(5, 0.5, 2);\n",
	} {
		warnings := stdlibDeprecations(t, src)
		assert.True(t, len(warnings) == 0, "%q: unexpected warnings: %+v", src, warnings)
	}
}

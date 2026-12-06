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

// domain.eulerAngles is built on the three, inside the library; that is not
// the document's to change, so a document calling it hears nothing.
func TestLibraryUseOfDeprecatedRotationsIsSilent(t *testing.T) {
	warnings := stdlibDeprecations(t, "return remap(sphere(1), domain.eulerAngles(p, [0.1, 0.2, 0.3]));\n")
	assert.True(t, len(warnings) == 0, "unexpected warnings: %+v", warnings)

	warnings = stdlibDeprecations(t, "return remap(sphere(1), domain.rotateAxis(p, vector.zero, vector.dirZ, 0.5));\n")
	assert.True(t, len(warnings) == 0, "unexpected warnings: %+v", warnings)
}

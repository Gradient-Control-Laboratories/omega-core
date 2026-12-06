package assembler_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
)

// openProfileXY is profileOpenXY now, noun first as sweepOpen is. The old name
// forwards: a document that calls it is told the new one, and still reads the
// chain's frame through it, as it does through the new name.
func TestOpenProfileOldNamesForwardWithTheirFrame(t *testing.T) {
	const pts = "[[0, 0], [10, 0], [10, 10]]"
	for _, tc := range []struct{ call, want string }{
		{"openProfileXY(" + pts + ")", "openProfileXY is deprecated: use profileOpenXY(points)"},
		{"openProfileXY(" + pts + ", [0, 0.05])", "openProfileXY is deprecated: use profileOpenXY(points, curvatures)"},
		{"openProfileEdgesXY(" + pts + ", [edgeLine(), edgeArc(0.05)])", "openProfileEdgesXY is deprecated: use profileOpenEdgesXY(points, edges)"},
	} {
		src := "chain = " + tc.call + ";\nwall = max(abs(chain) - 1, abs(p.z) - 2);\nwall.color = [fract(chain.u / 5), 0.5, 0.5];\nreturn wall;\n"
		warnings := stdlibDeprecations(t, src)
		assert.True(t, len(warnings) == 1, "%s: expected one deprecation warning, got %+v", tc.call, warnings)
		if len(warnings) == 1 {
			assert.True(t, warnings[0].Message == tc.want, "%s: unexpected message %q", tc.call, warnings[0].Message)
		}

		renamed := strings.NewReplacer("openProfileEdgesXY(", "profileOpenEdgesXY(", "openProfileXY(", "profileOpenXY(").Replace(src)
		_, err := assembler.Assemble([]string{renamed})
		assert.NoError(t, err)
		assert.True(t, len(stdlibDeprecations(t, renamed)) == 0, "%s: the new name warns", tc.call)
	}

	// The open sweep reads its frame and box from the renamed helpers.
	sweep := "section = rectangleXYCentered([0, 0], [2, 4]);\nrail = sweepOpen(section, " + pts + ");\nrail.color = [fract(rail.u / 5), 0.5, 0.5];\nreturn rail;\n"
	_, err := assembler.Assemble([]string{sweep})
	assert.NoError(t, err)
	assert.True(t, len(stdlibDeprecations(t, sweep)) == 0, "sweepOpen warns")
}

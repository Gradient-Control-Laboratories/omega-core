package link_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
	internalsource "github.com/Gradient-Control-Laboratories/omega-core/internal/source"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// A library with one retired overload of turn, a current overload of the same
// name, and a function of its own that still calls the retired one.
func newDeprecatingManager() source.Manager {
	return &internalsource.MockManager{
		PkgSources: map[string][]string{
			"pkgOld": {`
@deprecated("use pkgOld.turn(v, axis, angle)")
turn(v, angle) {
    return v * angle;
}
turn(v, axis, angle) {
    return v * angle + axis;
}
stillUses(v) {
    return turn(v, 2.0);
}
x = 1.0;
return x;
`},
		},
	}
}

func deprecationWarnings(diags []program.Diagnostic) []program.Diagnostic {
	var out []program.Diagnostic
	for _, d := range diags {
		if d.Severity == program.SeverityWarning && strings.Contains(d.Message, "is deprecated") {
			out = append(out, d)
		}
	}
	return out
}

// A document's call to a retired overload is reported at the call, with the
// annotation's own text.
func TestDeprecatedCallWarns(t *testing.T) {
	src := "import \"pkgOld\";\na = pkgOld.turn(1.0, 2.0);\nreturn a;\n"
	diags, err := parseAndLink(t, src, newDeprecatingManager())
	assert.NoError(t, err)

	warnings := deprecationWarnings(diags)
	assert.True(t, len(warnings) == 1, "expected one deprecation warning, got %+v", diags)
	w := warnings[0]
	assert.True(t, w.Message == "pkgOld.turn is deprecated: use pkgOld.turn(v, axis, angle)",
		"unexpected message: %q", w.Message)
	assert.True(t, w.LineNum == 2 && w.Column == 5, "warning is not at the call (2:5): %d:%d", w.LineNum, w.Column)
}

// Deprecation marks an overload: the current overload of the same name is
// called without comment.
func TestCurrentOverloadOfDeprecatedNameDoesNotWarn(t *testing.T) {
	src := "import \"pkgOld\";\na = pkgOld.turn(1.0, 2.0, 3.0);\nreturn a;\n"
	diags, err := parseAndLink(t, src, newDeprecatingManager())
	assert.NoError(t, err)
	assert.True(t, len(deprecationWarnings(diags)) == 0, "unexpected warning: %+v", diags)
}

// A library that still calls its own retired function is not the document's
// to fix, so nothing is reported for it.
func TestDeprecatedCallInsideLibraryDoesNotWarn(t *testing.T) {
	src := "import \"pkgOld\";\na = pkgOld.stillUses(1.0);\nreturn a;\n"
	diags, err := parseAndLink(t, src, newDeprecatingManager())
	assert.NoError(t, err)
	assert.True(t, len(deprecationWarnings(diags)) == 0, "unexpected warning: %+v", diags)
}

// Each call is reported, since each is a place to change.
func TestEachDeprecatedCallWarns(t *testing.T) {
	src := "import \"pkgOld\";\na = pkgOld.turn(1.0, 2.0);\nb = pkgOld.turn(3.0, 4.0);\nreturn a + b;\n"
	diags, err := parseAndLink(t, src, newDeprecatingManager())
	assert.NoError(t, err)
	assert.True(t, len(deprecationWarnings(diags)) == 2, "expected two warnings, got %+v", diags)
}

// A dot import reaches the function by its bare name, which is how the
// warning names it.
func TestDeprecatedCallThroughDotImportWarns(t *testing.T) {
	src := "import . \"pkgOld\";\na = turn(1.0, 2.0);\nreturn a;\n"
	diags, err := parseAndLink(t, src, newDeprecatingManager())
	assert.NoError(t, err)
	warnings := deprecationWarnings(diags)
	assert.True(t, len(warnings) == 1, "expected one deprecation warning, got %+v", diags)
	assert.True(t, strings.HasPrefix(warnings[0].Message, "turn is deprecated: "),
		"unexpected message: %q", warnings[0].Message)
}

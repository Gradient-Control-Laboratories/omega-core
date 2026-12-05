package link_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
)

// A call through a variable that is named like a package is not a call into
// the package. The error says so at the call, not with the linker's internal
// "is property reference" sentinel.
func TestCallThroughVariableNamedLikePackageReportsIt(t *testing.T) {
	src := "pattern = max(1.0, 2.0);\nc = pattern.fadeDetail(1.0);\nreturn c;\n"
	_, err := parseAndLink(t, src, newMockManager())
	assert.Error(t, err)
	msg := err.Error()
	assert.True(t, strings.Contains(msg, `"pattern" is a variable here, not the pattern package, so pattern.fadeDetail cannot be called`),
		"unexpected error: %v", err)
	assert.False(t, strings.Contains(msg, "is property reference"), "leaked the internal sentinel: %v", err)
	assert.True(t, strings.Contains(msg, "2:5:"), "error is not at the call (line 2, column 5): %v", err)
}

func TestCallThroughVariableThatIsNoPackageName(t *testing.T) {
	src := "v = 1.0;\nreturn v.f(1.0);\n"
	_, err := parseAndLink(t, src, newMockManager())
	assert.Error(t, err)
	assert.True(t, strings.Contains(err.Error(), `"v" is a variable here, not a package, so v.f cannot be called`),
		"unexpected error: %v", err)
}

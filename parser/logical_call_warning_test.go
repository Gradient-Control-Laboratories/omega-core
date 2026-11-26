package parser_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/parser"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func TestParsePackage_LogicalCallWarningsAndCaching(t *testing.T) {
	cleanSrc := "a = 1.0;\nb = 0.0;\nreturn !a || (a && b);\n"
	cleanRes, err := parser.ParsePackage([]string{cleanSrc})
	require.NoError(t, err)
	assert.Equal(t, 0, len(cleanRes.Diagnostics))

	legacySrc := "a = 1.0;\nb = 0.0;\nreturn or(not(a), and(a, b));\n"
	res, err := parser.ParsePackage([]string{legacySrc})
	require.NoError(t, err)
	require.Equal(t, 3, len(res.Diagnostics))
	for _, d := range res.Diagnostics {
		assert.Equal(t, program.SeverityWarning, d.Severity)
		assert.Contains(t, d.Message, "gsl fix")
	}

	cp := parser.NewCachingParser()
	cached1, err := cp.ParsePackage([]string{legacySrc})
	require.NoError(t, err)
	assert.Equal(t, 3, len(cached1.Diagnostics))

	cached2, err := cp.ParsePackage([]string{legacySrc})
	require.NoError(t, err)
	assert.Equal(t, 3, len(cached2.Diagnostics))
}

func TestParsePackage_Atan2Hint(t *testing.T) {
	_, err := parser.ParsePackage([]string{"return atan2(p.y, p.x);\n"})
	require.Error(t, err)
	assert.Contains(t, err.Error(), "reserved word")
	assert.Contains(t, err.Error(), "atan(y, x)")
}

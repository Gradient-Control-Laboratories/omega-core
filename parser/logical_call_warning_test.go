package parser_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/parser"
)

func TestParsePackage_RemovedFunctionalOperatorsReturnParseError(t *testing.T) {
	cleanSrc := "a = 1.0;\nb = 0.0;\nreturn !a || (a && b) + (-a % 2.0);\n"
	cleanRes, err := parser.ParsePackage([]string{cleanSrc})
	require.NoError(t, err)
	assert.Equal(t, 0, len(cleanRes.Diagnostics))

	cases := []struct {
		name string
		src  string
		want string
	}{
		{"add", "return add(1.0, 2.0);\n", "a + b (or run 'gsl fix')"},
		{"sub", "return sub(1.0, 2.0);\n", "a - b (or run 'gsl fix')"},
		{"mul", "return mul(1.0, 2.0);\n", "a * b (or run 'gsl fix')"},
		{"div", "return div(1.0, 2.0);\n", "a / b (or run 'gsl fix')"},
		{"mod", "return mod(1.0, 2.0);\n", "a % b (or run 'gsl fix')"},
		{"neg", "return neg(1.0);\n", "-x (or run 'gsl fix')"},
		{"and", "return and(1.0, 0.0);\n", "a && b (or run 'gsl fix')"},
		{"or", "return or(1.0, 0.0);\n", "a || b (or run 'gsl fix')"},
		{"not", "return not(1.0);\n", "!x (or run 'gsl fix')"},
	}

	cp := parser.NewCachingParser()
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := parser.ParsePackage([]string{tc.src})
			require.Error(t, err)
			assert.Contains(t, err.Error(), "reserved word, not a GSL function")
			assert.Contains(t, err.Error(), tc.want)

			_, cachedErr := cp.ParsePackage([]string{tc.src})
			require.Error(t, cachedErr)
			assert.Contains(t, cachedErr.Error(), tc.want)
		})
	}
}

func TestParsePackage_Atan2Hint(t *testing.T) {
	_, err := parser.ParsePackage([]string{"return atan2(p.y, p.x);\n"})
	require.Error(t, err)
	assert.Contains(t, err.Error(), "reserved word")
	assert.Contains(t, err.Error(), "atan(y, x)")
}

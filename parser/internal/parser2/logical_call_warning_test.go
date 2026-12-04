package parser2_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/parser/internal/parser2"
)

func TestLogicalAndArithmeticOperators_NoWarnings(t *testing.T) {
	src := `@scene(20)
a = 1.0;
b = 2.0;
c = !a;
d = a > 0 && b == 0;
e = c || d;
f = -a + b - a * b / 2.0 + b % 1.0;
ang = atan(a, b);
helper(x, y) {
	return !x && (x || y);
}
return helper(e, ang) + f;
`
	pkg, diags, err := parser2.Parse([]string{src})
	require.NoError(t, err)
	require.NotNil(t, pkg)
	assert.Equal(t, 0, len(diags))
}

func TestRemovedFunctionalOperators_ReturnParseErrorWithHint(t *testing.T) {
	tests := []struct {
		name     string
		src      string
		wantHint string
	}{
		{"add", "return add(1.0, 2.0);\n", "use a + b (or run 'gsl fix')"},
		{"sub", "return sub(1.0, 2.0);\n", "use a - b (or run 'gsl fix')"},
		{"mul", "return mul(1.0, 2.0);\n", "use a * b (or run 'gsl fix')"},
		{"div", "return div(1.0, 2.0);\n", "use a / b (or run 'gsl fix')"},
		{"mod", "return mod(1.0, 2.0);\n", "use a % b (or run 'gsl fix')"},
		{"neg", "return neg(1.0);\n", "use -x (or run 'gsl fix')"},
		{"and", "return and(1.0, 0.0);\n", "use a && b (or run 'gsl fix')"},
		{"or", "return or(1.0, 0.0);\n", "use a || b (or run 'gsl fix')"},
		{"not", "return not(1.0);\n", "use !x (or run 'gsl fix')"},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, diags, err := parser2.Parse([]string{tc.src})
			require.Error(t, err)
			assert.Equal(t, 0, len(diags))
			assert.Contains(t, err.Error(), "reserved word, not a GSL function")
			assert.Contains(t, err.Error(), tc.wantHint)
		})
	}
}

func TestRemovedFunctionalOperators_ReservedAsIdentifiers(t *testing.T) {
	for _, name := range []string{"add", "sub", "mul", "div", "mod", "neg", "and", "or", "not"} {
		t.Run(name, func(t *testing.T) {
			_, _, err := parser2.Parse([]string{name + " = 1.0;\nreturn 0;\n"})
			require.Error(t, err)
			assert.Contains(t, err.Error(), "reserved word")
		})
	}
}

func TestAtan2_ErrorIncludesAtan2ArgHintAndReservedWord(t *testing.T) {
	t.Run("FunctionCall", func(t *testing.T) {
		_, _, err := parser2.Parse([]string{"return atan2(1.0, 2.0);\n"})
		require.Error(t, err)
		assert.Contains(t, err.Error(), "reserved word")
		assert.Contains(t, err.Error(), "atan(y, x)")
	})

	t.Run("VariableAssignment", func(t *testing.T) {
		_, _, err := parser2.Parse([]string{"atan2 = 1.0;\nreturn atan2;\n"})
		require.Error(t, err)
		assert.Contains(t, err.Error(), "reserved word")
		assert.Contains(t, err.Error(), "atan(y, x)")
	})
}

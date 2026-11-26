package parser2_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/parser/internal/parser2"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func TestLogicalOperators_NoWarnings(t *testing.T) {
	src := `@scene(20)
a = 1.0;
b = 0.0;
c = !a;
d = a > 0 && b == 0;
e = c || d;
ang = atan(a, b);
helper(x, y) {
	return !x && (x || y);
}
return helper(e, ang);
`
	pkg, diags, err := parser2.Parse([]string{src})
	require.NoError(t, err)
	require.NotNil(t, pkg)
	assert.Equal(t, 0, len(diags))
}

func TestDeprecatedLogicalFunctionCalls_EmitWarningsAndCompile(t *testing.T) {
	tests := []struct {
		name       string
		src        string
		wantOp     program.Operation
		wantLine   string
		wantLineNo int
		wantCol    int
		wantLen    int
		wantSubstr string
	}{
		{
			name:       "not call",
			src:        "x = 1.0;\nreturn not(x);\n",
			wantOp:     program.Operation_NOT,
			wantLine:   "return not(x);",
			wantLineNo: 2,
			wantCol:    8,
			wantLen:    6,
			wantSubstr: "functional `not(...)` is deprecated; use `!x` instead (or run `gsl fix`)",
		},
		{
			name:       "and call 2 args",
			src:        "a = 1.0;\nb = 2.0;\nreturn and(a, b);\n",
			wantOp:     program.Operation_AND,
			wantLine:   "return and(a, b);",
			wantLineNo: 3,
			wantCol:    8,
			wantLen:    9,
			wantSubstr: "functional `and(...)` is deprecated; use `&&` instead (or run `gsl fix`)",
		},
		{
			name:       "and call variadic 3 args",
			src:        "a = 1.0;\nb = 2.0;\nc = 3.0;\nreturn and(a, b, c);\n",
			wantOp:     program.Operation_AND,
			wantLine:   "return and(a, b, c);",
			wantLineNo: 4,
			wantCol:    8,
			wantLen:    12,
			wantSubstr: "functional `and(...)` is deprecated; use `&&` instead (or run `gsl fix`)",
		},
		{
			name:       "or call 2 args",
			src:        "a = 1.0;\nb = 0.0;\nreturn or(a, b);\n",
			wantOp:     program.Operation_OR,
			wantLine:   "return or(a, b);",
			wantLineNo: 3,
			wantCol:    8,
			wantLen:    8,
			wantSubstr: "functional `or(...)` is deprecated; use `||` instead (or run `gsl fix`)",
		},
		{
			name:       "or call variadic 3 args",
			src:        "a = 1.0;\nb = 0.0;\nc = 1.0;\nreturn or(a, b, c);\n",
			wantOp:     program.Operation_OR,
			wantLine:   "return or(a, b, c);",
			wantLineNo: 4,
			wantCol:    8,
			wantLen:    11,
			wantSubstr: "functional `or(...)` is deprecated; use `||` instead (or run `gsl fix`)",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			pkg, diags, err := parser2.Parse([]string{tc.src})
			require.NoError(t, err)
			require.NotNil(t, pkg)
			require.Equal(t, 1, len(diags))

			d := diags[0]
			assert.Equal(t, program.SeverityWarning, d.Severity)
			assert.Equal(t, tc.wantLine, d.Line)
			assert.Equal(t, tc.wantLineNo, d.LineNum)
			assert.Equal(t, tc.wantCol, d.Column)
			assert.Equal(t, tc.wantLen, d.Length)
			assert.Equal(t, tc.wantSubstr, d.Message)

			require.Equal(t, 1, len(pkg.Files[0].Returns))
			expr := pkg.Files[0].Returns[0].GetExpression()
			require.NotNil(t, expr)
			assert.Equal(t, tc.wantOp, expr.Operation)
		})
	}
}

func TestDeprecatedLogicalFunctionCalls_ScopesMultiLineAndMultiFile(t *testing.T) {
	t.Run("InsideNamedNestedAndMultipleAnonymousFunctions", func(t *testing.T) {
		src := `outer(a, b) {
	inner(c) {
		return not(c);
	}
	f1 = (x) { return and(x, a); }(b);
	f2 = (y) { return or(y, b); }(a);
	return inner(f1) + f2;
}
return outer(1.0, 0.0);
`
		pkg, diags, err := parser2.Parse([]string{src})
		require.NoError(t, err)
		require.NotNil(t, pkg)
		require.Equal(t, 3, len(diags))

		assert.Contains(t, diags[0].Message, "`not(...)`")
		assert.Equal(t, 3, diags[0].LineNum)
		assert.Contains(t, diags[1].Message, "`and(...)`")
		assert.Equal(t, 5, diags[1].LineNum)
		assert.Contains(t, diags[2].Message, "`or(...)`")
		assert.Equal(t, 6, diags[2].LineNum)

		// Verify the two anonymous functions in outer() got distinct generated names (__anon, __anon_2).
		outerFn := pkg.Files[0].FnTypes[0].Groups[0].Functions[0]
		anonNames := make([]string, 0, len(outerFn.FnTypes))
		for _, ft := range outerFn.FnTypes {
			if strings.HasPrefix(ft.Name, program.AnonFnPrefix) {
				anonNames = append(anonNames, ft.Name)
			}
		}
		assert.Equal(t, []string{program.AnonFnPrefix, program.AnonFnPrefix + "_2"}, anonNames)
	})

	t.Run("MultiLineSpanAndCRLF", func(t *testing.T) {
		src := "a = 1.0;\r\nb = 0.0;\r\nreturn and(\r\n  a,\r\n  b\r\n);\r\n"
		pkg, diags, err := parser2.Parse([]string{src})
		require.NoError(t, err)
		require.NotNil(t, pkg)
		require.Equal(t, 1, len(diags))

		d := diags[0]
		assert.Equal(t, "return and(", d.Line)
		assert.Equal(t, 3, d.LineNum)
		assert.Equal(t, 8, d.Column)
		assert.Equal(t, len("and("), d.Length)
	})

	t.Run("MultiFilePackage", func(t *testing.T) {
		file0 := "a = not(1.0);\n"
		file1 := "return or(a, 0.0);\n"
		pkg, diags, err := parser2.Parse([]string{file0, file1})
		require.NoError(t, err)
		require.NotNil(t, pkg)
		require.Equal(t, 2, len(diags))
		assert.Contains(t, diags[0].Message, "`not(...)`")
		assert.Contains(t, diags[1].Message, "`or(...)`")
	})

	t.Run("InvalidArityAndQualifiedCallReturnErrorWithoutSpuriousWarning", func(t *testing.T) {
		badCases := []string{
			"return not();\n",
			"return not(1, 2);\n",
			"return and(1);\n",
			"return or(1);\n",
			"import \"math\";\nreturn math.not(1);\n",
		}
		for _, src := range badCases {
			_, diags, err := parser2.Parse([]string{src})
			assert.Error(t, err)
			assert.Equal(t, 0, len(diags))
		}
	})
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

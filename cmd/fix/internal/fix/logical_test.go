package fix_test

import (
	"fmt"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/cmd/fix/internal/fix"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/parser"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
	"google.golang.org/protobuf/proto"
)

func TestLogicalFixer_Registry(t *testing.T) {
	logicalFixer, ok := fix.ByName("logical")
	require.True(t, ok)
	assert.Equal(t, "logical", logicalFixer.Name)
	assert.Equal(t, "replace legacy not(...), and(...), and or(...) calls with !, &&, and || operators", logicalFixer.Doc)
	assert.Contains(t, logicalFixer.Help, "Before:")
	assert.Contains(t, logicalFixer.Help, "After:")
}

func TestLogicalFixer_Conversions(t *testing.T) {
	logicalFixer, ok := fix.ByName("logical")
	require.True(t, ok)
	onlyLogical := []fix.Fixer{logicalFixer}

	tests := []struct {
		name        string
		in          string
		want        string
		wantChanged bool
	}{
		// --- not(...) basic & inner precedence ---
		{
			name:        "not on plain identifier",
			in:          "x = 1;\nreturn not(x);\n",
			want:        "x = 1;\nreturn !x;\n",
			wantChanged: true,
		},
		{
			name:        "not on numeric and scientific notation literals",
			in:          "return not(0.0) + not(1e-5);\n",
			want:        "return !0.0 + !1e-5;\n",
			wantChanged: true,
		},
		{
			name:        "not on function call and postfix accessors",
			in:          "return not(sphere(1)) + not(p.x) + not([1, 0][0]);\n",
			want:        "return !sphere(1) + !p.x + ![1, 0][0];\n",
			wantChanged: true,
		},
		{
			name:        "not on already parenthesized expression avoids double parens",
			in:          "return not((p.x > 0));\n",
			want:        "return !(p.x > 0);\n",
			wantChanged: true,
		},
		{
			name:        "not on comparison and arithmetic wraps argument",
			in:          "return not(p.x > 0) + not(p.y + 1);\n",
			want:        "return !(p.x > 0) + !(p.y + 1);\n",
			wantChanged: true,
		},
		{
			name:        "not on logical and ternary expressions wraps argument",
			in:          "a = not(p.x > 0 && p.y > 0);\nb = not(p.z > 0 ? 1 : 0);\nreturn a + b;\n",
			want:        "a = !(p.x > 0 && p.y > 0);\nb = !(p.z > 0 ? 1 : 0);\nreturn a + b;\n",
			wantChanged: true,
		},
		{
			name:        "not on unary minus and unary not wraps argument",
			in:          "return not(-p.x) + not(!p.y);\n",
			want:        "return !(-p.x) + !(!p.y);\n",
			wantChanged: true,
		},

		// --- not(...) outer context precedence ---
		{
			name:        "outer bang and unary minus wrap rewritten not",
			in:          "a = !not(p.x) + (-not(p.y)) + (1 - not(p.z));\nreturn -not(a);\n",
			want:        "a = !(!p.x) + (-(!p.y)) + (1 - !p.z);\nreturn -(!a);\n",
			wantChanged: true,
		},
		{
			name:        "postfix swizzle and index on not wrap rewritten not",
			in:          "v = [1, 0, 1];\nreturn not(v).x + not(v)[1];\n",
			want:        "v = [1, 0, 1];\nreturn (!v).x + (!v)[1];\n",
			wantChanged: true,
		},

		// --- and(...) & or(...) basic, variadic, trailing comma, multi-line ---
		{
			name:        "two-arg and variadic and/or",
			in:          "a = and(p.x > 0, p.y > 0);\nb = and(1, 2, 3);\nc = or(p.x < 0, p.y < 0, p.z < 0);\nreturn a + b + c;\n",
			want:        "a = p.x > 0 && p.y > 0;\nb = 1 && 2 && 3;\nc = p.x < 0 || p.y < 0 || p.z < 0;\nreturn a + b + c;\n",
			wantChanged: true,
		},
		{
			name:        "trailing commas and multi-line calls",
			in:          "ok = and(\n  p.x > 0,\n  p.y > 0,\n);\ninv = not(ok,);\nreturn inv;\n",
			want:        "ok = p.x > 0 && p.y > 0;\ninv = !ok;\nreturn inv;\n",
			wantChanged: true,
		},

		// --- and(...) & or(...) inner argument precedence ---
		{
			name:        "and wraps lower-precedence or and ternary arguments",
			in:          "a = and(p.x > 0 || p.y > 0, p.z > 0);\nb = and(p.x > 0 ? 1 : 0, p.y > 0);\nreturn a + b;\n",
			want:        "a = (p.x > 0 || p.y > 0) && p.z > 0;\nb = (p.x > 0 ? 1 : 0) && p.y > 0;\nreturn a + b;\n",
			wantChanged: true,
		},
		{
			name:        "or wraps ternary arguments but leaves && unwrapped",
			in:          "a = or(p.x > 0 && p.y > 0, p.z > 0 && p.x < 5);\nb = or(p.x > 0 ? 1 : 0, p.y > 0 ? 1 : 0);\nreturn a + b;\n",
			want:        "a = p.x > 0 && p.y > 0 || p.z > 0 && p.x < 5;\nb = (p.x > 0 ? 1 : 0) || (p.y > 0 ? 1 : 0);\nreturn a + b;\n",
			wantChanged: true,
		},
		{
			name:        "equality arguments in and/or need no extra parens",
			in:          "return and(p.x == 0, p.y != 1) + or(p.z == 2, p.x == 3);\n",
			want:        "return (p.x == 0 && p.y != 1) + (p.z == 2 || p.x == 3);\n",
			wantChanged: true,
		},

		// --- and(...) & or(...) outer context precedence ---
		{
			name:        "or adjacent to && wraps in parens while and adjacent to || does not",
			in:          "a = p.x > 0 && or(p.y > 0, p.z > 0);\nb = or(p.x > 0, p.y > 0) && p.z > 0;\nc = p.x > 0 || and(p.y > 0, p.z > 0);\nreturn a + b + c;\n",
			want:        "a = p.x > 0 && (p.y > 0 || p.z > 0);\nb = (p.x > 0 || p.y > 0) && p.z > 0;\nc = p.x > 0 || p.y > 0 && p.z > 0;\nreturn a + b + c;\n",
			wantChanged: true,
		},
		{
			name:        "equality arithmetic unary and postfix around and/or wrap in parens",
			in:          "a = and(p.x > 0, p.y > 0) == 1;\nb = 1 + or(p.x > 0, p.y > 0) * 2;\nc = !and(p.x > 0, p.y > 0) + (-or(p.x > 0, p.y > 0));\nv = [1, 0];\nd = and(v, v).x + or(v, v)[1];\nreturn a + b + c + d;\n",
			want:        "a = (p.x > 0 && p.y > 0) == 1;\nb = 1 + (p.x > 0 || p.y > 0) * 2;\nc = !(p.x > 0 && p.y > 0) + (-(p.x > 0 || p.y > 0));\nv = [1, 0];\nd = (v && v).x + (v || v)[1];\nreturn a + b + c + d;\n",
			wantChanged: true,
		},
		{
			name:        "ternary condition and branches do not add redundant parens",
			in:          "a = and(p.x > 0, p.y > 0) ? 1 : 0;\nb = p.z > 0 ? and(p.x > 0, p.y > 0) : or(p.x < 0, p.y < 0);\nc = (and(p.x > 0, p.y > 0));\nreturn a + b + c;\n",
			want:        "a = p.x > 0 && p.y > 0 ? 1 : 0;\nb = p.z > 0 ? p.x > 0 && p.y > 0 : p.x < 0 || p.y < 0;\nc = (p.x > 0 && p.y > 0);\nreturn a + b + c;\n",
			wantChanged: true,
		},

		// --- Nested calls ---
		{
			name:        "nested not(and(a > 0, or(b > 0, c > 0)))",
			in:          "return not(and(p.x > 0, or(p.y > 0, p.z > 0)));\n",
			want:        "return !(p.x > 0 && (p.y > 0 || p.z > 0));\n",
			wantChanged: true,
		},
		{
			name:        "nested not(not(x)) emits valid !(!x)",
			in:          "return not(not(p.x));\n",
			want:        "return !(!p.x);\n",
			wantChanged: true,
		},
		{
			name:        "deeply nested mixed logical calls",
			in:          "return or(and(not(p.x > 0), p.y > 0), not(or(p.z > 0, p.x == 0)));\n",
			want:        "return !(p.x > 0) && p.y > 0 || !(p.z > 0 || p.x == 0);\n",
			wantChanged: true,
		},

		// --- Non-targets & edge cases ---
		{
			name:        "leaves comments strings similar identifiers qualified calls and fn decls untouched",
			in:          "// not(a) and(b, c) or(d, e)\n/* not(x) and(y, z) */\ns = \"not(a) and(b, c) or(d, e)\";\nband(a, b) { return a + b; }\nfloorVal = floor(1.5);\nq = pkg.not(1) + pkg.and(1, 2) + pkg.or(1, 2);\nnot(x) { return x; }\nreturn band(floorVal, q);\n",
			want:        "// not(a) and(b, c) or(d, e)\n/* not(x) and(y, z) */\ns = \"not(a) and(b, c) or(d, e)\";\nband(a, b) { return a + b; }\nfloorVal = floor(1.5);\nq = pkg.not(1) + pkg.and(1, 2) + pkg.or(1, 2);\nnot(x) { return x; }\nreturn band(floorVal, q);\n",
			wantChanged: false,
		},
		{
			name:        "leaves invalid arity calls untouched",
			in:          "a = not();\nb = not(1, 2);\nc = and(1);\nd = or(1);\n",
			want:        "a = not();\nb = not(1, 2);\nc = and(1);\nd = or(1);\n",
			wantChanged: false,
		},
		{
			name:        "preserves CRLF line endings",
			in:          "x = 1;\r\nreturn and(not(x), or(x, 0));\r\n",
			want:        "x = 1;\r\nreturn !x && (x || 0);\r\n",
			wantChanged: true,
		},
		{
			name:        "preserves line comments inside multi-line calls without swallowing operators or parens",
			in:          "a = not(\n  // keep comment\n  p.x > 0 // trailing comment\n);\nb = and(\n  // first check\n  p.x > 0, // x ok\n  // second check\n  p.y > 0 || p.z > 0\n);\nreturn a + b;\n",
			want:        "a = !(\n  // keep comment\n  p.x > 0 // trailing comment\n);\nb = \n  // first check\n  p.x > 0 && // x ok\n  // second check\n  (p.y > 0 || p.z > 0);\nreturn a + b;\n",
			wantChanged: true,
		},
		{
			name:        "handles leading-dot floats escaped strings annotations <=> and malformed partial syntax",
			in:          "s = \"escaped \\\"not(1)\\\"\";\na = not(.5) + (and(@range(0, 1) p.x, p.y * 2 - 1) <=> or(p.x / 2, p.y % 3));\nreturn a;\n",
			want:        "s = \"escaped \\\"not(1)\\\"\";\na = !.5 + (((@range(0, 1) p.x) && p.y * 2 - 1) <=> (p.x / 2 || p.y % 3));\nreturn a;\n",
			wantChanged: true,
		},
		{
			name:        "leaves unclosed parens and empty comma slots untouched without error",
			in:          "a = not(x;\nb = and(1, , 2);\nc = and(1, [2);\n",
			want:        "a = not(x;\nb = and(1, , 2);\nc = and(1, [2);\n",
			wantChanged: false,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got, changed, err := fix.Apply(tc.in, onlyLogical)
			require.NoError(t, err)
			assert.Equal(t, tc.wantChanged, changed)
			assert.Equal(t, tc.want, got)

			// Verify strict idempotency on second pass.
			got2, changed2, err2 := fix.Apply(got, onlyLogical)
			require.NoError(t, err2)
			assert.False(t, changed2)
			assert.Equal(t, got, got2)
		})
	}
}

func TestLogicalFixer_CombinedWithSceneFixer(t *testing.T) {
	in := "// Scene Size: 20\nx = not(p.x > 0);\nreturn and(x, or(p.y > 0, p.z > 0)) ? sphere(1) : sphere(2);\n"
	want := "@scene(20)\nx = !(p.x > 0);\nreturn x && (p.y > 0 || p.z > 0) ? sphere(1) : sphere(2);\n"

	got, changed, err := fix.Apply(in, nil)
	require.NoError(t, err)
	assert.True(t, changed)
	assert.Equal(t, want, got)

	res, err := parser.ParsePackage([]string{got})
	require.NoError(t, err)
	assert.Equal(t, 0, len(res.Diagnostics))
}

func TestLogicalFixer_SemanticAndASTEquivalence(t *testing.T) {
	programs := []string{
		"@scene(20)\nreturn not(p.x);\n",
		"@scene(20)\nreturn not(p.x > 0);\n",
		"@scene(20)\nreturn not(not(p.x > 0));\n",
		"@scene(20)\nreturn !not(p.x) + (-not(p.y)) + (1 - not(p.z));\n",
		"@scene(20)\nv = [p.x, p.y, p.z];\nreturn not(v).x + and(v, v)[1] + or(v, v).z;\n",
		"@scene(20)\nreturn not(and(p.x > 0, or(p.y > 0, p.z > 0)));\n",
		"@scene(20)\nreturn and(or(p.x > 0, p.y > 0), p.z > 0 ? 1 : 0, not(p.x == 2));\n",
		"@scene(20)\nreturn (or(p.x > 0, p.y > 0) == 1) && (1 + and(p.y > 0, p.z > 0) * 2 > 1);\n",
		"@scene(20)\nf(a, b, c) {\n  return or(and(not(a), b), and(a, not(c)));\n}\nreturn f(p.x > 0, p.y > 0, p.z > 0);\n",
		"@scene(20)\na = not(\n  // keep comment\n  p.x > 0 // trailing comment\n);\nb = and(\n  // first check\n  p.x > 0, // x ok\n  // second check\n  p.y > 0 || p.z > 0 // z ok\n);\nreturn -not(a + b);\n",
		"@scene(20)\na = not(.5) + (and(@direction([0, 0, 0]) [1, 0, 0], p).x <=> or(p.x / 2, p.y % 3));\nreturn a;\n",
	}

	for i, orig := range programs {
		t.Run(fmt.Sprintf("AST_%d", i), func(t *testing.T) {
			beforeRes, err := parser.ParsePackage([]string{orig})
			require.NoError(t, err)
			require.True(t, len(beforeRes.Diagnostics) > 0, "expected deprecation warnings before fix")

			fixed, changed, err := fix.Apply(orig, nil)
			require.NoError(t, err)
			require.True(t, changed)

			afterRes, err := parser.ParsePackage([]string{fixed})
			require.NoError(t, err)
			assert.Equal(t, 0, len(afterRes.Diagnostics), "expected zero diagnostics after fix for:\n%s", fixed)

			stripPkgLocations(beforeRes.Package)
			stripPkgLocations(afterRes.Package)
			assert.True(t, proto.Equal(beforeRes.Package, afterRes.Package),
				"AST mismatch after fix!\nbefore:\n%s\nafter:\n%s", orig, fixed)

			asmAfter, err := assembler.Assemble([]string{fixed})
			require.NoError(t, err)
			assert.Equal(t, 0, len(asmAfter.Diagnostics))
		})
	}

	// Exhaustive truth-table evaluation check across all 16 boolean combinations of (a, b, c, d),
	// including nested associative calls `and(a, and(b, c))` and `or(a, or(b, c))`.
	exprs := []string{
		"not(and(a, or(b, c)))",
		"and(a, and(b, c), not(d))",
		"or(a, or(b, and(c, not(d))))",
		"1 + and(or(a, b), c ? d : not(a)) * 3 - not(not(b))",
		"(or(a, b) == and(c, d)) ? not(a) : and(b, or(c, d))",
	}
	vals := []float64{0.0, 1.0}
	for _, expr := range exprs {
		for _, a := range vals {
			for _, b := range vals {
				for _, c := range vals {
					for _, d := range vals {
						origSrc := fmt.Sprintf("@scene(10)\na = %g; b = %g; c = %g; d = %g;\nreturn %s;\n", a, b, c, d, expr)
						fixedSrc, changed, err := fix.Apply(origSrc, nil)
						require.NoError(t, err)
						require.True(t, changed)

						beforeAsm, err := assembler.Assemble([]string{origSrc})
						require.NoError(t, err)
						afterAsm, err := assembler.Assemble([]string{fixedSrc})
						require.NoError(t, err)
						assert.Equal(t, 0, len(afterAsm.Diagnostics))

						gotBefore := beforeAsm.Program.Primary.Files[0].Returns[0].GetValue()
						gotAfter := afterAsm.Program.Primary.Files[0].Returns[0].GetValue()
						assert.Equal(t, gotBefore, gotAfter, "value mismatch for %s at (%g,%g,%g,%g) -> %s", expr, a, b, c, d, fixedSrc)
					}
				}
			}
		}
	}
}

func stripPkgLocations(pkg *program.Package) {
	if pkg.Scene != nil {
		pkg.Scene.Start = nil
		pkg.Scene.End = nil
	}
	for _, f := range pkg.Files {
		f.Source = ""
		for _, a := range f.Assignments {
			stripAssignmentLocations(a)
		}
		for _, ft := range f.FnTypes {
			stripFnTypeLocations(ft)
		}
		for _, r := range f.Returns {
			stripOperandLocations(r)
		}
	}
}

func stripAssignmentLocations(a *program.Assignment) {
	a.Start = nil
	a.End = nil
	if a.Range != nil {
		a.Range.Start = nil
		a.Range.End = nil
		stripOperandLocations(a.Range.Min)
		stripOperandLocations(a.Range.Max)
		stripOperandLocations(a.Range.Period)
	}
	for _, v := range a.Variables {
		for _, p := range v.Properties {
			p.Start = nil
			p.End = nil
			stripOperandLocations(p.Expression)
		}
	}
	stripOperandLocations(a.Expression)
}

func stripFnTypeLocations(ft *program.FnType) {
	for _, g := range ft.Groups {
		for _, fn := range g.Functions {
			for _, p := range fn.Parameters {
				p.Start = nil
				if p.Range != nil {
					p.Range.Start = nil
					p.Range.End = nil
					stripOperandLocations(p.Range.Min)
					stripOperandLocations(p.Range.Max)
					stripOperandLocations(p.Range.Period)
				}
			}
			for _, a := range fn.Assignments {
				stripAssignmentLocations(a)
			}
			for _, nested := range fn.FnTypes {
				stripFnTypeLocations(nested)
			}
			for _, r := range fn.Returns {
				stripOperandLocations(r)
			}
		}
	}
}

func stripOperandLocations(op *program.Operand) {
	if op == nil {
		return
	}
	op.Start = nil
	op.End = nil
	if expr := op.GetExpression(); expr != nil {
		for _, child := range expr.Operands {
			stripOperandLocations(child)
		}
	}
	if fc := op.GetFnCall(); fc != nil {
		for _, arg := range fc.Arguments {
			stripOperandLocations(arg)
		}
	}
}

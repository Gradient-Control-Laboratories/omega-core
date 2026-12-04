package fix_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/cmd/fix/internal/fix"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

func TestOperatorsFixer_Registry(t *testing.T) {
	opFixer, ok := fix.ByName("operators")
	require.True(t, ok)
	assert.Equal(t, "operators", opFixer.Name)
	assert.Contains(t, opFixer.Doc, "neg")
	assert.Contains(t, opFixer.Help, "Before:")
	assert.Contains(t, opFixer.Help, "After:")
}

func TestOperatorsFixer_Conversions(t *testing.T) {
	opFixer, ok := fix.ByName("operators")
	require.True(t, ok)
	onlyOperators := []fix.Fixer{opFixer}

	tests := []struct {
		name        string
		in          string
		want        string
		wantChanged bool
	}{
		// --- neg(...) basic & inner precedence ---
		{
			name:        "neg on identifier, literal, postfix, and call",
			in:          "a = neg(x) + neg(1.5) + neg(p.x) + neg(sphere(1)) + neg([1, 2][0]);\nreturn a;\n",
			want:        "a = -x + -1.5 + -p.x + -sphere(1) + -[1, 2][0];\nreturn a;\n",
			wantChanged: true,
		},
		{
			name:        "neg on already parenthesized expression avoids double parens",
			in:          "return neg((a + b));\n",
			want:        "return -(a + b);\n",
			wantChanged: true,
		},
		{
			name:        "neg on additive, multiplicative, comparison, and ternary wraps argument",
			in:          "a = neg(x + y);\nb = neg(x * y);\nc = neg(x > 0 ? 1 : 0);\nreturn a + b + c;\n",
			want:        "a = -(x + y);\nb = -(x * y);\nc = -(x > 0 ? 1 : 0);\nreturn a + b + c;\n",
			wantChanged: true,
		},
		{
			name:        "neg on unary minus, unary not, and nested neg wraps cleanly",
			in:          "a = neg(-x);\nb = neg(!x);\nc = neg(neg(x));\nreturn a + b + c;\n",
			want:        "a = -(-x);\nb = -(!x);\nc = -(-x);\nreturn a + b + c;\n",
			wantChanged: true,
		},
		{
			name:        "neg in outer prefix, binary minus, and postfix contexts",
			in:          "a = -neg(x);\nb = !neg(x);\nc = 1 - neg(x);\nd = neg(v).x + neg(v)[0];\nreturn a + b + c + d;\n",
			want:        "a = -(-x);\nb = !(-x);\nc = 1 - (-x);\nd = (-v).x + (-v)[0];\nreturn a + b + c + d;\n",
			wantChanged: true,
		},

		// --- add, sub, mul, div, mod basic & variadic ---
		{
			name:        "two-arg and variadic arithmetic and mod",
			in:          "a = add(x, y, z);\nb = sub(x, y, z);\nc = mul(x, y, z);\nd = div(x, y, z);\ne = mod(x, y);\nreturn a + b + c + d + e;\n",
			want:        "a = x + y + z;\nb = x - y - z;\nc = x * y * z;\nd = x / y / z;\ne = x % y;\nreturn a + b + c + d + e;\n",
			wantChanged: true,
		},

		// --- inner child precedence & non-associativity ---
		{
			name:        "non-associative right operands of sub, div, mod are parenthesized",
			in:          "a = sub(x, y + z);\nb = sub(x, y - z);\nc = div(x, y * z);\nd = div(x, y / z);\ne = mod(x, y % z);\nf = mod(x, y * z);\nreturn a + b + c + d + e + f;\n",
			want:        "a = x - (y + z);\nb = x - (y - z);\nc = x / (y * z);\nd = x / (y / z);\ne = x % (y % z);\nf = x % (y * z);\nreturn a + b + c + d + e + f;\n",
			wantChanged: true,
		},
		{
			name:        "sub with unary minus right operand avoids double minus",
			in:          "return sub(x, -y);\n",
			want:        "return x - (-y);\n",
			wantChanged: true,
		},
		{
			name:        "mul, div, mod wrap additive children",
			in:          "a = mul(x + 1, y - 2);\nb = div(x + 1, y + 2);\nc = mod(x + 1, y + 2);\nreturn a + b + c;\n",
			want:        "a = (x + 1) * (y - 2);\nb = (x + 1) / (y + 2);\nc = (x + 1) % (y + 2);\nreturn a + b + c;\n",
			wantChanged: true,
		},
		{
			name:        "add and sub wrap lower-precedence children (comparison/ternary)",
			in:          "a = add(x > 0 ? 1 : 2, y == 0);\nreturn a;\n",
			want:        "a = (x > 0 ? 1 : 2) + (y == 0);\nreturn a;\n",
			wantChanged: true,
		},

		// --- outer context precedence & non-associativity ---
		{
			name:        "outer non-associative left operators wrap equal-precedence rewritten calls",
			in:          "a = 1 - add(x, y);\nb = 1 - sub(x, y);\nc = 1 / mul(x, y);\nd = 1 / div(x, y);\ne = 1 % mod(x, y);\nf = 1 * add(x, y);\ng = add(x, y) * 2;\nreturn a + b + c + d + e + f + g;\n",
			want:        "a = 1 - (x + y);\nb = 1 - (x - y);\nc = 1 / (x * y);\nd = 1 / (x / y);\ne = 1 % (x % y);\nf = 1 * (x + y);\ng = (x + y) * 2;\nreturn a + b + c + d + e + f + g;\n",
			wantChanged: true,
		},

		// --- nested combinations ---
		{
			name:        "nested arithmetic and negation calls",
			in:          "return add(mul(a, neg(b)), div(sub(c, d), mod(e, f)));\n",
			want:        "return a * -b + (c - d) / (e % f);\n",
			wantChanged: true,
		},

		// --- comments, strings, qualified calls, declarations, invalid arity ---
		{
			name:        "ignores comments, strings, qualified calls, declarations, and invalid arity",
			in:          "// neg(a) add(b, c)\n/* mul(x, y) */\ns = \"neg(a) mod(b, c)\";\nneg(x) { return x; }\nq = pkg.neg(1) + pkg.add(1, 2) + pkg.mod(3, 2);\nr = neg() + add(1) + mod(1);\nreturn q + r;\n",
			want:        "// neg(a) add(b, c)\n/* mul(x, y) */\ns = \"neg(a) mod(b, c)\";\nneg(x) { return x; }\nq = pkg.neg(1) + pkg.add(1, 2) + pkg.mod(3, 2);\nr = neg() + add(1) + mod(1);\nreturn q + r;\n",
			wantChanged: false,
		},
		{
			name:        "preserves inline comments inside calls",
			in:          "a = add(\n  x, // first\n  y  // second\n);\nreturn a;\n",
			want:        "a = x + // first\n  y  // second\n;\nreturn a;\n",
			wantChanged: true,
		},
		{
			name:        "CRLF line endings preserved",
			in:          "a = neg(x);\r\nreturn add(a, 1);\r\n",
			want:        "a = -x;\r\nreturn a + 1;\r\n",
			wantChanged: true,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got, changed, err := fix.Apply(tc.in, onlyOperators)
			require.NoError(t, err)
			assert.Equal(t, tc.wantChanged, changed)
			assert.Equal(t, tc.want, got)

			// Idempotency check
			got2, changed2, err := fix.Apply(got, onlyOperators)
			require.NoError(t, err)
			assert.False(t, changed2)
			assert.Equal(t, got, got2)
		})
	}
}

func TestOperatorsFixer_CombinedWithLogical(t *testing.T) {
	opFixer, ok := fix.ByName("operators")
	require.True(t, ok)
	logicalFixer, ok := fix.ByName("logical")
	require.True(t, ok)

	in := "a = not(and(add(p.x, neg(1)) > 0, mod(p.y, 2) == 0));\nreturn a;\n"
	want := "a = !(p.x + -1 > 0 && p.y % 2 == 0);\nreturn a;\n"

	got, changed, err := fix.Apply(in, []fix.Fixer{logicalFixer, opFixer})
	require.NoError(t, err)
	assert.True(t, changed)
	assert.Equal(t, want, got)
}

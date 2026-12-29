package fix_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/cmd/fix/internal/fix"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/parser"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func TestTreatmentFixer_RegistryAndOrder(t *testing.T) {
	f, ok := fix.ByName("treatment")
	require.True(t, ok)
	assert.Equal(t, "treatment", f.Name)
	assert.True(t, f.Doc != "")
	assert.True(t, f.Help != "")

	// All token/text-based fixers must precede parser-dependent fixers
	// (scene, range, stdlib) in fix.All().
	parserBased := map[string]bool{
		"scene":  true,
		"range":  true,
		"stdlib": true,
	}
	seenParserBased := false
	for _, entry := range fix.All() {
		if parserBased[entry.Name] {
			seenParserBased = true
			continue
		}
		assert.False(t, seenParserBased, "token-based fixer %q must be registered before parser-dependent fixers", entry.Name)
	}
	assert.True(t, seenParserBased)
}

func TestTreatmentFixer_Conversions(t *testing.T) {
	f, ok := fix.ByName("treatment")
	require.True(t, ok)

	tests := []struct {
		name        string
		in          string
		want        string
		wantChanged bool
	}{
		{
			name:        "single-line function declaration",
			in:          "@surface turned(baseMaterial, @color baseColor, @frame frame) {\n  return baseMaterial;\n}\n",
			want:        "@treatment turned(baseMaterial, @color baseColor, @frame frame) {\n  return baseMaterial;\n}\n",
			wantChanged: true,
		},
		{
			name:        "multi-line function declaration",
			in:          "@surface\nblasted(m, @color c) {\n  return m;\n}\n",
			want:        "@treatment\nblasted(m, @color c) {\n  return m;\n}\n",
			wantChanged: true,
		},
		{
			name:        "comment between @surface and function name",
			in:          "@surface /* preset */ ground(m) {\n  return m;\n}\n@surface // line comment\nlapped(m) {\n  return m;\n}\n",
			want:        "@treatment /* preset */ ground(m) {\n  return m;\n}\n@treatment // line comment\nlapped(m) {\n  return m;\n}\n",
			wantChanged: true,
		},
		{
			name: "stacked annotations before and after @surface",
			in: "@deprecated(\"use brushed\")\n@surface\nturned(m) {\n  return m;\n}\n" +
				"@surface\n@deprecated(\"use brushed\")\nfaced(m) {\n  return m;\n}\n",
			want: "@deprecated(\"use brushed\")\n@treatment\nturned(m) {\n  return m;\n}\n" +
				"@treatment\n@deprecated(\"use brushed\")\nfaced(m) {\n  return m;\n}\n",
			wantChanged: true,
		},
		{
			name:        "preserves PR 273 @surface variable assignments",
			in:          "@surface low = p.z + 10;\n@surface\nhousing = boxCentered([0, 0, 0], [10, 10, 10]);\n@surface /* keep */ a = 1;\n@surface x, y = pair();\nreturn housing;\n",
			want:        "@surface low = p.z + 10;\n@surface\nhousing = boxCentered([0, 0, 0], [10, 10, 10]);\n@surface /* keep */ a = 1;\n@surface x, y = pair();\nreturn housing;\n",
			wantChanged: false,
		},
		{
			name:        "mixed file renames only function declaration and preserves variable assignment",
			in:          "@surface\nhousing = sphere(10);\n\n@surface turned(m, @color c) {\n  return m;\n}\n\nreturn housing;\n",
			want:        "@surface\nhousing = sphere(10);\n\n@treatment turned(m, @color c) {\n  return m;\n}\n\nreturn housing;\n",
			wantChanged: true,
		},
		{
			name:        "preserves comments and string literals",
			in:          "// @surface turned(m) { return m; }\n/* @surface faced(m) { return m; } */\ns = \"@surface ground(m) { return m; }\";\nreturn sphere(1);\n",
			want:        "// @surface turned(m) { return m; }\n/* @surface faced(m) { return m; } */\ns = \"@surface ground(m) { return m; }\";\nreturn sphere(1);\n",
			wantChanged: false,
		},
		{
			name:        "preserves nested function at brace depth > 0",
			in:          "outer(x) {\n  @surface inner(m) { return m; }\n  return inner(x);\n}\nreturn outer(1);\n",
			want:        "outer(x) {\n  @surface inner(m) { return m; }\n  return inner(x);\n}\nreturn outer(1);\n",
			wantChanged: false,
		},
		{
			name:        "preserves parameter annotation",
			in:          "coated(@surface m) {\n  return m;\n}\nreturn sphere(1);\n",
			want:        "coated(@surface m) {\n  return m;\n}\nreturn sphere(1);\n",
			wantChanged: false,
		},
		{
			name:        "preserves @surface with arguments",
			in:          "@surface(4) coated(m) {\n  return m;\n}\nreturn sphere(1);\n",
			want:        "@surface(4) coated(m) {\n  return m;\n}\nreturn sphere(1);\n",
			wantChanged: false,
		},
		{
			name:        "preserves keywords, malformed call, and non-adjacent @ surface",
			in:          "@surface return(1) { return 1; }\n@surface audio(1) { return 1; }\n@surface import(1) { return 1; }\n@surface foo(1);\n@ surface turned(m) { return m; }\n",
			want:        "@surface return(1) { return 1; }\n@surface audio(1) { return 1; }\n@surface import(1) { return 1; }\n@surface foo(1);\n@ surface turned(m) { return m; }\n",
			wantChanged: false,
		},
		{
			name:        "preserves CRLF line endings",
			in:          "@surface turned(m) {\r\n  return m;\r\n}\r\n",
			want:        "@treatment turned(m) {\r\n  return m;\r\n}\r\n",
			wantChanged: true,
		},
		{
			name:        "idempotent on already-migrated file",
			in:          "@treatment turned(m) {\n  return m;\n}\n",
			want:        "@treatment turned(m) {\n  return m;\n}\n",
			wantChanged: false,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, changed, err := fix.Apply(tt.in, []fix.Fixer{f})
			require.NoError(t, err)
			assert.Equal(t, tt.wantChanged, changed)
			assert.Equal(t, tt.want, got)

			// Second pass must always be a no-op.
			got2, changed2, err := fix.Apply(got, []fix.Fixer{f})
			require.NoError(t, err)
			assert.False(t, changed2)
			assert.Equal(t, got, got2)
		})
	}
}

func TestTreatmentFixer_SinglePassIntegrationWithRange(t *testing.T) {
	legacy := `r = 5;
r.min = 1;
r.max = 10;

@surface turned(baseMaterial, @color baseColor, @frame frame) {
  return baseMaterial;
}

return sphere(r);
`
	// Legacy @surface on a function declaration fails parsing before gsl fix.
	_, err := parser.ParsePackage([]string{legacy})
	require.Error(t, err)

	// A single gsl fix pass with all default fixers must migrate both
	// @surface -> @treatment and .min/.max -> @range(1, 10).
	fixed, changed, err := fix.Apply(legacy, nil)
	require.NoError(t, err)
	assert.True(t, changed)
	assert.Contains(t, fixed, "@range(1, 10) r = 5;")
	assert.Contains(t, fixed, "@treatment turned(baseMaterial, @color baseColor, @frame frame)")

	// The migrated file parses cleanly with both Range and Treatment populated.
	res, err := parser.ParsePackage([]string{fixed})
	require.NoError(t, err)
	require.Equal(t, 1, len(res.Package.Files))
	file := res.Package.Files[0]
	require.Equal(t, 1, len(file.Assignments))
	assert.True(t, file.Assignments[0].Range != nil)
	require.Equal(t, 1, len(file.FnTypes))
	fn := file.FnTypes[0].Groups[0].Functions[0]
	assert.Equal(t, program.TreatmentKind_TREATMENT_PRESET, fn.GetTreatment().GetKind())
}

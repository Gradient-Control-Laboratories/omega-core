package fix_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/cmd/fix/internal/fix"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

// A rewrite to a package prefix must not land on a name the file already
// uses for a variable: a call through the variable is not a call into the
// package, so the fixer reports it and leaves the file unchanged.
func TestPackagePrefixFixers_ReportShadowedName(t *testing.T) {
	tests := []struct {
		name     string
		fixer    string
		in       string
		wantLine int
		wantName string
	}{
		{
			name:     "texture to pattern, variable declared first",
			fixer:    "texture",
			in:       "pattern = max(skinned, ring);\nc = texture.fadeDetail(1.0);\n",
			wantLine: 1,
			wantName: `"pattern"`,
		},
		{
			name:     "texture to pattern, variable declared after the call",
			fixer:    "texture",
			in:       "m = texture.mask(d, 0, 0.5);\n\npattern = m;\n",
			wantLine: 3,
			wantName: `"pattern"`,
		},
		{
			name:     "texture to pattern, plain import",
			fixer:    "texture",
			in:       "import \"texture\";\npattern = 1.0;\nm = texture.mask(d, 0, 0.5);\n",
			wantLine: 2,
			wantName: `"pattern"`,
		},
		{
			name:     "texture to pattern, dot import",
			fixer:    "texture",
			in:       "import . \"texture\";\npattern = 1.0;\nreturn sphere(1);\n",
			wantLine: 2,
			wantName: `"pattern"`,
		},
		{
			name:     "texture to pattern, aliased import using both halves adds a pattern import",
			fixer:    "texture",
			in:       "import tex \"texture\";\npattern = 1.0;\nm = tex.mask(d, 0, 0.5);\nc = tex.paint(d, 0, 0.5, a, b);\n",
			wantLine: 2,
			wantName: `"pattern"`,
		},
		{
			name:     "map to domain",
			fixer:    "domain",
			in:       "domain = 1.0;\nreturn remap(sphere(1), map.rotateXY(p, 0.5));\n",
			wantLine: 1,
			wantName: `"domain"`,
		},
		{
			name:     "map to domain, plain import",
			fixer:    "domain",
			in:       "import \"map\";\ndomain = 1.0;\nreturn sphere(1);\n",
			wantLine: 2,
			wantName: `"domain"`,
		},
		{
			name:     "map to domain, import map",
			fixer:    "domain",
			in:       "import map \"map\";\nreturn remap(sphere(1), map.rotateXY(p, 0.5)) + domain;\n",
			wantLine: 2,
			wantName: `"domain"`,
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := mustFixer(t, tt.fixer)
			got, changed, notes, err := fix.ApplyWithNotes(tt.in, []fix.Fixer{f})
			require.NoError(t, err)
			assert.False(t, changed)
			assert.Equal(t, tt.in, got)
			require.Equal(t, 1, len(notes))
			assert.Equal(t, tt.wantLine, notes[0].Line)
			assert.True(t, strings.Contains(notes[0].Message, tt.wantName),
				"note does not name the variable: %s", notes[0].Message)
			assert.True(t, strings.Contains(notes[0].Message, tt.fixer+" fixer left this file unchanged"),
				"note does not name the fixer: %s", notes[0].Message)
		})
	}
}

// The check is about the name the rewrite introduces. Where the file reaches
// the package by another name, or already reaches it by the new one, the
// rewrite is as before and nothing is reported.
func TestPackagePrefixFixers_ShadowCheckLeavesSafeRewritesAlone(t *testing.T) {
	tests := []struct {
		name  string
		fixer string
		in    string
		want  string
	}{
		{
			name:  "texture: material/texture only introduces no pattern name",
			fixer: "texture",
			in:    "import \"texture\";\npattern = 1.0;\nc = texture.paint(d, 0, 0.5, a, b);\n",
			want:  "import \"material/texture\";\npattern = 1.0;\nc = texture.paint(d, 0, 0.5, a, b);\n",
		},
		{
			name:  "texture: an alias that keeps its name introduces no pattern name",
			fixer: "texture",
			in:    "import tex \"texture\";\npattern = 1.0;\nm = tex.mask(d, 0, 0.5);\n",
			want:  "import tex \"pattern\";\npattern = 1.0;\nm = tex.mask(d, 0, 0.5);\n",
		},
		{
			name:  "texture: pattern as an existing qualifier is not a variable",
			fixer: "texture",
			in:    "import \"pattern\";\ns = pattern.fadeDetail(0.5);\nm = texture.mask(d, 0, 0.5);\n",
			want:  "import \"pattern\";\ns = pattern.fadeDetail(0.5);\nm = pattern.mask(d, 0, 0.5);\n",
		},
		{
			name:  "texture: pattern as a member name is not a variable",
			fixer: "texture",
			in:    "x = obj.pattern;\nm = texture.mask(d, 0, 0.5);\n",
			want:  "x = obj.pattern;\nm = pattern.mask(d, 0, 0.5);\n",
		},
		{
			name:  "domain: an alias introduces no domain name",
			fixer: "domain",
			in:    "import m \"map\";\ndomain = 1.0;\nreturn m.rotateXY(p, 0.5);\n",
			want:  "import m \"domain\";\ndomain = 1.0;\nreturn m.rotateXY(p, 0.5);\n",
		},
		{
			name:  "domain: a dot import introduces no domain name",
			fixer: "domain",
			in:    "import . \"map\";\ndomain = 1.0;\nreturn rotateXY(p, 0.5);\n",
			want:  "import . \"domain\";\ndomain = 1.0;\nreturn rotateXY(p, 0.5);\n",
		},
		{
			name:  "domain: domain as an existing qualifier is not a variable",
			fixer: "domain",
			in:    "return domain.scaleXY(map.rotateXY(p, 0.5), 2);\n",
			want:  "return domain.scaleXY(domain.rotateXY(p, 0.5), 2);\n",
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, changed, notes, err := fix.ApplyWithNotes(tt.in, []fix.Fixer{mustFixer(t, tt.fixer)})
			require.NoError(t, err)
			assert.True(t, changed)
			assert.Equal(t, tt.want, got)
			assert.Equal(t, 0, len(notes))
		})
	}
}

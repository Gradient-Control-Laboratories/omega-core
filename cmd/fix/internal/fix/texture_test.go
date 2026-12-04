package fix_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/cmd/fix/internal/fix"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

func TestTextureFixer_Registry(t *testing.T) {
	f, ok := fix.ByName("texture")
	require.True(t, ok)
	assert.True(t, f.Doc != "")
	assert.True(t, f.Help != "")
}

func TestTextureFixer_Conversions(t *testing.T) {
	tests := []struct {
		name string
		in   string
		want string
	}{
		{
			name: "implicit mixed pattern and material/texture calls",
			in:   "m = texture.mask(d, 0, 0.5);\nc = texture.paint(d, 0, 0.5, a, b);\ns = texture.fadeDetail(0.5);\n",
			want: "m = pattern.mask(d, 0, 0.5);\nc = texture.paint(d, 0, 0.5, a, b);\ns = pattern.fadeDetail(0.5);\n",
		},
		{
			name: "plain import with pattern symbols only",
			in:   "import \"texture\";\nm = texture.mask(d, 0, 0.5);\n",
			want: "import \"pattern\";\nm = pattern.mask(d, 0, 0.5);\n",
		},
		{
			name: "plain import with material/texture symbols only",
			in:   "import \"texture\";\nc = texture.paint(d, 0, 0.5, a, b);\n",
			want: "import \"material/texture\";\nc = texture.paint(d, 0, 0.5, a, b);\n",
		},
		{
			name: "plain import with both splits into two imports",
			in:   "import \"texture\";\nm = texture.mask(d, 0, 0.5);\nc = texture.paintMaterial(d, 0, 0.5, a, b);\n",
			want: "import \"pattern\";\nimport \"material/texture\";\nm = pattern.mask(d, 0, 0.5);\nc = texture.paintMaterial(d, 0, 0.5, a, b);\n",
		},
		{
			name: "aliased import with pattern symbols only keeps alias",
			in:   "import tex \"texture\";\nm = tex.mask(d, 0, 0.5);\n",
			want: "import tex \"pattern\";\nm = tex.mask(d, 0, 0.5);\n",
		},
		{
			name: "aliased import with both rewrites pattern calls and adds pattern import",
			in:   "import tex \"texture\";\nm = tex.mask(d, 0, 0.5);\nc = tex.paint(d, 0, 0.5, a, b);\n",
			want: "import tex \"material/texture\";\nimport \"pattern\";\nm = pattern.mask(d, 0, 0.5);\nc = tex.paint(d, 0, 0.5, a, b);\n",
		},
		{
			name: "dot import splits into both dot imports",
			in:   "import . \"texture\";\nm = mask(d, 0, 0.5);\n",
			want: "import . \"pattern\";\nimport . \"material/texture\";\nm = mask(d, 0, 0.5);\n",
		},
		{
			name: "CRLF line endings preserved",
			in:   "import \"texture\";\r\nm = texture.mask(d, 0, 0.5);\r\nc = texture.paint(d, 0, 0.5, a, b);\r\n",
			want: "import \"pattern\";\r\nimport \"material/texture\";\r\nm = pattern.mask(d, 0, 0.5);\r\nc = texture.paint(d, 0, 0.5, a, b);\r\n",
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			f := mustFixer(t, "texture")
			got, changed, err := fix.Apply(tt.in, []fix.Fixer{f})
			require.NoError(t, err)
			assert.True(t, changed)
			assert.Equal(t, tt.want, got)

			// Idempotent on second pass.
			got2, changed2, err := fix.Apply(got, []fix.Fixer{f})
			require.NoError(t, err)
			assert.False(t, changed2)
			assert.Equal(t, got, got2)
		})
	}
}

func TestTextureFixer_LeavesMaterialTextureAndOthersAlone(t *testing.T) {
	for _, src := range []string{
		// Already valid material/texture calls.
		"c = texture.paint(d, 0, 0.5, a, b);\nm = texture.paintMaterial(d, 0, 0.5, m1, m2);\n",
		"import \"material/texture\";\nr = texture.reliefRoughness(0.3, 0.1, 1.0);\n",
		// Comments and strings.
		"// texture.mask is old\nreturn sphere(1);\n",
		"/* texture.fadeDetail */ return sphere(1);\n",
		"t = text(\"texture.mask\");\nreturn t;\n",
		// Another package imported under the name texture.
		"import texture \"custom/pkg\";\nreturn texture.mask(1);\n",
		// Property access on a member named texture.
		"x = obj.texture.mask;\n",
	} {
		got, changed, err := fix.Apply(src, []fix.Fixer{mustFixer(t, "texture")})
		require.NoError(t, err)
		assert.False(t, changed)
		assert.Equal(t, src, got)
	}
}

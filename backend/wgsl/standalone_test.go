package wgsl

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	assemblersource "github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

const standaloneSliders = `@scene(60)
@range(1, 10) r = 5;
@range(1, 4) h = 2.5;
return max(length(p) - r, abs(p.z) - h);`

func standaloneOf(t *testing.T, src string, manager assemblersource.Manager) (string, error) {
	t.Helper()
	res, err := assembler.Assemble([]string{src}, assembler.SourceManager(manager))
	require.NoError(t, err)
	out, err := Render(src, res.Program, WithStandalone(true))
	if err != nil {
		return "", err
	}
	return out.WGSL, nil
}

// A standalone module declares what sdShape expects, calls it with each slider
// at its source value and the camera's time, and marches the @scene box with
// the viewer's march.
func TestStandalone(t *testing.T) {
	text, err := standaloneOf(t, standaloneSliders, &source.MockManager{})
	require.NoError(t, err)
	for _, want := range []string{
		"struct gsl_shape {", "fn gsl_min(",
		"var<private> gsl_host: gsl_Host = gsl_Host(0.0, 5.0, 2.5);",
		"fn gsl_field(p: vec3<f32>) -> gsl_shape {",
		"fn gsl_march(",
		"const gsl_standaloneExtent: f32 = 30.0;",
		"@group(0) @binding(0) var<uniform> camera: CameraUniforms;",
		"@vertex\nfn vs_main(",
		"@fragment\nfn fs_main(",
		"gsl_host.time = camera.time;",
	} {
		require.Contains(t, text, want)
	}
	// The block is the page's own: nothing else is bound.
	require.False(t, strings.Contains(text, "var<uniform> gsl_host"), "var<uniform> gsl_host")
	require.Equal(t, 1, strings.Count(text, "@binding("))
}

// Without a @scene the box is ResolveWorldExtent's default.
func TestStandalone_NoScene(t *testing.T) {
	text, err := standaloneOf(t, `return length(p) - 5.0;`, &source.MockManager{})
	require.NoError(t, err)
	require.Contains(t, text, "var<private> gsl_host: gsl_Host = gsl_Host(0.0);")
	require.Contains(t, text, "const gsl_standaloneExtent: f32 = 10.0;")
}

// A field that reads a texture needs a host to bind it.
func TestStandalone_RefusesTextures(t *testing.T) {
	_, err := standaloneOf(t, "@scene(100)\nimport \"noise\";\nreturn max(noise.cellular(p / 10.0).x - 0.3, length(p) - 30.0);\n",
		source.NewLocalManager("../../stdlib"))
	require.Error(t, err)
	require.Contains(t, err.Error(), "a texture only a host can bind")
}

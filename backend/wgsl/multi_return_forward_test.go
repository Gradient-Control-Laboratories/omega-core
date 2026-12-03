package wgsl_test

import (
	"os"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/wgsl"
)

type memSourceManager struct {
	pkgs map[string][]string
}

func (m *memSourceManager) Sources(pkgPath string) ([]string, []string, error) {
	if s, ok := m.pkgs[pkgPath]; ok {
		return s, nil, nil
	}
	return nil, nil, source.ErrPkgNotFound
}

func (m *memSourceManager) Asset(pkg, filename string) ([]byte, error) {
	return nil, source.ErrPkgNotFound
}

// TestRender_TailForwardedMultiReturn verifies end-to-end assembly and WGSL
// codegen when functions tail-forward undestructured multi-return calls
// (`return fn(...);`), including the weathering material/color wrapper pattern
// and .dp differentiation across forwarded multi-returns.
func TestRender_TailForwardedMultiReturn(t *testing.T) {
	weatheringBytes, err := os.ReadFile("../../stdlib/material/coat/weathering/weathering.gsl")
	if err != nil {
		t.Fatalf("read weathering.gsl: %v", err)
	}
	forwardedWeathering := strings.Replace(
		string(weatheringBytes),
		"m, c = weathered(steelMat, steelColor, rustColor, amount);\n  return m, c;",
		"return weathered(steelMat, steelColor, rustColor, amount);",
		1,
	)
	forwardedWeathering = strings.Replace(
		forwardedWeathering,
		"m, c = weathered(copperMat, copperColor, patinaColor(), amount);\n  return m, c;",
		"return weathered(copperMat, copperColor, patinaColor(), amount);",
		1,
	)
	mgr := &memSourceManager{
		pkgs: map[string][]string{
			"forwardedweathering": {forwardedWeathering},
		},
	}

	cases := []struct {
		name string
		src  string
	}{
		{
			name: "library_tail_forwarding_weathered_material_and_color",
			src: `import "forwardedweathering";
rustedMat, rustedColor = forwardedweathering.rustedSteel(0.5);
patinaMat, patinaColor = forwardedweathering.patinaBronze(0.5);
a = transform.translate(sphere(25), [-15, 0, 0]);
a.material = rustedMat;
a.color = rustedColor;
b = transform.translate(sphere(25), [15, 0, 0]);
b.material = patinaMat;
b.color = patinaColor;
return unionRound(a, b, 5);
`,
		},
		{
			name: "document_wrapper_tail_forwarding_weathered_with_dp",
			src: `myRusted(amount) {
  steelMat, steelColor = metal.steel();
  return weathering.weathered(steelMat, steelColor, [0.42, 0.24, 0.125], amount);
}
rustedMat, rustedColor = myRusted(0.5);
cx = rustedColor.x;
ball = sphere(25) + length(cx.dp) * 0.001;
ball.material = rustedMat;
ball.color = rustedColor;
return ball;
`,
		},
		{
			name: "forwarded_multi_return_shapes_carried_color_and_dp",
			src: `pair(r) {
  a = sphere(r);
  a.color = [1, 0, 0];
  b = transform.translate(sphere(r), [30, 0, 0]);
  b.color = [0, 0, 1];
  return a, b;
}
wrapPair(r) {
  return pair(r);
}
x, y = wrapPair(20);
return unionRound(x, y, 5), length(y.dp);
`,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			res, err := assembler.Assemble([]string{tc.src}, assembler.WithSourceManager(mgr))
			if err != nil {
				t.Fatalf("Assemble failed: %v", err)
			}
			renderRes, err := wgsl.Render(tc.src, res.Program)
			if err != nil {
				t.Fatalf("wgsl.Render failed: %v", err)
			}
			if renderRes == nil || renderRes.WGSL == "" {
				t.Fatal("expected non-empty WGSL output")
			}
		})
	}
}

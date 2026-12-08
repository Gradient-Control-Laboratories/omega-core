package wgsl_test

import (
	"regexp"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/wgsl"
)

// TestScalarInstanceOfAVectorLoweredFunction_StaysScalar (issue #246): mix had
// one body for all its calls, and a vector caller anywhere in the document
// made lowering route its operators through the vector library, whose
// functions map over their argument. The scalar caller's instance mapped over
// an f32 and gave a one-element array, which WGSL cannot add to an f32 or pass
// where one is declared. typespec now gives the scalar calls a body of their
// own, plain arithmetic, and map over one number is one number besides.
func TestScalarInstanceOfAVectorLoweredFunction_StaysScalar(t *testing.T) {
	srcs := map[string]string{
		"constant ends": `return sphere(mix(10, 20, p.y * 0.01) + mix([0, 0, 0], [0, 0, 9], 0.5).z);`,
		"named callers": `r(z) { return mix(10, 20, z); }
c(q) { return mix([1, 0, 0], [0, 0, 1], q.x * 0.01); }
s = sphere(r(p.x * 0.01));
s.color = c(p);
return s;
`,
		"varying ends": `r(z, a) { return mix(a, 20, z); }
c(q) { return mix([1, 0, 0], [0, 0, 1], q.x * 0.01); }
s = sphere(r(p.x * 0.01, p.z));
s.color = c(p);
return s;
`,
	}
	scalarMix := regexp.MustCompile(`fn builtin_mix\w*\(a: f32, [^)]*\) -> ([^{]+?) \{`)
	scalarMixBody := regexp.MustCompile(`fn builtin_mix\w*\(a: f32, [^)]*\) -> [^{]+\{\n  return ([^\n]*);`)
	for name, src := range srcs {
		for _, lift := range []bool{true, false} {
			var opts []assembler.Option
			if !lift {
				opts = append(opts, assembler.WithDisableParameterLift())
			}
			res, err := assembler.Assemble([]string{src}, opts...)
			if err != nil {
				t.Fatalf("%s (lift %v): Assemble failed: %v", name, lift, err)
			}
			out, err := wgsl.Render(src, res.Program)
			if err != nil {
				t.Fatalf("%s (lift %v): wgsl.Render failed: %v", name, lift, err)
			}
			if strings.Contains(out.WGSL, "array<f32, 1>") {
				t.Errorf("%s (lift %v): a scalar was written as a one-element array:\n%s", name, lift, out.WGSL)
			}
			m := scalarMix.FindStringSubmatch(out.WGSL)
			if m == nil {
				t.Errorf("%s (lift %v): no scalar instance of mix in the shader:\n%s", name, lift, out.WGSL)
			} else if m[1] != "f32" {
				t.Errorf("%s (lift %v): the scalar mix returns %s, want f32", name, lift, m[1])
			}
			if body := scalarMixBody.FindStringSubmatch(out.WGSL); body != nil && strings.Contains(body[1], "vector_") {
				t.Errorf("%s (lift %v): the scalar mix is lowered through the vector library: %s", name, lift, body[1])
			}
		}
	}
}

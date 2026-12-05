package wgsl_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/wgsl"
)

// renderLocalRemap is the shader of src.
func renderLocalRemap(t *testing.T, src string, opts ...assembler.Option) string {
	t.Helper()
	res, err := assembler.Assemble([]string{src}, opts...)
	if err != nil {
		t.Fatalf("Assemble failed: %v", err)
	}
	out, err := wgsl.Render(src, res.Program)
	if err != nil {
		t.Fatalf("wgsl.Render failed: %v", err)
	}
	return out.WGSL
}

// wgslFunction is the text of the function name in a shader, or "".
func wgslFunction(shader, name string) string {
	start := strings.Index(shader, "fn "+name+"(")
	if start < 0 {
		return ""
	}
	end := strings.Index(shader[start:], "\n}")
	if end < 0 {
		return shader[start:]
	}
	return shader[start : start+end+2]
}

// TestTransformOfALocalFieldInsideAFunction: a function builds a field in a
// local and hands the local to a transform. The function is called twice, one
// call following time, so it is kept as a function of its own, and inside it
// the inliner has to see that the local is a field: a transform is a remap,
// which evaluates its target again at the turned point, and a call handed the
// local's value has only the value at the caller's p to return.
//
// It looked the name up among the file's declarations, did not find it, and
// kept the call: the shader returned the box unturned, where the same two
// lines at file level turned it.
func TestTransformOfALocalFieldInsideAFunction(t *testing.T) {
	// Without the parameter lift: lugsAt would become its kernel, lugsAt__lift1,
	// and this looks for lugsAt kept as a function of its own.
	shader := renderLocalRemap(t, `
lugsAt(from, to, phase) {
  lugs = box([15.0, -4.0, from], [19.5, 4.0, to]);
  turned = transform.rotateZ(lugs, phase);
  return turned;
}
shift = sin(time);
return unionSharp(lugsAt(0.0 + shift, 2.0 + shift, pi / 3.0), lugsAt(10.0, 12.0, 0.0));
`, assembler.WithDisableParameterLift())
	body := wgslFunction(shader, "lugsAt")
	if body == "" {
		t.Fatalf("lugsAt is no longer a function of its own, so this shader does not test the case:\n%s", shader)
	}
	if strings.Contains(body, "builtin_box(p,") {
		t.Errorf("lugsAt evaluates the box at its own p and hands the value on, so the turn is lost:\n%s", body)
	}
	if !strings.Contains(body, "cos(phase)") {
		t.Errorf("lugsAt does not turn the point it evaluates the box at:\n%s", body)
	}
	turnedAt := wgslFunction(shader, "gsl_lugsAt_remap")
	if !strings.Contains(turnedAt, "builtin_box(p,") {
		t.Errorf("the box is not evaluated at the turned point (gsl_lugsAt_remap):\n%s", shader)
	}
}

// TestLocalFieldArgumentOfARemapTarget: the other place the inliner asks
// whether an argument is a field. The radius here grows along x and is a
// local of the function; the ball it sizes is a remap's target, so the radius
// is read where the ball is, at the shifted point. Kept as a call, the ball
// took the radius worked out at the caller's p.
func TestLocalFieldArgumentOfARemapTarget(t *testing.T) {
	shader := renderLocalRemap(t, `
ball(r) { return length(p) - r; }
bulged(shift, grow) {
  k = 1.0 + grow * p.x;
  return remap(ball(k), [p.x - shift, p.y, p.z]);
}
t = sin(time);
return unionSharp(bulged(5.0 + t, 0.1), bulged(-9.0, 0.2));
`)
	body := wgslFunction(shader, "bulged")
	if body == "" {
		t.Fatalf("bulged is no longer a function of its own, so this shader does not test the case:\n%s", shader)
	}
	if strings.Contains(body, "let k =") {
		t.Errorf("bulged works the radius out at its own p, not at the shifted point:\n%s", body)
	}
	shifted := wgslFunction(shader, "gsl_bulged_remap")
	if !strings.Contains(shifted, "let k =") {
		t.Errorf("the radius is not worked out at the shifted point (gsl_bulged_remap):\n%s", shader)
	}
}

// TestParameterHandedToATransformKeepsTheCall: a parameter is not a local
// with a field written in it. What it holds is the caller's to say, and a
// caller that hands such a wrapper a field has its own call inlined
// (remapsParam), which this leaves as it was: here the wrapper is called with
// a field, twice, and the shader turns each box where it is used.
func TestParameterHandedToATransformKeepsTheCall(t *testing.T) {
	shader := renderLocalRemap(t, `
turnedBy(shape, phase) {
  return transform.rotateZ(shape, phase);
}
a = box([15.0, -4.0, 0.0], [19.5, 4.0, 2.0]);
b = box([15.0, -4.0, 10.0], [19.5, 4.0, 12.0]);
return unionSharp(turnedBy(a, pi / 3.0), turnedBy(b, sin(time)));
`)
	if body := wgslFunction(shader, "turnedBy"); body != "" {
		t.Errorf("turnedBy is handed a field and should be inlined at each call, not kept:\n%s", body)
	}
	if !strings.Contains(shader, "0.8660254") {
		t.Errorf("the first box is not turned by pi/3:\n%s", shader)
	}
}

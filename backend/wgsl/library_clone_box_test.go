package wgsl_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/wgsl"
)

// TestLibraryBoxSurvivesTheClosurePass: shaft.body takes its segments as
// functions, so the closure pass clones it into the document's file. Its box
// is the library's, proven to hold the shaft's solid, and stays so in the
// clone: each shaft is a part whose solid is in its box, which the viewer's
// march reads as the box wherever it is far from it, and no crop is applied.
// Applied as the document's own, the box was a crop whose solid is unbounded,
// and neither part got the guard.
func TestLibraryBoxSurvivesTheClosurePass(t *testing.T) {
	src := `
a = shaft.body([shaft.diameter(20.0, 0.0, 30.0), shaft.diameter(12.0, 30.0, 50.0)]);
b = transform.translate(shaft.body([shaft.diameter(10.0, 0.0, 20.0)]), [40.0, 0.0, 0.0]);
return a, b;
`
	res, err := assembler.Assemble([]string{src})
	if err != nil {
		t.Fatalf("Assemble failed: %v", err)
	}
	out, err := wgsl.Render(src, res.Program)
	if err != nil {
		t.Fatalf("wgsl.Render failed: %v", err)
	}
	if n := strings.Count(out.WGSL, "= gsl_boxDistance(p, "); n != 2 {
		t.Errorf("%d parts are skipped far from their boxes; want both shafts", n)
	}
	if strings.Contains(out.WGSL, "builtin_cropToBox(") {
		t.Errorf("a shaft's library box is applied as a crop:\n%s", out.WGSL)
	}
}

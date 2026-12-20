package ui_test

import (
	"fmt"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/ui"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
)

// A document that differentiates (here through unionRoundExact, whose library
// body reads .dp) is rewritten by the property expansion before the controls
// are read. Its controls are those of the same document without the
// derivative: every kind, with its params and anchor. The expansion used to
// rebuild the operands without their UI markers, so the viewer showed no
// handles at all in such a document.
func TestControlsSurviveDerivatives(t *testing.T) {
	cases := map[string]string{
		"point": `
@point center = [10, 0, 0];
a = sphere(center, 5);
b = sphere(5);
return BLEND(a, b, 4);
`,
		"inline point": `
a = sphere(@point [10, 0, 0], 5);
b = sphere(5);
return BLEND(a, b, 4);
`,
		"transform": `
@transform place = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [10, 0, 0, 1]];
a = transform.affine(sphere(5), place);
b = sphere(5);
return BLEND(a, b, 4);
`,
		"direction": `
@point base = [0, 0, 0];
@direction(base) axis = [0, 0, 1];
@direction free = [1, 0, 0];
a = length(p - base - 10 * axis) - 5;
b = length(p - 10 * free) - 5;
return BLEND(a, b, 4);
`,
		"color": `
@color tint = [0.8, 0.1, 0.1];
a = sphere(5);
b = sphere([8, 0, 0], 5);
s = BLEND(a, b, 4);
s.color = tint;
return s;
`,
		"spline": `
@transform start = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]];
@transform bend = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [6, 7, 8, 1]];
@transform end = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [9, 10, 11, 1]];
@spline path = [start, bend, end];
first = path[0];
last = path[2];
f = first[3];
l = last[3];
a = length(p - f.xyz) - 3;
b = length(p - l.xyz) - 3;
return BLEND(a, b, 4);
`,
	}
	for name, src := range cases {
		t.Run(name, func(t *testing.T) {
			plain := extract(t, strings.ReplaceAll(src, "BLEND", "unionRound"))
			assert.True(t, len(plain) > 0, "no controls without a derivative")
			differentiated := extract(t, strings.ReplaceAll(src, "BLEND", "unionRoundExact"))
			assert.Equal(t, summarize(plain), summarize(differentiated))
		})
	}
}

// summarize is what the viewer draws from each control: its kind, where it
// edits, its value, its params and its anchor.
func summarize(controls []ui.Control) []string {
	out := make([]string, len(controls))
	for i, c := range controls {
		out[i] = fmt.Sprintf("%s %s value=%v params=%d anchor=%v", c.Kind, c.Span.VarName(), c.Value, len(c.Params), c.Anchor)
	}
	return out
}

package codegen_test

import (
	"regexp"
	"strconv"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
)

// A stand-in inside a feature, inside a part. A part's guard writes its
// stand-in's switch inside its own branch, so a part far from the ray does not
// evaluate it; but a feature's guard reads its field outside that branch. A
// tapped hole is both: a plate (a part) minus a hole (a feature) whose thread
// carries a pitch-cylinder stand-in. The stand-in's value was read by the
// feature before the branch that declared it, which Tint rejects ("unresolved
// value 'gsl_simplePart'"). Every stand-in local must be read where it is in
// scope.
func TestStandInInsideFeatureIsReadInScope(t *testing.T) {
	for _, c := range []struct {
		name string
		src  string
	}{
		{"one tapped hole", `plate = box([-20.0, -20.0, -10.0], [20.0, 20.0, 0.0]);
tapped = max(plate, neg(drill.hole(drill.tapThreaded(6.0, 1.0, 8.0), 0.0)));
return shrinkToVanish(tapped, [-20.0, -20.0, -10.0], [20.0, 20.0, 0.0], 1);
`},
		{"two tapped holes", `plate = box([-30.0, -20.0, -10.0], [30.0, 20.0, 0.0]);
a = transform.translate(drill.hole(drill.tapThreaded(6.0, 1.0, 8.0), 0.0), [-10.0, 0.0, 0.0]);
b = transform.translate(drill.hole(drill.tapThreaded(8.0, 1.25, 8.0), 0.0), [10.0, 0.0, 0.0]);
tapped = max(plate, neg(min(a, b)));
return shrinkToVanish(tapped, [-30.0, -20.0, -10.0], [30.0, 20.0, 0.0], 1);
`},
		// A named value that carries a stand-in, read by a part's shape: the
		// value's let is written in the enclosing scope as the shape is
		// generated, ahead of the part's guard.
		{"named values under a part", `alongX(body, axisPoint) {
  return transform.translate(transform.rotateY(body, pi / 2.0), axisPoint);
}
mainAxis = [0.0, 0.0, 10.0];
left = alongX(bearing.deepGroove(6008.0, -71.0), mainAxis);
right = alongX(bearing.deepGroove(6204.0, 56.0), mainAxis);
bearings = unionSharp([left, right]);
return shrinkToVanish(bearings, [-80.0, -40.0, -40.0], [80.0, 40.0, 60.0], 1);
`},
		{"tapped hole and a threaded stud", `plate = box([-20.0, -20.0, -10.0], [20.0, 20.0, 0.0]);
tapped = max(plate, neg(drill.hole(drill.tapThreaded(6.0, 1.0, 8.0), 0.0)));
stud = shaft.body([shaft.thread(6.0, 1.0, 0.0, 20.0), shaft.gear(20.0, 1.0, radians(20.0), 0.0, 20.0, 28.0)]);
return min(tapped, stud);
`},
	} {
		t.Run(c.name, func(t *testing.T) {
			res, err := assembler.Assemble([]string{c.src}, assembler.SourceManager(mockMgr))
			if err != nil {
				t.Fatalf("assemble: %v", err)
			}
			out, err := renderHelper(c.src, res.Program)
			if err != nil {
				t.Fatalf("render: %v", err)
			}
			if !strings.Contains(out.WGSL, "var gsl_simplePart") {
				t.Fatalf("want a stand-in in the program, found none:\n%s", out.WGSL)
			}
			for _, problem := range readsOutOfScope(out.WGSL, "gsl_simple") {
				t.Error(problem)
			}
		})
	}
}

// readsOutOfScope reports each local whose name starts with prefix that is
// read in a block its declaration is not in, or on a line before it. It tracks
// WGSL's braces: a local is in scope from its declaration to the end of the
// block it is declared in.
func readsOutOfScope(code, prefix string) []string {
	decl := regexp.MustCompile(`^\s*(?:let|var) (` + prefix + `\w*)\b`)
	ident := regexp.MustCompile(`\b` + prefix + `\w*\b`)
	type scope struct{ id int }
	var stack []scope
	nextID := 0
	declared := map[string]int{} // local -> id of the block that declares it
	var problems []string
	fnStart := regexp.MustCompile(`^fn \w+\(`)

	for n, line := range strings.Split(code, "\n") {
		if fnStart.MatchString(line) {
			// Locals do not outlive their function; the next may reuse a name.
			declared = map[string]int{}
			stack = stack[:0]
		}
		declaredHere := ""
		if m := decl.FindStringSubmatch(line); m != nil {
			declaredHere = m[1]
		}
		for _, name := range ident.FindAllString(line, -1) {
			if name == declaredHere {
				continue
			}
			id, ok := declared[name]
			if !ok {
				if isLocal(code, name) {
					problems = append(problems, "line "+strconv.Itoa(n+1)+": "+name+" is read before it is declared: "+strings.TrimSpace(line))
				}
				continue
			}
			inScope := false
			for _, s := range stack {
				if s.id == id {
					inScope = true
				}
			}
			if !inScope {
				problems = append(problems, "line "+strconv.Itoa(n+1)+": "+name+" is read outside the block that declares it: "+strings.TrimSpace(line))
			}
		}
		if declaredHere != "" {
			id := 0
			if len(stack) > 0 {
				id = stack[len(stack)-1].id
			}
			declared[declaredHere] = id
		}
		for _, r := range line {
			switch r {
			case '{':
				nextID++
				stack = append(stack, scope{nextID})
			case '}':
				if len(stack) > 0 {
					stack = stack[:len(stack)-1]
				}
			}
		}
	}
	return problems
}

// isLocal reports whether name is declared as a let or var somewhere in code:
// the module's own functions and variables (gsl_simpleSized, gsl_simpleRung)
// are not locals and may be read anywhere.
func isLocal(code, name string) bool {
	return regexp.MustCompile(`(?m)^\s+(?:let|var) ` + regexp.QuoteMeta(name) + `\b`).MatchString(code)
}

package assembler

import (
	"fmt"
	"math"
	"math/rand"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/link"
	internalsource "github.com/Gradient-Control-Laboratories/omega-core/internal/source"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/types"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
	"google.golang.org/protobuf/proto"
)

// TestParameterLiftFoldsParameterWorkAtConstantCalls: a function that reads p
// and is called twice is kept as a call, so what it computes from its
// parameters alone (here a cosine and a square root, in the library a catalog
// table) runs at every point. With the lift each call hands the kernel that
// value already folded, and nothing of it is left in the program.
func TestParameterLiftFoldsParameterWorkAtConstantCalls(t *testing.T) {
	src := `
table(k) { return 2.0 * cos(k) + sqrt(k); }
ring(k, r) { c = table(k); return length(p) - r - c; }
return min(ring(1.0, 5.0), ring(2.0, 6.0));
`
	plain, err := Assemble([]string{src}, WithDisableParameterLift())
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if countOperations(plain.Program, program.Operation_COS) == 0 {
		t.Skip("assembly folds this without the lift, which then has nothing to show here")
	}

	lifted, err := Assemble([]string{src})
	if err != nil {
		t.Fatalf("unexpected error with the lift: %v", err)
	}
	for _, op := range []program.Operation{program.Operation_COS, program.Operation_SQRT} {
		if n := countOperations(lifted.Program, op); n != 0 {
			t.Errorf("%d %s left in the program; each call's value should be a number", n, op)
		}
	}
	names := functionNames(lifted.Program)
	if !hasPrefixed(names, "ring__lift") {
		t.Errorf("functions %v: want the kernel ring__lift1", names)
	}
	for _, gone := range []string{"table", "ring"} {
		for _, n := range names {
			if n == gone {
				t.Errorf("functions %v: %s is called by nothing and should be gone", names, gone)
			}
		}
	}
}

// TestParameterLiftReachesThroughCallers: the value is two calls down from
// the constants that decide it. inner's split leaves it in outer, written on
// outer's parameter, and outer's split carries it to the calls that know k.
func TestParameterLiftReachesThroughCallers(t *testing.T) {
	src := `
table(k) { return 2.0 * cos(k); }
inner(k, r) { return length(p) - r - table(k); }
outer(k, r, s) { return max(inner(k, r), s); }
return min(outer(1.0, 5.0, p.x), outer(2.0, 6.0, p.y));
`
	lifted, err := Assemble([]string{src})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if n := countOperations(lifted.Program, program.Operation_COS); n != 0 {
		t.Errorf("%d cosines left; the calls to outer pass constants for k", n)
	}
}

// TestParameterLiftIsOnByDefault: assembly lifts unless told not to, and with
// WithDisableParameterLift writes the program it wrote before the lift.
func TestParameterLiftIsOnByDefault(t *testing.T) {
	src := `
table(k) { return 2.0 * cos(k); }
ring(k, r) { return length(p) - r - table(k); }
return min(ring(1.0, 5.0), ring(2.0, 6.0));
`
	res, err := Assemble([]string{src})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if names := functionNames(res.Program); !hasContaining(names, "__lift") {
		t.Errorf("functions %v: want a kernel by default", names)
	}
	off, err := Assemble([]string{src}, WithDisableParameterLift())
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if names := functionNames(off.Program); hasContaining(names, "__lift") {
		t.Errorf("functions %v: nothing is lifted when it is disabled", names)
	}
}

// TestParameterLiftLeavesSliderDrivenCallsAlone: a slider's value is not a
// constant, so a helper given one folds to nothing; written at the call it
// would only be the same work in more places. The call keeps its function.
func TestParameterLiftLeavesSliderDrivenCallsAlone(t *testing.T) {
	src := `
@range(0, 3) k = 1.0;
table(q) { return 2.0 * cos(q); }
ring(q, r) { return length(p) - r - table(q); }
return min(ring(k, 5.0), ring(k + 1.0, 6.0));
`
	res, err := Assemble([]string{src})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if names := functionNames(res.Program); hasContaining(names, "__lift") {
		t.Errorf("functions %v: neither call passes a constant for q", names)
	}
}

// TestParameterLiftKeepsTheField: the lifted program computes the same
// numbers, on library parts whose dimensions come from catalog tables, a
// joint that cuts two bodies, and a call the lift has nothing to give.
func TestParameterLiftKeepsTheField(t *testing.T) {
	src := `
ringed(k, r) { c = 2.0 * cos(k) + sqrt(k); return length(p.xy) - r - c; }
plate = boxCentered([0.0, 0.0, 5.0], [80.0, 40.0, 10.0]);
base = boxCentered([0.0, 0.0, -10.0], [80.0, 40.0, 20.0]);
bolt = joint.cylindrical([-25.0, 0.0, 10.0], vector.dirZ, 6.0, fastener.fitMedium);
screw, plateCut, baseCut = joint.insert(bolt, joint.socketHead, plate, base, 10.0);
bolt2 = joint.cylindrical([25.0, 0.0, 10.0], vector.dirZ, 6.0, fastener.fitMedium);
screw2, plateCut2, baseCut2 = joint.insert(bolt2, joint.socketHead, plateCut, baseCut, 10.0);
bushA = bearing.bushing(20.0, 1.0, 20.0, 0.0);
bushB = bearing.bushing(25.0, 1.0, 13.8, 20.0);
ballA = bearing.deepGroove(6204.0, 30.0);
ballB = bearing.deepGroove(6203.0, 46.0);
moving = min(ringed(1.5, 4.0), ringed(0.3 + 2.0, 9.0));
return plateCut2, baseCut2, min(screw, screw2), bushA, bushB, ballA, ballB, moving;
`
	points := [][3]float64{
		{0, 0, 0}, {12.5, 0, 3}, {10.2, 1.5, 9}, {-11, 4, 19.5}, {20.5, 0, 37}, {0, 23.4, 36},
		{14, -14, 31}, {30, 2, -4}, {0.5, 9.9, 10}, {-23.5, 0.1, 44}, {7, 7, 60}, {3, -31, 12},
		{-25, 0, 10.5}, {-25, 2.8, 4}, {-22, 0, -8}, {25, 1, 12}, {27.5, 0, -3}, {-25, 0, -19},
	}
	plain, err := Assemble([]string{src}, WithDisableParameterLift())
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	lifted, err := Assemble([]string{src})
	if err != nil {
		t.Fatalf("unexpected error with the lift: %v", err)
	}
	// The comparison says something only if the lifted program is another
	// program: its returns go through kernels, the plain one's through none.
	if !callsNamed(lifted.Program, "__lift") {
		t.Fatalf("the lift split nothing here, so there is nothing to compare")
	}
	if callsNamed(plain.Program, "__lift") {
		t.Fatalf("the plain program calls a kernel")
	}
	want := fieldValues(t, plain.Program, points)
	got := fieldValues(t, lifted.Program, points)
	if len(want) == 0 || len(got) != len(want) {
		t.Fatalf("%d and %d values to compare", len(want), len(got))
	}
	for name, a := range want {
		b, ok := got[name]
		if !ok || math.Abs(a-b) > 1e-9*math.Max(1, math.Abs(a)) {
			t.Errorf("%s: %v without the lift, %v with it", name, a, b)
		}
	}
}

// TestParameterLiftKeepsTheFieldOfADocument compares a document on disk the
// same way, for trying the lift on a real model:
//
//	GSL_LIFT_DOCUMENT=model.gsl GSL_LIFT_POINTS=40 GSL_LIFT_EXTENT=70 go test ./assembler -run FieldOfADocument
//
// The document must not read time or declare sliders, which no probe folds.
func TestParameterLiftKeepsTheFieldOfADocument(t *testing.T) {
	path := os.Getenv("GSL_LIFT_DOCUMENT")
	if path == "" {
		t.Skip("set GSL_LIFT_DOCUMENT to a .gsl file")
	}
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	count, extent := 24, 70.0
	if v, err := strconv.Atoi(os.Getenv("GSL_LIFT_POINTS")); err == nil && v > 0 {
		count = v
	}
	if v, err := strconv.ParseFloat(os.Getenv("GSL_LIFT_EXTENT"), 64); err == nil && v > 0 {
		extent = v
	}
	rng := rand.New(rand.NewSource(7))
	points := make([][3]float64, count)
	for i := range points {
		for a := range points[i] {
			points[i][a] = math.Round((rng.Float64()*2-1)*extent*1000) / 1000
		}
	}
	opts := []Option{WithSourcePaths(filepath.Dir(path))}
	plain, err := Assemble([]string{string(data)}, append(opts[:len(opts):len(opts)], WithDisableParameterLift())...)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	lifted, err := Assemble([]string{string(data)}, opts...)
	if err != nil {
		t.Fatalf("unexpected error with the lift: %v", err)
	}
	if !callsNamed(lifted.Program, "__lift") {
		t.Fatalf("the lift split nothing in %s", path)
	}
	want := fieldValues(t, plain.Program, points)
	got := fieldValues(t, lifted.Program, points)
	if len(want) == 0 || len(got) != len(want) {
		t.Fatalf("%d and %d values to compare", len(want), len(got))
	}
	differ, near := 0, 0
	worst := 0.0
	for name, a := range want {
		b := got[name]
		if math.Abs(a) < 5 {
			near++
		}
		d := math.Abs(a - b)
		worst = math.Max(worst, d)
		if d > 1e-9*math.Max(1, math.Abs(a)) {
			differ++
			if differ <= 10 {
				t.Errorf("%s: %v without the lift, %v with it", name, a, b)
			}
		}
	}
	t.Logf("%s: %d values compared (%d within 5 of a surface), %d differ, largest difference %g", filepath.Base(path), len(want), near, differ, worst)
}

// fieldValues is the value of each return of an assembled program at each
// point, keyed "return x point". It adds probe = remap(return, point) to the
// program and folds, which evaluates the returns as assembly left them,
// kernels and all, and so changes prog.
//
// The probes cannot be written in the source instead. The optimizer folds a
// remap to a constant point in its first round, before the lift has run, and
// both programs would then hold the unlifted field's numbers.
func fieldValues(t *testing.T, prog *program.Program, points [][3]float64) map[string]float64 {
	t.Helper()
	file := prog.Primary.Files[len(prog.Primary.Files)-1]
	names := map[string]string{}
	for i, r := range file.Returns {
		for j, q := range points {
			name := fmt.Sprintf("gslProbe%dx%d", i, j)
			names[name] = fmt.Sprintf("return %d at %v", i, q)
			point := program.NewExpression(program.Operation_COLLECT, []*program.Operand{
				program.NewValue(q[0], r.Start, r.End),
				program.NewValue(q[1], r.Start, r.End),
				program.NewValue(q[2], r.Start, r.End),
			}, r.Start, r.End)
			target := proto.Clone(r).(*program.Operand)
			file.Assignments = append(file.Assignments, &program.Assignment{
				Start:      r.Start,
				End:        r.End,
				Variables:  []*program.Variable{{Name: name}},
				Expression: program.NewExpression(program.Operation_REMAP, []*program.Operand{target, point}, r.Start, r.End),
			})
		}
	}
	o := defaultOptions()
	o.enableDeadcodeRemoval = false
	srcMgr := internalsource.NewStdLibManager()
	if err := link.References(prog, srcMgr, o.parsePkg); err != nil {
		t.Fatalf("linking the probes: %v", err)
	}
	if err := types.Analyze(prog); err != nil {
		t.Fatalf("typing the probes: %v", err)
	}
	prog, err := optimizeProgram(prog, &o, srcMgr)
	if err != nil {
		t.Fatalf("folding the probes: %v", err)
	}
	out := map[string]float64{}
	for _, f := range prog.Primary.Files {
		for _, a := range f.Assignments {
			if len(a.Variables) != 1 {
				continue
			}
			key, ok := names[a.Variables[0].Name]
			if !ok {
				continue
			}
			switch {
			case len(a.Variables[0].ConstValues) == 1:
				out[key] = a.Variables[0].ConstValues[0]
			case a.Expression != nil && len(a.Expression.ConstValues) == 1:
				out[key] = a.Expression.ConstValues[0]
			default:
				if v, isValue := a.Expression.GetT().(*program.Operand_Value); isValue {
					out[key] = v.Value
				} else {
					t.Errorf("%s did not fold to a number", key)
				}
			}
		}
	}
	return out
}

// callsNamed reports whether prog calls, from file level, a function whose
// name contains part.
func callsNamed(prog *program.Program, part string) bool {
	found := false
	var op func(*program.Operand)
	op = func(o *program.Operand) {
		if o == nil || found {
			return
		}
		switch t := o.T.(type) {
		case *program.Operand_Expression:
			for _, sub := range t.Expression.Operands {
				op(sub)
			}
		case *program.Operand_FnCall:
			if t.FnCall.Reference != nil && strings.Contains(t.FnCall.Reference.Name, part) {
				found = true
				return
			}
			for _, a := range t.FnCall.Arguments {
				op(a)
			}
		}
	}
	for _, f := range prog.Primary.Files {
		for _, a := range f.Assignments {
			op(a.Expression)
		}
		for _, r := range f.Returns {
			op(r)
		}
	}
	return found
}

func hasPrefixed(names []string, prefix string) bool {
	for _, n := range names {
		if strings.HasPrefix(n, prefix) {
			return true
		}
	}
	return false
}

func hasContaining(names []string, part string) bool {
	for _, n := range names {
		if strings.Contains(n, part) {
			return true
		}
	}
	return false
}

// functionNames are the names of every top-level function in prog.
func functionNames(prog *program.Program) []string {
	var names []string
	for _, pkg := range append([]*program.Package{prog.Primary}, prog.Dependencies...) {
		for _, f := range pkg.Files {
			for _, ft := range f.FnTypes {
				names = append(names, ft.Name)
			}
		}
	}
	return names
}

// countOperations is the number of expressions of one operation anywhere in
// prog.
func countOperations(prog *program.Program, want program.Operation) int {
	n := 0
	var op func(*program.Operand)
	op = func(o *program.Operand) {
		if o == nil {
			return
		}
		switch t := o.T.(type) {
		case *program.Operand_Expression:
			if t.Expression.Operation == want {
				n++
			}
			for _, sub := range t.Expression.Operands {
				op(sub)
			}
		case *program.Operand_FnCall:
			for _, a := range t.FnCall.Arguments {
				op(a)
			}
		}
	}
	var fn func(*program.Function)
	fn = func(f *program.Function) {
		for _, a := range f.Assignments {
			op(a.Expression)
		}
		for _, r := range f.Returns {
			op(r)
		}
		for _, ft := range f.FnTypes {
			for _, g := range ft.Groups {
				for _, inner := range g.Functions {
					fn(inner)
				}
			}
		}
	}
	for _, pkg := range append([]*program.Package{prog.Primary}, prog.Dependencies...) {
		for _, f := range pkg.Files {
			for _, a := range f.Assignments {
				op(a.Expression)
			}
			for _, r := range f.Returns {
				op(r)
			}
			for _, ft := range f.FnTypes {
				for _, g := range ft.Groups {
					for _, inner := range g.Functions {
						fn(inner)
					}
				}
			}
		}
	}
	return n
}

// TestParameterLiftSplitsBuiltinPrimitives: the primitives of the builtin
// package are functions as any library's are, and a document's constants land
// in them more often than anywhere: a cone turns its angle into a sine and a
// cosine and normalizes its direction, at every point, from numbers the call
// wrote out. Each call gets a kernel that is handed those values, the field is
// the same, and no sine or cosine is left in the program.
func TestParameterLiftSplitsBuiltinPrimitives(t *testing.T) {
	src := `
a = cylinder([0.0, 0.0, 0.0], [1.0, 2.0, 2.0], 3.0);
b = cylinder([9.0, 0.0, 0.0], [0.0, 3.0, 4.0], 2.0);
c = cone([0.0, 0.0, 20.0], [0.0, 1.0, 1.0], 0.4);
d = cone([0.0, 9.0, 20.0], [1.0, 0.0, 1.0], 0.3);
return a, b, c, d;
`
	plain, err := Assemble([]string{src}, WithDisableParameterLift())
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	trig := countOperations(plain.Program, program.Operation_SIN) + countOperations(plain.Program, program.Operation_COS)
	if trig == 0 {
		t.Skip("assembly folds the cone's angle without the lift, which then has nothing to show here")
	}

	lifted, err := Assemble([]string{src})
	if err != nil {
		t.Fatalf("unexpected error with the lift: %v", err)
	}
	names := functionNames(lifted.Program)
	for _, kernel := range []string{"cone__lift", "axis__lift"} {
		if !hasPrefixed(names, kernel) {
			t.Errorf("functions %v: want a kernel %s1", names, kernel)
		}
	}
	for _, op := range []program.Operation{program.Operation_SIN, program.Operation_COS} {
		if n := countOperations(lifted.Program, op); n != 0 {
			t.Errorf("%d %s left in the program; each cone's angle is a constant", n, op)
		}
	}

	points := [][3]float64{{0, 0, 0}, {3, 1, -2}, {9, 4, 5}, {-6, 2, 18}, {1, 9.5, 22}, {12, -7, 30}}
	want := fieldValues(t, plain.Program, points)
	got := fieldValues(t, lifted.Program, points)
	if len(want) == 0 || len(got) != len(want) {
		t.Fatalf("%d and %d values to compare", len(want), len(got))
	}
	for name, a := range want {
		b, ok := got[name]
		if !ok || math.Abs(a-b) > 1e-9*math.Max(1, math.Abs(a)) {
			t.Errorf("%s: %v without the lift, %v with it", name, a, b)
		}
	}
}

// TestParameterLiftKeepsNamedBuiltinsWhole: a few functions of the builtin
// package are known by name to what comes after the lift. cropToBox is the
// crop a declared box applies, and the WGSL codegen reads the box off the call
// by that name; a kernel of it, cropToBox__lift1, would be an ordinary
// function to the codegen. The same holds for choose, shrinkToVanish,
// pruneBelow and simplified. Here two declared boxes with constant corners
// give cropToBox work the lift would otherwise take out.
func TestParameterLiftKeepsNamedBuiltinsWhole(t *testing.T) {
	src := `
a = sphere(5.0);
a.box = [[-4.0, -4.0, -4.0], [4.0, 4.0, 4.0]];
b = transform.translate(sphere(6.0), [20.0, 0.0, 0.0]);
b.box = [[15.0, -5.0, -5.0], [25.0, 5.0, 5.0]];
return a, b;
`
	lifted, err := Assemble([]string{src})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	names := functionNames(lifted.Program)
	found := false
	for _, n := range names {
		if n == "cropToBox" {
			found = true
		}
	}
	if !found {
		t.Fatalf("functions %v: the declared boxes no longer call cropToBox, so this document does not test the case", names)
	}
	for _, kept := range []string{"choose", "cropToBox", "shrinkToVanish", "pruneBelow", "simplified"} {
		if hasPrefixed(names, kept+"__lift") {
			t.Errorf("functions %v: %s is known by name to later passes and must not be split", names, kept)
		}
	}
}

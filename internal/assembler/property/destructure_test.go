package property

import (
	"math"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// fnCallOp is a call operand to a same-package function.
func fnCallOp(name string, args ...*program.Operand) *program.Operand {
	return call(name, args...)
}

// multiAssign is `names... = expr` — a destructuring assignment. vars carry no
// properties; use multiAssignVars to attach them.
func multiAssign(expr *program.Operand, names ...string) *program.Assignment {
	vs := make([]*program.Variable, len(names))
	for i, n := range names {
		vs[i] = &program.Variable{Name: n}
	}
	return &program.Assignment{Variables: vs, Expression: expr}
}

// TestDestructureDeriv differentiates through names bound by a destructuring
// assignment: `a, b = f()` where f returns two fields. Before multiDecls such a
// name resolved as an opaque given, so its derivative was silently zero.
func TestDestructureDeriv(t *testing.T) {
	// f() { return x*x*time, sin(time); }
	f := &program.Function{Returns: []*program.Operand{
		mul(mul(ref(program.XVarName), ref(program.XVarName)), ref(program.TimeVarName)),
		un(program.Operation_SIN, ref(program.TimeVarName)),
	}}
	callF := fnCallOp("f")
	d := &derivative{
		decls: map[string]*program.Operand{},
		multiDecls: map[string]multiBinding{
			"a": {value: callF, index: 0},
			"b": {value: callF, index: 1},
		},
		funcs: map[string][]*program.Function{"f": {f}},
	}

	da, err := d.temporal(ref("a"))
	if err != nil {
		t.Fatalf("temporal(a): %v", err)
	}
	db, err := d.temporal(ref("b"))
	if err != nil {
		t.Fatalf("temporal(b): %v", err)
	}
	for _, pt := range []point{{x: 0.7, time: 0.4}, {x: -1.3, time: 1.1}} {
		// d(x*x*time)/dtime = x*x; d(sin(time))/dtime = cos(time).
		if got, want := evalScalar(t, da, pt), pt.x*pt.x; !closeEnough(got, want) {
			t.Errorf("da at %+v: got %v want %v", pt, got, want)
		}
		if got, want := evalScalar(t, db, pt), math.Cos(pt.time); !closeEnough(got, want) {
			t.Errorf("db at %+v: got %v want %v", pt, got, want)
		}
	}
}

// TestDestructureExpand runs the destructure through the package-level Expand
// pass: the DERIV of a destructured name expands via the file's multi-variable
// assignment.
func TestDestructureExpand(t *testing.T) {
	f := &program.Function{Returns: []*program.Operand{
		mul(ref(program.TimeVarName), num(3)),
		mul(ref(program.TimeVarName), ref(program.TimeVarName)),
	}}
	pkg := &program.Package{Files: []*program.PackageFile{{
		FnTypes: []*program.FnType{{Name: "f", Groups: []*program.FnGroup{{
			Functions: []*program.Function{f},
		}}}},
		Assignments: []*program.Assignment{multiAssign(fnCallOp("f"), "a", "b")},
		Returns: []*program.Operand{
			nary(program.Operation_DERIV, ref("b"), ref(program.TimeVarName)),
		},
	}}}
	prog, err := Expand(&program.Program{Primary: pkg})
	if err != nil {
		t.Fatalf("Expand: %v", err)
	}
	out := prog.Primary
	got := out.Files[0].Returns[0]
	for _, pt := range []point{{time: 0.5}, {time: -2.0}} {
		// d(time*time)/dtime = 2*time.
		if want := 2 * pt.time; !closeEnough(evalScalar(t, got, pt), want) {
			t.Errorf("at %+v: got %v want %v", pt, evalScalar(t, got, pt), want)
		}
	}
}

// TestDestructureColor resolves colors on shapes bound by a destructuring
// assignment: `s, r = twoShapes()`, each with its own .color, combined by
// min(s, r). Inside each sphere the blend weight picks that sphere's color.
// Exercises collectPackageColors (properties on a multi-variable assignment)
// and the gradient engine resolving the names through multiDecls.
func TestDestructureColor(t *testing.T) {
	// twoShapes() { return <sphere@origin>, <sphere@(3,0,0)>; }
	twoShapes := &program.Function{Returns: []*program.Operand{
		sphereSDF(0, 0, 0, 1),
		sphereSDF(3, 0, 0, 1),
	}}
	assign := multiAssign(fnCallOp("twoShapes"), "s", "r")
	assign.Variables[0].Properties = []*program.Property{{Name: colorProperty, Expression: rgb(1, 0, 0)}}
	assign.Variables[1].Properties = []*program.Property{{Name: colorProperty, Expression: rgb(0, 0, 1)}}
	pkg := &program.Package{Files: []*program.PackageFile{{
		FnTypes: []*program.FnType{{Name: "twoShapes", Groups: []*program.FnGroup{{
			Functions: []*program.Function{twoShapes},
		}}}},
		Assignments: []*program.Assignment{assign},
		Returns:     []*program.Operand{bin(program.Operation_MIN, ref("s"), ref("r"))},
	}}}

	fields, err := ColorFields(pkg, nil)
	if err != nil {
		t.Fatalf("ColorFields: %v", err)
	}
	if len(fields) != 1 || fields[0] == nil {
		t.Fatalf("expected one color field, got %v", fields)
	}
	// Substitute the destructured names' fields (the function's returns) so the
	// numeric evaluator can run the emitted refs.
	op := flattenRemap(fields[0])
	op = substRef(op, "s", sphereSDF(0, 0, 0, 1))
	op = substRef(op, "r", sphereSDF(3, 0, 0, 1))

	red := evalVec(t, op, point{})      // inside s
	blue := evalVec(t, op, point{x: 3}) // inside r
	if !closeEnough(red[0], 1) || !closeEnough(red[2], 0) {
		t.Errorf("inside s: got %v, want red", red)
	}
	if !closeEnough(blue[0], 0) || !closeEnough(blue[2], 1) {
		t.Errorf("inside r: got %v, want blue", blue)
	}
}

// TestDestructureRemap: a destructuring assignment whose right-hand side is a
// remap of a multi-return call — `a, b = remap(f(), q)`, the aerospace
// bracket's `clevisShape, horizPlane = remap(arcShape(), clevisRot)`. Remap
// distributes over the returns, so each name binds its own return evaluated
// under the rebound coordinate.
func TestDestructureRemap(t *testing.T) {
	// f() { return x, y; }  under q = p - [1, 2, 0]
	f := &program.Function{Returns: []*program.Operand{
		ref(program.XVarName),
		ref(program.YVarName),
	}}
	coord := nary(program.Operation_COLLECT,
		sub(ref(program.XVarName), num(1)),
		sub(ref(program.YVarName), num(2)),
		ref(program.ZVarName))
	remapped := nary(program.Operation_REMAP, fnCallOp("f"), coord)

	pkg := &program.Package{Files: []*program.PackageFile{{
		FnTypes: []*program.FnType{{Name: "f", Groups: []*program.FnGroup{{
			Functions: []*program.Function{f},
		}}}},
		Assignments: []*program.Assignment{multiAssign(remapped, "a", "b")},
		// d(a)/dp = d(x-1)/dp = (1,0,0); d(b)/dp = d(y-2)/dp = (0,1,0).
		Returns: []*program.Operand{
			nary(program.Operation_DERIV, ref("a"), ref(program.PVarName)),
			nary(program.Operation_DERIV, ref("b"), ref(program.PVarName)),
		},
	}}}

	prog, err := Expand(&program.Program{Primary: pkg})
	if err != nil {
		t.Fatalf("Expand: %v", err)
	}
	out := prog.Primary
	pt := point{x: 0.4, y: -0.7, z: 0.2}
	for i, want := range [][]float64{{1, 0, 0}, {0, 1, 0}} {
		got := evalVec(t, flattenRemap(out.Files[0].Returns[i]), pt)
		for k := range want {
			if !closeEnough(got[k], want[k]) {
				t.Errorf("return %d component %d: got %v want %v (full %v)", i, k, got[k], want[k], got)
			}
		}
	}
}

// TestDestructureTailForwardedMultiReturn differentiates .dp and .dtime across
// chained single-expression functions that tail-forward a multi-return call
// (including through remap), covering both slot 0 and slot 1.
func TestDestructureTailForwardedMultiReturn(t *testing.T) {
	// inner(k) { return k*x + time, k*y*y + 2*time; }
	inner := &program.Function{
		Parameters: []*program.Parameter{{Name: "k"}},
		Returns: []*program.Operand{
			add(mul(ref("k"), ref(program.XVarName)), ref(program.TimeVarName)),
			add(mul(ref("k"), mul(ref(program.YVarName), ref(program.YVarName))), mul(num(2), ref(program.TimeVarName))),
		},
	}
	// mid(k) { return remap(inner(k), [x + 1, y - 3, z]); }
	coord := nary(program.Operation_COLLECT,
		add(ref(program.XVarName), num(1)),
		sub(ref(program.YVarName), num(3)),
		ref(program.ZVarName))
	mid := &program.Function{
		Parameters: []*program.Parameter{{Name: "k"}},
		Returns: []*program.Operand{
			nary(program.Operation_REMAP, fnCallOp("inner", ref("k")), coord),
		},
	}
	// outer(k) { return mid(k); }
	outer := &program.Function{
		Parameters: []*program.Parameter{{Name: "k"}},
		Returns:    []*program.Operand{fnCallOp("mid", ref("k"))},
	}

	pkg := &program.Package{Files: []*program.PackageFile{{
		FnTypes: []*program.FnType{
			{Name: "inner", Groups: []*program.FnGroup{{ParamCount: 1, Functions: []*program.Function{inner}}}},
			{Name: "mid", Groups: []*program.FnGroup{{ParamCount: 1, Functions: []*program.Function{mid}}}},
			{Name: "outer", Groups: []*program.FnGroup{{ParamCount: 1, Functions: []*program.Function{outer}}}},
		},
		Assignments: []*program.Assignment{multiAssign(fnCallOp("outer", num(3)), "a", "b")},
		Returns: []*program.Operand{
			nary(program.Operation_DERIV, ref("a"), ref(program.PVarName)),
			nary(program.Operation_DERIV, ref("b"), ref(program.PVarName)),
			nary(program.Operation_DERIV, ref("b"), ref(program.TimeVarName)),
		},
	}}}

	prog, err := Expand(&program.Program{Primary: pkg})
	if err != nil {
		t.Fatalf("Expand: %v", err)
	}
	rets := prog.Primary.Files[0].Returns
	pt := point{x: 0.5, y: 4.0, z: -1.0, time: 0.7}

	// a = 3*(x+1) + time -> da/dp = [3, 0, 0].
	gotA := evalVec(t, flattenRemap(rets[0]), pt)
	for i, want := range []float64{3, 0, 0} {
		if !closeEnough(gotA[i], want) {
			t.Errorf("da/dp[%d] = %v, want %v (full %v)", i, gotA[i], want, gotA)
		}
	}
	// b = 3*(y-3)^2 + 2*time -> db/dp = [0, 6*(y-3), 0] = [0, 6, 0]; db/dtime = 2.
	gotB := evalVec(t, flattenRemap(rets[1]), pt)
	for i, want := range []float64{0, 6 * (pt.y - 3), 0} {
		if !closeEnough(gotB[i], want) {
			t.Errorf("db/dp[%d] = %v, want %v (full %v)", i, gotB[i], want, gotB)
		}
	}
	if gotDt := evalScalar(t, flattenRemap(rets[2]), pt); !closeEnough(gotDt, 2) {
		t.Errorf("db/dtime = %v, want 2", gotDt)
	}
}

// TestDestructureNegatedVectorZeroTangent verifies that negating a constant
// vector returned through a tail-forwarded multi-return function preserves the
// sparse-zero scalar tangent (0 rather than -0), so length(-v) does not emit an
// ill-typed dot(vec3, scalar) in property-gradient differentiation.
func TestDestructureNegatedVectorZeroTangent(t *testing.T) {
	// vecPair() { return [1, 0, 0], [3, 0, 0]; }
	// wrapVecPair() { return vecPair(); }
	vecPair := &program.Function{Returns: []*program.Operand{
		rgb(1, 0, 0),
		rgb(3, 0, 0),
	}}
	wrapVecPair := &program.Function{Returns: []*program.Operand{fnCallOp("vecPair")}}
	d := &derivative{
		decls: map[string]*program.Operand{},
		multiDecls: map[string]multiBinding{
			"v0": {value: fnCallOp("wrapVecPair"), index: 0},
			"v1": {value: fnCallOp("wrapVecPair"), index: 1},
		},
		funcs: map[string][]*program.Function{
			"vecPair":     {vecPair},
			"wrapVecPair": {wrapVecPair},
		},
	}
	// length(-v1) has constant primal and zero spatial gradient; if -v1 produced
	// tangent -0 instead of 0, length's derivative would emit dot(-v1, -0).
	grad, err := d.gradient(call("length", neg(ref("v1"))))
	if err != nil {
		t.Fatalf("gradient(length(-v1)): %v", err)
	}
	got := evalVec(t, grad, point{x: 1, y: 2, z: 3})
	for i, c := range got {
		if !closeEnough(c, 0) {
			t.Errorf("grad[%d] = %v, want 0 (tree:\n%s)", i, c, grad.PrettyPrint(0))
		}
	}
}

// TestCompanionDestructuredMultiReturn checks companion generation when a
// tainted function destructures a tail-forwarded multi-return call internally,
// both propagating parameter tangent needs through the destructured local and
// shadowing a package-level variable of the same name.
func TestCompanionDestructuredMultiReturn(t *testing.T) {
	// pair(u) { return u, 2 * u; }
	// wrapPair(u) { return pair(u); }
	// probe(u) { a, b = wrapPair(u); return b.dp; }
	pairFn := &program.Function{
		Parameters: []*program.Parameter{{Name: "u"}},
		Returns:    []*program.Operand{ref("u"), mul(num(2), ref("u"))},
	}
	wrapPairFn := &program.Function{
		Parameters: []*program.Parameter{{Name: "u"}},
		Returns:    []*program.Operand{fnCallOp("pair", ref("u"))},
	}
	probeFn := &program.Function{
		Parameters:  []*program.Parameter{{Name: "u"}},
		Assignments: []*program.Assignment{multiAssign(fnCallOp("wrapPair", ref("u")), "a", "b")},
		Returns:     []*program.Operand{nary(program.Operation_DERIV, ref("b"), ref(program.PVarName))},
	}
	pkg := &program.Package{Files: []*program.PackageFile{{
		// Top-level "b" is a vec3 to catch accidental lookup of package decls
		// when local multi-assignment "b" must shadow it.
		Assignments: []*program.Assignment{{
			Variables:  []*program.Variable{{Name: "b"}},
			Expression: rgb(9, 9, 9),
		}},
		FnTypes: []*program.FnType{
			{Name: "pair", Groups: []*program.FnGroup{{ParamCount: 1, Functions: []*program.Function{pairFn}}}},
			{Name: "wrapPair", Groups: []*program.FnGroup{{ParamCount: 1, Functions: []*program.Function{wrapPairFn}}}},
			{Name: "probe", Groups: []*program.FnGroup{{ParamCount: 1, Functions: []*program.Function{probeFn}}}},
		},
		Returns: []*program.Operand{fnCallOp("probe", mul(num(5), ref(program.XVarName)))},
	}}}

	prog, err := Expand(&program.Program{Primary: pkg})
	if err != nil {
		t.Fatalf("Expand: %v", err)
	}
	comp := findFunction(prog.Primary, "probe__d")
	if comp == nil {
		t.Fatal("companion probe__d was not generated")
	}
	if len(comp.Parameters) != 4 {
		t.Fatalf("probe__d params = %v, want [u u__dp0 u__dp1 u__dp2]", comp.Parameters)
	}
	// Substitute probe__d's call arguments into its return expression:
	// d(2 * (5*x))/dp = [10, 0, 0].
	retCall := prog.Primary.Files[0].Returns[0].GetFnCall()
	if retCall == nil || retCall.Reference.Name != "probe__d" {
		t.Fatalf("expected call to probe__d, got %s", prog.Primary.Files[0].Returns[0].PrettyPrint(0))
	}
	body := comp.Returns[0]
	for i, p := range comp.Parameters {
		body = substRef(body, p.Name, retCall.Arguments[i])
	}
	got := evalVec(t, body, point{x: 1.2, y: -0.4, z: 0.8})
	for i, want := range []float64{10, 0, 0} {
		if !closeEnough(got[i], want) {
			t.Errorf("probe__d[%d] = %v, want %v (full %v)", i, got[i], want, got)
		}
	}
}

// TestCarryReturnPropertiesTailForwardedMultiReturn verifies that a function
// tail-forwarding a multi-return shape carrier forwards every slot's carried
// properties without collapsing the call to a single-slot carrier.
func TestCarryReturnPropertiesTailForwardedMultiReturn(t *testing.T) {
	// pair() {
	//   a = 1; a.color = [1, 0, 0];
	//   b = 2; b.color = [0, 0, 1];
	//   return a, b;
	// }
	// wrapPair() { return pair(); }
	// x, y = wrapPair();
	pairFn := &program.Function{
		Assignments: []*program.Assignment{
			coloredShape("a", num(1), rgb(1, 0, 0)),
			coloredShape("b", num(2), rgb(0, 0, 1)),
		},
		Returns: []*program.Operand{ref("a"), ref("b")},
	}
	wrapPairFn := &program.Function{
		Returns: []*program.Operand{fnCallOp("pair")},
	}
	prog := &program.Program{
		Primary: &program.Package{Files: []*program.PackageFile{{
			FnTypes: []*program.FnType{
				{Name: "pair", Groups: []*program.FnGroup{{ParamCount: 0, Functions: []*program.Function{pairFn}}}},
				{Name: "wrapPair", Groups: []*program.FnGroup{{ParamCount: 0, Functions: []*program.Function{wrapPairFn}}}},
			},
			Assignments: []*program.Assignment{multiAssign(fnCallOp("wrapPair"), "x", "y")},
			Returns:     []*program.Operand{bin(program.Operation_MIN, ref("x"), ref("y"))},
		}}},
	}

	if err := CarryReturnProperties(prog); err != nil {
		t.Fatalf("CarryReturnProperties: %v", err)
	}
	if fnNamed(prog, "wrapPair__color__0") == nil || fnNamed(prog, "wrapPair__color__1") == nil {
		t.Fatalf("expected per-slot companions wrapPair__color__0 and wrapPair__color__1")
	}

	var xyAssign *program.Assignment
	for _, a := range prog.Primary.Files[0].Assignments {
		if len(a.Variables) == 2 && a.Variables[0].Name == "x" && a.Variables[1].Name == "y" {
			xyAssign = a
			break
		}
	}
	if xyAssign == nil {
		t.Fatalf("destructured assignment x, y = wrapPair() was lost: %v", prog.Primary.Files[0].Assignments)
	}
	for i, v := range xyAssign.Variables {
		if !hasProperty(v, colorProperty) {
			t.Errorf("slot %d (%s) did not receive carried .color property", i, v.Name)
		}
	}
}

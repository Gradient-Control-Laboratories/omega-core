// Package lift folds the work a function does on its constant arguments,
// where the function reads p and so is kept as a call.
//
// The inliner folds a call whose every argument is constant, but it keeps a
// function that reads p as a call once it is called more than once, so the
// body ships once. What the body computes from its parameters alone then runs
// at every point, for every call, though no point changes it:
//
//	bushing(boreDia, series, length, at) {
//	  c  = bushingChamfer(boreDia);                 // a table of 25 rows
//	  ro = 0.5 * bushingOuterDia(boreDia, series);  // a table of 100
//	  rho = length(p.xy);
//	  ...
//	}
//
// A call that passes constants for those parameters is given a KERNEL of the
// function instead: the body, taking each such value as one more parameter,
// with a HELPER per value, a function of the parameters it reads and of
// nothing else, to compute it:
//
//	bushing__lift1(length, at, gsl_lift1, gsl_lift2) { rho = length(p.xy); ... }
//	bushing__lift1_k1(boreDia)         { return bushingChamfer(boreDia); }
//	bushing__lift1_k2(boreDia, series) { return 0.5 * bushingOuterDia(boreDia, series); }
//
//	bushing(20, 1, 20, -104)
//	  ->  bushing__lift1(20, -104, bushing__lift1_k1(20), bushing__lift1_k2(20, 1))
//
// The helpers read neither p nor time and their arguments are constant, so
// the inliner inlines them and the fold leaves a number: the tables are gone
// from the field, and every such call shares the one kernel.
//
// A value is lifted only along a path on which it folds. Which parameters a
// call passes constants for is its MASK, and the kernel is cut for that mask:
// only what the masked parameters decide is lifted, and the rest of the body
// is as it was. Inside a kernel a call may pass on what the kernel knows, a
// masked parameter or a local computed from them, and the callee's kernel for
// that mask is used in turn, its helpers written on the kernel's own names,
// from where this kernel's split carries them to its callers. So a table three
// calls down from the constants that decide it reaches them, and a helper is
// never left to run: a call that passes a slider's value, or one that follows
// time, keeps the function it had, and that function is not touched.
//
// f(a) is f'(a, g(a)) for any g that is a function of its arguments alone,
// whatever a is, so correctness asks only that a lifted expression read
// nothing but the parameters. pure admits only what it can see is so:
// arithmetic, the native functions of their arguments, a map or reduce over a
// function the body declares that is itself so, and functions it has checked
// the same way. A function it does not know, a remap, a property or any name
// it cannot place keeps the expression where it is.
package lift

import (
	"fmt"
	"strconv"
	"strings"

	"github.com/Gradient-Control-Laboratories/omega-core/program"
	"google.golang.org/protobuf/proto"
)

const (
	// liftCost is the least work worth a parameter: one transcendental
	// operation or one call. Sums and products stay in the kernel.
	liftCost = 1
	// maxLifts caps a kernel's added parameters, well under WGSL's 255.
	maxLifts = 48
	// maxCopyNodes is the largest argument a call copies into its helpers.
	maxCopyNodes = 12
)

// skipPkgs are packages whose functions are never split: text's glyph
// functions are kept whole by the inliner, for a backend to write as routines
// of their own.
var skipPkgs = map[string]bool{"text": true}

// builtinKeptWhole are the functions of the builtin package that a later pass
// or a backend knows by name, and writes its own code for: choose (constspec
// and the WGSL codegen's branch), cropToBox, which a declared box applies,
// shrinkToVanish, which marks a part (the WGSL codegen and fidget's
// converter), pruneBelow and simplified. A kernel of one would be another
// function to them, and the crop, the part or the stand-in would be lost.
//
// The rest of builtin is split as any library is. Its primitives are where a
// document's constants most often land: an axis's direction is normalized, a
// capped cylinder's length measured and a cone's angle turned into a sine and
// a cosine at every sample, from numbers the call wrote out.
var builtinKeptWhole = map[string]bool{
	"choose":         true,
	"cropToBox":      true,
	"shrinkToVanish": true,
	"pruneBelow":     true,
	"simplified":     true,
}

// keptWhole reports whether e is a function the lift never splits.
func keptWhole(e *fnEntry) bool {
	if e.pkgPath == "builtin" {
		return builtinKeptWhole[e.name]
	}
	return skipPkgs[e.pkgPath]
}

// Transform gives every call that passes constants a kernel of its callee
// with what those constants decide lifted out, and reports whether it changed
// anything.
func Transform(prog *program.Program) (bool, error) {
	if prog == nil {
		return false, nil
	}
	l := &lifter{
		fns:   map[fnKey]*fnEntry{},
		taken: map[string]bool{},
	}
	pkgs := append([]*program.Package{prog.Primary}, prog.Dependencies...)
	for i, pkg := range pkgs {
		if pkg != nil {
			l.index(pkg, pkgPathOf(pkg, i))
		}
	}
	for i, pkg := range pkgs {
		if pkg != nil {
			l.rewritePackage(pkg, pkgPathOf(pkg, i))
		}
	}
	return l.modified, nil
}

// pkgPathOf is the path references into pkg carry: none for the primary.
func pkgPathOf(pkg *program.Package, i int) string {
	if i == 0 {
		return ""
	}
	return pkg.Path
}

type fnKey struct {
	pkgPath string
	name    string
	params  int
}

type fnEntry struct {
	file    *program.PackageFile
	pkgPath string
	name    string
	fn      *program.Function

	// made is set on a kernel or a helper this run wrote: its body is already
	// as lifted as this run can make it.
	made bool
	// plans holds the kernel cut for each set of parameters its lifted values
	// read, and asked the answer already given for a mask (nil: nothing to
	// lift for it).
	plans map[string]*plan
	asked map[string]*plan
	busy  map[string]bool

	pureKnown   bool
	pureChecked bool
	pure        bool
}

type lifter struct {
	fns      map[fnKey]*fnEntry
	order    []*fnEntry
	taken    map[string]bool
	modified bool
}

// index records every top-level function of pkg that its name and parameter
// count pick out alone.
func (l *lifter) index(pkg *program.Package, pkgPath string) {
	for _, f := range pkg.Files {
		if f == nil {
			continue
		}
		for _, ft := range f.FnTypes {
			if ft == nil {
				continue
			}
			l.taken[pkgPath+"."+ft.Name] = true
			for _, g := range ft.Groups {
				if g == nil || len(g.Functions) != 1 || g.Functions[0] == nil {
					continue
				}
				e := &fnEntry{file: f, pkgPath: pkgPath, name: ft.Name, fn: g.Functions[0]}
				l.fns[fnKey{pkgPath, ft.Name, int(g.ParamCount)}] = e
				l.order = append(l.order, e)
			}
		}
	}
}

// site is where a call is written: the package, the names the enclosing body
// defines, and, inside a kernel being cut, the names that kernel knows and
// the kernels its calls have asked for. At file level and in a function as
// written nothing is known but constants.
type site struct {
	pkgPath string
	shadow  map[string]bool
	known   map[string]bool
	cut     *cutting
}

// cutting collects the kernels a kernel being cut calls. They are written to
// the program only if the kernel itself is, so a cut that lifts nothing
// leaves no trace.
type cutting struct {
	needs []need
}

type need struct {
	e  *fnEntry
	pl *plan
}

func (l *lifter) rewritePackage(pkg *program.Package, pkgPath string) {
	top := &site{pkgPath: pkgPath}
	for _, f := range pkg.Files {
		if f == nil {
			continue
		}
		for _, a := range f.Assignments {
			if a == nil {
				continue
			}
			l.operand(a.Expression, top)
			for _, v := range a.Variables {
				for _, prop := range v.GetProperties() {
					l.operand(prop.Expression, top)
				}
			}
			for _, op := range a.Range.Operands() {
				l.operand(op, top)
			}
		}
		for _, list := range [][]*program.Operand{f.Returns, f.ColorReturns, f.MaterialReturns, f.GradientReturns} {
			for _, r := range list {
				l.operand(r, top)
			}
		}
	}
	// A call written in a function's body with constants of its own is
	// redirected there too. Kernels and helpers added as the walk goes are
	// already done.
	for i := 0; i < len(l.order); i++ {
		if e := l.order[i]; e.pkgPath == pkgPath && !e.made {
			l.function(e.fn, pkgPath, nil)
		}
	}
}

func (l *lifter) function(fn *program.Function, pkgPath string, outer map[string]bool) {
	if fn == nil {
		return
	}
	at := &site{pkgPath: pkgPath, shadow: localNames(fn, outer)}
	for _, a := range fn.Assignments {
		if a == nil {
			continue
		}
		l.operand(a.Expression, at)
		for _, v := range a.Variables {
			for _, prop := range v.GetProperties() {
				l.operand(prop.Expression, at)
			}
		}
	}
	for _, r := range fn.Returns {
		l.operand(r, at)
	}
	for _, ft := range fn.FnTypes {
		if ft == nil {
			continue
		}
		for _, g := range ft.Groups {
			if g == nil {
				continue
			}
			for _, nested := range g.Functions {
				l.function(nested, pkgPath, at.shadow)
			}
		}
	}
}

// localNames are the names fn's body gives a meaning of its own, over those of
// the functions it is declared in: a call to one of them is not a call to the
// file's function of that name.
func localNames(fn *program.Function, outer map[string]bool) map[string]bool {
	names := map[string]bool{}
	for n := range outer {
		names[n] = true
	}
	for _, prm := range fn.Parameters {
		if prm != nil {
			names[prm.Name] = true
		}
	}
	for _, a := range fn.Assignments {
		if a == nil {
			continue
		}
		for _, v := range a.Variables {
			if v != nil {
				names[v.Name] = true
			}
		}
	}
	for _, ft := range fn.FnTypes {
		if ft != nil {
			names[ft.Name] = true
		}
	}
	return names
}

func (l *lifter) operand(op *program.Operand, at *site) {
	if op == nil {
		return
	}
	switch t := op.T.(type) {
	case *program.Operand_Expression:
		if t.Expression != nil {
			for _, o := range t.Expression.Operands {
				l.operand(o, at)
			}
		}
	case *program.Operand_FnCall:
		if t.FnCall != nil {
			for _, a := range t.FnCall.Arguments {
				l.operand(a, at)
			}
			l.call(op, t.FnCall, at)
		}
	}
}

// callee is the indexed function fc calls from code in pkgPath, or nil.
func (l *lifter) callee(fc *program.FnCall, pkgPath string, shadow map[string]bool) *fnEntry {
	r := fc.Reference
	if r == nil {
		return nil
	}
	path := r.PkgPath
	if path == "" {
		if r.Prefix != "" || shadow[r.Name] {
			return nil
		}
		path = pkgPath
	}
	return l.fns[fnKey{path, r.Name, len(fc.Arguments)}]
}

// call redirects fc to the kernel its callee has for the arguments this call
// can supply, handing it each lifted value as a call to that value's helper.
func (l *lifter) call(op *program.Operand, fc *program.FnCall, at *site) {
	e := l.callee(fc, at.pkgPath, at.shadow)
	if e == nil || e.made {
		return
	}
	mask := make([]bool, len(fc.Arguments))
	any := false
	for i, a := range fc.Arguments {
		if supplies(a, at.known) {
			mask[i] = true
			any = true
		}
	}
	if !any {
		return
	}
	pl := l.planFor(e, mask)
	if pl == nil {
		return
	}
	if at.cut != nil {
		at.cut.needs = append(at.cut.needs, need{e, pl})
	} else {
		l.emit(e, pl)
		l.modified = true
	}
	args := make([]*program.Operand, 0, len(pl.keep)+len(pl.lifts))
	for _, i := range pl.keep {
		args = append(args, fc.Arguments[i])
	}
	for _, lf := range pl.lifts {
		helperArgs := make([]*program.Operand, 0, len(lf.params))
		for _, i := range lf.params {
			helperArgs = append(helperArgs, helperArg(fc.Arguments[i]))
		}
		args = append(args, &program.Operand{
			Start: op.Start,
			End:   op.End,
			T: &program.Operand_FnCall{FnCall: &program.FnCall{
				Reference: &program.Reference{Prefix: fc.Reference.Prefix, Name: lf.helper, PkgPath: fc.Reference.PkgPath},
				Arguments: helperArgs,
			}},
		})
	}
	fc.Arguments = args
	fc.Reference.Name = pl.kernel
	fc.Reference.RefPath = ""
}

// supplies reports whether a call can hand arg to a helper that will fold: a
// constant, or, inside a kernel being cut, a name that kernel knows (or a
// little arithmetic on those), which the kernel's own split carries out to
// the constants behind it.
//
// A value that is neither, a slider's or one that follows time, would leave
// the helper to run. The inliner would then write its body out at the call,
// in each of the fields a document compiles to, for no gain: such a call
// keeps the function it had. Anything that might evaluate a field is refused
// too, since the call writes the argument once for the kernel and again for
// each helper that reads it.
func supplies(arg *program.Operand, known map[string]bool) bool {
	n := 0
	return suppliesUpTo(arg, known, &n)
}

func suppliesUpTo(op *program.Operand, known map[string]bool, n *int) bool {
	if op == nil {
		return false
	}
	*n++
	if *n > maxCopyNodes {
		return false
	}
	if len(op.ConstValues) > 0 {
		return true
	}
	switch t := op.T.(type) {
	case *program.Operand_Value:
		return true
	case *program.Operand_Reference:
		r := t.Reference
		return r != nil && r.Prefix == "" && known[r.Name]
	case *program.Operand_Expression:
		if t.Expression == nil || !arithmetic[t.Expression.Operation] {
			return false
		}
		operands := t.Expression.Operands
		if t.Expression.Operation == program.Operation_ACCESS && len(operands) == 2 {
			operands = operands[:1]
		}
		for _, o := range operands {
			if !suppliesUpTo(o, known, n) {
				return false
			}
		}
		return true
	}
	return false
}

// register makes pl's kernel and helpers known to the pass, so a kernel being
// cut around a call to them can see that the helpers are functions of their
// arguments alone. They are not in the program until emit writes them.
func (l *lifter) register(e *fnEntry, pl *plan) {
	add := func(name string, fn *program.Function) {
		l.fns[fnKey{e.pkgPath, name, len(fn.Parameters)}] = &fnEntry{file: e.file, pkgPath: e.pkgPath, name: name, fn: fn, made: true}
	}
	add(pl.kernel, pl.kernelFn)
	for _, lf := range pl.lifts {
		add(lf.helper, lf.fn)
	}
}

// emit adds pl's kernel and helpers to the file that declares e, once, and
// the kernels that kernel calls.
func (l *lifter) emit(e *fnEntry, pl *plan) {
	if pl.emitted {
		return
	}
	pl.emitted = true
	add := func(name string, fn *program.Function) {
		e.file.FnTypes = append(e.file.FnTypes, &program.FnType{
			Name:   name,
			Groups: []*program.FnGroup{{ParamCount: int32(len(fn.Parameters)), Functions: []*program.Function{fn}}},
		})
	}
	add(pl.kernel, pl.kernelFn)
	for _, lf := range pl.lifts {
		add(lf.helper, lf.fn)
	}
	for _, n := range pl.needs {
		l.emit(n.e, n.pl)
	}
}

// freshName is an unused name for a kernel of e.
func (l *lifter) freshName(e *fnEntry) string {
	for n := 1; ; n++ {
		c := fmt.Sprintf("%s__lift%d", e.name, n)
		if !l.taken[e.pkgPath+"."+c] {
			l.taken[e.pkgPath+"."+c] = true
			return c
		}
	}
}

// arithmetic are the operations that are functions of their operands alone.
// A remap, a derivative and the property queries are not among them, and a
// map or reduce is judged by its function (pureFold).
var arithmetic = map[program.Operation]bool{
	program.Operation_ADD: true, program.Operation_SUB: true, program.Operation_MUL: true,
	program.Operation_DIV: true, program.Operation_MODULO: true, program.Operation_MIN: true,
	program.Operation_MAX: true, program.Operation_AND: true, program.Operation_OR: true,
	program.Operation_NOT: true, program.Operation_SQUARE: true, program.Operation_SQRT: true,
	program.Operation_FLOOR: true, program.Operation_CEIL: true, program.Operation_ROUND: true,
	program.Operation_NEG: true, program.Operation_ABS: true, program.Operation_EXP: true,
	program.Operation_LN: true, program.Operation_POW: true, program.Operation_SIN: true,
	program.Operation_COS: true, program.Operation_TAN: true, program.Operation_ASIN: true,
	program.Operation_ACOS: true, program.Operation_ATAN: true, program.Operation_ATAN2: true,
	program.Operation_GT: true, program.Operation_GE: true, program.Operation_EQ: true,
	program.Operation_NE: true, program.Operation_LE: true, program.Operation_LT: true,
	program.Operation_COMPARE: true, program.Operation_COLLECT: true, program.Operation_ACCESS: true,
	program.Operation_SELECT: true, program.Operation_INDEX: true,
}

// transcendental are the arithmetic operations dear enough to lift alone.
var transcendental = map[program.Operation]bool{
	program.Operation_SQRT: true, program.Operation_EXP: true, program.Operation_LN: true,
	program.Operation_POW: true, program.Operation_SIN: true, program.Operation_COS: true,
	program.Operation_TAN: true, program.Operation_ASIN: true, program.Operation_ACOS: true,
	program.Operation_ATAN: true, program.Operation_ATAN2: true,
}

// pureBuiltins are the native builtins that are functions of their arguments
// alone (constspec's list). The rest of program.IsBuiltin's names read meshes,
// fields or the UI.
var pureBuiltins = map[string]bool{
	"acosh": true, "asinh": true, "atanh": true, "clamp": true, "cosh": true, "cross": true,
	"degrees": true, "distance": true, "dot": true, "exp2": true, "fract": true, "length": true,
	"normalize": true, "radians": true, "sign": true, "sinh": true, "tanh": true, "trunc": true,
}

// scope is where an expression is judged: the names known to be functions of
// the parameters alone, the names the body defines (so a call through one is
// not taken for a call to the file's function of that name), and the body's
// own functions, which a map or a reduce may name.
type scope struct {
	l       *lifter
	pkgPath string
	env     map[string]bool
	shadow  map[string]bool
	nested  map[string]*program.Function
}

// pure reports whether op is a function of the scope's names alone.
func (sc *scope) pure(op *program.Operand) bool {
	if op == nil {
		return false
	}
	if len(op.ConstValues) > 0 {
		return true
	}
	switch t := op.T.(type) {
	case *program.Operand_Value:
		return true
	case *program.Operand_Reference:
		r := t.Reference
		return r != nil && r.Prefix == "" && sc.env[r.Name]
	case *program.Operand_Expression:
		if t.Expression == nil {
			return false
		}
		if t.Expression.Operation == program.Operation_MAP || t.Expression.Operation == program.Operation_REDUCE {
			return sc.pureFold(t.Expression)
		}
		if !arithmetic[t.Expression.Operation] {
			return false
		}
		operands := t.Expression.Operands
		if t.Expression.Operation == program.Operation_ACCESS {
			if len(operands) != 2 {
				return false
			}
			operands = operands[:1] // the second names the member
		}
		for _, o := range operands {
			if !sc.pure(o) {
				return false
			}
		}
		return true
	case *program.Operand_FnCall:
		fc := t.FnCall
		if fc == nil || fc.Reference == nil {
			return false
		}
		if e := sc.l.callee(fc, sc.pkgPath, sc.shadow); e != nil {
			if !sc.l.isPure(e) {
				return false
			}
		} else if fc.Reference.Prefix != "" || fc.Reference.PkgPath != "" || sc.shadow[fc.Reference.Name] ||
			!pureBuiltins[fc.Reference.Name] {
			return false
		}
		for _, a := range fc.Arguments {
			if !sc.pure(a) {
				return false
			}
		}
		return true
	}
	return false
}

// pureFold reports whether a map or a reduce is a function of the scope's
// names alone: its function is one the body declares, itself such a function
// of its own parameters and the scope's names, and what it runs over is too.
// A catalog table is this, reduce(map(rows, row => value * onRow(key, ...))).
func (sc *scope) pureFold(expr *program.Expression) bool {
	callback := 0
	if expr.Operation == program.Operation_REDUCE && len(expr.Operands) >= 3 {
		callback = 1
	}
	if callback >= len(expr.Operands) {
		return false
	}
	for i, o := range expr.Operands {
		if i == callback {
			if !sc.pureCallback(o) {
				return false
			}
		} else if !sc.pure(o) {
			return false
		}
	}
	return true
}

func (sc *scope) pureCallback(op *program.Operand) bool {
	ref, ok := op.T.(*program.Operand_Reference)
	if !ok || ref.Reference == nil || ref.Reference.Prefix != "" {
		return false
	}
	fn := sc.nested[ref.Reference.Name]
	if fn == nil || len(fn.FnTypes) > 0 || len(fn.Returns) != 1 {
		return false
	}
	inner := &scope{l: sc.l, pkgPath: sc.pkgPath, env: map[string]bool{}, shadow: localNames(fn, sc.shadow)}
	for n := range sc.env {
		inner.env[n] = true
	}
	for _, prm := range fn.Parameters {
		if prm == nil {
			return false
		}
		inner.env[prm.Name] = true
	}
	for _, a := range fn.Assignments {
		if a == nil || len(a.Variables) != 1 || a.Variables[0] == nil || len(a.Variables[0].Properties) > 0 {
			return false
		}
		if !inner.pure(a.Expression) {
			return false
		}
		inner.env[a.Variables[0].Name] = true
	}
	return inner.pure(fn.Returns[0])
}

// isPure reports whether e's function is one of its parameters alone: one
// return, and every local and the return built by pure from the parameters
// and the locals above it.
func (l *lifter) isPure(e *fnEntry) bool {
	if e.pureKnown {
		return e.pure
	}
	if e.pureChecked {
		return false // asked about while being checked: a cycle, which GSL forbids
	}
	e.pureChecked = true
	e.pure = l.checkPure(e)
	e.pureKnown = true
	return e.pure
}

func (l *lifter) checkPure(e *fnEntry) bool {
	fn := e.fn
	if len(fn.Returns) != 1 {
		return false
	}
	sc := &scope{l: l, pkgPath: e.pkgPath, env: map[string]bool{}, shadow: localNames(fn, nil), nested: map[string]*program.Function{}}
	for _, ft := range fn.FnTypes {
		if ft != nil && len(ft.Groups) == 1 && ft.Groups[0] != nil && len(ft.Groups[0].Functions) == 1 {
			sc.nested[ft.Name] = ft.Groups[0].Functions[0]
		}
	}
	for _, prm := range fn.Parameters {
		if prm == nil {
			return false
		}
		sc.env[prm.Name] = true
	}
	for _, a := range fn.Assignments {
		if a == nil || len(a.Variables) != 1 || a.Variables[0] == nil || len(a.Variables[0].Properties) > 0 {
			return false
		}
		if sc.env[a.Variables[0].Name] || !sc.pure(a.Expression) {
			return false
		}
		sc.env[a.Variables[0].Name] = true
	}
	return sc.pure(fn.Returns[0])
}

// plan is a kernel of a function and what it takes in place of computing.
type plan struct {
	kernel   string
	kernelFn *program.Function
	keep     []int // the function's parameters the kernel still takes, by index
	lifts    []*lifted
	needs    []need // the kernels the kernel's body calls
	emitted  bool
}

// lifted is one value a kernel takes in place of computing it.
type lifted struct {
	param  string // the kernel's parameter
	helper string
	fn     *program.Function
	params []int // the function's parameters the helper takes, by index
}

// planFor is e's kernel for a call that supplies the masked parameters, or
// nil when they decide nothing worth lifting.
//
// Two masks that lift the same values share a kernel: it is kept by the
// parameters its helpers read, which every call given it supplies.
func (l *lifter) planFor(e *fnEntry, mask []bool) *plan {
	key := maskKey(mask)
	if pl, ok := e.asked[key]; ok {
		return pl
	}
	if e.busy[key] {
		return nil // being cut: a cycle, which GSL forbids
	}
	if e.asked == nil {
		e.asked, e.plans, e.busy = map[string]*plan{}, map[string]*plan{}, map[string]bool{}
	}
	e.busy[key] = true
	pl := l.buildPlan(e, mask)
	delete(e.busy, key)
	if pl != nil {
		reads := make([]bool, len(mask))
		for _, lf := range pl.lifts {
			for _, i := range lf.params {
				reads[i] = true
			}
		}
		by := maskKey(reads)
		if same, ok := e.plans[by]; ok {
			pl = same
		} else {
			pl.kernel = l.freshName(e)
			for k, lf := range pl.lifts {
				lf.helper = fmt.Sprintf("%s_k%d", pl.kernel, k+1)
			}
			l.register(e, pl)
			e.plans[by] = pl
		}
	}
	e.asked[key] = pl
	return pl
}

func maskKey(mask []bool) string {
	b := make([]byte, len(mask))
	for i, m := range mask {
		b[i] = '0'
		if m {
			b[i] = '1'
		}
	}
	return string(b)
}

func (l *lifter) buildPlan(e *fnEntry, mask []bool) *plan {
	src := e.fn
	if keptWhole(e) || len(src.Parameters) != len(mask) || len(src.FnTypes) > 0 || len(src.Returns) == 0 {
		return nil
	}
	shadow := localNames(src, nil)
	paramAt := map[string]int{}
	for i, prm := range src.Parameters {
		if prm == nil {
			return nil
		}
		if _, dup := paramAt[prm.Name]; dup {
			return nil
		}
		paramAt[prm.Name] = i
	}
	assigned := map[string]bool{}
	for _, a := range src.Assignments {
		if a == nil {
			return nil
		}
		for _, v := range a.Variables {
			if v == nil || assigned[v.Name] {
				return nil
			}
			if _, isParam := paramAt[v.Name]; isParam {
				return nil
			}
			assigned[v.Name] = true
		}
	}

	fn := proto.Clone(src).(*program.Function)
	cut := &cutting{}

	// What the kernel knows: the masked parameters, and each local that is a
	// function of what it knows already. A call in the body is redirected on
	// the way, against what is known when it is reached, so the helpers it
	// gains are known in turn and lifted with the rest.
	sc := &scope{l: l, pkgPath: e.pkgPath, env: map[string]bool{}, shadow: shadow}
	for name, i := range paramAt {
		if mask[i] {
			sc.env[name] = true
		}
	}
	at := &site{pkgPath: e.pkgPath, shadow: shadow, known: sc.env, cut: cut}
	defs := map[string]*program.Operand{}
	pureAt := map[int]bool{}
	for i, a := range fn.Assignments {
		l.operand(a.Expression, at)
		// A local that carries properties stays where it is: what reads them
		// reads them off the declaration.
		if len(a.Variables) == 1 && len(a.Variables[0].Properties) == 0 && sc.pure(a.Expression) {
			name := a.Variables[0].Name
			sc.env[name] = true
			defs[name] = a.Expression
			pureAt[i] = true
		}
	}
	for _, r := range fn.Returns {
		l.operand(r, at)
	}

	b := &builder{sc: sc, defs: defs, costs: map[string]int{}, byKey: map[string]int{}, taken: map[string]bool{}}
	for n := range shadow {
		b.taken[n] = true
	}
	// A property's expression is left as written. The expansion has already
	// made its own function of each property a call can carry, which is
	// split on its own account, and a value lifted for one here would be a
	// parameter of this kernel that its field never reads.
	for i, a := range fn.Assignments {
		if !pureAt[i] {
			a.Expression = b.rewrite(a.Expression)
		}
	}
	for i, r := range fn.Returns {
		if !sc.pure(r) {
			fn.Returns[i] = b.rewrite(r)
		}
	}
	if len(b.exprs) == 0 || len(b.exprs) > maxLifts {
		return nil
	}

	pl := &plan{needs: cut.needs}

	// One helper per lifted value: the parameters and the pure locals its
	// expression reads, through the locals those read in turn.
	for k, expr := range b.exprs {
		names := map[string]bool{}
		readsThrough(expr, defs, names)
		helper := &program.Function{}
		var params []int
		for i, prm := range src.Parameters {
			if names[prm.Name] {
				params = append(params, i)
				helper.Parameters = append(helper.Parameters, proto.Clone(prm).(*program.Parameter))
			}
		}
		for i, a := range fn.Assignments {
			if pureAt[i] && names[a.Variables[0].Name] {
				helper.Assignments = append(helper.Assignments, proto.Clone(a).(*program.Assignment))
			}
		}
		helper.Returns = []*program.Operand{proto.Clone(expr).(*program.Operand)}
		clearTypes(helper)
		pl.lifts = append(pl.lifts, &lifted{param: b.names[k], fn: helper, params: params})
	}

	// The kernel drops the pure locals nothing in it reads any more, then the
	// parameters nothing reads, and takes the lifted values after those left.
	needed := map[string]bool{}
	for i, a := range fn.Assignments {
		if !pureAt[i] {
			readsThrough(a.Expression, defs, needed)
		}
		for _, v := range a.Variables {
			for _, prop := range v.Properties {
				if prop != nil {
					readsThrough(prop.Expression, defs, needed)
				}
			}
		}
	}
	for _, r := range fn.Returns {
		readsThrough(r, defs, needed)
	}
	var kept []*program.Assignment
	for i, a := range fn.Assignments {
		if !pureAt[i] || needed[a.Variables[0].Name] {
			kept = append(kept, a)
		}
	}
	fn.Assignments = kept
	var params []*program.Parameter
	for i, prm := range fn.Parameters {
		if needed[prm.Name] {
			pl.keep = append(pl.keep, i)
			params = append(params, prm)
		}
	}
	start := src.Parameters[0].Start
	for _, lf := range pl.lifts {
		params = append(params, &program.Parameter{Start: start, Name: lf.param})
	}
	fn.Parameters = params
	pl.kernelFn = fn
	return pl
}

// builder replaces, in a function's clone, each expression worth lifting with
// a reference to the kernel parameter that will carry it.
type builder struct {
	sc    *scope
	defs  map[string]*program.Operand
	costs map[string]int
	taken map[string]bool

	exprs []*program.Operand // the lifted expressions, as the function wrote them
	names []string           // the kernel parameter each became
	byKey map[string]int
}

// rewrite returns op with every largest subexpression that is a function of
// what the kernel knows, and costs enough, replaced by its kernel parameter.
func (b *builder) rewrite(op *program.Operand) *program.Operand {
	if op == nil {
		return op
	}
	if b.sc.pure(op) {
		if b.cost(op) < liftCost {
			return op
		}
		key := keyOf(op)
		k, ok := b.byKey[key]
		if !ok {
			k = len(b.exprs)
			b.byKey[key] = k
			b.exprs = append(b.exprs, op)
			b.names = append(b.names, b.freshParam())
		}
		return &program.Operand{
			Start: op.Start,
			End:   op.End,
			T:     &program.Operand_Reference{Reference: &program.Reference{Name: b.names[k]}},
		}
	}
	switch t := op.T.(type) {
	case *program.Operand_Expression:
		if t.Expression == nil {
			return op
		}
		operands := t.Expression.Operands
		if t.Expression.Operation == program.Operation_ACCESS && len(operands) == 2 {
			operands = operands[:1]
		}
		for i, o := range operands {
			t.Expression.Operands[i] = b.rewrite(o)
		}
	case *program.Operand_FnCall:
		if t.FnCall != nil {
			for i, a := range t.FnCall.Arguments {
				t.FnCall.Arguments[i] = b.rewrite(a)
			}
		}
	}
	return op
}

func (b *builder) freshParam() string {
	for n := len(b.names) + 1; ; n++ {
		c := fmt.Sprintf("gsl_lift%d", n)
		if !b.taken[c] {
			b.taken[c] = true
			return c
		}
	}
}

// cost counts the transcendental operations and calls in op, through the pure
// locals it names. A constant costs nothing: the fold has it already.
func (b *builder) cost(op *program.Operand) int {
	if op == nil || len(op.ConstValues) > 0 {
		return 0
	}
	switch t := op.T.(type) {
	case *program.Operand_Reference:
		r := t.Reference
		if r == nil || r.Prefix != "" {
			return 0
		}
		def, ok := b.defs[r.Name]
		if !ok {
			return 0
		}
		if c, ok := b.costs[r.Name]; ok {
			return c
		}
		b.costs[r.Name] = 0
		c := b.cost(def)
		b.costs[r.Name] = c
		return c
	case *program.Operand_Expression:
		if t.Expression == nil {
			return 0
		}
		c := 0
		if transcendental[t.Expression.Operation] {
			c = 1
		}
		operands := t.Expression.Operands
		if t.Expression.Operation == program.Operation_ACCESS && len(operands) == 2 {
			operands = operands[:1]
		}
		for _, o := range operands {
			c += b.cost(o)
		}
		return c
	case *program.Operand_FnCall:
		c := 1
		if t.FnCall != nil {
			for _, a := range t.FnCall.Arguments {
				c += b.cost(a)
			}
		}
		return c
	}
	return 0
}

// clearTypes drops the types written on fn's parameters, locals and operands,
// so the next analysis works them out where the helper is used.
//
// A function that takes a scalar or a vector is typed afresh for each call,
// but lowering leaves the type of whichever call it saw on the calls it
// writes in the body (period * 0.5 as vector.multiplyScalar, a vec2 if the
// last caller passed one). Nothing reads that in a function's body. A helper
// is inlined at file level, though, where the analysis takes a type already
// written as final: beam_gallery's octet got a vec2 for a three-component
// constant that way.
func clearTypes(fn *program.Function) {
	for _, prm := range fn.Parameters {
		prm.Type = nil
	}
	for _, a := range fn.Assignments {
		for _, v := range a.Variables {
			v.Type = nil
		}
		clearOperandTypes(a.Expression)
	}
	for _, r := range fn.Returns {
		clearOperandTypes(r)
	}
}

func clearOperandTypes(op *program.Operand) {
	if op == nil {
		return
	}
	op.Type = nil
	switch t := op.T.(type) {
	case *program.Operand_Expression:
		if t.Expression != nil {
			for _, o := range t.Expression.Operands {
				clearOperandTypes(o)
			}
		}
	case *program.Operand_FnCall:
		if t.FnCall != nil {
			for _, a := range t.FnCall.Arguments {
				clearOperandTypes(a)
			}
		}
	}
}

// readsThrough adds to names every unqualified name op reads, and those the
// pure locals among them read in turn.
func readsThrough(op *program.Operand, defs map[string]*program.Operand, names map[string]bool) {
	if op == nil {
		return
	}
	switch t := op.T.(type) {
	case *program.Operand_Reference:
		r := t.Reference
		if r == nil || r.Prefix != "" || names[r.Name] {
			return
		}
		names[r.Name] = true
		if def, ok := defs[r.Name]; ok {
			readsThrough(def, defs, names)
		}
	case *program.Operand_Expression:
		if t.Expression == nil {
			return
		}
		operands := t.Expression.Operands
		if t.Expression.Operation == program.Operation_ACCESS && len(operands) == 2 {
			operands = operands[:1]
		}
		for _, o := range operands {
			readsThrough(o, defs, names)
		}
	case *program.Operand_FnCall:
		if t.FnCall != nil {
			for _, a := range t.FnCall.Arguments {
				readsThrough(a, defs, names)
			}
		}
	}
}

// keyOf writes op's structure, so two spellings of one expression in a
// function lift to one parameter.
func keyOf(op *program.Operand) string {
	var sb strings.Builder
	writeKey(&sb, op)
	return sb.String()
}

func writeKey(sb *strings.Builder, op *program.Operand) {
	if op == nil {
		sb.WriteString("nil")
		return
	}
	switch t := op.T.(type) {
	case *program.Operand_Value:
		sb.WriteString(strconv.FormatFloat(t.Value, 'g', -1, 64))
	case *program.Operand_Reference:
		if r := t.Reference; r != nil {
			sb.WriteString("$" + r.Prefix + "." + r.Name)
		}
	case *program.Operand_Expression:
		if t.Expression == nil {
			sb.WriteString("nil")
			return
		}
		sb.WriteString(t.Expression.Operation.String())
		sb.WriteByte('(')
		for i, o := range t.Expression.Operands {
			if i > 0 {
				sb.WriteByte(',')
			}
			writeKey(sb, o)
		}
		sb.WriteByte(')')
	case *program.Operand_FnCall:
		if t.FnCall == nil || t.FnCall.Reference == nil {
			sb.WriteString("nil")
			return
		}
		r := t.FnCall.Reference
		sb.WriteString("@" + r.PkgPath + "|" + r.Prefix + "." + r.Name)
		sb.WriteByte('(')
		for i, a := range t.FnCall.Arguments {
			if i > 0 {
				sb.WriteByte(',')
			}
			writeKey(sb, a)
		}
		sb.WriteByte(')')
	default:
		// Nothing else is lifted; a key no other operand shares.
		fmt.Fprintf(sb, "?%p", op)
	}
}

// helperArg is the argument a call hands a helper for arg: a copy, or, for a
// constant that reads another package's variable, the constant's literal.
//
// The WGSL backend takes a variable of another package for a parameter of the
// shader (vector.dirZ is passed down as vector_dirZ), so a helper handed
// -vector.dirZ is a call it cannot fold, and its body runs at every sample.
// The assembler has already found the value: written out, it folds as any
// literal does. A helper of the builtin package needs this most, since the
// inliner never writes one out at the call.
func helperArg(arg *program.Operand) *program.Operand {
	if lit := literalOf(arg); lit != nil && readsOtherPackage(arg) {
		return lit
	}
	return proto.Clone(arg).(*program.Operand)
}

// literalOf is the literal of a constant number or vector, or nil.
func literalOf(op *program.Operand) *program.Operand {
	vals := op.ConstValues
	switch {
	case len(vals) == 1 && (op.Type == nil || op.Type.IsScalar()):
		return &program.Operand{Start: op.Start, End: op.End, Type: program.NewScalarType(),
			ConstValues: []float64{vals[0]}, T: &program.Operand_Value{Value: vals[0]}}
	case len(vals) >= 2 && len(vals) <= 4 && op.Type != nil && op.Type.IsList() &&
		int(op.Type.Size) == len(vals) && op.Type.ElemType != nil && op.Type.ElemType.IsScalar():
		elems := make([]*program.Operand, len(vals))
		for i, v := range vals {
			elems[i] = &program.Operand{Start: op.Start, End: op.End, Type: program.NewScalarType(),
				ConstValues: []float64{v}, T: &program.Operand_Value{Value: v}}
		}
		lit := program.NewExpression(program.Operation_COLLECT, elems, op.Start, op.End)
		lit.Type = program.NewListType(int32(len(vals)), program.NewScalarType())
		lit.ConstValues = append([]float64(nil), vals...)
		return lit
	}
	return nil
}

// readsOtherPackage reports whether op reads a variable of a package other
// than its own and builtin.
func readsOtherPackage(op *program.Operand) bool {
	if op == nil {
		return false
	}
	switch t := op.T.(type) {
	case *program.Operand_Reference:
		return t.Reference != nil && t.Reference.PkgPath != "" && t.Reference.PkgPath != "builtin"
	case *program.Operand_Expression:
		for _, o := range t.Expression.Operands {
			if readsOtherPackage(o) {
				return true
			}
		}
	case *program.Operand_FnCall:
		for _, a := range t.FnCall.Arguments {
			if readsOtherPackage(a) {
				return true
			}
		}
	}
	return false
}

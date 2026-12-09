// Package typespec gives a function one body per class of argument types its
// calls pass, before lowering reads those types.
//
// A function's body is shared by all its calls, and type inference writes the
// types of the call it saw last onto it. Lowering then rewrites the body's
// operators by those types: with a vector caller anywhere,
//
//	mix(a, b, t) { return a + (b - a) * t; }
//
// becomes vector.addVector(a, vector.multiplyScalar(b - a, t)) for every
// caller, the scalar ones included (issue #246). This pass clones such a
// function once per class of its arguments (lower.OperatorClass: scalar,
// vector, matrix, other), so each clone is typed, and lowered, for calls of
// one class. vec2 and vec3 calls lower alike and share a body.
//
// Only a function whose lowering depends on those types is split: one whose
// own body has an operator lowering rewrites by type (lower.TypeDirected), or
// that calls such a function. The rest are left whole, the markers a backend
// knows by name among them (detailValue, simpleValue, pruneBelow, choose: each
// returns an argument as it is), and the vector library, whose functions are
// a map the backends write per call (and the WGSL codegen as an operator, by
// the function's name).
//
// A call's argument types can be trusted only once the function it sits in is
// typed for its own calls alone, so the pass works down from the top level in
// rounds: a function is split once every call to it sits at top level or in a
// function already settled, and the program is retyped between rounds.
package typespec

import (
	"fmt"
	"strings"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/lower"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
	"google.golang.org/protobuf/proto"
)

// maxRounds bounds the split-retype rounds: each settles at least one more
// level of calls below the top level.
const maxRounds = 32

// Transform specializes prog as described above. retype re-links and retypes
// the program; it is called after each round that cloned anything. It
// reports whether anything changed.
// Invariant: prog and its packages, files, functions, statements, and AST nodes
// are non-nil (guaranteed by the parser and linker).
func Transform(prog *program.Program, retype func() error) (bool, error) {
	if prog == nil {
		return false, nil
	}
	// Type inference keeps a top-level expression's type without looking
	// inside it again, so a call redirected beneath one would never be typed:
	// each retype starts from the top-level expressions untyped.
	inner := retype
	retype = func() error {
		clearTopLevelTypes(prog)
		return inner()
	}
	s := &specializer{clones: map[string]string{}, taken: map[string]bool{}}
	changed := false
	for round := 0; round < maxRounds; round++ {
		s.index(prog)
		if !s.splitRound(prog) {
			break
		}
		changed = true
		if err := retype(); err != nil {
			return true, err
		}
	}
	return changed, nil
}

type fnKey struct {
	pkgPath string
	name    string
	params  int
}

type fnEntry struct {
	file *program.PackageFile
	name string
	path string
	fn   *program.Function
}

// site is one call: the call, and the top-level function whose body holds it
// (nil at a file's top level).
type site struct {
	fc   *program.FnCall
	host *program.Function
	path string
}

type specializer struct {
	fns    map[fnKey]*fnEntry
	byFn   map[*program.Function]*fnEntry
	clones map[string]string // callee and argument classes -> clone name
	taken  map[string]bool
}

func pkgs(prog *program.Program) []*program.Package {
	return append([]*program.Package{prog.Primary}, prog.Dependencies...)
}

func pkgPathOf(pkg *program.Package, i int) string {
	if i == 0 {
		return ""
	}
	return pkg.Path
}

func (s *specializer) index(prog *program.Program) {
	s.fns = map[fnKey]*fnEntry{}
	s.byFn = map[*program.Function]*fnEntry{}
	for i, pkg := range pkgs(prog) {
		path := pkgPathOf(pkg, i)
		for _, f := range pkg.Files {
			for _, ft := range f.FnTypes {
				s.taken[path+"."+ft.Name] = true
				for _, g := range ft.Groups {
					for _, fn := range g.Functions {
						e := &fnEntry{file: f, name: ft.Name, path: path, fn: fn}
						s.fns[fnKey{path, ft.Name, int(g.ParamCount)}] = e
						s.byFn[fn] = e
					}
				}
			}
		}
	}
}

// callee is the top-level function fc calls, or nil: a native builtin, or a
// name a function nested around the call declares.
func (s *specializer) callee(fc *program.FnCall, path string, nests []*program.Function) *fnEntry {
	ref := fc.Reference
	if ref == nil {
		return nil
	}
	p := ref.PkgPath
	if p == "" && ref.Prefix == "" {
		p = path
		for _, n := range nests {
			if declares(n, ref.Name) {
				return nil
			}
		}
	}
	return s.fns[fnKey{p, ref.Name, len(fc.Arguments)}]
}

// classes is the operator class of each of fc's arguments, joined; ok is false
// while one is untyped.
func classes(fc *program.FnCall) (string, bool) {
	parts := make([]string, len(fc.Arguments))
	for i, a := range fc.Arguments {
		c := lower.OperatorClass(a.Type)
		if c == "" {
			return "", false
		}
		parts[i] = c
	}
	return strings.Join(parts, ","), true
}

// splitRound clones, for each function whose calls are all settled and pass
// more than one class of arguments, one body per class beyond the first, and
// redirects the calls. It reports whether it redirected any.
func (s *specializer) splitRound(prog *program.Program) bool {
	calls := map[*program.Function][]site{}
	var order []*program.Function
	for i, pkg := range pkgs(prog) {
		path := pkgPathOf(pkg, i)
		for _, f := range pkg.Files {
			eachCall(f, func(fc *program.FnCall, host *program.Function, nests []*program.Function) {
				e := s.callee(fc, path, nests)
				if e == nil {
					return
				}
				if _, seen := calls[e.fn]; !seen {
					order = append(order, e.fn)
				}
				calls[e.fn] = append(calls[e.fn], site{fc: fc, host: host, path: e.path})
			})
		}
	}

	// A function is settled when its body was typed for calls of one class:
	// every call to it is at top level or in a settled function, and they
	// agree. A function no call reaches is settled as it stands.
	settled := map[*program.Function]bool{}
	visiting := map[*program.Function]bool{}
	var isSettled func(fn *program.Function) bool
	isSettled = func(fn *program.Function) bool {
		if v, ok := settled[fn]; ok {
			return v
		}
		if visiting[fn] {
			return false // a cycle, which GSL forbids
		}
		visiting[fn] = true
		defer delete(visiting, fn)
		v := s.readyFor(fn, calls[fn], isSettled) && len(distinct(calls[fn])) <= 1
		settled[fn] = v
		return v
	}

	sensitive := s.sensitivity()
	changed := false
	for _, fn := range order {
		sites := calls[fn]
		if !sensitive(fn) || !s.readyFor(fn, sites, isSettled) {
			continue
		}
		kinds := distinct(sites)
		if len(kinds) <= 1 {
			continue
		}
		e := s.byFn[fn]
		for _, st := range sites {
			sig, _ := classes(st.fc)
			if sig == kinds[0] {
				continue // the first class keeps the function
			}
			st.fc.Reference.Name = s.clone(e, sig)
			st.fc.Reference.RefPath = ""
			changed = true
		}
	}
	return changed
}

// sensitivity reports, for a function, whether lowering its body depends on
// its arguments' classes: its own body (not the functions nested in it, whose
// arguments are their own) has an operator lowering rewrites by type, or it
// calls a function that does.
func (s *specializer) sensitivity() func(*program.Function) bool {
	memo := map[*program.Function]bool{}
	var sensitive func(fn *program.Function) bool
	sensitive = func(fn *program.Function) bool {
		if v, ok := memo[fn]; ok {
			return v
		}
		memo[fn] = false // a call back into fn while it is worked out: GSL forbids it
		e := s.byFn[fn]
		found := false
		var walk func(op *program.Operand)
		walk = func(op *program.Operand) {
			if op == nil || found {
				return
			}
			switch t := op.T.(type) {
			case *program.Operand_Expression:
				if lower.TypeDirected(t.Expression.Operation) {
					found = true
					return
				}
				for _, o := range t.Expression.Operands {
					walk(o)
				}
			case *program.Operand_FnCall:
				if e != nil {
					if c := s.callee(t.FnCall, e.path, []*program.Function{fn}); c != nil && sensitive(c.fn) {
						found = true
						return
					}
				}
				for _, a := range t.FnCall.Arguments {
					walk(a)
				}
			}
		}
		for _, a := range fn.Assignments {
			walk(a.Expression)
		}
		for _, r := range fn.Returns {
			walk(r)
		}
		memo[fn] = found
		return found
	}
	return sensitive
}

// readyFor reports whether every call in sites is typed and sits at top level
// or in a settled function.
func (s *specializer) readyFor(fn *program.Function, sites []site, isSettled func(*program.Function) bool) bool {
	for _, st := range sites {
		if _, ok := classes(st.fc); !ok {
			return false
		}
		if st.host != nil && st.host != fn && !isSettled(st.host) {
			return false
		}
	}
	return true
}

// distinct are the argument classes sites pass, in the order first seen.
func distinct(sites []site) []string {
	var out []string
	seen := map[string]bool{}
	for _, st := range sites {
		sig, ok := classes(st.fc)
		if ok && !seen[sig] {
			seen[sig] = true
			out = append(out, sig)
		}
	}
	return out
}

// clone is the name of e's body for calls passing sig, made on first use.
func (s *specializer) clone(e *fnEntry, sig string) string {
	key := fmt.Sprintf("%s|%s|%d|%s", e.path, e.name, len(e.fn.Parameters), sig)
	if name, ok := s.clones[key]; ok {
		return name
	}
	name := s.freshName(e.path, e.name)
	s.clones[key] = name
	c := proto.Clone(e.fn).(*program.Function)
	e.file.FnTypes = append(e.file.FnTypes, &program.FnType{
		Name:   name,
		Groups: []*program.FnGroup{{ParamCount: int32(len(c.Parameters)), Functions: []*program.Function{c}}},
	})
	return name
}

func (s *specializer) freshName(path, name string) string {
	for n := 1; ; n++ {
		c := fmt.Sprintf("%s__type%d", name, n)
		if !s.taken[path+"."+c] {
			s.taken[path+"."+c] = true
			return c
		}
	}
}

// declares reports whether fn declares a function named name in its body.
func declares(fn *program.Function, name string) bool {
	for _, ft := range fn.FnTypes {
		if ft.Name == name {
			return true
		}
	}
	return false
}

// eachCall calls visit on every call in the file: in its declarations, their
// properties and ranges, its returns, and its functions' bodies. host is the
// top-level function holding the call, nil at top level; nests are the
// functions around the call, outermost first.
func eachCall(f *program.PackageFile, visit func(fc *program.FnCall, host *program.Function, nests []*program.Function)) {
	var host *program.Function
	var nests []*program.Function
	var walk func(op *program.Operand)
	walk = func(op *program.Operand) {
		if op == nil {
			return
		}
		switch t := op.T.(type) {
		case *program.Operand_Expression:
			for _, o := range t.Expression.Operands {
				walk(o)
			}
		case *program.Operand_FnCall:
			for _, a := range t.FnCall.Arguments {
				walk(a)
			}
			visit(t.FnCall, host, nests)
		}
	}
	var fnWalk func(fn *program.Function)
	fnWalk = func(fn *program.Function) {
		nests = append(nests, fn)
		defer func() { nests = nests[:len(nests)-1] }()
		for _, a := range fn.Assignments {
			walk(a.Expression)
			for _, v := range a.Variables {
				for _, prop := range v.GetProperties() {
					walk(prop.Expression)
				}
			}
		}
		for _, r := range fn.Returns {
			walk(r)
		}
		for _, ft := range fn.FnTypes {
			for _, g := range ft.Groups {
				for _, inner := range g.Functions {
					fnWalk(inner)
				}
			}
		}
	}
	for _, a := range f.Assignments {
		walk(a.Expression)
		for _, v := range a.Variables {
			for _, prop := range v.GetProperties() {
				walk(prop.Expression)
			}
		}
		for _, op := range a.Range.Operands() {
			walk(op)
		}
	}
	for _, r := range f.Returns {
		walk(r)
	}
	for i := 0; i < len(f.FnTypes); i++ {
		for _, g := range f.FnTypes[i].Groups {
			for _, fn := range g.Functions {
				host = fn
				fnWalk(fn)
				host = nil
			}
		}
	}
}

// clearTopLevelTypes drops the types of every top-level declaration and
// return expression in prog, and of the declarations' properties, operands
// nested in them included.
func clearTopLevelTypes(prog *program.Program) {
	var clear func(op *program.Operand)
	clear = func(op *program.Operand) {
		if op == nil {
			return
		}
		op.Type = nil
		switch t := op.T.(type) {
		case *program.Operand_Expression:
			for _, o := range t.Expression.Operands {
				clear(o)
			}
		case *program.Operand_FnCall:
			for _, a := range t.FnCall.Arguments {
				clear(a)
			}
		}
	}
	for _, pkg := range pkgs(prog) {
		for _, f := range pkg.Files {
			for _, a := range f.Assignments {
				clear(a.Expression)
				for _, v := range a.Variables {
					for _, prop := range v.GetProperties() {
						clear(prop.Expression)
					}
				}
			}
			for _, r := range f.Returns {
				clear(r)
			}
		}
	}
}

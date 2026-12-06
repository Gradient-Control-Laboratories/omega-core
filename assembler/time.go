package assembler

import "github.com/Gradient-Control-Laboratories/omega-core/program"

// usesTime says whether the viewer's animation clock changes anything the
// document shows: the program reads time, a slider animates (its @range
// period runs on the clock), a caption comes and goes, the document sets a
// @duration, or it plays audio. Without any of them the viewer hides its Time
// slider and transport. res carries the extracted UI and the audio returns.
func usesTime(prog *program.Program, res *Result) bool {
	if len(res.AudioReturns) > 0 || res.Duration != nil || len(res.Captions) > 0 {
		return true
	}
	for _, s := range res.Sliders {
		if s.Period > 0 {
			return true
		}
	}
	return readsTime(prog)
}

// readsTime reports whether any expression left in prog references time.
// prog has been through dead-code removal, so whatever is left is reachable
// from a return.
func readsTime(prog *program.Program) bool {
	if prog == nil {
		return false
	}
	v := &timeRefVisitor{}
	pkgs := append([]*program.Package{prog.Primary}, prog.Dependencies...)
	for _, pkg := range pkgs {
		if pkg == nil {
			continue
		}
		for _, f := range pkg.Files {
			if v.assignments(f.Assignments) || v.fnTypes(f.FnTypes) ||
				v.operands(f.Returns) || v.operands(f.ColorReturns) || v.operands(f.MaterialReturns) {
				return true
			}
		}
	}
	return false
}

// timeRefVisitor finds a reference to time in an operand tree.
type timeRefVisitor struct{}

func isTimeRef(ref *program.Reference) bool {
	return ref != nil && (ref.Prefix == program.TimeVarName ||
		(ref.Prefix == "" && ref.Name == program.TimeVarName))
}

func (v *timeRefVisitor) operand(op *program.Operand) bool {
	found, _ := program.VisitOperand[bool](op, v)
	return found
}

func (v *timeRefVisitor) operands(ops []*program.Operand) bool {
	for _, op := range ops {
		if v.operand(op) {
			return true
		}
	}
	return false
}

func (v *timeRefVisitor) assignments(as []*program.Assignment) bool {
	for _, a := range as {
		if v.operand(a.Expression) || v.operands(a.Range.Operands()) {
			return true
		}
		for _, variable := range a.Variables {
			for _, prop := range variable.Properties {
				if v.operand(prop.Expression) {
					return true
				}
			}
		}
	}
	return false
}

func (v *timeRefVisitor) fnTypes(fts []*program.FnType) bool {
	for _, ft := range fts {
		for _, g := range ft.Groups {
			for _, fn := range g.Functions {
				if v.assignments(fn.Assignments) || v.fnTypes(fn.FnTypes) || v.operands(fn.Returns) {
					return true
				}
			}
		}
	}
	return false
}

func (v *timeRefVisitor) VisitValue(*program.Operand, float64) (bool, error) { return false, nil }

func (v *timeRefVisitor) VisitReference(_ *program.Operand, ref *program.Reference) (bool, error) {
	return isTimeRef(ref), nil
}

func (v *timeRefVisitor) VisitExpression(_ *program.Operand, expr *program.Expression) (bool, error) {
	return v.operands(expr.Operands), nil
}

func (v *timeRefVisitor) VisitFnCall(_ *program.Operand, fc *program.FnCall) (bool, error) {
	return v.operands(fc.Arguments), nil
}

func (v *timeRefVisitor) VisitPropRef(_ *program.Operand, pr *program.PropertyRef) (bool, error) {
	return isTimeRef(pr.Reference), nil
}

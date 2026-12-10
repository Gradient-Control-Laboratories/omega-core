package eval

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func TestConstSplinePreservesMatrixShape(t *testing.T) {
	mk := func() *program.Operand {
		m := matOp([]float64{1, 0, 0, 0}, []float64{0, 1, 0, 0}, []float64{0, 0, 1, 0}, []float64{3, 4, 5, 1})
		m.UiControl = &program.UIControl{Kind: program.UIControlKind_UI_CONTROL_TRANSFORM}
		return m
	}
	list := expr(program.Operation_COLLECT, mk(), mk(), mk())
	list.UiControl = &program.UIControl{Kind: program.UIControlKind_UI_CONTROL_SPLINE}
	column := expr(program.Operation_INDEX, expr(program.Operation_INDEX, list, val(2)), val(3))
	got, err := Const(column, nil, nil)
	if err != nil || !approxEqual(got, []float64{3, 4, 5, 1}) {
		t.Fatalf("@spline index lost matrix shape: %v, %v", got, err)
	}
}

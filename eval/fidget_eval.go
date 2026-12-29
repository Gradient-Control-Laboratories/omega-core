//go:build cgo

package eval

import (
	"fmt"
	"math"
	"sort"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/fidget"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/fidget/convert"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// EvalGrad evaluates each scalar return of the program at the given points,
// returning the field value and spatial gradient per point. Vector-valued
// returns flatten into consecutive scalar results, matching how the meshing
// pipeline treats returns. xs, ys, zs must be the same length.
func EvalGrad(
	prog *program.Program,
	xs, ys, zs []float32,
) ([][]GradSample, error) {
	return evalGrad(prog, convert.Surface{}, xs, ys, zs)
}

// evalGrad is EvalGrad with the surfaces at s (Evaluator.SetCondition).
func evalGrad(
	prog *program.Program,
	s convert.Surface,
	xs, ys, zs []float32,
) ([][]GradSample, error) {
	var results [][]GradSample
	err := scalarTrees(prog, s, func(treeIndices []fidget.TreeIndex) error {
		for _, treeIndex := range treeIndices {
			canvasIndex := fidget.BuildCanvas(treeIndex)
			grads, err := fidget.EvalGrad(canvasIndex, xs, ys, zs)
			if err != nil {
				return err
			}
			results = append(results, toGradSamples(grads))
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	return results, nil
}

// EvalInterval interval-bounds each scalar return of the program over every
// box, returning a sound [lower, upper] bracket per box (oracle-aware). It
// mirrors EvalGrad's canvas-build path; a query program has one scalar return,
// so results[0] holds the brackets. Each box is [xMin,yMin,zMin,xMax,yMax,zMax].
func EvalInterval(
	prog *program.Program,
	boxes [][6]float32,
) ([][]IntervalSample, error) {
	return evalInterval(prog, convert.Surface{}, boxes)
}

// evalInterval is EvalInterval with the surfaces at s (Evaluator.SetCondition).
func evalInterval(
	prog *program.Program,
	s convert.Surface,
	boxes [][6]float32,
) ([][]IntervalSample, error) {
	var results [][]IntervalSample
	err := scalarTrees(prog, s, func(treeIndices []fidget.TreeIndex) error {
		for _, treeIndex := range treeIndices {
			canvasIndex := fidget.BuildCanvas(treeIndex)
			ivals, err := fidget.EvalInterval(canvasIndex, boxes)
			if err != nil {
				return err
			}
			results = append(results, toIntervalSamples(ivals))
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	return results, nil
}

// EvalGradGroups evaluates every return of the program at the given points,
// accepting vector- and matrix-valued returns: each return becomes one
// GradGroup whose components are evaluated in order.
func EvalGradGroups(
	prog *program.Program,
	xs, ys, zs []float32,
) ([]GradGroup, error) {
	return evalGradGroups(prog, convert.Surface{}, xs, ys, zs)
}

// evalGradGroups is EvalGradGroups with the surfaces at s (Evaluator.SetCondition).
func evalGradGroups(
	prog *program.Program,
	s convert.Surface,
	xs, ys, zs []float32,
) ([]GradGroup, error) {
	var results []GradGroup
	err := groupTrees(prog, s, func(treeIndices []fidget.TreeIndex, groups []convert.ReturnGroup) error {
		next := 0
		for _, group := range groups {
			g := GradGroup{TypeName: group.TypeName}
			for c := 0; c < group.Count; c++ {
				canvasIndex := fidget.BuildCanvas(treeIndices[next])
				next++
				grads, err := fidget.EvalGrad(canvasIndex, xs, ys, zs)
				if err != nil {
					return err
				}
				g.Samples = append(g.Samples, toGradSamples(grads))
			}
			results = append(results, g)
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	return results, nil
}

// EvalIntervalParamBoxes bounds the program's single scalar return over each
// spatial box with each box's OWN parameter ranges: names orders the
// parameters and bounds[i] carries box i's [lo, hi] per name. Each param's
// slider declaration builds as a tape var, so every bracket is sound over its
// box and its parameter ranges simultaneously. These are the bounds
// CertifyParams searches with, rounded outward to float32.
func EvalIntervalParamBoxes(
	prog *program.Program,
	names []string,
	boxes [][6]float32,
	bounds [][][2]float64,
) ([]IntervalSample, error) {
	wide := make([][6]float64, len(boxes))
	for i, b := range boxes {
		for k, v := range b {
			wide[i][k] = float64(v)
		}
	}
	brackets, err := encloseBoxes(prog, convert.Surface{}, names, wide, bounds)
	if err != nil {
		return nil, err
	}
	out := make([]IntervalSample, len(brackets))
	for i, b := range brackets {
		lo, hi := float32(b[0]), float32(b[1])
		if float64(lo) > b[0] {
			lo = math.Nextafter32(lo, float32(math.Inf(-1)))
		}
		if float64(hi) < b[1] {
			hi = math.Nextafter32(hi, float32(math.Inf(1)))
		}
		out[i] = IntervalSample{Lower: lo, Upper: hi}
	}
	return out, nil
}

// encloseBoxes bounds the program's single scalar return, its surfaces at s
// (Evaluator.SetCondition), over each box and each box's ranges of the named
// parameters, of which there may be none. The bounds are fidget.Enclose's: f64,
// rounded outward, and NaN where the field may be undefined.
func encloseBoxes(
	prog *program.Program,
	s convert.Surface,
	names []string,
	boxes [][6]float64,
	bounds [][][2]float64,
) ([][2]float64, error) {
	var results [][2]float64
	err := paramTrees(prog, s, names, func(treeIndices []fidget.TreeIndex, paramTrees map[string]fidget.TreeIndex) error {
		if len(treeIndices) != 1 {
			return fmt.Errorf("certify requires a single scalar expression, got %d values", len(treeIndices))
		}
		varTrees := make([]fidget.TreeIndex, 0, len(names))
		for _, n := range names {
			varTrees = append(varTrees, paramTrees[n])
		}
		var err error
		results, err = fidget.Enclose(fidget.BuildCanvas(treeIndices[0]), boxes, varTrees, bounds)
		return err
	})
	if err != nil {
		return nil, err
	}
	return results, nil
}

// EvalIntervalParams is EvalIntervalParamBoxes with one shared parameter
// range applied to every box.
func EvalIntervalParams(
	prog *program.Program,
	boxes [][6]float32,
	params map[string][2]float64,
) ([]IntervalSample, error) {
	names := make([]string, 0, len(params))
	for n := range params {
		names = append(names, n)
	}
	sort.Strings(names)
	row := make([][2]float64, len(names))
	for i, n := range names {
		row[i] = params[n]
	}
	bounds := make([][][2]float64, len(boxes))
	for i := range bounds {
		bounds[i] = row
	}
	return EvalIntervalParamBoxes(prog, names, boxes, bounds)
}

// scalarTrees builds prog's scalar returns with the surfaces at s: ToTrees's
// trees for the field as built, else ToSurfaceTrees's, refusing a return that
// is not a number as ToTrees refuses it.
func scalarTrees(prog *program.Program, s convert.Surface, f func([]fidget.TreeIndex) error) error {
	if !s.Moved() {
		return convert.ToTrees(prog, func(treeIndices []fidget.TreeIndex, _ []string) error {
			return f(treeIndices)
		})
	}
	return convert.ToSurfaceTrees(prog, s, nil, func(treeIndices []fidget.TreeIndex, groups []convert.ReturnGroup, _ map[string]fidget.TreeIndex) error {
		if err := scalarGroups(groups); err != nil {
			return err
		}
		return f(treeIndices)
	})
}

// groupTrees is scalarTrees for returns of any numeric type, as ToTreeGroups
// builds them.
func groupTrees(prog *program.Program, s convert.Surface, f func([]fidget.TreeIndex, []convert.ReturnGroup) error) error {
	if !s.Moved() {
		return convert.ToTreeGroups(prog, f)
	}
	return convert.ToSurfaceTrees(prog, s, nil, func(treeIndices []fidget.TreeIndex, groups []convert.ReturnGroup, _ map[string]fidget.TreeIndex) error {
		return f(treeIndices, groups)
	})
}

// paramTrees is scalarTrees for fidget.Enclose, with the named declarations, if
// any, built as input vars, as ToTreesWithParams builds them.
func paramTrees(prog *program.Program, s convert.Surface, names []string, f func([]fidget.TreeIndex, map[string]fidget.TreeIndex) error) error {
	if !s.Moved() {
		return convert.ToTreesWithParams(prog, names, f)
	}
	// Not nil, which would ask for trees that are not for fidget.Enclose.
	names = append([]string{}, names...)
	return convert.ToSurfaceTrees(prog, s, names, func(treeIndices []fidget.TreeIndex, groups []convert.ReturnGroup, vars map[string]fidget.TreeIndex) error {
		if err := scalarGroups(groups); err != nil {
			return err
		}
		return f(treeIndices, vars)
	})
}

// scalarGroups refuses a return that is not one number.
func scalarGroups(groups []convert.ReturnGroup) error {
	for _, g := range groups {
		if g.Count != 1 {
			return fmt.Errorf("expected numeric return values, got %s", g.TypeName)
		}
	}
	return nil
}

func toGradSamples(samples []fidget.GradResult) []GradSample {
	out := make([]GradSample, len(samples))
	for i, s := range samples {
		out[i] = GradSample{Value: s.Value, Dx: s.Dx, Dy: s.Dy, Dz: s.Dz}
	}
	return out
}

func toIntervalSamples(samples []fidget.IntervalResult) []IntervalSample {
	out := make([]IntervalSample, len(samples))
	for i, s := range samples {
		out[i] = IntervalSample{Lower: s.Lower, Upper: s.Upper}
	}
	return out
}

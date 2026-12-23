//go:build cgo

package eval

import (
	"context"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// unreadPinDoc is a pin in its bore with 0.2 mm radial clearance and a slider
// the claim never reads (issue #307).
const unreadPinDoc = `
@range(0, 1) unused = 0.5;
r = length(p.xy);
pin = max(r - 2.0, abs(p.z) - 3.0);
link = max(r - 6.0, 2.2 - r, abs(p.z) - 2.3);
return link, pin;
`

var unreadPinRegion = [6]float64{-4.8, -4.8, -4, 4.8, 4.8, 4}

// TestCertifyParamsNeverSplitsAnUnreadParameter: a slider the claim does not
// read is never split, so its range, however wide, costs nothing. Before
// #307 a zero-leverage parameter was normalized as if its leverage were 1,
// split first when its range was wide, and every split repeated the spatial
// search: [0, 1] cost 109,644 evals here against 24,009 without params.
func TestCertifyParamsNeverSplitsAnUnreadParameter(t *testing.T) {
	e := New(&source.MockManager{}, nil)
	var evals []int
	for _, rng := range [][2]float64{{0, 1}, {0, 1000}} {
		r, err := e.CertifyParams(context.Background(), nil, unreadPinDoc, "", "max(link, pin)",
			unreadPinRegion, 0.05, 0, map[string][2]float64{"unused": rng})
		if err != nil {
			t.Fatal(err)
		}
		if !r.Proven {
			t.Fatalf("unused over %v: want proven, got %+v", rng, r)
		}
		evals = append(evals, r.Evals)
	}
	if evals[0] != evals[1] {
		t.Errorf("an unread parameter's range changed the search: %d evals over [0, 1], %d over [0, 1000]", evals[0], evals[1])
	}
}

// TestCertifyParamsDisproofKeepsAnUnreadRange: a disproof holds for every
// value of a parameter the claim does not read, so its counterexample names
// that parameter's whole range.
func TestCertifyParamsDisproofKeepsAnUnreadRange(t *testing.T) {
	e := New(&source.MockManager{}, nil)
	r, err := e.CertifyParams(context.Background(), nil, unreadPinDoc, "", "max(link, pin)",
		unreadPinRegion, 0.5, 0, map[string][2]float64{"unused": {0, 1}})
	if err != nil {
		t.Fatal(err)
	}
	if !r.Disproven {
		t.Fatalf("the clearance is at most 0.1, so >= 0.5 must be disproven: %+v", r)
	}
	if got := r.CounterParams["unused"]; got != [2]float64{0, 1} {
		t.Errorf("counterexample range of unused = %v, want [0 1]", got)
	}
}

// TestUnreadParams: a name the built program no longer declares is unread; a
// declared one is not, and neither is the implicit clock, which has no
// declaration.
func TestUnreadParams(t *testing.T) {
	prog := &program.Program{Primary: &program.Package{Files: []*program.PackageFile{{
		Assignments: []*program.Assignment{{Variables: []*program.Variable{{Name: "k"}}}},
	}}}}
	got := unreadParams(prog, []string{"gone", "k", program.TimeVarName})
	want := []bool{true, false, false}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("unreadParams = %v, want %v", got, want)
			break
		}
	}
}

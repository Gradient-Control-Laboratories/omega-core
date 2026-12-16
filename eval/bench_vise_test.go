//go:build cgo

package eval

import (
	"context"
	"math/rand"
	"os"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
)

// TestBenchVise_PartsClear samples every pair of examples/assemblies/bench_vise.gsl's
// parts for overlap, with its jaws shut, part open and wide open. Only a screw and what it
// is threaded into may share space: both are drawn at their most material, and the overlap
// is the thread. The lead screw and its nut have real threads, so they may not.
func TestBenchVise_PartsClear(t *testing.T) {
	src, err := os.ReadFile("../examples/assemblies/bench_vise.gsl")
	if err != nil {
		t.Fatal(err)
	}
	const slider = "@range(0, 100) opening = 34;"
	if !strings.Contains(string(src), slider) {
		t.Fatalf("no %q in the example", slider)
	}
	// Whole castings: what the section leaves off could not be seen to clash.
	const cut = "@range(-90, 90) sectionY = 0;"
	if !strings.Contains(string(src), cut) {
		t.Fatalf("no %q in the example", cut)
	}
	whole := strings.Replace(string(src), cut, "sectionY = 90;", 1)
	_, returned, _ := strings.Cut(string(src), "\nreturn ")
	names := strings.Split(strings.Join(strings.Fields(strings.TrimSuffix(strings.TrimSpace(returned), ";")), ""), ",")
	threaded := map[string]bool{
		"benchBolts benchNuts": true, "fixedJaw fixedPlateScrews": true, "movingJaw movingPlateScrews": true,
		"leadNut nutScrews": true, "levers lockBolts": true, "collar collarScrew": true,
	}

	e := New(source.NewLocalManager("testpkg", "../stdlib"), nil)
	rng := rand.New(rand.NewSource(7))
	for _, opening := range []string{"0.0", "34.3", "100.0"} {
		points := make([][3]float64, 300000)
		for i := range points {
			points[i] = [3]float64{-165 + rng.Float64()*370, -80 + rng.Float64()*160, -72 + rng.Float64()*255}
		}
		groups, err := e.EvalGsl(context.Background(), nil, strings.Replace(whole, slider, "opening = "+opening+";", 1), "", names, points)
		if err != nil {
			t.Fatal(err)
		}
		reported := map[string]bool{}
		for j, p := range points {
			var in []int
			for i := range names {
				if groups[i].Samples[0][j].Value < -0.05 {
					in = append(in, i)
				}
			}
			for k, a := range in {
				for _, b := range in[k+1:] {
					if pair := names[a] + " " + names[b]; !threaded[pair] && !reported[pair] {
						reported[pair] = true
						t.Errorf("%s open, %s and %s overlap at %.2f", opening, names[a], names[b], p)
					}
				}
			}
		}
	}
}

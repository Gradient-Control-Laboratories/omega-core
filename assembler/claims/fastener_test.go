package claims_test

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/claims"
)

const bolted = `@quilt
deck = p.z;
@quilt
top = p.z - 12;
axis1 = joint.cylindrical([0, 0, 100], -vector.dirZ, 11.4, fastener.fitMedium);
axis2 = joint.cylindrical([40, 0, 100], -vector.dirZ, 6.3, fastener.fitMedium);
around = domain.repeatPolarXY(3);
@quilt
bolt = joint.datum(axis1);
hold = joint.boltThrough(axis1, joint.hexHead, top, deck + 45);
fix = joint.screwInto(axis2, joint.socketHead, top - -7, deck);
steelMat, steelColor = metal.steel();
@part
lid = max(top, -deck, -joint.clearanceHole(hold, around), -joint.clearanceHole(fix));
@part
base = max(deck, -deck - 45, -joint.clearanceHole(hold, around), -joint.tappedHole(fix));
@part
bolts = joint.screw(hold, steelMat, around);
nuts = joint.nut(hold, steelMat, around);
return lid, base, bolts, nuts;
`

// A fastener is read with the parts that meet it and what each is to it, and its numbers
// are what its datum and its faces come to.
func TestFasteners_Read(t *testing.T) {
	g := read(t, bolted)
	if len(g.Fasteners) != 2 {
		t.Fatalf("%d fasteners", len(g.Fasteners))
	}
	if err := g.Evaluate(bolted); err != nil {
		t.Fatal(err)
	}
	hold, fix := g.Fasteners[0], g.Fasteners[1]
	for _, tt := range []struct {
		name string
		n    *claims.Number
		want float64
	}{
		{"the bolt's size, nearest 11.4", &hold.Size, 12}, {"what it is drawn at", hold.About, 11.4},
		{"its grip", &hold.Grip, 57}, {"its length", &hold.Length, 80},
		{"the screw's size", &fix.Size, 6}, {"its grip", &fix.Grip, 5}, {"its length", &fix.Length, 16},
	} {
		if tt.n.Value == nil || *tt.n.Value < tt.want-1e-9 || *tt.n.Value > tt.want+1e-9 {
			t.Errorf("%s is %v, want %g", tt.name, tt.n.Value, tt.want)
		}
	}
	if hold.Kind != "bolt" || fix.Kind != "screw" || strings.Join(hold.Quilts, ",") != "bolt" || len(fix.Quilts) != 0 {
		t.Errorf("they are %+v and %+v", hold, fix)
	}
	var met []string
	for _, r := range append(hold.Roles, fix.Roles...) {
		met = append(met, r.Claim+" "+r.Role)
	}
	if got := strings.Join(met, ", "); got != "lid clamped, base clamped, bolts screw, lid clamped, base threaded" {
		t.Errorf("they meet %s", got)
	}

	// A part's other rows are still its own, and the fastener's is cut away.
	lid := claimNamed(t, g, "lid")
	var kinds []string
	for _, r := range lid.Rows {
		kinds = append(kinds, r.Kind+" "+r.Surface)
	}
	if got := strings.Join(kinds, ", "); got != "quilt top, quilt deck, role hold, role fix" || !lid.Rows[2].Flip || len(lid.Edges) != 0 {
		t.Errorf("the lid is %s", got)
	}
}

// Editing a part leaves its fasteners as they were written, and editing a fastener
// changes the one line it is.
func TestFasteners_Edit(t *testing.T) {
	out := apply(t, bolted, claims.Edit{Do: "offset", Claim: "lid", Row: 0, Text: "1"})
	if got := statement(t, out, "lid"); got != "lid = max(top + 1, -deck, -joint.clearanceHole(hold, around), -joint.clearanceHole(fix))" {
		t.Errorf("the lid is %s", got)
	}
	out = apply(t, bolted, claims.Edit{Do: "fastener", Fastener: "fix", Head: "joint.flatHead"}, claims.Edit{Do: "fastener", Fastener: "fix", Text: "7.8"},
		claims.Edit{Do: "removeRow", Claim: "lid", Row: 2})
	for name, want := range map[string]string{
		"fix":   "fix = joint.screwInto(axis2, joint.flatHead, top - -7, deck)",
		"axis2": "axis2 = joint.cylindrical([40, 0, 100], -vector.dirZ, 7.8, fastener.fitMedium)",
		"lid":   "lid = max(top, -deck, -joint.clearanceHole(fix))",
	} {
		if got := statement(t, out, name); got != want {
			t.Errorf("got  %s\nwant %s", got, want)
		}
	}
	if _, err := assembler.Assemble([]string{out}); err != nil {
		t.Errorf("the result does not compile: %v", err)
	}
	for _, e := range []claims.Edit{
		{Do: "fastener", Fastener: "gone", Text: "5"}, {Do: "fastener", Fastener: "fix", Head: "joint.brimHead"}, {Do: "fastener", Fastener: "fix", Text: "5; x = 1"},
		{Do: "offset", Claim: "lid", Row: 3, Text: "1"},
	} {
		if out, err := claims.Apply(bolted, []claims.Edit{e}); err == nil {
			t.Errorf("made %+v:\n%s", e, out)
		}
	}
}

// The bench vise's fasteners all come to standard parts, and each holds something.
func TestFasteners_BenchVise(t *testing.T) {
	src, err := os.ReadFile(filepath.Join("..", "..", "examples", "assemblies", "bench_vise.gsl"))
	if err != nil {
		t.Fatal(err)
	}
	g := read(t, string(src))
	if err := g.Evaluate(string(src)); err != nil {
		t.Fatal(err)
	}
	want := map[string]string{"benchHold": "12x80", "jawHold": "6x20", "nutHold": "6x20", "lockHold": "10x40"}
	for _, f := range g.Fasteners {
		roles := map[string]bool{}
		for _, r := range f.Roles {
			roles[r.Role] = true
		}
		if f.Size.Value == nil || f.Length.Value == nil || itoa(int(*f.Size.Value))+"x"+itoa(int(*f.Length.Value)) != want[f.Name] {
			t.Errorf("%s is %v by %v, want %s", f.Name, f.Size.Value, f.Length.Value, want[f.Name])
		}
		if !roles["screw"] || !roles["clamped"] || !(roles["threaded"] || roles["nut"]) || len(f.Quilts) == 0 {
			t.Errorf("%s has roles %v and datums %v", f.Name, f.Roles, f.Quilts)
		}
		delete(want, f.Name)
	}
	if len(want) != 0 {
		t.Errorf("no %v", want)
	}
}

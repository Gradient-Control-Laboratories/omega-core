package claims_test

import (
	"fmt"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/claims"
)

// usesText is a quilt's uses in a line each.
func usesText(t *testing.T, g *claims.Graph, name string) string {
	t.Helper()
	for _, q := range g.Quilts {
		if q.Name != name {
			continue
		}
		var out []string
		for _, u := range q.Uses {
			out = append(out, strings.TrimSpace(fmt.Sprintf("%d %s %s %s", u.Line, u.Kind, u.Name, strings.Join(u.Into, " "))))
		}
		return strings.Join(out, "\n")
	}
	t.Fatalf("no quilt %s", name)
	return ""
}

// Every statement that names a quilt is a use of it, whatever it makes: a claim, with a
// row of its own for it or not, an annotation, a fastener, or a step the model has not.
func TestRead_Uses(t *testing.T) {
	const source = `@scene(100, 10)
@quilt
ground = p.z;
@quilt
wall = p.x; // not ground
deep = [ground, 2];
lift(ground) { return ground + 1; }
rise(q) {
  return q + ground;
}
blank = rise(p.y);
hidden = max(deep.x, 3);
@attachment(wall, ground - 1)
axis = joint.cylindrical([0, 0, 0], vector.dirZ, 6, fastener.fitMedium);
@quilt
bolt = joint.datum(axis);
hold = joint.screwInto(axis, joint.socketHead, ground - 8,
                       ground);
@part
base = max(ground, -wall, hidden);
@part
lid = max(abs(ground) - 1, wall, blank, -joint.clearanceHole(hold));
mask = ground < 1 ? 1 : 0;
lid.color = [mask, 0, 0];
return base, lid, ground;
`
	g := read(t, source)
	want := `6  deep base
8  rise lid
13 attachment ground × wall
17 fastener hold
20 part base
22 part lid
23  mask lid
25  return`
	if got := usesText(t, g, "ground"); got != want {
		t.Errorf("ground's uses are\n%s\nwant\n%s", got, want)
	}
	// The fastener stands on what shows its datum, which it does not name.
	if got := usesText(t, g, "bolt"); got != "17 fastener hold" {
		t.Errorf("bolt's uses are\n%s", got)
	}
}

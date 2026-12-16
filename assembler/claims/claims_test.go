package claims_test

import (
	"math"
	"math/rand"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/claims"
)

// boxDemo is the case in two halves the panel was designed on.
func boxDemo(t *testing.T) string {
	t.Helper()
	src, err := os.ReadFile(filepath.Join("..", "..", "examples", "assemblies", "box_claims.gsl"))
	if err != nil {
		t.Fatal(err)
	}
	return string(src)
}

func read(t *testing.T, source string) *claims.Graph {
	t.Helper()
	g, err := claims.Read(source)
	if err != nil {
		t.Fatal(err)
	}
	return g
}

func claimNamed(t *testing.T, g *claims.Graph, name string) *claims.Claim {
	t.Helper()
	for _, c := range g.Claims {
		if c.Name == name {
			return c
		}
	}
	t.Fatalf("no claim %s", name)
	return nil
}

func apply(t *testing.T, source string, edits ...claims.Edit) string {
	t.Helper()
	out, err := claims.Apply(source, edits)
	if err != nil {
		t.Fatal(err)
	}
	return out
}

// statement is the text of name's assignment, with its white space evened out.
func statement(t *testing.T, source, name string) string {
	t.Helper()
	start := strings.Index(source, "\n"+name+" = ")
	if start < 0 {
		t.Fatalf("no %s in\n%s", name, source)
	}
	end := strings.Index(source[start:], ";")
	return strings.Join(strings.Fields(source[start:start+end]), " ")
}

// valuesAt is each named variable of source at points. remap at a constant point
// folds while the document is assembled, so no evaluator is needed.
func valuesAt(t *testing.T, source string, names []string, points [][3]float64) [][]float64 {
	t.Helper()
	ret := strings.LastIndex(source, "\nreturn ")
	var b strings.Builder
	b.WriteString(source[:ret])
	var returns []string
	for i, name := range names {
		for j, p := range points {
			probe := "probe_" + itoa(i) + "_" + itoa(j)
			b.WriteString("\n" + probe + " = remap(" + name + ", [" + ftoa(p[0]) + ", " + ftoa(p[1]) + ", " + ftoa(p[2]) + "]);")
			returns = append(returns, probe)
		}
	}
	b.WriteString("\nreturn " + strings.Join(returns, ", ") + ";\n")
	res, err := assembler.Assemble([]string{b.String()})
	if err != nil {
		t.Fatalf("%v in\n%s", err, b.String())
	}
	out := make([][]float64, len(names))
	ops := res.Program.Returns()
	for i := range names {
		for j := range points {
			op := ops[i*len(points)+j]
			if len(op.ConstValues) == 1 {
				out[i] = append(out[i], op.ConstValues[0])
			} else {
				out[i] = append(out[i], op.GetValue())
			}
		}
	}
	return out
}

func randomPoints(n int, half float64) [][3]float64 {
	rng := rand.New(rand.NewSource(5))
	out := make([][3]float64, n)
	for i := range out {
		for k := range 3 {
			out[i][k] = math.Round((rng.Float64()*2-1)*half*1000) / 1000
		}
	}
	return out
}

func TestRead_Nothing(t *testing.T) {
	if g := read(t, "a = sphere(3);\nreturn a;\n"); g != nil {
		t.Errorf("a document without a model has %+v", g)
	}
}

func TestRead_UnknownSurface(t *testing.T) {
	const head = "@quilt\na = p.x;\nb = p.y;\nu = unionRound(2);\n"
	for args, want := range map[string]string{
		"a, b": "@attachment is given b", "a, z": "@attachment is given z", "a, a * 2": "@attachment is given a * 2", "a, max(a, 1)": "@attachment is given max(a, 1)",
		"a, a, soft": "no blend is named soft", "a, a, b": "", "a, a, u": "unionRound(2) is for what is inside either", "a, a, unionRound(1)": "unionRound(1) is for",
	} {
		_, err := claims.Read(head + "@attachment(" + args + ")\nreturn a;\n")
		if want == "" {
			if err != nil {
				t.Errorf("(%s): %v", args, err)
			}
			continue
		}
		if err == nil || !strings.Contains(err.Error(), "line 5: "+want) {
			t.Errorf("(%s): %v, want %q", args, err, want)
		}
	}
}

func TestRead_BoxDemo(t *testing.T) {
	g := read(t, boxDemo(t))
	var roles []string
	for _, c := range g.Claims {
		roles = append(roles, c.Name+" "+c.Role)
	}
	if got, want := strings.Join(roles, ", "), "terrace piece, under piece, lip piece, parting claim, top part, bottom part"; got != want {
		t.Errorf("made of surfaces are %s, want %s", got, want)
	}
	if len(g.Quilts) != 5 || len(g.Attachments) != 3 {
		t.Fatalf("%d quilts, %d attachments", len(g.Quilts), len(g.Attachments))
	}
	top := claimNamed(t, g, "top")
	if top.Op != "all" || len(top.Rows) != 3 || len(top.Edges) != 2 {
		t.Fatalf("top is %+v", top)
	}
	want := []struct {
		surface string
		flip    bool
		offset  string
	}{{"housing", false, "0"}, {"parting", true, "seam / 2"}, {"housing", true, "-wall"}}
	for i, w := range want {
		if r := top.Rows[i]; r.Surface != w.surface || r.Flip != w.flip || r.Offset.Text != w.offset {
			t.Errorf("row %d is %+v, want %+v", i, r, w)
		}
	}
	if e := top.Edges[0]; e.Mode != "shared" || e.Operator != "rim" || e.Attachment != "housing × parting" || e.Warning != "" {
		t.Errorf("the outer rim is %+v", e)
	}
	if e := top.Edges[1]; e.Mode != "special" || e.Own.Params[0].Text != "1.1" {
		t.Errorf("the inner rim is %+v", e)
	}
	if under := claimNamed(t, g, "under"); under.Op != "any" {
		t.Errorf("under is inside %q of its rows", under.Op)
	} else if e := under.Edges[0]; e.Operator != "bend" || e.Attachment != "low × step" {
		t.Errorf("under's edge is %+v", e)
	}
	var operators []string
	for _, o := range g.Operators {
		operators = append(operators, o.Name+" "+o.Blend+" "+o.Params[0].Text+" "+strings.Join(o.UsedBy, ","))
	}
	if got := strings.Join(operators, "; "); got != "bend round 7.5 terrace,under; rim round 1.1 top,bottom" {
		t.Errorf("the blends are %s", got)
	}
	if step := g.Quilts[2]; step.Name != "step" || strings.Join(step.UsedBy, ",") != "terrace" {
		t.Errorf("step is %+v", step)
	}
	if parting := g.Quilts[4]; parting.Name != "parting" || strings.Join(parting.UsedBy, ",") != "top,bottom" {
		t.Errorf("parting is %+v", parting)
	}
}

// What a claim or a quilt is made of is read without an annotation of its own,
// and other variables are left alone.
func TestRead_Pieces(t *testing.T) {
	const source = `
@quilt
a = p.x;
@quilt
b = p.y;
unused = intersectRound(1);
@quilt
ball = length(p) - 9;
depth = 2;
corner = intersectRound(a, b, depth);
moved = corner + depth;
loose = max(a, b);
far = remap(a, p * 2);
@claim
both = min(moved, ball);
@part
body = max(both, -far);
return body, loose;
`
	g := read(t, source)
	var got []string
	for _, c := range g.Claims {
		var rows []string
		for _, r := range c.Rows {
			rows = append(rows, r.Kind+" "+r.Surface)
		}
		got = append(got, c.Role+" "+c.Name+": "+strings.Join(rows, ", "))
	}
	want := []string{
		"piece corner: quilt a, quilt b",
		"piece moved: made corner",
		"claim both: made moved, quilt ball",
		"part body: made both, other -far",
	}
	if strings.Join(got, "\n") != strings.Join(want, "\n") {
		t.Errorf("got\n%s\nwant\n%s", strings.Join(got, "\n"), strings.Join(want, "\n"))
	}
	out := apply(t, source, claims.Edit{Do: "offset", Claim: "moved", Row: 0, Text: "3"},
		claims.Edit{Do: "offset", Claim: "both", Row: 1, Text: "1"})
	if got := statement(t, out, "moved") + "; " + statement(t, out, "both"); got != "moved = corner + 3; both = min(moved, ball + 1)" {
		t.Errorf("edited, they are %s", got)
	}
}

// A quilt meets another surface as itself: the edges what it is made of could have
// are not offered to it, as those of a piece are. And an offer is only that: an
// edge has the attachment its text names.
func TestRead_OffersOfAMadeQuilt(t *testing.T) {
	for role, want := range map[string]string{"": "a × c", "@quilt\n": "", "@claim\n": ""} {
		source := "@quilt\na = p.x;\n@quilt\nb = p.y;\n@quilt\nc = p.z;\ncorner = intersectRound(2);\n@edge(a, c, corner)\n" +
			role + "two = max(a, b);\n@part\nbody = intersectRound(two, c, 3);\nreturn body;\n"
		e := claimNamed(t, read(t, source), "body").Edges[0]
		if strings.Join(e.Offers, ",") != want || e.Attachment != "" || e.Mode != "special" {
			t.Errorf("with %q on it, the edge is %+v, want an offer of %q", role, e, want)
		}
	}
}

// What an attachment has, by its kind and its signs: which quilts stop where, and
// the edges a claim can take, with a warning for one it does not have.
func TestRead_Topology(t *testing.T) {
	const head = "wall = 9;\n@quilt\na = p.x;\n@quilt\nb = p.y;\nat = intersectRound(2);\n"
	tests := []struct {
		attachment, claim string
		stopsA, stopsB    string // where each quilt is drawn
		offered           bool
		warning           string
	}{
		{"@edge(a, b, at)", "at([a, b])", "b < 0", "a < 0", true, ""},
		{"@edge(a, b, at)", "-at([a, b])", "b < 0", "a < 0", true, ""},
		{"@edge(a, b, at)", "claim.unionBlend([-a, -b], at)", "b < 0", "a < 0", true, ""},
		{"@edge(a, b, at)", "claim.intersectBlend([b, a], [1, 2], at)", "b < 0", "a < 0", true, ""},
		{"@edge(a, b, at)", "at([a, -b])", "b < 0", "a < 0", false,
			"@edge(a, b, at) has no such edge: it is where a < 0 and b < 0, and body takes one where a < 0 and b > 0"},
		{"@edge(a, b, at)", "claim.unionBlend([a, b], at)", "b < 0", "a < 0", false,
			"@edge(a, b, at) has no such edge: it is where a < 0 and b < 0, and body takes one where a > 0 and b > 0"},
		{"@attachment(a, b, at)", "at([a, b])", "b < 0", "", true, ""},
		{"@attachment(a, b, at)", "at([-a, b])", "b < 0", "", true, ""},
		{"@attachment(a, b, at)", "claim.unionBlend([a, -b], at)", "b < 0", "", true, ""},
		{"@attachment(a, b, at)", "at([a, -b])", "b < 0", "", false,
			"@attachment(a, b, at) has no such edge: it is where b < 0, and body takes one where b > 0"},
		{"@attachment(a, -b - wall, at)", "at([a + 1, -b - wall + 0.5])", "b > -wall", "", true, ""},
		{"@attachment(a, b + 2, at)", "claim.unionBlend([-a, -b - 2], at)", "b < -2", "", true, ""},
	}
	for _, tt := range tests {
		t.Run(tt.attachment+" "+tt.claim, func(t *testing.T) {
			g := read(t, head+tt.attachment+"\n@part\nbody = "+tt.claim+";\nreturn body;\n")
			for i, want := range []string{tt.stopsA, tt.stopsB} {
				var where []string
				for _, s := range g.Quilts[i].Stops {
					where = append(where, s.Where)
				}
				if got := strings.Join(where, " and "); got != want {
					t.Errorf("%s is drawn where %q, want %q", g.Quilts[i].Name, got, want)
				}
			}
			e := claimNamed(t, g, "body").Edges[0]
			if e.Mode != "shared" || e.Operator != "at" || e.Attachment != "a × b" || (len(e.Offers) == 1) != tt.offered || e.Warning != tt.warning {
				t.Errorf("the edge is %+v\nwant offered %v, warning %q", e, tt.offered, tt.warning)
			}
		})
	}

	// The warning is where the claim names the blend, wherever the annotation is.
	source := head + "@part\nbody = max(a,\n  at([a, -b])); // at\n@edge(a, b, at)\nreturn body;\n"
	w := read(t, source).Warnings(source)
	if len(w) != 1 || w[0].LineNum != 9 || w[0].Column != 3 || w[0].Length != 2 || w[0].Line != "  at([a, -b])); // at" {
		t.Errorf("the warning is %+v", w)
	}

	// A blend is an ordinary operator: called where no annotation has an edge it is
	// only that, and the same numbers written out are the claim's own.
	tail := "@quilt\nc = p.z;\n@edge(a, b, at)\n@part\nbody = "
	if e := claimNamed(t, read(t, head+tail+"at([a, c]);\nreturn body;\n"), "body").Edges[0]; e.Mode != "shared" || e.Attachment != "" || e.Warning != "" {
		t.Errorf("the blend somewhere else is %+v", e)
	}
	if e := claimNamed(t, read(t, head+tail+"intersectRound(a, b, 2);\nreturn body;\n"), "body").Edges[0]; e.Mode != "special" || e.Attachment != "" || len(e.Offers) != 1 {
		t.Errorf("the numbers written out are %+v", e)
	}
}

// Where two attachments of the same two surfaces have one blend, a claim's edge is of
// the one that has it there.
func TestRead_SameBlendTwice(t *testing.T) {
	const source = "@quilt\na = p.x;\n@quilt\nb = p.y;\nat = intersectRound(2);\n@edge(a, b, at)\n@edge(-a, b, at)\n@part\nbody = at([b, -a]);\nreturn body;\n"
	g := read(t, source)
	if e := claimNamed(t, g, "body").Edges[0]; e.Attachment != "a × b (2)" || e.Warning != "" || g.Attachments[1].UsedBy[0] != "body" || len(g.Attachments[0].UsedBy) != 0 {
		t.Errorf("the edge is %+v", e)
	}
}

// A blend can be anything a list of fields can be given to, and one written in the
// annotation has no name for a claim to call.
func TestRead_OwnBlends(t *testing.T) {
	const source = `@quilt
a = p.x;
@quilt
b = p.y;
soft(fields) { return max(fields) + 1; }
hard = (fields) { return max(fields); };
@edge(a, b, soft)
@edge(-a, b, hard)
@edge(a, -b, intersectChamfer(3))
@edge(-a, -b)
@part
body = max(soft([a, b + 1]), hard([-a - 9, b]));
return body;
`
	g := read(t, source)
	for i, want := range []string{"soft", "hard", "", ""} {
		if g.Attachments[i].Operator != want {
			t.Errorf("attachment %d has %q", i, g.Attachments[i].Operator)
		}
	}
	if own := g.Attachments[2].Own; own == nil || own.Blend != "chamfer" || own.Params[0].Text != "3" || g.Attachments[3].Own != nil {
		t.Errorf("the blends of their own are %+v and %+v", own, g.Attachments[3].Own)
	}
	if o := g.Operators[0]; o.Name != "soft" || o.Line != 5 || o.Blend != "" {
		t.Errorf("the function is %+v", o)
	}
	body := claimNamed(t, g, "body")
	if len(body.Rows) != 4 || body.Edges[0].Attachment != "a × b" || body.Edges[1].Operator != "hard" {
		t.Errorf("body is %+v", body)
	}
	if _, err := claims.Apply(source, []claims.Edit{{Do: "edge", Claim: "body", A: 0, B: 1, Mode: "shared", Attachment: "a × b (3)"}}); err == nil {
		t.Error("a claim took a blend with no name")
	}
	if _, err := claims.Apply(source, []claims.Edit{{Do: "blend", Operator: "soft", Blend: "round", Params: []string{"1"}}}); err == nil {
		t.Error("a function was written over")
	}
	out := apply(t, source, claims.Edit{Do: "blend", Attachment: "a × b (4)", Blend: "chamferRound", Params: []string{"3", "1"}},
		claims.Edit{Do: "blend", Operator: "hard", Blend: "round", Params: []string{"4"}})
	if !strings.Contains(out, "@edge(-a, -b, intersectChamferRound(3, 1))") || !strings.Contains(out, "hard = intersectRound(4);") {
		t.Errorf("edited, it is\n%s", out)
	}
}

// The ways a claim can be written are read as the same rows and edges.
func TestRead_Forms(t *testing.T) {
	const head = "@quilt\na = p.x;\n@quilt\nb = p.y;\n@quilt\nc = p.z;\nw = 2;\nat = intersectRound(3);\n@part\nbody = "
	tests := []struct {
		text, op, rows, edges string
	}{
		{"max(a, b)", "all", "a+0 b+0", ""},
		{"min([a, b])", "any", "a+0 b+0", ""},
		{"max(a + 1, -b - w)", "all", "a+1 -b+-w", ""},
		{"max(-(a + w), 3 - b)", "all", "-a+-w -b+3", ""},
		{"max(a, -(b - (w + 1) * 2))", "all", "a+0 -b+(w + 1) * 2", ""},
		{"intersectRound(a, b, 2)", "all", "a+0 b+0", "0-1"},
		{"unionChamferRound([a, b, c], 2, 1)", "any", "a+0 b+0 c+0", "0-1 0-2 1-2"},
		{"differenceRound(a, b + 1, 2)", "all", "a+0 -b+-1", "0-1"},
		{"differenceSharp(a, b)", "all", "a+0 -b+0", ""},
		{"max(c, intersectRound(a, b, 2))", "all", "c+0 a+0 b+0", "1-2"},
		{"max(a, sphere(3) + 1)", "all", "a+0 ?sphere(3) + 1", ""},
		{"max(a, min(b, c))", "all", "a+0 ?min(b, c)", ""},
		{"at([a, b + 1, c])", "all", "a+0 b+1 c+0", "0-1 0-2 1-2"},
		{"-at([-a, b - 1])", "any", "a+0 -b+1", "0-1"},
		{"max(c, at([a, b]))", "all", "c+0 a+0 b+0", "1-2"},
		{"min(c, -at([a, b]))", "any", "c+0 -a+0 -b+0", "1-2"},
		{"claim.intersectBlend([a, -b - 1], [w, 0.5], at)", "all", "a+w -b+-1 + 0.5", "0-1"},
		{"claim.unionBlend([sphere(3) + 1, c], at)", "any", "?sphere(3) + 1 c+0", "0-1"},
		{"claim.unionBlend([a, c], intersectChamfer(2))", "any", "a+0 c+0", "0-1"},
		{"claim.intersectBlend([a, c], [1, 2], intersectChamfer(2))", "all", "?claim.intersectBlend([a, c], [1, 2], intersectChamfer(2))", ""},
		{"a + b", "all", "?a + b", ""},
		{"-a + 1e-3", "all", "-a+1e-3", ""},
	}
	for _, tt := range tests {
		t.Run(tt.text, func(t *testing.T) {
			part := claimNamed(t, read(t, head+tt.text+";\nreturn body;\n"), "body")
			var rows, edges []string
			for _, r := range part.Rows {
				switch {
				case r.Kind == "other":
					rows = append(rows, "?"+r.Surface)
				case r.Flip:
					rows = append(rows, "-"+r.Surface+"+"+r.Offset.Text)
				default:
					rows = append(rows, r.Surface+"+"+r.Offset.Text)
				}
			}
			for _, e := range part.Edges {
				edges = append(edges, itoa(e.A)+"-"+itoa(e.B))
			}
			if part.Op != tt.op || strings.Join(rows, " ") != tt.rows || strings.Join(edges, " ") != tt.edges {
				t.Errorf("inside %s of %q with edges %q, want %s of %q with %q",
					part.Op, strings.Join(rows, " "), strings.Join(edges, " "), tt.op, tt.rows, tt.edges)
			}
		})
	}
}

// Writing every claim again without changing it leaves every field as it was.
func TestApply_RewritesWhatItRead(t *testing.T) {
	source := boxDemo(t)
	g := read(t, source)
	var edits []claims.Edit
	var names []string
	for _, c := range g.Claims {
		names = append(names, c.Name)
		edits = append(edits, claims.Edit{Do: "side", Claim: c.Name, Row: 0, Flip: c.Rows[0].Flip})
	}
	points := randomPoints(25, 55)
	before, after := valuesAt(t, source, names, points), valuesAt(t, apply(t, source, edits...), names, points)
	for i, name := range names {
		for j := range points {
			if d := math.Abs(before[i][j] - after[i][j]); d > 1e-9 {
				t.Errorf("%s at %v moved by %g", name, points[j], d)
			}
		}
	}
}

func TestApply_Edits(t *testing.T) {
	tests := []struct {
		name  string
		edits []claims.Edit
		claim string
		want  string
	}{
		{"an attachment's blend stays as it is when a part stands off", []claims.Edit{{Do: "offset", Claim: "top", Row: 1, Text: "0.5"}}, "top",
			"top = max(rim([housing, -parting + 0.5]), intersectRound(-housing - wall, -parting + 0.5, 1.1))"},
		{"an edge's goes with it", []claims.Edit{{Do: "offset", Claim: "terrace", Row: 1, Text: "seam"}}, "terrace",
			"terrace = claim.intersectBlend([step, high], [0, seam], bend)"},
		{"on the other side too", []claims.Edit{{Do: "offset", Claim: "under", Row: 0, Text: "1"}}, "under",
			"under = claim.unionBlend([low, terrace], [1, 0], bend)"},
		{"and back", []claims.Edit{{Do: "offset", Claim: "under", Row: 0, Text: "1"}, {Do: "offset", Claim: "under", Row: 0, Text: "0"}}, "under",
			"under = claim.unionBlend([low, terrace], bend)"},
		{"side", []claims.Edit{{Do: "side", Claim: "terrace", Row: 0, Flip: true}}, "terrace",
			"terrace = bend([-step, high])"},
		{"special", []claims.Edit{{Do: "edge", Claim: "top", A: 0, B: 1, Mode: "special", Blend: "chamfer", Params: []string{"2"}}}, "top",
			"top = max(intersectChamfer(housing, -parting + seam / 2, 2), intersectRound(-housing - wall, -parting + seam / 2, 1.1))"},
		{"sharp keeps the rows in order", []claims.Edit{{Do: "edge", Claim: "top", A: 0, B: 1, Mode: "sharp"}}, "top",
			"top = max(housing, -parting + seam / 2, -housing - wall, intersectRound(-housing - wall, -parting + seam / 2, 1.1))"},
		{"add a row with no edge to take", []claims.Edit{{Do: "addRow", Claim: "terrace", Surface: "low", Flip: true, Text: "1"}}, "terrace",
			"terrace = max(bend([step, high]), -low + 1)"},
		{"an edge is taken by calling its blend", []claims.Edit{{Do: "edge", Claim: "under", A: 0, B: 1, Mode: "sharp"},
			{Do: "offset", Claim: "under", Row: 1, Text: "seam"}, {Do: "edge", Claim: "under", A: 0, B: 1, Mode: "shared", Attachment: "low × step"}}, "under",
			"under = claim.unionBlend([low, terrace], [0, seam], bend)"},
		{"and an attachment's is", []claims.Edit{{Do: "edge", Claim: "top", A: 0, B: 1, Mode: "sharp"},
			{Do: "edge", Claim: "top", A: 0, B: 1, Mode: "shared", Attachment: "housing × parting"}}, "top",
			"top = max(rim([housing, -parting + seam / 2]), intersectRound(-housing - wall, -parting + seam / 2, 1.1))"},
		{"remove a row", []claims.Edit{{Do: "removeRow", Claim: "top", Row: 2}}, "top",
			"top = rim([housing, -parting + seam / 2])"},
		{"a blend changes in one place", []claims.Edit{{Do: "blend", Operator: "rim", Blend: "chamfer", Params: []string{"2 * seam"}}}, "rim",
			"rim = intersectChamfer(2 * seam)"},
		{"and the claims do not", []claims.Edit{{Do: "blend", Operator: "rim", Blend: "chamfer", Params: []string{"2"}}}, "bottom",
			"bottom = max(rim([housing, parting + seam / 2]), intersectRound(-housing - wall, parting + seam / 2, 1.1))"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			out := apply(t, boxDemo(t), tt.edits...)
			if got := statement(t, out, tt.claim); got != tt.want {
				t.Errorf("got  %s\nwant %s", got, tt.want)
			}
			if _, err := assembler.Assemble([]string{out}); err != nil {
				t.Errorf("the result does not compile: %v", err)
			}
		})
	}
}

func TestApply_Attachment(t *testing.T) {
	const at = "high × step"
	out := apply(t, boxDemo(t), claims.Edit{Do: "stops", Attachment: at, Kind: "attachment", Surface: "high"},
		claims.Edit{Do: "keeps", Attachment: at, Surface: "step", Flip: true})
	if !strings.Contains(out, "\n@attachment(high, -step, bend)\n") {
		t.Errorf("the attachment is not written as asked:\n%s", out)
	}
	back := apply(t, out, claims.Edit{Do: "keeps", Attachment: at, Surface: "step"},
		claims.Edit{Do: "stops", Attachment: at, Kind: "attachment", Surface: "step"},
		claims.Edit{Do: "stops", Attachment: at, Kind: "edge"})
	if back != boxDemo(t) {
		t.Errorf("setting it back does not give the document back:\n%s", back)
	}
}

// An edge's field may have an offset, which the blend is not moved for: a claim's
// offset is from there.
func TestApply_EdgeWithAnOffset(t *testing.T) {
	const source = `wall = 9;
root = intersectRound(2);
@quilt
housing = p.x;
@quilt
rib = p.y;
@edge(rib, -housing - wall, root)
@part
body = root([-housing - wall, rib]);
return body;
`
	tests := []struct {
		name  string
		edits []claims.Edit
		want  string
	}{
		{"the rib's offset", []claims.Edit{{Do: "offset", Claim: "body", Row: 1, Text: "0.5"}},
			"body = claim.intersectBlend([-housing - wall, rib], [0, 0.5], root)"},
		{"the wall's", []claims.Edit{{Do: "offset", Claim: "body", Row: 0, Text: "0.25 - wall"}},
			"body = claim.intersectBlend([-housing - wall, rib], [0.25, 0], root)"},
		{"an offset without the edge's in it", []claims.Edit{{Do: "offset", Claim: "body", Row: 0, Text: "-8"}},
			"body = claim.intersectBlend([-housing - wall, rib], [-8 + wall, 0], root)"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			out := apply(t, source, tt.edits...)
			if got := statement(t, out, "body"); got != tt.want {
				t.Errorf("got  %s\nwant %s", got, tt.want)
			}
			// What was written is read as it was meant.
			again := apply(t, out, claims.Edit{Do: "offset", Claim: "body", Row: 1, Text: "3"})
			if got := statement(t, again, "body"); !strings.Contains(got, ", 3], root)") {
				t.Errorf("changed again it is %s", got)
			}
		})
	}
	out := apply(t, source, claims.Edit{Do: "keeps", Attachment: "housing × rib", Surface: "housing", Flip: false})
	if !strings.Contains(out, "@edge(rib, housing + wall, root)") {
		t.Errorf("kept on the other side, it is\n%s", out)
	}

	// An edge whose blend the author left where it was is left so.
	plain := strings.Replace(source, "root([-housing - wall, rib])", "root([-housing - wall, rib + 1])", 1)
	if got := statement(t, apply(t, plain, claims.Edit{Do: "offset", Claim: "body", Row: 1, Text: "2"}), "body"); got != "body = root([-housing - wall, rib + 2])" {
		t.Errorf("a blend left as it was became %s", got)
	}
}

// Three surfaces one call blends stay in one call, whose offset is the average of all
// three; blended in pairs, they stay in pairs.
func TestApply_ThreeSurfaces(t *testing.T) {
	const head = "at = intersectRound(2);\n@quilt\na = p.x;\n@quilt\nb = p.y;\n@quilt\nc = p.z;\n@edge(a, b, at)\n@edge(b, c, at)\n@edge(a, c, at)\n@part\nbody = "
	for text, want := range map[string]string{
		"at([a, b, c])": "claim.intersectBlend([a, b, c], [0, 0, 1], at)",
		"claim.intersectBlend([a, b, c], [0, 3, 0], at)":                            "claim.intersectBlend([a, b, c], [0, 3, 1], at)",
		"max(claim.intersectBlend([a, b], [0, 3], at), at([b + 3, c]), at([a, c]))": "max(claim.intersectBlend([a, b], [0, 3], at), claim.intersectBlend([a, c], [0, 1], at), at([b + 3, c + 1]))",
	} {
		out := apply(t, head+text+";\nreturn body;\n", claims.Edit{Do: "offset", Claim: "body", Row: 2, Text: "1"})
		if got := statement(t, out, "body"); got != "body = "+want {
			t.Errorf("%s became %s, want %s", text, got, want)
		}
		if _, err := assembler.Assemble([]string{out}); err != nil {
			t.Errorf("%s does not compile: %v", want, err)
		}
	}
}

func TestApply_Refuses(t *testing.T) {
	tests := []struct {
		name string
		edit claims.Edit
	}{
		{"a second statement", claims.Edit{Do: "offset", Claim: "top", Row: 1, Text: "1; x = 2"}},
		{"an open bracket", claims.Edit{Do: "offset", Claim: "top", Row: 1, Text: "(1"}},
		{"a comment", claims.Edit{Do: "offset", Claim: "top", Row: 1, Text: "1 // one"}},
		{"two numbers", claims.Edit{Do: "offset", Claim: "top", Row: 1, Text: "1, 2"}},
		{"half a sum", claims.Edit{Do: "offset", Claim: "top", Row: 1, Text: "seam +"}},
		{"nothing", claims.Edit{Do: "offset", Claim: "top", Row: 1, Text: " "}},
		{"an unknown row", claims.Edit{Do: "offset", Claim: "top", Row: 7, Text: "1"}},
		{"an unknown claim", claims.Edit{Do: "offset", Claim: "lid", Row: 0, Text: "1"}},
		{"an unknown blend", claims.Edit{Do: "edge", Claim: "top", A: 0, B: 1, Mode: "special", Blend: "wavy", Params: []string{"1"}}},
		{"too few numbers", claims.Edit{Do: "edge", Claim: "top", A: 0, B: 1, Mode: "special", Blend: "lp", Params: []string{"1"}}},
		{"sharing without an attachment", claims.Edit{Do: "edge", Claim: "parting", A: 0, B: 1, Mode: "shared"}},
		{"an edge an attachment does not have", claims.Edit{Do: "edge", Claim: "top", A: 1, B: 2, Mode: "shared", Attachment: "housing × parting"}},
		{"a surface an attachment is not at", claims.Edit{Do: "stops", Attachment: "housing × parting", Kind: "attachment", Surface: "low"}},
		{"a blend written over a named one", claims.Edit{Do: "blend", Attachment: "housing × parting", Blend: "round", Params: []string{"1"}}},
		{"an unknown operator", claims.Edit{Do: "blend", Operator: "brim", Blend: "round", Params: []string{"1"}}},
		{"a claim in itself", claims.Edit{Do: "addRow", Claim: "terrace", Surface: "under"}},
		{"the last row", claims.Edit{Do: "removeRow", Claim: "only", Row: 0}},
	}
	source := strings.Replace(boxDemo(t), "\nreturn top", "\n@part\nonly = housing;\n\nreturn top", 1)
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if out, err := claims.Apply(source, []claims.Edit{tt.edit}); err == nil {
				t.Errorf("made %+v:\n%s", tt.edit, out)
			}
		})
	}
}

// The rule for an edge's blend, wherever a round is what it blends with: the radius
// changes by the average of the offsets. And with equal offsets any blend is offset as
// one surface.
func TestRule(t *testing.T) {
	const source = `
a = p.x;
b = p.z;
fillet = intersectRound(3);
bevel = intersectChamfer(2);
convex = claim.intersectBlend([a, b], [0.5, 0.25], fillet) - intersectRound(a + 0.5, b + 0.25, 3 - 0.375);
concave = claim.unionBlend([a, b], [0.5, 0.25], fillet) - unionRound(a + 0.5, b + 0.25, 3 + 0.375);
other = claim.unionBlend([a, b], fillet) - unionRound(a, b, 3);
equal = claim.intersectBlend([a, b], [0.5, 0.5], bevel) - bevel([a, b]) - 0.5;
return a;
`
	names := []string{"convex", "concave", "other", "equal"}
	for i, values := range valuesAt(t, source, names, randomPoints(40, 8)) {
		for _, v := range values {
			if math.Abs(v) > 1e-9 {
				t.Errorf("%s is off by %g", names[i], v)
			}
		}
	}
}

func TestEvaluate(t *testing.T) {
	// A slider counts where it starts.
	source := strings.Replace(boxDemo(t), "seam = 0.5;      // the gap between the halves", "@range(0, 2)\nseam = 0.5;", 1)
	g := read(t, source)
	if err := g.Evaluate(source); err != nil {
		t.Fatal(err)
	}
	top := claimNamed(t, g, "top")
	if v := top.Rows[1].Offset.Value; v == nil || *v != 0.25 {
		t.Errorf("seam / 2 is %v", v)
	}
	if v := g.Operators[1].Params[0].Value; v == nil || *v != 1.1 || top.Edges[0].Offset != nil {
		t.Errorf("the rim's radius is %v, offset %v", v, top.Edges[0].Offset)
	}

	// An edge's blend is offset by the average.
	source = apply(t, source, claims.Edit{Do: "offset", Claim: "under", Row: 0, Text: "seam"})
	g = read(t, source)
	if err := g.Evaluate(source); err != nil {
		t.Fatal(err)
	}
	if o := claimNamed(t, g, "under").Edges[0].Offset; o == nil || o.Value == nil || *o.Value != 0.25 {
		t.Errorf("the bend is offset %+v", o)
	}
}

// The overlay tells which row or edge makes the surface, down through the claims
// a row names.
func TestOverlay_Items(t *testing.T) {
	source := boxDemo(t)
	g := read(t, source)
	overlay, names, ok := claims.Overlay(source, g, []string{"top", "bottom"})
	if !ok || strings.Join(names.Quilts, ",") != "housing,low,step,high,parting" ||
		strings.Join(names.Claims, ",") != "top,bottom" || strings.Join(names.Attachments, ",") != "low × step,high × step,housing × parting" {
		t.Fatalf("overlay of %+v, %v", names, ok)
	}
	top, parting, lip := claimNamed(t, g, "top"), claimNamed(t, g, "parting"), claimNamed(t, g, "lip")
	tests := []struct {
		name  string
		point [3]float64
		item  int
	}{
		{"the outside", [3]float64{20, 49.5, 30}, top.Rows[0].ID},
		{"the cavity", [3]float64{20, 40.5, 30}, top.Rows[2].ID},
		{"the outer rim's round", [3]float64{20, 49.5 - 1.1*(1-math.Sqrt2/2), 10.25 + 1.1*(1-math.Sqrt2/2)}, top.Edges[0].ID},
		{"the top of the groove, through parting, lip and under", [3]float64{20, 45, 14.75},
			top.Rows[1].ID + parting.Rows[1].ID + lip.Rows[1].ID + 2 + 2},
	}
	var points [][3]float64
	for _, tt := range tests {
		points = append(points, tt.point)
	}
	items := valuesAt(t, overlay, []string{"overlayItem_top"}, points)[0]
	for i, tt := range tests {
		if int(items[i]) != tt.item {
			t.Errorf("%s is item %g, want %d", tt.name, items[i], tt.item)
		}
	}

	// And a quilt made of others is told apart the same way, on its own sheet.
	sheet := valuesAt(t, overlay, []string{"overlayItem_parting"}, [][3]float64{{20, 0, 10}, {20, 45, 14.5}})[0]
	if want := parting.Rows[0].ID; int(sheet[0]) <= want || int(sheet[0]) >= parting.Rows[1].ID {
		t.Errorf("the open parting plane is item %g, want one of under's, from %d", sheet[0], want)
	}
	if want := parting.Rows[1].ID; int(sheet[1]) <= want || int(sheet[1]) >= parting.Edges[0].ID {
		t.Errorf("the top of the lip is item %g, want one of lip's, from %d", sheet[1], want)
	}
}

// A round that three surfaces' call makes is told apart though its offset is all
// three's.
func TestOverlay_ThreeSurfaces(t *testing.T) {
	for _, tt := range []struct{ call string }{{"intersectBlend([a, b, c]"}, {"unionBlend([-a, -b, -c]"}} {
		source := "at = intersectRound(2);\n@quilt\na = p.x;\n@quilt\nb = p.y;\n@quilt\nc = p.z;\n@part\nbody = claim." + tt.call + ", [0.3, 0.6, 0], at);\nreturn body;\n"
		g := read(t, source)
		overlay, _, ok := claims.Overlay(source, g, []string{"body"})
		if !ok {
			t.Fatal("no overlay")
		}
		body := claimNamed(t, g, "body")
		if items := valuesAt(t, overlay, []string{"overlayItem_body"}, [][3]float64{{-0.9, -1, -9}, {-9, -1, -0.6}})[0]; int(items[0]) != body.Edges[0].ID || int(items[1]) != body.Edges[2].ID {
			t.Errorf("%s: the rounds are items %v, want %d and %d", tt.call, items, body.Edges[0].ID, body.Edges[2].ID)
		}
	}
}

// The overlay of a part with sharp edges compiles, with one of them or more.
func TestOverlay_SharpEdges(t *testing.T) {
	for _, text := range []string{"max(a, b)", "max(a, b, c)"} {
		source := "@quilt\na = p.x;\n@quilt\nb = p.y;\n@quilt\nc = p.z;\n@edge(a, b)\n@attachment(b, c)\n" +
			"@part\nbody = " + text + ";\nreturn body;\n"
		g := read(t, source)
		overlay, _, ok := claims.Overlay(source, g, []string{"body"})
		if !ok {
			t.Fatal("no overlay")
		}
		if _, err := assembler.Assemble([]string{overlay}); err != nil {
			t.Errorf("the overlay of %s does not compile: %v", text, err)
		}
	}
}

// An attachment's curve is where its two fields are zero, as far as anything else
// stops either surface.
func TestOverlay_Curves(t *testing.T) {
	const source = `@quilt
a = p.x;
@quilt
b = p.y;
@quilt
c = p.z;
@edge(a, -b)
@attachment(b, c - 5)
@attachment(c, -a - 2, intersectRound(1))
return a;
`
	overlay, _, ok := claims.Overlay(source, read(t, source), []string{"a"})
	if !ok {
		t.Fatal("no overlay")
	}
	for i, want := range []string{
		"overlayCurve1.color = [a, -b, c - 5];",             // b stops at c
		"overlayCurve2.color = [b, c - 5, max(a, -a - 2)];", // b stops at a, and c at a
		"overlayCurve3.color = [c, -a - 2, -b];",            // c runs on past b; a stops there
	} {
		if !strings.Contains(overlay, want) {
			t.Errorf("curve %d is not %q in\n%s", i+1, want, overlay)
		}
	}
	// Each sheet says which of them it is nearest to stopping at.
	for _, want := range []string{
		"overlayTrim1.color = [-b, 0.0, (p.x * 0.0 + 1.0)];",
		"overlayTrim2.color = [max(a, c - 5), 0.0, ((c - 5) > (a) ? 2.0 : (p.x * 0.0 + 1.0))];",
	} {
		if !strings.Contains(overlay, want) {
			t.Errorf("no sheet is %q in\n%s", want, overlay)
		}
	}
	if _, err := assembler.Assemble([]string{overlay}); err != nil {
		t.Errorf("the overlay does not compile: %v", err)
	}
}

// A quilt is a plane when its text is a sum of p's coordinates and what does not read p.
func TestOverlay_Flat(t *testing.T) {
	const source = `wide = 4;
tall = wide * 2;
offAxis = p.y;
@quilt
floorLine = p.z;
@quilt
far1 = -p.x + p.y - tall / 2;
@quilt
leaning = offAxis + p.x;
@quilt
drum = length(p.xy) - wide;
@quilt
curved = p.x * p.x - tall;
@part
body = max(floorLine, far1, leaning, drum, curved);
return body;
`
	_, names, ok := claims.Overlay(source, read(t, source), []string{"body"})
	if got := strings.Join(names.Flat, ","); !ok || got != "floorLine,far1" {
		t.Errorf("the planes are %s", got)
	}
}

func itoa(i int) string { return strings.TrimSuffix(ftoa(float64(i)), ".0") }

func ftoa(v float64) string {
	s := strconv.FormatFloat(v, 'f', -1, 64)
	if !strings.Contains(s, ".") {
		s += ".0"
	}
	return s
}

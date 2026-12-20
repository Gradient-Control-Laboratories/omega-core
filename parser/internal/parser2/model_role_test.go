package parser2_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/parser/internal/parser2"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func TestModelRole(t *testing.T) {
	const source = `@quilt
wall = p.x;
@quilt
deck = p.z;
corner = intersectChamfer(2);
@edge(wall, -deck, corner)
@attachment(deck, -wall - 2, (fields) { return intersectRound(fields, 1); })
@edge(deck, wall)
@claim
both = corner([wall, deck]);
@part
block = both + 1;
return block;
`
	pkg, _, err := parser2.Parse([]string{source})
	if err != nil {
		t.Fatal(err)
	}
	file := pkg.Files[0]
	for name, want := range map[string]program.ModelRoleKind{
		"wall": program.ModelRoleKind_MODEL_ROLE_QUILT, "corner": program.ModelRoleKind_MODEL_ROLE_UNSPECIFIED,
		"both": program.ModelRoleKind_MODEL_ROLE_CLAIM, "block": program.ModelRoleKind_MODEL_ROLE_PART,
	} {
		for _, assign := range file.Assignments {
			if assign.Variables[0].Name == name && assign.GetModelRole().GetKind() != want {
				t.Errorf("%s is a %v, want %v", name, assign.GetModelRole().GetKind(), want)
			}
		}
	}
	if len(file.Attachments) != 3 {
		t.Fatalf("%d attachments", len(file.Attachments))
	}
	corner := file.Attachments[0]
	if got := source[corner.Start.Offset:corner.End.Offset]; got != "@edge(wall, -deck, corner)" {
		t.Errorf("the edge spans %q", got)
	}
	if corner.Kind != program.AttachmentKind_ATTACHMENT_BOTH_STOP || corner.Surfaces[0].GetReference().GetName() != "wall" ||
		corner.Surfaces[1].GetExpression().GetOperation() != program.Operation_NEG || corner.Blend.GetReference().GetName() != "corner" {
		t.Errorf("the edge is %v", corner)
	}
	if a := file.Attachments[1]; a.Kind != program.AttachmentKind_ATTACHMENT_FIRST_STOPS || a.Blend == nil {
		t.Errorf("the attachment is %v", a)
	}
	if bare := file.Attachments[2]; bare.Blend != nil {
		t.Errorf("an edge with no blend has %v", bare.Blend)
	}
	clone := program.ClonePackageFile(file).Attachments
	if len(clone) != 3 || clone[0] == corner || len(clone[0].Surfaces) != 2 || clone[0].Blend.GetReference().GetName() != "corner" {
		t.Errorf("a clone keeps %v", clone)
	}
}

func TestModelRole_Refused(t *testing.T) {
	const head = "a = p.x;\nb = p.y;\n"
	tests := []struct{ name, source, want string }{
		{"a function", "@quilt\nf(x) { return x; }\nreturn f(1);", "variable assignments"},
		{"inside a function", "f(x) {\n  @claim\n  y = x;\n  return y;\n}\nreturn f(1);", "top-level"},
		{"two names", "@part\nc, d = joint.planar([0, 0, 0], [0, 0, 1]);\nreturn c;", "single name"},
		{"an argument to a quilt", head + "@quilt(a)\nc = b;\nreturn c;", "does not take arguments"},
		{"one surface", head + "@attachment(a)\nreturn a;", "two fields"},
		{"no surfaces", head + "@edge()\nreturn a;", "two fields"},
		{"two blends", head + "@edge(a, b, a, b)\nreturn a;", "two fields"},
		{"an edge inside a function", "f(x) {\n  @edge(x, x)\n  return x;\n}\nreturn f(1);", "top-level"},
		{"a semicolon", head + "@edge(a, b);\nreturn a;", `";"`},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, _, err := parser2.Parse([]string{tt.source})
			if err == nil {
				t.Fatal("parsed")
			}
			if !strings.Contains(err.Error(), tt.want) {
				t.Errorf("error %q does not say %q", err, tt.want)
			}
		})
	}
}

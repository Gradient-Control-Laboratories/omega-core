package parser2_test

import (
	"strings"
	"testing"
)

// @deprecated("use ...") is recorded on the file with its text and the arity
// of the overload it marks, and the function is built as it would be without.
func TestDeprecatedAnnotationRecordsMessageAndArity(t *testing.T) {
	file := parseFile(t, "@deprecated(\"use turn(shape, angle)\")\nspin(v, angle) { return v * angle; }\nreturn sphere(1);")

	if len(file.Annotations) != 1 {
		t.Fatalf("expected one annotation, got %d", len(file.Annotations))
	}
	ann := file.Annotations[0]
	if ann.Kind != "deprecated" || ann.Symbol != "spin" {
		t.Errorf("got kind=%q symbol=%q, want deprecated and spin", ann.Kind, ann.Symbol)
	}
	if ann.Message != "use turn(shape, angle)" {
		t.Errorf("got message %q", ann.Message)
	}
	if ann.ParamCount != 2 {
		t.Errorf("got paramCount %d, want 2", ann.ParamCount)
	}
	if len(file.FnTypes) != 1 || file.FnTypes[0].Name != "spin" {
		t.Errorf("the annotated function was not built: %+v", file.FnTypes)
	}
}

// Deprecation marks an overload, so one overload can be retired while another
// stays, and two overloads can each carry their own text.
func TestDeprecatedAnnotationMarksOneOverload(t *testing.T) {
	file := parseFile(t, strings.Join([]string{
		"@deprecated(\"use spin(v, angle)\")",
		"spin(v) { return v; }",
		"spin(v, angle) { return v * angle; }",
		"@deprecated(\"use spin(v, angle) about an axis\")",
		"spin(v, axis, angle) { return v * angle + axis; }",
		"return sphere(1);",
	}, "\n"))

	if len(file.Annotations) != 2 {
		t.Fatalf("expected two annotations, got %d", len(file.Annotations))
	}
	if file.Annotations[0].ParamCount != 1 || file.Annotations[1].ParamCount != 3 {
		t.Errorf("got arities %d and %d, want 1 and 3",
			file.Annotations[0].ParamCount, file.Annotations[1].ParamCount)
	}
}

func TestDeprecatedAnnotationRejections(t *testing.T) {
	cases := []struct {
		name, src, want string
	}{
		{
			name: "no message",
			src:  "@deprecated\nspin(v) { return v; }\nreturn sphere(1);",
			want: "@deprecated annotation requires one argument",
		},
		{
			name: "empty parentheses",
			src:  "@deprecated()\nspin(v) { return v; }\nreturn sphere(1);",
			want: "@deprecated annotation requires one argument",
		},
		{
			name: "message is not a string",
			src:  "@deprecated(3)\nspin(v) { return v; }\nreturn sphere(1);",
			want: "@deprecated takes a string saying what to use instead",
		},
		{
			name: "blank message",
			src:  "@deprecated(\" \")\nspin(v) { return v; }\nreturn sphere(1);",
			want: "@deprecated takes a string saying what to use instead",
		},
		{
			name: "on a constant",
			src:  "@deprecated(\"use tau\")\ntwoPi = 6.28;\nreturn sphere(1);",
			want: "@deprecated annotation can only be applied to function declarations",
		},
		{
			name: "same overload twice",
			src:  "@deprecated(\"a\")\nspin(v) { return v; }\n@deprecated(\"b\")\nspin(w) { return w; }\nreturn sphere(1);",
			want: "already",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got := parseErr(t, tc.src)
			if !strings.Contains(got, tc.want) {
				t.Errorf("got %q, want it to contain %q", got, tc.want)
			}
		})
	}
}

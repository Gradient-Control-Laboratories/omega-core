package assembler

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
)

// UsesTime is filled with the extracted UI, so a host that runs the assembler
// itself can hide the viewer's Time panel as compile does.
func TestAssemble_ExtractUI_UsesTime(t *testing.T) {
	cases := []struct {
		name   string
		source string
		opts   []Option
		want   bool
	}{
		{"static", "return sphere(5);\n", []Option{ExtractUI()}, false},
		{"return reads time", "return sphere(5 + time);\n", []Option{ExtractUI()}, true},
		{"caption", "@caption(\"hello\", 0, 2)\nreturn sphere(5);\n", []Option{ExtractUI()}, true},
		{"without ExtractUI", "return sphere(5 + time);\n", nil, false},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			opts := append([]Option{SourceManager(&source.MockManager{})}, c.opts...)
			res, err := Assemble([]string{c.source}, opts...)
			if err != nil {
				t.Fatalf("Assemble failed: %v", err)
			}
			if res.UsesTime != c.want {
				t.Errorf("UsesTime = %v, want %v", res.UsesTime, c.want)
			}
		})
	}
}

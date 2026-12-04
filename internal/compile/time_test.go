package compile_test

import (
	"encoding/json"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/compile"
)

// The viewer shows its Time slider and transport only for a document the
// animation clock changes, which the response's usesTime says.
func TestCompile_UsesTime(t *testing.T) {
	cases := []struct {
		name   string
		source string
		want   bool
	}{
		{"static", "return sphere(5);\n", false},
		{"unused time is dead code", "spin = time * 2;\nreturn sphere(5);\n", false},
		{"return reads time", "return sphere(5 + time);\n", true},
		{"function reads time", "grow(r) {\n  return r + time;\n}\nreturn sphere(grow(5));\n", true},
		{"duration", "@duration(4)\nreturn sphere(5);\n", true},
		{"caption", "@caption(\"hello\", 0, 2)\nreturn sphere(5);\n", true},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			resp := compile.Process(compile.Request{ID: c.name, Source: c.source}, nil, nil)
			if len(resp.Errors) > 0 {
				t.Fatalf("unexpected errors: %+v", resp.Errors)
			}
			if resp.UsesTime != c.want {
				t.Errorf("UsesTime = %v, want %v", resp.UsesTime, c.want)
			}
		})
	}
}

// usesTime is always written, so a viewer reading a bundle without it (an
// older export) can tell that apart from a document that has no time.
func TestCompile_UsesTimeAlwaysWritten(t *testing.T) {
	resp := compile.Process(compile.Request{ID: "static", Source: "return sphere(5);\n"}, nil, nil)
	raw, err := json.Marshal(resp)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(raw), `"usesTime":false`) {
		t.Errorf("response JSON lacks usesTime:false: %s", raw)
	}
}

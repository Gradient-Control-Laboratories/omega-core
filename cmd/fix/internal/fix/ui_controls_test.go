package fix

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/parser"
)

func TestUIControlsFixer(t *testing.T) {
	cases := []struct {
		name        string
		in          string
		want        string
		wantChanged bool
	}{
		{
			name:        "assignment uiPoint",
			in:          "pt = uiPoint([1, 2, 3]);\nreturn sphere(1);\n",
			want:        "@point pt = [1, 2, 3];\nreturn sphere(1);\n",
			wantChanged: true,
		},
		{
			name:        "assignment uiTransform",
			in:          "partXf = uiTransform([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [4, 5, 6, 1]]);\n",
			want:        "@transform partXf = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [4, 5, 6, 1]];\n",
			wantChanged: true,
		},
		{
			name:        "assignment uiColor",
			in:          "c = uiColor([0.8, 0.2, 0.1]);\n",
			want:        "@color c = [0.8, 0.2, 0.1];\n",
			wantChanged: true,
		},
		{
			name:        "assignment uiDirection without anchor",
			in:          "axis = uiDirection([0, 0, 1]);\n",
			want:        "@direction axis = [0, 0, 1];\n",
			wantChanged: true,
		},
		{
			name:        "assignment uiDirection with anchor",
			in:          "axis = uiDirection([0, 0, 1], center);\n",
			want:        "@direction(center) axis = [0, 0, 1];\n",
			wantChanged: true,
		},
		{
			name:        "assignment uiSpline with nested uiTransform elements",
			in:          "path = uiSpline([uiTransform(a), uiTransform(b)]);\n",
			want:        "@spline path = [@transform a, @transform b];\n",
			wantChanged: true,
		},
		{
			name:        "inline uiPoint in call",
			in:          "return sphere(uiPoint([1, 2, 3]), 5);\n",
			want:        "return sphere(@point [1, 2, 3], 5);\n",
			wantChanged: true,
		},
		{
			name:        "inline uiDirection with literal anchor in return",
			in:          "return uiDirection([0, 1, 0], [10, 0, 5]);\n",
			want:        "return @direction([10, 0, 5]) [0, 1, 0];\n",
			wantChanged: true,
		},
		{
			name:        "postfix index on uiTransform wraps in parens",
			in:          "x = uiTransform(shapes)[0];\n",
			want:        "x = (@transform shapes)[0];\n",
			wantChanged: true,
		},
		{
			name:        "idempotent on already-annotated code",
			in:          "@point pt = [1, 2, 3];\n@direction(pt) d = [0, 0, 1];\nreturn sphere(1);\n",
			want:        "@point pt = [1, 2, 3];\n@direction(pt) d = [0, 0, 1];\nreturn sphere(1);\n",
			wantChanged: false,
		},
		{
			name:        "ignores comments and strings",
			in:          "// uiPoint([1, 2, 3])\nreturn sphere(1);\n",
			want:        "// uiPoint([1, 2, 3])\nreturn sphere(1);\n",
			wantChanged: false,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			f, ok := ByName("uicontrol")
			if !ok {
				t.Fatalf("uicontrol fixer not registered")
			}
			got, changed, err := Apply(tc.in, []Fixer{f})
			if err != nil {
				t.Fatalf("Apply error: %v", err)
			}
			if changed != tc.wantChanged {
				t.Errorf("changed = %v, want %v", changed, tc.wantChanged)
			}
			if got != tc.want {
				t.Errorf("got:\n%s\nwant:\n%s", got, tc.want)
			}
			// Idempotency check
			got2, changed2, err := Apply(got, []Fixer{f})
			if err != nil {
				t.Fatalf("second Apply error: %v", err)
			}
			if changed2 || got2 != got {
				t.Errorf("not idempotent: second pass changed=%v got:\n%s", changed2, got2)
			}
		})
	}
}

func TestUIControlsFixer_RoundTripParseAfterFix(t *testing.T) {
	legacy := `pt = uiPoint([1, 2, 3]);
axis = uiDirection([0, 0, 1], pt);
partXf = uiTransform([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [4, 5, 6, 1]]);
c = uiColor([0.8, 0.2, 0.1]);
path = uiSpline([partXf, uiTransform([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [7, 8, 9, 1]])]);
return sphere(1);
`
	if _, err := parser.ParsePackage([]string{legacy}); err == nil {
		t.Fatalf("expected legacy ui* calls to fail parsing before gsl fix")
	} else if !strings.Contains(err.Error(), "gsl fix") {
		t.Errorf("parse error = %q, want suggestion to run gsl fix", err.Error())
	}

	f, ok := ByName("uicontrol")
	if !ok {
		t.Fatalf("uicontrol fixer not registered")
	}
	fixed, changed, err := Apply(legacy, []Fixer{f})
	if err != nil {
		t.Fatalf("Apply error: %v", err)
	}
	if !changed {
		t.Fatalf("expected fixer to modify legacy source")
	}
	if _, err := parser.ParsePackage([]string{fixed}); err != nil {
		t.Fatalf("expected fixed source to parse cleanly, got error: %v\nfixed:\n%s", err, fixed)
	}
}

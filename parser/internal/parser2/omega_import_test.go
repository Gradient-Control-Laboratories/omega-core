package parser2_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/parser/internal/parser2"
)

func TestParseOmegaDotImportNoRewrite(t *testing.T) {
	src := "import . \"omega\";\nreturn sphere(1);\n"
	pkg, diags, err := parser2.Parse([]string{src})
	if err != nil {
		t.Fatalf("unexpected parse error: %v", err)
	}
	if len(diags) != 0 {
		t.Fatalf("expected 0 diagnostics, got %+v", diags)
	}
	if len(pkg.Files) != 1 || len(pkg.Files[0].Imports) != 1 {
		t.Fatalf("expected 1 import, got %+v", pkg.Files)
	}
	imp := pkg.Files[0].Imports[0]
	if imp.Prefix != "." || imp.Path != "omega" {
		t.Fatalf("import = (%q, %q), want (\".\", \"omega\") without legacy rewrite", imp.Prefix, imp.Path)
	}
}

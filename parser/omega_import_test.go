package parser_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/parser"
)

func TestParsePackage_OmegaDotImportNoRewrite(t *testing.T) {
	src := "@scene(20)\n  import . \"omega\";\nreturn sphere(5);\n"

	res, err := parser.ParsePackage([]string{src})
	if err != nil {
		t.Fatalf("ParsePackage failed: %v", err)
	}
	if len(res.Diagnostics) != 0 {
		t.Fatalf("expected 0 diagnostics, got %+v", res.Diagnostics)
	}
	if len(res.Package.Files) != 1 || len(res.Package.Files[0].Imports) != 1 {
		t.Fatalf("expected 1 import, got %+v", res.Package.Files)
	}
	imp := res.Package.Files[0].Imports[0]
	if imp.Prefix != "." || imp.Path != "omega" {
		t.Fatalf("import = (%q, %q), want (\".\", \"omega\")", imp.Prefix, imp.Path)
	}
}

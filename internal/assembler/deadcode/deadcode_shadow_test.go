package deadcode_test

import (
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/assembler/deadcode"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/collect"
	internalsource "github.com/Gradient-Control-Laboratories/omega-core/internal/source"
	parserlib "github.com/Gradient-Control-Laboratories/omega-core/parser"
)

// The assembler links before it removes dead code, so linking reports a call
// through a variable named like a package first. Removal resolves references
// the same way and reports it the same way when it is handed a program that
// was not linked.
func TestRemove_CallThroughVariableNamedLikePackageReportsIt(t *testing.T) {
	src := "pattern = max(1.0, 2.0);\nc = pattern.fadeDetail(1.0);\nreturn c;\n"
	prog, diags, err := collect.Program([]string{src}, &internalsource.MockManager{}, parserlib.ParsePackage)
	if err != nil || len(diags) != 0 {
		t.Fatalf("collect: %v %+v", err, diags)
	}
	_, err = deadcode.Remove(prog)
	if err == nil {
		t.Fatal("expected an error")
	}
	if !strings.Contains(err.Error(), `"pattern" is a variable here, not the pattern package`) ||
		strings.Contains(err.Error(), "is property reference") {
		t.Fatalf("unexpected error: %v", err)
	}
}

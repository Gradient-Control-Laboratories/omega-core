package assembler_test

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
)

func TestAssemble_OmegaImportError_PrimaryPackage(t *testing.T) {
	for _, tc := range []struct {
		name string
		src  string
	}{
		{name: "dot_import", src: "import . \"omega\";\nreturn sphere(1);\n"},
		{name: "qualified_import", src: "import \"omega\";\nreturn omega.sphere(1);\n"},
		{name: "aliased_import", src: "import o \"omega\";\nreturn o.sphere(1);\n"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			_, err := assembler.Assemble([]string{tc.src})
			if err == nil {
				t.Fatalf("expected error for %s, got nil", tc.name)
			}
			assert.Contains(t, err.Error(), `"omega"`)
			assert.Contains(t, err.Error(), "builtin")
			assert.Contains(t, err.Error(), "gsl fix")
		})
	}
}

func TestAssemble_OmegaImportError_ImportedPackage(t *testing.T) {
	root := t.TempDir()
	depDir := filepath.Join(root, "omegaused")
	if err := os.MkdirAll(depDir, 0o755); err != nil {
		t.Fatal(err)
	}
	depFile := filepath.Join(depDir, "omegaused.gsl")
	depSrc := "// Helper pkg\nimport . \"omega\";\nrad = 4;\n"
	if err := os.WriteFile(depFile, []byte(depSrc), 0o644); err != nil {
		t.Fatal(err)
	}

	primarySrc := "import \"omegaused\";\nreturn sphere(omegaused.rad);\n"
	_, err := assembler.Assemble([]string{primarySrc}, assembler.WithSourcePaths(root))
	if err == nil {
		t.Fatal("expected error for `import . \"omega\"` in imported package, got nil")
	}
	assert.Contains(t, err.Error(), `"omega"`)
	assert.Contains(t, err.Error(), "gsl fix")
}

func TestAssemble_CleanImportsEmitNoOmegaErrorOrWarning(t *testing.T) {
	src := "import \"vector\";\nreturn sphere(length(vector.dirX * 5));\n"
	res, err := assembler.Assemble([]string{src})
	if err != nil {
		t.Fatalf("Assemble failed: %v", err)
	}
	if len(res.Diagnostics) != 0 {
		t.Fatalf("expected 0 diagnostics, got %+v", res.Diagnostics)
	}
}

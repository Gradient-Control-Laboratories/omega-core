package assembler_test

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

func TestAssemble_RemovedFunctionalOperatorsAndCleanOperators(t *testing.T) {
	cleanSrc := `@scene(20)
r = 5.0;
flag = !(r < 0) && (r > 1 || r == 5);
return flag ? sphere(r) : sphere(1);
`
	cleanRes, err := assembler.Assemble([]string{cleanSrc})
	require.NoError(t, err)
	assert.Equal(t, 0, len(cleanRes.Diagnostics))

	legacySrc := `@scene(20)
r = 5.0;
flag = and(not(r < 0), or(r > 1, r == 5));
return flag ? sphere(r) : sphere(1);
`
	_, err = assembler.Assemble([]string{legacySrc})
	require.Error(t, err)
	assert.Contains(t, err.Error(), "reserved word, not a GSL function")
	assert.Contains(t, err.Error(), "gsl fix")

	negSrc := "@scene(20)\nreturn neg(sphere(5.0));\n"
	_, err = assembler.Assemble([]string{negSrc})
	require.Error(t, err)
	assert.Contains(t, err.Error(), "-x (or run 'gsl fix')")
}

func TestAssemble_ImportedPackageRemovedFunctionalOperatorError(t *testing.T) {
	root := t.TempDir()
	depDir := filepath.Join(root, "logicdep")
	require.NoError(t, os.MkdirAll(depDir, 0o755))

	depFile := filepath.Join(depDir, "logicdep.gsl")
	depSrc := "mask = not(0.0);\n"
	require.NoError(t, os.WriteFile(depFile, []byte(depSrc), 0o644))

	primarySrc := "@scene(20)\nimport \"logicdep\";\nreturn sphere(logicdep.mask * 5.0);\n"
	_, err := assembler.Assemble([]string{primarySrc}, assembler.WithSourcePaths(root))
	require.Error(t, err)
	assert.Contains(t, err.Error(), "!x (or run 'gsl fix')")
}

func TestAssemble_Atan2Hint(t *testing.T) {
	_, err := assembler.Assemble([]string{"@scene(20)\nreturn atan2(p.y, p.x);\n"})
	require.Error(t, err)
	assert.Contains(t, err.Error(), "reserved word")
	assert.Contains(t, err.Error(), "atan(y, x)")
}

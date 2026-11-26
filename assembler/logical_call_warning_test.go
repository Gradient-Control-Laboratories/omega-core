package assembler_test

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func TestAssemble_LogicalCallWarningsAndCleanOperators(t *testing.T) {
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
	res, err := assembler.Assemble([]string{legacySrc})
	require.NoError(t, err)
	require.Equal(t, 3, len(res.Diagnostics))

	var sawNot, sawAnd, sawOr bool
	for _, d := range res.Diagnostics {
		assert.Equal(t, program.SeverityWarning, d.Severity)
		assert.Equal(t, "", d.PackagePath)
		assert.Equal(t, 3, d.LineNum)
		if strings.Contains(d.Message, "`not(...)`") {
			sawNot = true
		}
		if strings.Contains(d.Message, "`and(...)`") {
			sawAnd = true
		}
		if strings.Contains(d.Message, "`or(...)`") {
			sawOr = true
		}
	}
	assert.True(t, sawNot)
	assert.True(t, sawAnd)
	assert.True(t, sawOr)
}

func TestAssemble_ImportedPackageLogicalCallWarning(t *testing.T) {
	root := t.TempDir()
	depDir := filepath.Join(root, "logicdep")
	require.NoError(t, os.MkdirAll(depDir, 0o755))

	depFile := filepath.Join(depDir, "logicdep.gsl")
	depSrc := "mask = not(0.0);\n"
	require.NoError(t, os.WriteFile(depFile, []byte(depSrc), 0o644))

	primarySrc := "@scene(20)\nimport \"logicdep\";\nreturn sphere(logicdep.mask * 5.0);\n"
	res, err := assembler.Assemble([]string{primarySrc}, assembler.SourcePaths(root))
	require.NoError(t, err)
	require.Equal(t, 1, len(res.Diagnostics))

	d := res.Diagnostics[0]
	assert.Equal(t, program.SeverityWarning, d.Severity)
	assert.Equal(t, "logicdep", d.PackagePath)
	assert.Equal(t, 1, d.LineNum)
	assert.Contains(t, d.Message, "`not(...)`")
}

func TestAssemble_Atan2Hint(t *testing.T) {
	_, err := assembler.Assemble([]string{"@scene(20)\nreturn atan2(p.y, p.x);\n"})
	require.Error(t, err)
	assert.Contains(t, err.Error(), "reserved word")
	assert.Contains(t, err.Error(), "atan(y, x)")
}

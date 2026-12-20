package main

import (
	"archive/zip"
	"bytes"
	"compress/gzip"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

// The skill in the repository is one the surfaces take.
func TestTheSkillsFrontmatter(t *testing.T) {
	text, err := os.ReadFile("../../skill/gsl/SKILL.md")
	require.NoError(t, err)
	fm, err := readFrontmatter(string(text))
	require.NoError(t, err)
	require.Equal(t, "gsl", fm.Name)
}

func TestFrontmatterRefusals(t *testing.T) {
	for name, text := range map[string]string{
		"no frontmatter":  "# gsl\n",
		"unclosed":        "---\nname: gsl\ndescription: d\n",
		"upper case name": "---\nname: GSL\ndescription: d\n---\n",
		"claude in name":  "---\nname: claude-gsl\ndescription: d\n---\n",
		"no description":  "---\nname: gsl\n---\n",
		"long":            "---\nname: gsl\ndescription: " + strings.Repeat("x", maxDescription+1) + "\n---\n",
		"angle brackets":  "---\nname: gsl\ndescription: a <tag>\n---\n",
		"folded":          "---\nname: gsl\ndescription: >\n  folded\n---\n",
	} {
		t.Run(name, func(t *testing.T) {
			_, err := readFrontmatter(text)
			require.Error(t, err)
		})
	}
}

// fakeWheel writes a wheel holding stand-in programs and a manifest of tag.
func fakeWheel(t *testing.T, tag string) string {
	t.Helper()
	p := filepath.Join(t.TempDir(), "omega_core-0.0.0-py3-none-"+tag+".whl")
	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	for name, data := range map[string]string{
		"omega_core/_bin/gsl":           "gsl program",
		"omega_core/_bin/compile":       "compile program",
		"omega_core/_bin/manifest.json": `{"version": "0.0.0", "tag": "` + tag + `"}`,
	} {
		w, err := zw.Create(name)
		require.NoError(t, err)
		_, err = w.Write([]byte(data))
		require.NoError(t, err)
	}
	require.NoError(t, zw.Close())
	require.NoError(t, os.WriteFile(p, buf.Bytes(), 0o644))
	return p
}

// zipFiles opens the zip at p and returns its files by name.
func zipFiles(t *testing.T, p string) map[string]*zip.File {
	t.Helper()
	zr, err := zip.OpenReader(p)
	require.NoError(t, err)
	t.Cleanup(func() { zr.Close() })
	files := map[string]*zip.File{}
	for _, f := range zr.File {
		files[f.Name] = f
	}
	return files
}

// readZipFile returns the file's bytes.
func readZipFile(t *testing.T, f *zip.File) []byte {
	t.Helper()
	r, err := f.Open()
	require.NoError(t, err)
	defer r.Close()
	data, err := io.ReadAll(r)
	require.NoError(t, err)
	return data
}

// The skill's zip holds the skill's folder under its name, its scripts executable, the wheel's programs gzipped,
// the manifest, and the examples.
func TestBuild(t *testing.T) {
	dir := t.TempDir()
	skillZip, _, err := build(fakeWheel(t, wheelTag), "../../skill/gsl", []string{"../../examples/mechanical/gears.gsl"}, dir)
	require.NoError(t, err)
	require.Equal(t, filepath.Join(dir, "gsl-skill-0.0.0.zip"), skillZip)

	files := zipFiles(t, skillZip)
	for _, name := range []string{"gsl/SKILL.md", "gsl/scripts/gsl", "gsl/scripts/viewer", "gsl/viewer/viewer.html",
		"gsl/bin/gsl.gz", "gsl/bin/compile.gz", "gsl/bin/manifest.json", "gsl/examples/gears.gsl"} {
		require.NotNil(t, files[name], name)
	}
	require.Equal(t, os.FileMode(0o755), files["gsl/scripts/gsl"].Mode().Perm())
	require.Equal(t, os.FileMode(0o755), files["gsl/scripts/viewer"].Mode().Perm())
	require.Equal(t, os.FileMode(0o644), files["gsl/SKILL.md"].Mode().Perm())

	f, err := files["gsl/bin/compile.gz"].Open()
	require.NoError(t, err)
	defer f.Close()
	gz, err := gzip.NewReader(f)
	require.NoError(t, err)
	data, err := io.ReadAll(gz)
	require.NoError(t, err)
	require.Equal(t, "compile program", string(data))
}

// The plugin's zip holds the omega plugin: its manifest, of the wheel's version, and under skills/gsl every file of
// the skill's zip, with the same bytes and modes.
func TestBuildPlugin(t *testing.T) {
	dir := t.TempDir()
	skillZip, pluginZip, err := build(fakeWheel(t, wheelTag), "../../skill/gsl", []string{"../../examples/mechanical/gears.gsl"}, dir)
	require.NoError(t, err)
	require.Equal(t, filepath.Join(dir, "omega-plugin-0.0.0.zip"), pluginZip)

	skill, plugin := zipFiles(t, skillZip), zipFiles(t, pluginZip)
	require.Equal(t, len(skill)+1, len(plugin))
	var pm pluginManifest
	require.NoError(t, json.Unmarshal(readZipFile(t, plugin["omega/.claude-plugin/plugin.json"]), &pm))
	require.Equal(t, pluginManifest{"omega", "0.0.0", pluginDescription}, pm)
	for name, f := range skill {
		g := plugin["omega/skills/"+name]
		require.NotNil(t, g, name)
		require.Equal(t, f.Mode(), g.Mode(), name)
		require.Equal(t, readZipFile(t, f), readZipFile(t, g), name)
	}
}

// Only the Linux x86_64 wheel's programs run in the sandboxes.
func TestBuildRefusesOtherWheels(t *testing.T) {
	_, _, err := build(fakeWheel(t, "macosx_11_0_arm64"), "../../skill/gsl", nil, t.TempDir())
	require.Error(t, err)
	require.Contains(t, err.Error(), wheelTag)
}

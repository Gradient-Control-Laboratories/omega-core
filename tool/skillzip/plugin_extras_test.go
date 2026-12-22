package main

import (
	"archive/zip"
	"bytes"
	"encoding/json"
	"image"
	"image/png"
	"math/rand"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

const (
	repoReadme  = "../../skill/plugin/README.md"
	repoLicense = "../../LICENSE"
	repoIcon    = "../../skill/plugin/icon.png"
)

// The README, licence and icon in the repository are ones the plugin directory takes.
func TestTheRepositoryPluginReadmeLicenseAndIcon(t *testing.T) {
	extras, err := readExtras(repoReadme, repoLicense, repoIcon)
	require.NoError(t, err)
	require.True(t, strings.HasPrefix(string(extras.license), pluginLicense+" License"), "the LICENSE is the "+pluginLicense+" licence")
}

// writePNG writes a w by h PNG to a new file: noisy when noise, which no encoder shrinks, else one flat colour.
func writePNG(t *testing.T, dir, name string, w, h int, noise bool) string {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, w, h))
	if noise {
		rand.New(rand.NewSource(1)).Read(img.Pix)
	}
	var buf bytes.Buffer
	require.NoError(t, png.Encode(&buf, img))
	p := filepath.Join(dir, name)
	require.NoError(t, os.WriteFile(p, buf.Bytes(), 0o644))
	return p
}

func TestReadExtrasRefusals(t *testing.T) {
	dir := t.TempDir()
	write := func(name, text string) string {
		p := filepath.Join(dir, name)
		require.NoError(t, os.WriteFile(p, []byte(text), 0o644))
		return p
	}
	long := write("long.md", strings.Repeat("word ", minReadmeWords))
	icon := writePNG(t, dir, "ok.png", minIconPixels, minIconPixels, false)
	for name, paths := range map[string][3]string{
		"short README":          {write("short.md", "four words are not enough"), repoLicense, icon},
		"README one word short": {write("one-short.md", strings.Repeat("w ", minReadmeWords-1)), repoLicense, icon},
		"empty licence":         {long, write("empty", "  \n"), icon},
		"no README":             {filepath.Join(dir, "absent.md"), repoLicense, icon},
		"no licence":            {long, filepath.Join(dir, "absent"), icon},
		"no icon":               {long, repoLicense, filepath.Join(dir, "absent.png")},
		"icon not a PNG":        {long, repoLicense, write("icon.png", "not a png")},
		"icon not square":       {long, repoLicense, writePNG(t, dir, "wide.png", 1024, 600, false)},
		"icon too small":        {long, repoLicense, writePNG(t, dir, "small.png", minIconPixels/2, minIconPixels/2, false)},
		"icon too large":        {long, repoLicense, writePNG(t, dir, "huge.png", maxIconPixels+1, maxIconPixels+1, false)},
		"icon over 2 MB":        {long, repoLicense, writePNG(t, dir, "noisy.png", 1024, 1024, true)},
	} {
		t.Run(name, func(t *testing.T) {
			_, err := readExtras(paths[0], paths[1], paths[2])
			require.Error(t, err)
		})
	}
	_, err := readExtras(write("exact.md", strings.Repeat("w ", minReadmeWords)), repoLicense, icon)
	require.NoError(t, err)
}

// fakeWheelWithNotices is fakeWheel's wheel, also holding the licence texts the real one carries.
func fakeWheelWithNotices(t *testing.T) string {
	t.Helper()
	p := filepath.Join(t.TempDir(), "omega_core-0.0.0-py3-none-"+wheelTag+".whl")
	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	files := map[string]string{
		"omega_core/_bin/gsl":           "gsl program",
		"omega_core/_bin/compile":       "compile program",
		"omega_core/_bin/manifest.json": `{"version": "0.0.0", "tag": "` + wheelTag + `"}`,
	}
	for _, name := range noticeFiles {
		files[wheelLicenses+name] = "the text of " + name
	}
	for name, data := range files {
		w, err := zw.Create(name)
		require.NoError(t, err)
		_, err = w.Write([]byte(data))
		require.NoError(t, err)
	}
	require.NoError(t, zw.Close())
	require.NoError(t, os.WriteFile(p, buf.Bytes(), 0o644))
	return p
}

// With extras the plugin gains its README, LICENSE and icon and its listing in plugin.json, and both zips gain the
// wheel's licence texts beside the programs; the rest of the plugin is what the plain plugin holds.
func TestBuildWithExtras(t *testing.T) {
	dir := t.TempDir()
	extras, err := readExtras(repoReadme, repoLicense, repoIcon)
	require.NoError(t, err)
	skillZip, pluginZip, err := buildWith(fakeWheelWithNotices(t), "../../skill/gsl", []string{"../../examples/mechanical/gears.gsl"}, dir, extras)
	require.NoError(t, err)

	skill, plugin := zipFiles(t, skillZip), zipFiles(t, pluginZip)
	require.Equal(t, len(skill)+4, len(plugin))
	require.Equal(t, string(extras.readme), string(readZipFile(t, plugin["omega/README.md"])))
	require.Equal(t, string(extras.license), string(readZipFile(t, plugin["omega/LICENSE"])))
	require.Equal(t, string(extras.icon), string(readZipFile(t, plugin["omega/.claude-plugin/icon.png"])))
	require.Equal(t, os.FileMode(0o644), plugin["omega/README.md"].Mode().Perm())
	for name, f := range skill {
		g := plugin["omega/skills/"+name]
		require.NotNil(t, g, name)
		require.Equal(t, readZipFile(t, f), readZipFile(t, g), name)
	}
	for _, name := range noticeFiles {
		require.Equal(t, "the text of "+name, string(readZipFile(t, skill["gsl/licenses/"+name])), name)
		require.NotNil(t, plugin["omega/skills/gsl/licenses/"+name], name)
	}

	var listing pluginListing
	require.NoError(t, json.Unmarshal(readZipFile(t, plugin["omega/.claude-plugin/plugin.json"]), &listing))
	require.Equal(t, pluginManifest{"omega", "0.0.0", pluginDescription}, listing.pluginManifest)
	require.NotNil(t, listing.Author)
	require.Equal(t, pluginAuthorName, listing.Author.Name)
	require.Equal(t, pluginHomepage, listing.Homepage)
	require.Equal(t, pluginHomepage, listing.Repository)
	require.Equal(t, pluginLicense, listing.License)
	require.NotEmpty(t, listing.Keywords)
}

// A wheel without the licence texts cannot make the plugin: the programs may not go out without their notices.
func TestBuildWithExtrasRefusesAWheelWithoutNotices(t *testing.T) {
	extras, err := readExtras(repoReadme, repoLicense, repoIcon)
	require.NoError(t, err)
	_, _, err = buildWith(fakeWheel(t, wheelTag), "../../skill/gsl", nil, t.TempDir(), extras)
	require.Error(t, err)
	require.Contains(t, err.Error(), wheelLicenses)
}

// Without extras, plugin.json is the manifest's three fields and no others: the listing's omitted fields stay out.
func TestBuildWithoutExtrasKeepsTheManifestsThreeFields(t *testing.T) {
	_, pluginZip, err := buildWith(fakeWheel(t, wheelTag), "../../skill/gsl", []string{"../../examples/mechanical/gears.gsl"}, t.TempDir(), nil)
	require.NoError(t, err)
	var fields map[string]any
	require.NoError(t, json.Unmarshal(readZipFile(t, zipFiles(t, pluginZip)["omega/.claude-plugin/plugin.json"]), &fields))
	require.Len(t, fields, 3)
}

// The marketplace at the repository's root installs the plugin skillzip builds, from the release's one asset whose
// name has no version, so no release has to edit it.
func TestTheMarketplaceInstallsThePlugin(t *testing.T) {
	text, err := os.ReadFile("../../.claude-plugin/marketplace.json")
	require.NoError(t, err)
	var m struct {
		Name    string `json:"name"`
		Owner   struct{ Name string }
		Plugins []struct {
			Name        string `json:"name"`
			Description string `json:"description"`
			Version     string `json:"version"`
			License     string `json:"license"`
			Homepage    string `json:"homepage"`
			Source      struct {
				Source string `json:"source"`
				URL    string `json:"url"`
				SHA256 string `json:"sha256"`
			} `json:"source"`
		} `json:"plugins"`
	}
	require.NoError(t, json.Unmarshal(text, &m))
	require.NotEmpty(t, m.Name)
	require.NotEmpty(t, m.Owner.Name)
	require.Len(t, m.Plugins, 1)

	p := m.Plugins[0]
	require.Equal(t, pluginName, p.Name)
	require.Equal(t, pluginDescription, p.Description)
	require.Equal(t, pluginLicense, p.License)
	require.Equal(t, pluginHomepage, p.Homepage)
	require.Equal(t, "archive", p.Source.Source)
	require.Equal(t, pluginHomepage+"/releases/latest/download/"+pluginName+"-plugin.zip", p.Source.URL)
	require.Empty(t, p.Version, "the version is the zip's plugin.json's, so no release edits the marketplace")
	require.Empty(t, p.Source.SHA256, "a checksum would have to change with every release")
}

package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

const (
	repoReadme  = "../../skill/plugin/README.md"
	repoLicense = "../../LICENSE"
)

// The README and licence in the repository are ones the plugin directory takes.
func TestTheRepositoryPluginReadmeAndLicense(t *testing.T) {
	extras, err := readExtras(repoReadme, repoLicense)
	require.NoError(t, err)
	require.True(t, strings.HasPrefix(string(extras.license), pluginLicense+" License"), "the LICENSE is the "+pluginLicense+" licence")
}

func TestReadExtrasRefusals(t *testing.T) {
	dir := t.TempDir()
	write := func(name, text string) string {
		p := filepath.Join(dir, name)
		require.NoError(t, os.WriteFile(p, []byte(text), 0o644))
		return p
	}
	long := strings.Repeat("word ", minReadmeWords)
	for name, paths := range map[string][2]string{
		"short README":          {write("short.md", "four words are not enough"), repoLicense},
		"empty licence":         {write("long.md", long), write("empty", "  \n")},
		"no README":             {filepath.Join(dir, "absent.md"), repoLicense},
		"no licence":            {write("long2.md", long), filepath.Join(dir, "absent")},
		"README one word short": {write("one-short.md", strings.Repeat("w ", minReadmeWords-1)), repoLicense},
	} {
		t.Run(name, func(t *testing.T) {
			_, err := readExtras(paths[0], paths[1])
			require.Error(t, err)
		})
	}
	_, err := readExtras(write("exact.md", strings.Repeat("w ", minReadmeWords)), repoLicense)
	require.NoError(t, err)
}

// With extras the plugin gains its README and LICENSE at its root and its listing in plugin.json; the rest of it is
// what the plain plugin holds.
func TestBuildWithExtras(t *testing.T) {
	dir := t.TempDir()
	extras, err := readExtras(repoReadme, repoLicense)
	require.NoError(t, err)
	skillZip, pluginZip, err := buildWith(fakeWheel(t, wheelTag), "../../skill/gsl", []string{"../../examples/mechanical/gears.gsl"}, dir, extras)
	require.NoError(t, err)

	skill, plugin := zipFiles(t, skillZip), zipFiles(t, pluginZip)
	require.Equal(t, len(skill)+3, len(plugin))
	require.Equal(t, string(extras.readme), string(readZipFile(t, plugin["omega/README.md"])))
	require.Equal(t, string(extras.license), string(readZipFile(t, plugin["omega/LICENSE"])))
	require.Equal(t, os.FileMode(0o644), plugin["omega/README.md"].Mode().Perm())
	for name, f := range skill {
		g := plugin["omega/skills/"+name]
		require.NotNil(t, g, name)
		require.Equal(t, readZipFile(t, f), readZipFile(t, g), name)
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

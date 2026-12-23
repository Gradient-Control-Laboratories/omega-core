// skillzip builds the gsl Agent Skill from the skill's folder (skill/gsl) and a manylinux x86_64 omega-core wheel,
// whose gsl and compile it carries gzipped. It writes two zips of the same skill: gsl-skill-VERSION.zip, the bare
// skill the Claude API takes, and omega-plugin-VERSION.zip, the omega plugin holding it, which claude.ai and Claude
// Code take and name the skill omega:gsl in. The code execution sandboxes those surfaces run are Linux x86_64; on
// any other machine the skill's scripts/gsl runs the gsl on PATH.
//
// usage: skillzip -wheel WHEEL [-skill skill/gsl] [-example examples/mechanical/gears.gsl] [-dir dist] [-smoke]
//
//	[-plugin-readme skill/plugin/README.md] [-license LICENSE] [-plugin-icon skill/plugin/icon.png]
//
// The plugin is one Claude's plugin directory takes: its README.md (-plugin-readme), LICENSE (-license) and icon
// (-plugin-icon, in .claude-plugin/) at its root, and its author, homepage, repository, license and keywords in
// plugin.json. Both zips also carry the wheel's licence texts, in licenses/ beside the programs they cover. The
// marketplace at the repository's root (.claude-plugin/marketplace.json) installs the plugin from the release's
// omega-plugin.zip, its zip under a name that has no version.
//
// It refuses a skill the surfaces would refuse: a name or description out of bounds, or more than 30 MB
// unpacked; and a plugin the directory would refuse: a README under 40 words, or an icon that is not a square PNG
// of 512 to 2048 pixels under 2 MB. -smoke then unpacks the bare skill's
// zip and runs it as a sandbox would, with no gsl on PATH: gsl's version, every gsl block in SKILL.md and every
// example checked, a still rendered, and a viewer page written. -smoke runs only on Linux x86_64.
package main

import (
	"archive/zip"
	"bytes"
	"compress/gzip"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"image/png"
	"io"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"time"
)

// The bounds the surfaces set: claude.ai takes descriptions of at most 200 characters, the API 1024; the API takes
// a skill of under 30 MB unpacked.
const (
	maxName        = 64
	maxDescription = 200
	maxUnpacked    = 30_000_000
	wheelTag       = "manylinux_2_28_x86_64"
)

// The programs the wheel carries, by their path in it.
const wheelBin = "omega_core/_bin/"

var wheelPrograms = []string{"gsl", "compile"}

// The plugin that holds the skill on claude.ai and in Claude Code, where the skill is plugin:skill (omega:gsl).
const (
	pluginName        = "omega"
	pluginDescription = "omega-core's GSL: model parts as implicit distance fields, then check, render, view live and mesh them."
)

// pluginManifest is the plugin's .claude-plugin/plugin.json.
type pluginManifest struct {
	Name        string `json:"name"`
	Version     string `json:"version"`
	Description string `json:"description"`
}

// What the plugin directory lists the plugin by, beside what the surfaces need of it.
const (
	pluginHomepage   = "https://github.com/Gradient-Control-Laboratories/omega-core"
	pluginLicense    = "MIT"
	pluginAuthorName = "Gradient Control Laboratories"
	pluginAuthorURL  = "https://github.com/Gradient-Control-Laboratories"

	// The directory's bounds on a plugin's README, and on its icon: a square PNG of 512 to 2048 pixels under 2 MB.
	minReadmeWords = 40
	minIconPixels  = 512
	maxIconPixels  = 2048
	maxIconBytes   = 2_000_000

	// wheelLicenses is where the wheel keeps the texts of what its programs link.
	wheelLicenses = "omega_core/licenses/"
)

// noticeFiles are the wheel's licence texts that go beside the programs it hands on, in licenses/: the terms of
// everything linked into gsl and compile, the notices of the third-party code and of the standard library's
// sources, and the MPL-2.0 that part of it is under.
var noticeFiles = []string{"THIRD_PARTY_LICENSES.txt", "THIRD_PARTY_NOTICES.md", "MPL-2.0.txt", "STDLIB_NOTICES.md"}

var pluginKeywords = []string{"gsl", "cad", "implicit", "sdf", "3d-modeling"}

type pluginAuthor struct {
	Name string `json:"name"`
	URL  string `json:"url,omitempty"`
}

// pluginListing is a plugin.json that also carries the plugin's listing. It embeds pluginManifest, so a listing
// with no details marshals to the manifest's three fields and no others.
type pluginListing struct {
	pluginManifest
	Author     *pluginAuthor `json:"author,omitempty"`
	Homepage   string        `json:"homepage,omitempty"`
	Repository string        `json:"repository,omitempty"`
	License    string        `json:"license,omitempty"`
	Keywords   []string      `json:"keywords,omitempty"`
}

// pluginExtras are the files that make the plugin one the directory takes: the README, the licence and the icon,
// which go to the plugin's root (the icon in .claude-plugin); having them also puts the listing's details in
// plugin.json, and the wheel's licence texts in licenses/ beside the programs, in the skill's zip as well.
type pluginExtras struct {
	readme  []byte
	license []byte
	icon    []byte
}

// readExtras reads the plugin's README, licence and icon, and holds the README and the icon to the directory's bounds.
func readExtras(readmePath, licensePath, iconPath string) (*pluginExtras, error) {
	readme, err := os.ReadFile(readmePath)
	if err != nil {
		return nil, err
	}
	if n := len(strings.Fields(string(readme))); n < minReadmeWords {
		return nil, fmt.Errorf("%s has %d words; the plugin directory takes a README of at least %d", readmePath, n, minReadmeWords)
	}
	license, err := os.ReadFile(licensePath)
	if err != nil {
		return nil, err
	}
	if len(bytes.TrimSpace(license)) == 0 {
		return nil, fmt.Errorf("%s is empty", licensePath)
	}
	icon, err := os.ReadFile(iconPath)
	if err != nil {
		return nil, err
	}
	cfg, err := png.DecodeConfig(bytes.NewReader(icon))
	switch {
	case err != nil:
		return nil, fmt.Errorf("%s is not a PNG: %w", iconPath, err)
	case cfg.Width != cfg.Height || cfg.Width < minIconPixels || cfg.Width > maxIconPixels:
		return nil, fmt.Errorf("%s is %dx%d; the plugin directory takes a square icon of %d to %d pixels", iconPath, cfg.Width, cfg.Height, minIconPixels, maxIconPixels)
	case len(icon) >= maxIconBytes:
		return nil, fmt.Errorf("%s is %d bytes; the plugin directory takes an icon under %d", iconPath, len(icon), maxIconBytes)
	}
	return &pluginExtras{readme: readme, license: license, icon: icon}, nil
}

// readNotices reads the wheel's licence texts, which every program it hands on needs beside it.
func readNotices(wheelPath string) ([]entry, error) {
	zr, err := zip.OpenReader(wheelPath)
	if err != nil {
		return nil, err
	}
	defer zr.Close()
	var notices []entry
	for _, name := range noticeFiles {
		f, err := zr.Open(wheelLicenses + name)
		if err != nil {
			return nil, fmt.Errorf("%s has no %s%s", wheelPath, wheelLicenses, name)
		}
		data, err := io.ReadAll(f)
		f.Close()
		if err != nil {
			return nil, err
		}
		notices = append(notices, entry{"licenses/" + name, data, 0o644})
	}
	return notices, nil
}

// zipTime is every entry's time, so one wheel and one folder make the same zip.
var zipTime = time.Date(2020, 2, 2, 0, 0, 0, 0, time.UTC)

type stringList []string

func (l *stringList) String() string     { return strings.Join(*l, ",") }
func (l *stringList) Set(v string) error { *l = append(*l, v); return nil }

func main() {
	wheel := flag.String("wheel", "", "the manylinux x86_64 omega-core wheel")
	skill := flag.String("skill", "skill/gsl", "the skill's folder")
	dir := flag.String("dir", "dist", "the folder to write gsl-skill-VERSION.zip and omega-plugin-VERSION.zip in")
	smoke := flag.Bool("smoke", false, "unpack the skill's zip and run it, as a sandbox would")
	readme := flag.String("plugin-readme", "skill/plugin/README.md", "the plugin's README.md")
	license := flag.String("license", "LICENSE", "the licence the plugin carries")
	icon := flag.String("plugin-icon", "skill/plugin/icon.png", "the plugin's icon, a square PNG of 512 to 2048 pixels")
	var examples stringList
	flag.Var(&examples, "example", "a .gsl file to ship in examples/ (repeatable; default examples/mechanical/gears.gsl)")
	flag.Parse()
	if *wheel == "" || flag.NArg() > 0 {
		flag.Usage()
		os.Exit(2)
	}
	if len(examples) == 0 {
		examples = stringList{"examples/mechanical/gears.gsl"}
	}
	extras, err := readExtras(*readme, *license, *icon)
	var skillZip string
	if err == nil {
		skillZip, _, err = buildWith(*wheel, *skill, examples, *dir, extras)
	}
	if err == nil && *smoke {
		err = smokeTest(skillZip)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "skillzip:", err)
		os.Exit(1)
	}
}

// frontmatter is what SKILL.md says of itself.
type frontmatter struct {
	Name        string
	Description string
}

var (
	skillName = regexp.MustCompile(`^[a-z0-9-]+$`)
	field     = regexp.MustCompile(`^([a-z]+):\s*(.*)$`)
)

// readFrontmatter reads SKILL.md's frontmatter and holds it to the surfaces' bounds.
func readFrontmatter(text string) (frontmatter, error) {
	var fm frontmatter
	lines := strings.Split(text, "\n")
	if len(lines) == 0 || strings.TrimSpace(lines[0]) != "---" {
		return fm, errors.New("SKILL.md does not open with --- frontmatter")
	}
	closed := false
	for _, line := range lines[1:] {
		if strings.TrimSpace(line) == "---" {
			closed = true
			break
		}
		m := field.FindStringSubmatch(line)
		if m == nil {
			return fm, fmt.Errorf("SKILL.md frontmatter line %q is not a one-line key: value", line)
		}
		switch m[1] {
		case "name":
			fm.Name = strings.TrimSpace(m[2])
		case "description":
			fm.Description = strings.TrimSpace(m[2])
		}
	}
	switch {
	case !closed:
		return fm, errors.New("SKILL.md frontmatter has no closing ---")
	case fm.Name == "" || len(fm.Name) > maxName || !skillName.MatchString(fm.Name):
		return fm, fmt.Errorf("skill name %q must be 1 to %d lowercase letters, digits and hyphens", fm.Name, maxName)
	case strings.Contains(fm.Name, "anthropic") || strings.Contains(fm.Name, "claude"):
		return fm, fmt.Errorf("skill name %q may not contain anthropic or claude", fm.Name)
	case fm.Description == "":
		return fm, errors.New("SKILL.md has no description")
	case len([]rune(fm.Description)) > maxDescription:
		return fm, fmt.Errorf("the description is %d characters; claude.ai takes at most %d", len([]rune(fm.Description)), maxDescription)
	case strings.ContainsAny(fm.Description, "<>"):
		return fm, errors.New("the description may not hold < or >")
	}
	return fm, nil
}

// manifest is the wheel's _bin/manifest.json.
type manifest struct {
	Version string `json:"version"`
	Tag     string `json:"tag"`
}

// entry is one file of the zip, by its path under the skill's folder.
type entry struct {
	name string
	data []byte
	mode fs.FileMode
}

// build writes the skill's two zips in dir and returns their paths: the bare skill's and the plugin's, which holds
// only the manifest and the skill.
func build(wheelPath, skillDir string, examples []string, dir string) (skillZip, pluginZip string, err error) {
	return buildWith(wheelPath, skillDir, examples, dir, nil)
}

// buildWith is build, with the plugin carrying extras (when not nil): its README and licence at its root, and its
// listing in plugin.json.
func buildWith(wheelPath, skillDir string, examples []string, dir string, extras *pluginExtras) (skillZip, pluginZip string, err error) {
	skillText, err := os.ReadFile(filepath.Join(skillDir, "SKILL.md"))
	if err != nil {
		return "", "", err
	}
	fm, err := readFrontmatter(string(skillText))
	if err != nil {
		return "", "", err
	}
	bin, m, err := readWheel(wheelPath)
	if err != nil {
		return "", "", err
	}

	var entries []entry
	err = filepath.WalkDir(skillDir, func(p string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() {
			return err
		}
		rel, err := filepath.Rel(skillDir, p)
		if err != nil {
			return err
		}
		rel = filepath.ToSlash(rel)
		if strings.HasPrefix(rel, "bin/") || strings.HasPrefix(rel, "examples/") {
			return fmt.Errorf("%s: bin/ and examples/ are skillzip's to write", p)
		}
		if strings.HasPrefix(path.Base(rel), ".") {
			return nil
		}
		data, err := os.ReadFile(p)
		if err != nil {
			return err
		}
		mode := fs.FileMode(0o644)
		if strings.HasPrefix(rel, "scripts/") {
			mode = 0o755
		}
		entries = append(entries, entry{rel, data, mode})
		return nil
	})
	if err != nil {
		return "", "", err
	}
	for _, name := range wheelPrograms {
		entries = append(entries, entry{"bin/" + name + ".gz", bin[name], 0o644})
	}
	entries = append(entries, entry{"bin/manifest.json", bin["manifest.json"], 0o644})
	for _, ex := range examples {
		data, err := os.ReadFile(ex)
		if err != nil {
			return "", "", err
		}
		entries = append(entries, entry{"examples/" + filepath.Base(ex), data, 0o644})
	}
	if extras != nil {
		notices, err := readNotices(wheelPath)
		if err != nil {
			return "", "", err
		}
		entries = append(entries, notices...)
	}

	unpacked := 0
	for _, e := range entries {
		unpacked += len(e.data)
	}
	if unpacked >= maxUnpacked {
		return "", "", fmt.Errorf("the skill is %d bytes unpacked; the API takes under %d", unpacked, maxUnpacked)
	}

	if err := os.MkdirAll(dir, 0o755); err != nil {
		return "", "", err
	}
	// The folder at the zip's root is the skill's name, as claude.ai asks.
	skillZip = filepath.Join(dir, "gsl-skill-"+m.Version+".zip")
	if err := writeZip(skillZip, fm.Name+"/", entries); err != nil {
		return "", "", err
	}
	fmt.Printf("wrote %s: gsl %s, %d files, %.1f MB unpacked\n", skillZip, m.Version, len(entries), float64(unpacked)/1e6)

	// The plugin holds the same files under skills/NAME, beside its manifest.
	listing := pluginListing{pluginManifest: pluginManifest{pluginName, m.Version, pluginDescription}}
	if extras != nil {
		listing.Author = &pluginAuthor{pluginAuthorName, pluginAuthorURL}
		listing.Homepage, listing.Repository = pluginHomepage, pluginHomepage
		listing.License, listing.Keywords = pluginLicense, pluginKeywords
	}
	manifestJSON, err := json.MarshalIndent(listing, "", "  ")
	if err != nil {
		return "", "", err
	}
	plugin := []entry{{".claude-plugin/plugin.json", append(manifestJSON, '\n'), 0o644}}
	if extras != nil {
		plugin = append(plugin, entry{"README.md", extras.readme, 0o644}, entry{"LICENSE", extras.license, 0o644},
			entry{".claude-plugin/icon.png", extras.icon, 0o644})
	}
	for _, e := range entries {
		plugin = append(plugin, entry{"skills/" + fm.Name + "/" + e.name, e.data, e.mode})
	}
	pluginZip = filepath.Join(dir, pluginName+"-plugin-"+m.Version+".zip")
	if err := writeZip(pluginZip, pluginName+"/", plugin); err != nil {
		return "", "", err
	}
	fmt.Printf("wrote %s: the plugin %s, its skill %s:%s\n", pluginZip, pluginName, pluginName, fm.Name)
	return skillZip, pluginZip, nil
}

// writeZip writes the entries to a zip at p, each under root.
func writeZip(p, root string, entries []entry) error {
	var buf bytes.Buffer
	zw := zip.NewWriter(&buf)
	for _, e := range entries {
		h := &zip.FileHeader{Name: root + e.name, Method: zip.Deflate, Modified: zipTime}
		h.SetMode(e.mode)
		w, err := zw.CreateHeader(h)
		if err != nil {
			return err
		}
		if _, err := w.Write(e.data); err != nil {
			return err
		}
	}
	if err := zw.Close(); err != nil {
		return err
	}
	return os.WriteFile(p, buf.Bytes(), 0o644)
}

// readWheel returns the wheel's programs gzipped, by name, and its manifest, which must be the Linux x86_64 build's.
func readWheel(wheelPath string) (map[string][]byte, manifest, error) {
	var m manifest
	zr, err := zip.OpenReader(wheelPath)
	if err != nil {
		return nil, m, err
	}
	defer zr.Close()
	read := func(name string) ([]byte, error) {
		f, err := zr.Open(wheelBin + name)
		if err != nil {
			return nil, fmt.Errorf("%s has no %s%s", wheelPath, wheelBin, name)
		}
		defer f.Close()
		return io.ReadAll(f)
	}
	out := map[string][]byte{}
	raw, err := read("manifest.json")
	if err != nil {
		return nil, m, err
	}
	if err := json.Unmarshal(raw, &m); err != nil {
		return nil, m, fmt.Errorf("%s: manifest.json: %w", wheelPath, err)
	}
	if m.Tag != wheelTag || m.Version == "" {
		return nil, m, fmt.Errorf("%s is a %q wheel of version %q; the skill carries the %s build", wheelPath, m.Tag, m.Version, wheelTag)
	}
	out["manifest.json"] = raw
	for _, name := range wheelPrograms {
		data, err := read(name)
		if err != nil {
			return nil, m, err
		}
		var gz bytes.Buffer
		w, err := gzip.NewWriterLevel(&gz, gzip.BestCompression)
		if err != nil {
			return nil, m, err
		}
		w.Name = name
		w.ModTime = zipTime
		if _, err := w.Write(data); err != nil {
			return nil, m, err
		}
		if err := w.Close(); err != nil {
			return nil, m, err
		}
		out[name] = gz.Bytes()
	}
	return out, m, nil
}

// gslBlocks are SKILL.md's ```gsl blocks.
var gslBlocks = regexp.MustCompile("(?s)```gsl\n(.*?)```")

// smokeTest unpacks the zip and runs the skill as a sandbox would: no gsl on PATH, so scripts/gsl unpacks its own.
func smokeTest(zipPath string) error {
	if runtime.GOOS != "linux" || runtime.GOARCH != "amd64" {
		return fmt.Errorf("-smoke runs the skill's Linux x86_64 programs, so it runs only there, not on %s/%s", runtime.GOOS, runtime.GOARCH)
	}
	dir, err := os.MkdirTemp("", "skillzip-smoke-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	root, err := unzip(zipPath, dir)
	if err != nil {
		return err
	}
	work := filepath.Join(dir, "work")
	if err := os.MkdirAll(work, 0o755); err != nil {
		return err
	}
	env := []string{"PATH=/usr/bin:/bin", "HOME=" + work, "TMPDIR=" + work}
	run := func(args ...string) (string, error) {
		return runIn(root, env, args...)
	}

	var m manifest
	raw, err := os.ReadFile(filepath.Join(root, "bin", "manifest.json"))
	if err != nil {
		return err
	}
	if err := json.Unmarshal(raw, &m); err != nil {
		return err
	}
	if got, err := run("scripts/gsl", "version"); err != nil || strings.TrimSpace(got) != "gsl "+m.Version {
		return fmt.Errorf("scripts/gsl version said %q (%v), not gsl %s", strings.TrimSpace(got), err, m.Version)
	}

	skillText, err := os.ReadFile(filepath.Join(root, "SKILL.md"))
	if err != nil {
		return err
	}
	var checks []string
	for i, b := range gslBlocks.FindAllStringSubmatch(string(skillText), -1) {
		p := filepath.Join(work, fmt.Sprintf("skill-block-%d.gsl", i+1))
		if err := os.WriteFile(p, []byte(b[1]), 0o644); err != nil {
			return err
		}
		checks = append(checks, p)
	}
	if len(checks) == 0 {
		return errors.New("SKILL.md has no ```gsl block to check")
	}
	examples, err := filepath.Glob(filepath.Join(root, "examples", "*.gsl"))
	if err != nil {
		return err
	}
	if len(examples) == 0 {
		return errors.New("the skill has no examples")
	}
	checks = append(checks, examples...)
	for _, p := range checks {
		if _, err := run("scripts/gsl", "compile", "-t", "ast", "--no-meta", "-o", "/dev/null", p); err != nil {
			return fmt.Errorf("check %s: %w", filepath.Base(p), err)
		}
	}

	png := filepath.Join(work, "still.png")
	if _, err := run("scripts/gsl", "render", "--views", "iso", "--size", "160x120", "-o", png, examples[0]); err != nil {
		return fmt.Errorf("render: %w", err)
	}
	if data, err := os.ReadFile(png); err != nil || !bytes.HasPrefix(data, []byte("\x89PNG")) {
		return fmt.Errorf("render wrote no PNG at %s (%v)", png, err)
	}

	page := filepath.Join(work, "view.html")
	if _, err := run("scripts/viewer", examples[0], page); err != nil {
		return fmt.Errorf("viewer: %w", err)
	}
	html, err := os.ReadFile(page)
	if err != nil {
		return err
	}
	for _, want := range []string{"fn gsl_march(", `"ok":true`} {
		if !bytes.Contains(html, []byte(want)) {
			return fmt.Errorf("the viewer page has no %s", want)
		}
	}
	for _, gone := range []string{"GSL_SHADER_JSON", "GSL_TITLE"} {
		if bytes.Contains(html, []byte(gone)) {
			return fmt.Errorf("the viewer page still holds its placeholder %s", gone)
		}
	}
	fmt.Printf("smoke: gsl %s ran; %d checked, a still rendered, a viewer page written\n", m.Version, len(checks))
	return nil
}

// unzip writes the zip under dir and returns the skill's folder in it.
func unzip(zipPath, dir string) (string, error) {
	zr, err := zip.OpenReader(zipPath)
	if err != nil {
		return "", err
	}
	defer zr.Close()
	root := ""
	for _, f := range zr.File {
		top, _, _ := strings.Cut(f.Name, "/")
		root = filepath.Join(dir, top)
		p := filepath.Join(dir, filepath.FromSlash(f.Name))
		if !strings.HasPrefix(p, dir+string(filepath.Separator)) {
			return "", fmt.Errorf("%s: entry %q leaves the folder", zipPath, f.Name)
		}
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			return "", err
		}
		r, err := f.Open()
		if err != nil {
			return "", err
		}
		data, err := io.ReadAll(r)
		r.Close()
		if err != nil {
			return "", err
		}
		if err := os.WriteFile(p, data, f.Mode().Perm()); err != nil {
			return "", err
		}
	}
	return root, nil
}

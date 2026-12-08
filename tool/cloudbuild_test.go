package tool_test

import (
	"bufio"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"gopkg.in/yaml.v3"
)

type cloudBuildConfig struct {
	Timeout       string            `yaml:"timeout"`
	Substitutions map[string]string `yaml:"substitutions"`
	Options       struct {
		Logging     string `yaml:"logging"`
		MachineType string `yaml:"machineType"`
	} `yaml:"options"`
	Steps []cloudBuildStep `yaml:"steps"`
}

type cloudBuildVolume struct {
	Name string `yaml:"name"`
	Path string `yaml:"path"`
}

type cloudBuildStep struct {
	ID         string             `yaml:"id"`
	Name       string             `yaml:"name"`
	Entrypoint string             `yaml:"entrypoint"`
	Env        []string           `yaml:"env"`
	Args       []string           `yaml:"args"`
	WaitFor    []string           `yaml:"waitFor"`
	Volumes    []cloudBuildVolume `yaml:"volumes"`
}

func readGoModVersion(t *testing.T, path string) string {
	t.Helper()
	f, err := os.Open(path)
	if err != nil {
		t.Fatalf("open %s: %v", path, err)
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if after, ok := strings.CutPrefix(line, "go "); ok {
			return strings.TrimSpace(after)
		}
	}
	if err := scanner.Err(); err != nil {
		t.Fatalf("scan %s: %v", path, err)
	}
	t.Fatalf("no 'go <version>' directive found in %s", path)
	return ""
}

func readWasmBindgenVersion(t *testing.T, path string) string {
	t.Helper()
	f, err := os.Open(path)
	if err != nil {
		t.Fatalf("open %s: %v", path, err)
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	sawPkg := false
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == `name = "wasm-bindgen"` {
			sawPkg = true
			continue
		}
		if sawPkg {
			if after, ok := strings.CutPrefix(line, `version = "`); ok {
				return strings.TrimSuffix(after, `"`)
			}
			sawPkg = false
		}
	}
	if err := scanner.Err(); err != nil {
		t.Fatalf("scan %s: %v", path, err)
	}
	t.Fatalf("no wasm-bindgen version found in %s", path)
	return ""
}

func dockerfileShortSHA256(t *testing.T, path string) string {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("read %s: %v", path, err)
	}
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])[:8]
}

func imageRebuildHint(goVersion, wbVersion, shortHash string) string {
	tag := fmt.Sprintf("us-central1-docker.pkg.dev/gcl-test-475901/ci/omega-core-ci:%s-%s", goVersion, shortHash)
	return "\nToolchain / CI image bump checklist (see doc/gcp_ci.md):\n" +
		"  1. Ensure FROM golang:" + goVersion + "-bookworm and ARG WASM_BINDGEN_VERSION=" + wbVersion + " in tool/ci/Dockerfile\n" +
		"  2. Update omega-core-ci image tag in cloudbuild.yaml to " + tag + "\n" +
		"  3. Update go-ci:" + goVersion + " in cloudbuild-docs.yaml if Go changed\n" +
		"  4. Rebuild and push omega-core-ci:\n" +
		"     gcloud builds submit tool/ci \\\n" +
		"       --region=us-central1 \\\n" +
		"       --project=gcl-test-475901 \\\n" +
		"       --tag=\"" + tag + "\""
}

func TestCIDockerfileToolchains(t *testing.T) {
	rootDir := filepath.Clean("..")
	goVersion := readGoModVersion(t, filepath.Join(rootDir, "go.mod"))
	wbVersion := readWasmBindgenVersion(t, filepath.Join(rootDir, "internal", "rust", "wgpu-web", "Cargo.lock"))
	dockerfilePath := filepath.Join(rootDir, "tool", "ci", "Dockerfile")
	shortHash := dockerfileShortSHA256(t, dockerfilePath)

	data, err := os.ReadFile(dockerfilePath)
	if err != nil {
		t.Fatalf("read tool/ci/Dockerfile: %v", err)
	}
	content := string(data)

	wantFrom := "FROM golang:" + goVersion + "-bookworm"
	if !strings.Contains(content, wantFrom) {
		t.Errorf("tool/ci/Dockerfile missing %q (must match go.mod)%s", wantFrom, imageRebuildHint(goVersion, wbVersion, shortHash))
	}

	wantWB := "ARG WASM_BINDGEN_VERSION=" + wbVersion
	if !strings.Contains(content, wantWB) {
		t.Errorf("tool/ci/Dockerfile missing %q (must match internal/rust/wgpu-web/Cargo.lock)%s", wantWB, imageRebuildHint(goVersion, wbVersion, shortHash))
	}

	for _, pkg := range []string{"mesa-vulkan-drivers", "libvulkan1", "nodejs", "zstd", "cmake", "google-cloud-cli"} {
		if !strings.Contains(content, pkg) {
			t.Errorf("tool/ci/Dockerfile missing required package %q", pkg)
		}
	}
}

func TestCloudBuildConfig(t *testing.T) {
	rootDir := filepath.Clean("..")
	goVersion := readGoModVersion(t, filepath.Join(rootDir, "go.mod"))
	wbVersion := readWasmBindgenVersion(t, filepath.Join(rootDir, "internal", "rust", "wgpu-web", "Cargo.lock"))
	shortHash := dockerfileShortSHA256(t, filepath.Join(rootDir, "tool", "ci", "Dockerfile"))
	wantCIImage := fmt.Sprintf("us-central1-docker.pkg.dev/gcl-test-475901/ci/omega-core-ci:%s-%s", goVersion, shortHash)

	data, err := os.ReadFile(filepath.Join(rootDir, "cloudbuild.yaml"))
	if err != nil {
		t.Fatalf("read cloudbuild.yaml: %v", err)
	}

	var cfg cloudBuildConfig
	if err := yaml.Unmarshal(data, &cfg); err != nil {
		t.Fatalf("parse cloudbuild.yaml: %v", err)
	}

	if cfg.Options.Logging != "CLOUD_LOGGING_ONLY" {
		t.Errorf("options.logging = %q, want %q", cfg.Options.Logging, "CLOUD_LOGGING_ONLY")
	}
	if cfg.Options.MachineType != "E2_HIGHCPU_8" {
		t.Errorf("options.machineType = %q, want %q", cfg.Options.MachineType, "E2_HIGHCPU_8")
	}
	if cfg.Timeout != "4500s" {
		t.Errorf("timeout = %q, want %q", cfg.Timeout, "4500s")
	}

	wantSubs := map[string]string{
		"_CACHE_BUCKET":      "gcl-test-475901-omega-core-ci-cache",
		"_ARTIFACTS_BUCKET":  "gcl-test-475901-omega-core-ci-artifacts",
		"_CACHE_WRITE":       "false",
		"_PUBLISH_ARTIFACTS": "false",
		"_PR_NUMBER":         "",
	}
	for k, want := range wantSubs {
		if got := cfg.Substitutions[k]; got != want {
			t.Errorf("substitutions.%s = %q, want %q", k, got, want)
		}
	}

	stepsByID := make(map[string]cloudBuildStep, len(cfg.Steps))
	for _, step := range cfg.Steps {
		if step.Name != wantCIImage {
			t.Errorf("step %q image = %q, want %q%s", step.ID, step.Name, wantCIImage, imageRebuildHint(goVersion, wbVersion, shortHash))
		}
		stepsByID[step.ID] = step
	}

	// Verify cancel-previous runs in parallel with restore-cache and skips on TAG_NAME.
	cancelStep, ok := stepsByID["cancel-previous"]
	if !ok {
		t.Fatalf("missing cancel-previous step")
	}
	if !slices.Equal(cancelStep.WaitFor, []string{"-"}) {
		t.Errorf("cancel-previous waitFor = %v, want ['-']", cancelStep.WaitFor)
	}
	cancelArgs := strings.Join(cancelStep.Args, " ")
	if !strings.Contains(cancelArgs, "TAG_NAME") {
		t.Errorf("cancel-previous must skip cancellation when TAG_NAME is set")
	}
	if !strings.Contains(cancelArgs, "${_PR_NUMBER}") || strings.Contains(cancelArgs, "$PR_NUMBER") {
		t.Errorf("cancel-previous must use ${_PR_NUMBER} (not invalid built-in $PR_NUMBER)")
	}

	// Verify 4-way split zstd caches in restore-cache and save-cache.
	for _, id := range []string{"restore-cache", "save-cache"} {
		step, ok := stepsByID[id]
		if !ok {
			t.Fatalf("missing %s step", id)
		}
		if !slices.Contains(step.Volumes, cloudBuildVolume{Name: "ci-cache", Path: "/ci-cache"}) {
			t.Errorf("step %q must mount ci-cache at /ci-cache", id)
		}
		joined := strings.Join(step.Args, " ")
		for _, token := range []string{"go-mod-", "go-build-latest.tar.zst", "cargo-home-", "rust-target-"} {
			if !strings.Contains(joined, token) {
				t.Errorf("step %q missing 4-way split cache token %q", id, token)
			}
		}
	}

	// Verify all 8 test shards run in bounded waves and pass --skip-stdlib.
	testShards := []struct {
		shard   string
		waitFor []string
		wantEnv string
	}{
		{shard: "eval-0", waitFor: []string{"lint", "build-native"}, wantEnv: "GOMAXPROCS=4"},
		{shard: "eval-1", waitFor: []string{"lint", "build-native"}, wantEnv: "GOMAXPROCS=4"},
		{shard: "eval-2", waitFor: []string{"test-eval-0", "test-eval-1"}, wantEnv: "GOMAXPROCS=4"},
		{shard: "eval-heavy", waitFor: []string{"test-eval-0", "test-eval-1"}, wantEnv: "GOMAXPROCS=4"},
		{shard: "eval-sub", waitFor: []string{"test-eval-2", "test-eval-heavy"}, wantEnv: "GOMAXPROCS=4"},
		{shard: "other", waitFor: []string{"test-eval-2", "test-eval-heavy"}, wantEnv: "GOMAXPROCS=4"},
		{shard: "other-swatch", waitFor: []string{"test-other"}, wantEnv: "GOMAXPROCS=4"},
		{shard: "other-gpu", waitFor: []string{"test-eval-sub", "test-other-swatch"}, wantEnv: "XDG_RUNTIME_DIR=/tmp"},
	}
	for _, tc := range testShards {
		stepID := "test-" + tc.shard
		step, ok := stepsByID[stepID]
		if !ok {
			t.Fatalf("missing test shard step %q", stepID)
		}
		if !slices.Equal(step.WaitFor, tc.waitFor) {
			t.Errorf("step %q waitFor = %v, want %v", stepID, step.WaitFor, tc.waitFor)
		}
		if !slices.Contains(step.Env, tc.wantEnv) {
			t.Errorf("step %q env %v missing %q", stepID, step.Env, tc.wantEnv)
		}
		joined := strings.Join(step.Args, " ")
		wantCmd := "./tool/check.sh --shard " + tc.shard + " --skip-stdlib"
		if !strings.Contains(joined, wantCmd) {
			t.Errorf("step %q args do not invoke %q", stepID, wantCmd)
		}
	}

	// Verify publish-artifacts handles 12-char short SHA and v* TAG_NAME tag/ copy.
	pubStep, ok := stepsByID["publish-artifacts"]
	if !ok {
		t.Fatalf("missing publish-artifacts step")
	}
	pubArgs := strings.Join(pubStep.Args, " ")
	for _, token := range []string{
		"_PUBLISH_ARTIFACTS",
		"omega-core/sha/",
		"omega-core/tag/",
		"TAG_NAME",
		"omega-core-native-",
		"omega-core-wasm-",
		".sha256",
	} {
		if !strings.Contains(pubArgs, token) {
			t.Errorf("publish-artifacts missing %q", token)
		}
	}
}

func TestCloudBuildDocsConfig(t *testing.T) {
	rootDir := filepath.Clean("..")
	goVersion := readGoModVersion(t, filepath.Join(rootDir, "go.mod"))
	wantCIImage := "us-central1-docker.pkg.dev/gcl-test-475901/ci/go-ci:" + goVersion

	data, err := os.ReadFile(filepath.Join(rootDir, "cloudbuild-docs.yaml"))
	if err != nil {
		t.Fatalf("read cloudbuild-docs.yaml: %v", err)
	}

	var cfg cloudBuildConfig
	if err := yaml.Unmarshal(data, &cfg); err != nil {
		t.Fatalf("parse cloudbuild-docs.yaml: %v", err)
	}

	if cfg.Options.Logging != "CLOUD_LOGGING_ONLY" {
		t.Errorf("options.logging = %q, want %q", cfg.Options.Logging, "CLOUD_LOGGING_ONLY")
	}
	if cfg.Timeout != "300s" {
		t.Errorf("timeout = %q, want %q", cfg.Timeout, "300s")
	}
	if len(cfg.Steps) != 1 {
		t.Fatalf("len(steps) = %d, want 1", len(cfg.Steps))
	}
	step := cfg.Steps[0]
	if step.ID != "docs" {
		t.Errorf("steps[0].id = %q, want %q", step.ID, "docs")
	}
	if step.Name != wantCIImage {
		t.Errorf("steps[0].name = %q, want %q", step.Name, wantCIImage)
	}
	if joined := strings.Join(step.Args, " "); !strings.Contains(joined, "./tool/check.sh --shard docs") {
		t.Errorf("steps[0].args %q do not invoke ./tool/check.sh --shard docs", joined)
	}
}

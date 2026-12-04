package source

import (
	"errors"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
)

func TestLocalManagerLoadsLocalSourcesAndAssets(t *testing.T) {
	root := t.TempDir()
	pkgDir := filepath.Join(root, "custom/pkg")
	assetsSubdir := filepath.Join(pkgDir, "assets")
	if err := os.MkdirAll(assetsSubdir, 0o755); err != nil {
		t.Fatalf("mkdir pkg/assets: %v", err)
	}
	if err := os.WriteFile(filepath.Join(pkgDir, "pkg.gsl"), []byte("x = 1;\n"), 0o644); err != nil {
		t.Fatalf("write gsl: %v", err)
	}
	stlPath := filepath.Join(pkgDir, "part.stl")
	if err := os.WriteFile(stlPath, []byte("stl-bytes"), 0o644); err != nil {
		t.Fatalf("write asset: %v", err)
	}
	stepPath := filepath.Join(assetsSubdir, "cad.step")
	if err := os.WriteFile(stepPath, []byte("step-bytes"), 0o644); err != nil {
		t.Fatalf("write subdir asset: %v", err)
	}
	rootVdbPath := filepath.Join(root, "field.vdb")
	if err := os.WriteFile(rootVdbPath, []byte("vdb-bytes"), 0o644); err != nil {
		t.Fatalf("write root asset: %v", err)
	}

	mgr := NewLocalManager(root)
	sources, assets, err := mgr.Sources("custom/pkg")
	if err != nil {
		t.Fatalf("Sources(custom/pkg) error: %v", err)
	}
	if len(sources) != 1 || sources[0] != "x = 1;\n" {
		t.Fatalf("unexpected sources: %v", sources)
	}
	if len(assets) != 1 || assets[0] != "part.stl" {
		t.Fatalf("unexpected assets: %v", assets)
	}

	// Direct byte read.
	data, err := mgr.Asset("custom/pkg", "part.stl")
	if err != nil {
		t.Fatalf("Asset(custom/pkg, part.stl) error: %v", err)
	}
	if string(data) != "stl-bytes" {
		t.Fatalf("unexpected asset data %q", string(data))
	}

	// LocalAssetPath resolves both package root and assets/ subdirectory, plus primary pkg == "".
	gotStlPath, err := source.LocalAssetPath(mgr, "custom/pkg", "part.stl")
	if err != nil || gotStlPath != stlPath {
		t.Fatalf("LocalAssetPath(part.stl) = (%q, %v), want (%q, nil)", gotStlPath, err, stlPath)
	}
	gotStepPath, err := source.LocalAssetPath(mgr, "custom/pkg", "cad.step")
	if err != nil || gotStepPath != stepPath {
		t.Fatalf("LocalAssetPath(cad.step) = (%q, %v), want (%q, nil)", gotStepPath, err, stepPath)
	}
	gotVdbPath, err := source.LocalAssetPath(mgr, "", "field.vdb")
	if err != nil || gotVdbPath != rootVdbPath {
		t.Fatalf("LocalAssetPath(\"\", field.vdb) = (%q, %v), want (%q, nil)", gotVdbPath, err, rootVdbPath)
	}

	// OpenAsset returns a streaming *os.File directly without buffering the whole file.
	rc, err := source.OpenAsset(mgr, "custom/pkg", "cad.step")
	if err != nil || rc == nil {
		t.Fatalf("OpenAsset(cad.step) = (%v, %v), want non-nil reader", rc, err)
	}
	defer rc.Close()
	if _, ok := rc.(*os.File); !ok {
		t.Fatalf("expected *os.File from LocalManager.OpenAsset, got %T", rc)
	}
	streamed, err := io.ReadAll(rc)
	if err != nil || string(streamed) != "step-bytes" {
		t.Fatalf("streamed OpenAsset = (%q, %v), want (\"step-bytes\", nil)", string(streamed), err)
	}
}

func TestLocalManagerDoesNotLoadEmbeddedStdLib(t *testing.T) {
	mgr := NewLocalManager(t.TempDir())
	srcs, assets, err := mgr.Sources("builtin")
	if err != source.ErrPkgNotFound || srcs != nil || assets != nil {
		t.Fatalf("expected (nil, nil, ErrPkgNotFound) for embedded stdlib package 'builtin' on LocalManager, got (%v, %v, %v)", srcs, assets, err)
	}
}

func TestLocalManagerMissesReturnErrPkgNotFound(t *testing.T) {
	mgr := NewLocalManager(filepath.Join(t.TempDir(), "nonexistent-root"), t.TempDir())

	if srcs, assets, err := mgr.Sources("missing/pkg"); err != source.ErrPkgNotFound || srcs != nil || assets != nil {
		t.Fatalf("Sources miss = (%v, %v, %v), want (nil, nil, ErrPkgNotFound)", srcs, assets, err)
	}
	if srcs, assets, err := mgr.Sources(""); err != source.ErrPkgNotFound || srcs != nil || assets != nil {
		t.Fatalf("Sources(\"\") = (%v, %v, %v), want (nil, nil, ErrPkgNotFound)", srcs, assets, err)
	}
	if data, err := mgr.Asset("missing/pkg", "part.stl"); err != source.ErrAssetNotFound || data != nil {
		t.Fatalf("Asset miss = (%v, %v), want (nil, ErrAssetNotFound)", data, err)
	}
	if rc, err := mgr.OpenAsset("missing/pkg", "part.stl"); err != source.ErrAssetNotFound || rc != nil {
		t.Fatalf("OpenAsset miss = (%v, %v), want (nil, ErrAssetNotFound)", rc, err)
	}
	if p, err := mgr.LocalAssetPath("missing/pkg", "part.stl"); err != source.ErrAssetNotFound || p != "" {
		t.Fatalf("LocalAssetPath miss = (%q, %v), want (\"\", ErrAssetNotFound)", p, err)
	}
}

func TestLocalManagerPathTraversalAndSymlinkContainment(t *testing.T) {
	outer := t.TempDir()
	root := filepath.Join(outer, "workspace")
	pkgDir := filepath.Join(root, "pkg")
	sharedDir := filepath.Join(root, "shared")
	if err := os.MkdirAll(pkgDir, 0o755); err != nil {
		t.Fatalf("mkdir pkg: %v", err)
	}
	if err := os.MkdirAll(sharedDir, 0o755); err != nil {
		t.Fatalf("mkdir shared: %v", err)
	}
	secretFile := filepath.Join(outer, "secret.stl")
	if err := os.WriteFile(secretFile, []byte("secret"), 0o644); err != nil {
		t.Fatalf("write secret: %v", err)
	}
	outsidePkgDir := filepath.Join(outer, "outsidepkg")
	if err := os.MkdirAll(outsidePkgDir, 0o755); err != nil {
		t.Fatalf("mkdir outsidepkg: %v", err)
	}
	if err := os.WriteFile(filepath.Join(outsidePkgDir, "outsidepkg.gsl"), []byte("y = 2;\n"), 0o644); err != nil {
		t.Fatalf("write outsidepkg.gsl: %v", err)
	}
	internalSharedAsset := filepath.Join(sharedDir, "ok.stl")
	if err := os.WriteFile(internalSharedAsset, []byte("ok-asset"), 0o644); err != nil {
		t.Fatalf("write ok.stl: %v", err)
	}

	mgr := NewLocalManager(root)

	// Lexical traversal attempts are rejected with an error.
	badPkgPaths := []string{"..", "../outsidepkg", "/etc", `pkg\sub`, "."}
	for _, badPkg := range badPkgPaths {
		if _, _, err := mgr.Sources(badPkg); err == nil {
			t.Errorf("Sources(%q) expected error, got nil", badPkg)
		}
		if _, err := mgr.LocalAssetPath(badPkg, "part.stl"); err == nil {
			t.Errorf("LocalAssetPath(pkg=%q) expected error, got nil", badPkg)
		}
	}

	badFilenames := []string{"", ".", "..", "../secret.stl", "../../secret.stl", "/etc/passwd", `a\b.stl`}
	for _, badFile := range badFilenames {
		if _, err := mgr.LocalAssetPath("pkg", badFile); err == nil {
			t.Errorf("LocalAssetPath(file=%q) expected error, got nil", badFile)
		}
		if _, err := mgr.OpenAsset("pkg", badFile); err == nil {
			t.Errorf("OpenAsset(file=%q) expected error, got nil", badFile)
		}
		if _, err := mgr.Asset("pkg", badFile); err == nil {
			t.Errorf("Asset(file=%q) expected error, got nil", badFile)
		}
	}

	// Symlink escaping rootPath is rejected, while symlink staying inside rootPath is allowed.
	escapeAssetLink := filepath.Join(pkgDir, "escape.stl")
	if err := os.Symlink(secretFile, escapeAssetLink); err != nil {
		t.Fatalf("symlink escape.stl: %v", err)
	}
	if _, err := mgr.LocalAssetPath("pkg", "escape.stl"); err == nil {
		t.Fatal("expected error for asset symlink escaping rootPath")
	}
	if _, err := mgr.OpenAsset("pkg", "escape.stl"); err == nil {
		t.Fatal("expected error opening asset symlink escaping rootPath")
	}

	escapePkgLink := filepath.Join(root, "escapedpkg")
	if err := os.Symlink(outsidePkgDir, escapePkgLink); err != nil {
		t.Fatalf("symlink escapedpkg: %v", err)
	}
	if _, _, err := mgr.Sources("escapedpkg"); err == nil {
		t.Fatal("expected error for package directory symlink escaping rootPath")
	}

	inRootLink := filepath.Join(pkgDir, "inroot.stl")
	if err := os.Symlink(internalSharedAsset, inRootLink); err != nil {
		t.Fatalf("symlink inroot.stl: %v", err)
	}
	if p, err := mgr.LocalAssetPath("pkg", "inroot.stl"); err != nil || p != inRootLink {
		t.Fatalf("expected symlink within rootPath to succeed, got (%q, %v)", p, err)
	}

	// package.yaml attempting to reference source outside package directory is rejected.
	yamlEscapeDir := filepath.Join(root, "yamlescape")
	if err := os.MkdirAll(yamlEscapeDir, 0o755); err != nil {
		t.Fatalf("mkdir yamlescape: %v", err)
	}
	if err := os.WriteFile(filepath.Join(yamlEscapeDir, "package.yaml"), []byte("sources:\n  - ../outside.gsl\n"), 0o644); err != nil {
		t.Fatalf("write package.yaml: %v", err)
	}
	if _, _, err := mgr.Sources("yamlescape"); err == nil {
		t.Fatal("expected error for package.yaml escaping package directory")
	}
}

func TestLocalManagerPropagatesRealIOErrors(t *testing.T) {
	if os.Getuid() == 0 {
		t.Skip("chmod 0000 permission test does not fail as root")
	}

	root := t.TempDir()
	pkgDir := filepath.Join(root, "unreadable")
	if err := os.MkdirAll(pkgDir, 0o755); err != nil {
		t.Fatalf("mkdir: %v", err)
	}
	unreadableAsset := filepath.Join(pkgDir, "locked.stl")
	if err := os.WriteFile(unreadableAsset, []byte("data"), 0o000); err != nil {
		t.Fatalf("write locked.stl: %v", err)
	}
	t.Cleanup(func() { _ = os.Chmod(unreadableAsset, 0o644) })

	mgr := NewLocalManager(root)
	if _, err := mgr.Asset("unreadable", "locked.stl"); !errors.Is(err, fs.ErrPermission) {
		t.Fatalf("expected ErrPermission from Asset, got %v", err)
	}
	if _, err := mgr.OpenAsset("unreadable", "locked.stl"); !errors.Is(err, fs.ErrPermission) {
		t.Fatalf("expected ErrPermission from OpenAsset, got %v", err)
	}
}

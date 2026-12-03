package source

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
)

type errManager struct {
	srcErr   error
	assetErr error
}

func (e *errManager) Sources(_ string) ([]string, []string, error) {
	return nil, nil, e.srcErr
}

func (e *errManager) Asset(_, _ string) ([]byte, error) {
	return nil, e.assetErr
}

func TestMultiSourceManagerSources(t *testing.T) {
	first := &MockManager{
		PkgSources: map[string][]string{
			"custom/pkg": {"first = 1;"},
		},
		AssetNames: map[string][]string{
			"custom/pkg": {"mesh.stl"},
		},
	}
	second := &MockManager{
		PkgSources: map[string][]string{
			"custom/pkg": {"second = 2;"},
			"other/pkg":  {"other = 3;"},
		},
	}
	stdlib := NewStdLibManager()

	multi := NewMultiSourceManager(nil, first, second, stdlib)

	// First manager takes precedence on "custom/pkg".
	srcs, assets, err := multi.Sources("custom/pkg")
	if err != nil {
		t.Fatalf("unexpected error loading custom/pkg: %v", err)
	}
	if len(srcs) != 1 || srcs[0] != "first = 1;" {
		t.Fatalf("expected first manager sources, got %v", srcs)
	}
	if len(assets) != 1 || assets[0] != "mesh.stl" {
		t.Fatalf("expected first manager assets, got %v", assets)
	}

	// Falls through to second manager for "other/pkg".
	srcs, _, err = multi.Sources("other/pkg")
	if err != nil {
		t.Fatalf("unexpected error loading other/pkg: %v", err)
	}
	if len(srcs) != 1 || srcs[0] != "other = 3;" {
		t.Fatalf("expected second manager sources, got %v", srcs)
	}

	// Falls through to trailing StdLibManager for "builtin".
	srcs, _, err = multi.Sources("builtin")
	if err != nil || len(srcs) == 0 {
		t.Fatalf("expected builtin from trailing StdLibManager, got srcs=%d, err=%v", len(srcs), err)
	}

	// Returns ErrPkgNotFound when no manager has the package.
	srcs, assets, err = multi.Sources("missing/pkg")
	if err != source.ErrPkgNotFound || srcs != nil || assets != nil {
		t.Fatalf("expected (nil, nil, ErrPkgNotFound) for missing/pkg, got (%v, %v, %v)", srcs, assets, err)
	}
}

func TestMultiSourceManagerAssetsStreamingAndLocalPaths(t *testing.T) {
	localEmpty := NewLocalManager(t.TempDir())
	mockWithAsset := &MockManager{
		Assets: map[string]map[string][]byte{
			"pkg/a": {"part.stl": []byte("memory-override-bytes")},
		},
	}
	diskRoot := t.TempDir()
	diskPkg := filepath.Join(diskRoot, "pkg/a")
	if err := os.MkdirAll(diskPkg, 0o755); err != nil {
		t.Fatalf("mkdir diskPkg: %v", err)
	}
	diskStl := filepath.Join(diskPkg, "part.stl")
	if err := os.WriteFile(diskStl, []byte("shadowed-disk-bytes"), 0o644); err != nil {
		t.Fatalf("write diskStl: %v", err)
	}
	diskStep := filepath.Join(diskPkg, "cad.step")
	if err := os.WriteFile(diskStep, []byte("disk-step-bytes"), 0o644); err != nil {
		t.Fatalf("write diskStep: %v", err)
	}
	localWithAssets := NewLocalManager(diskRoot)
	stdlib := NewStdLibManager()

	multi := NewMultiSourceManager(localEmpty, mockWithAsset, localWithAssets, stdlib)

	// Asset and OpenAsset resolve mockWithAsset ahead of localWithAssets.
	data, err := multi.Asset("pkg/a", "part.stl")
	if err != nil || !bytes.Equal(data, []byte("memory-override-bytes")) {
		t.Fatalf("Asset(part.stl) = (%q, %v), want memory-override-bytes", data, err)
	}
	rc, err := source.OpenAsset(multi, "pkg/a", "part.stl")
	if err != nil || rc == nil {
		t.Fatalf("OpenAsset(part.stl) = (%v, %v), want non-nil reader", rc, err)
	}
	gotBytes, err := io.ReadAll(rc)
	_ = rc.Close()
	if err != nil || !bytes.Equal(gotBytes, []byte("memory-override-bytes")) {
		t.Fatalf("OpenAsset ReadAll = (%q, %v), want memory-override-bytes", gotBytes, err)
	}

	// LocalAssetPath returns ("", nil) when an earlier non-local manager shadows localWithAssets,
	// including when nested inside another MultiSourceManager.
	if p, err := source.LocalAssetPath(multi, "pkg/a", "part.stl"); err != nil || p != "" {
		t.Fatalf("expected shadowed asset to return (\"\", nil), got (%q, %v)", p, err)
	}
	nestedMulti := NewMultiSourceManager(NewMultiSourceManager(mockWithAsset), localWithAssets)
	if p, err := source.LocalAssetPath(nestedMulti, "pkg/a", "part.stl"); err != nil || p != "" {
		t.Fatalf("expected nested shadowed asset to return (\"\", nil), got (%q, %v)", p, err)
	}

	// Unshadowed disk asset resolves directly to its local path and streams via *os.File.
	gotStepPath, err := source.LocalAssetPath(multi, "pkg/a", "cad.step")
	if err != nil || gotStepPath != diskStep {
		t.Fatalf("LocalAssetPath(cad.step) = (%q, %v), want (%q, nil)", gotStepPath, err, diskStep)
	}
	stepRC, err := source.OpenAsset(multi, "pkg/a", "cad.step")
	if err != nil || stepRC == nil {
		t.Fatalf("OpenAsset(cad.step) = (%v, %v), want non-nil reader", stepRC, err)
	}
	if _, ok := stepRC.(*os.File); !ok {
		_ = stepRC.Close()
		t.Fatalf("expected *os.File for local asset stream, got %T", stepRC)
	}
	_ = stepRC.Close()

	// Missing asset across all managers returns bare ErrAssetNotFound.
	if d, err := multi.Asset("pkg/a", "missing.stl"); err != source.ErrAssetNotFound || d != nil {
		t.Fatalf("Asset(missing) = (%v, %v), want (nil, ErrAssetNotFound)", d, err)
	}
	if r, err := multi.OpenAsset("pkg/a", "missing.stl"); err != source.ErrAssetNotFound || r != nil {
		t.Fatalf("OpenAsset(missing) = (%v, %v), want (nil, ErrAssetNotFound)", r, err)
	}
	if p, err := multi.LocalAssetPath("pkg/a", "missing.stl"); err != source.ErrAssetNotFound || p != "" {
		t.Fatalf("LocalAssetPath(missing) = (%q, %v), want (\"\", ErrAssetNotFound)", p, err)
	}
}

func TestMultiSourceManagerLegacyErrPkgNotFoundFallback(t *testing.T) {
	legacy := &errManager{
		srcErr:   fmt.Errorf("wrapped: %w", source.ErrPkgNotFound),
		assetErr: fmt.Errorf("wrapped: %w", source.ErrPkgNotFound),
	}
	fallback := &MockManager{
		PkgSources: map[string][]string{"pkg/a": {"x = 1;"}},
		Assets:     map[string]map[string][]byte{"pkg/a": {"part.stl": []byte("ok")}},
	}
	multi := NewMultiSourceManager(legacy, fallback)

	srcs, _, err := multi.Sources("pkg/a")
	if err != nil || len(srcs) != 1 {
		t.Fatalf("expected legacy ErrPkgNotFound to fall through to fallback Sources, got (%v, %v)", srcs, err)
	}
	data, err := multi.Asset("pkg/a", "part.stl")
	if err != nil || string(data) != "ok" {
		t.Fatalf("expected legacy ErrPkgNotFound to fall through to fallback Asset, got (%q, %v)", data, err)
	}
	rc, err := multi.OpenAsset("pkg/a", "part.stl")
	if err != nil || rc == nil {
		t.Fatalf("expected legacy ErrPkgNotFound to fall through to fallback OpenAsset, got (%v, %v)", rc, err)
	}
	_ = rc.Close()
}

func TestMultiSourceManagerPropagatesNonNotFoundError(t *testing.T) {
	ioErr := errors.New("disk I/O failure")
	failing := &errManager{srcErr: ioErr, assetErr: ioErr}
	stdlib := NewStdLibManager()

	multi := NewMultiSourceManager(failing, stdlib)

	if _, _, err := multi.Sources("builtin"); !errors.Is(err, ioErr) {
		t.Fatalf("expected disk I/O failure to propagate from Sources, got %v", err)
	}
	if _, err := multi.Asset("builtin", "file.stl"); !errors.Is(err, ioErr) {
		t.Fatalf("expected disk I/O failure to propagate from Asset, got %v", err)
	}
	if _, err := multi.OpenAsset("builtin", "file.stl"); !errors.Is(err, ioErr) {
		t.Fatalf("expected disk I/O failure to propagate from OpenAsset, got %v", err)
	}
	if _, err := multi.LocalAssetPath("builtin", "file.stl"); !errors.Is(err, ioErr) {
		t.Fatalf("expected disk I/O failure to propagate from LocalAssetPath, got %v", err)
	}
}

func TestMultiSourceManagerZeroAllocsOnMiss(t *testing.T) {
	m1 := &MockManager{PkgSources: map[string][]string{}, Assets: map[string]map[string][]byte{}}
	m2 := &MockManager{PkgSources: map[string][]string{}, Assets: map[string]map[string][]byte{}}
	stdlib := NewStdLibManager()
	multi := NewMultiSourceManager(m1, m2, stdlib)

	if allocs := testing.AllocsPerRun(100, func() {
		srcs, assets, err := multi.Sources("missing/pkg")
		if err != source.ErrPkgNotFound || srcs != nil || assets != nil {
			t.Fatalf("unexpected (%v, %v, %v)", srcs, assets, err)
		}
	}); allocs != 0 {
		t.Fatalf("expected 0 allocs on MultiSourceManager.Sources miss, got %v", allocs)
	}

	if allocs := testing.AllocsPerRun(100, func() {
		data, err := multi.Asset("pkg/a", "missing.stl")
		if err != source.ErrAssetNotFound || data != nil {
			t.Fatalf("unexpected (%v, %v)", data, err)
		}
	}); allocs != 0 {
		t.Fatalf("expected 0 allocs on MultiSourceManager.Asset miss, got %v", allocs)
	}

	if allocs := testing.AllocsPerRun(100, func() {
		rc, err := multi.OpenAsset("pkg/a", "missing.stl")
		if err != source.ErrAssetNotFound || rc != nil {
			t.Fatalf("unexpected (%v, %v)", rc, err)
		}
	}); allocs != 0 {
		t.Fatalf("expected 0 allocs on MultiSourceManager.OpenAsset miss, got %v", allocs)
	}

	if allocs := testing.AllocsPerRun(100, func() {
		p, err := multi.LocalAssetPath("pkg/a", "missing.stl")
		if err != source.ErrAssetNotFound || p != "" {
			t.Fatalf("unexpected (%q, %v)", p, err)
		}
	}); allocs != 0 {
		t.Fatalf("expected 0 allocs on MultiSourceManager.LocalAssetPath miss, got %v", allocs)
	}
}

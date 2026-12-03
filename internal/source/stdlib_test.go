package source

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
)

func TestStdLibManagerSources(t *testing.T) {
	mgr := NewStdLibManager()

	sources, assets, err := mgr.Sources("builtin")
	if err != nil {
		t.Fatalf("expected builtin package to load, got error: %v", err)
	}
	if len(sources) == 0 {
		t.Fatalf("expected non-empty sources for builtin")
	}
	if len(assets) != 0 {
		t.Fatalf("expected zero assets for builtin, got %d", len(assets))
	}

	srcs, assets, err := mgr.Sources("nonexistent/pkg")
	if err != source.ErrPkgNotFound || srcs != nil || assets != nil {
		t.Fatalf("expected (nil, nil, ErrPkgNotFound) for unknown package, got (%v, %v, %v)", srcs, assets, err)
	}
}

func TestStdLibManagerAssetAndOpenAsset(t *testing.T) {
	mgr := NewStdLibManager()

	data, err := mgr.Asset("builtin", "part.stl")
	if err != source.ErrAssetNotFound || data != nil {
		t.Fatalf("expected (nil, ErrAssetNotFound) from Asset, got (%v, %v)", data, err)
	}

	rc, err := mgr.OpenAsset("builtin", "part.stl")
	if err != source.ErrAssetNotFound || rc != nil {
		t.Fatalf("expected (nil, ErrAssetNotFound) from OpenAsset, got (%v, %v)", rc, err)
	}
}

func TestStdLibManagerZeroAllocsOnMiss(t *testing.T) {
	mgr := NewStdLibManager()

	if allocs := testing.AllocsPerRun(100, func() {
		srcs, assets, err := mgr.Sources("nonexistent/pkg")
		if err != source.ErrPkgNotFound || srcs != nil || assets != nil {
			t.Fatalf("unexpected (%v, %v, %v)", srcs, assets, err)
		}
	}); allocs != 0 {
		t.Fatalf("expected 0 allocs on StdLibManager.Sources miss, got %v", allocs)
	}

	if allocs := testing.AllocsPerRun(100, func() {
		data, err := mgr.Asset("builtin", "part.stl")
		if err != source.ErrAssetNotFound || data != nil {
			t.Fatalf("unexpected (%v, %v)", data, err)
		}
	}); allocs != 0 {
		t.Fatalf("expected 0 allocs on StdLibManager.Asset miss, got %v", allocs)
	}
}

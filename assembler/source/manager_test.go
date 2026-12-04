package source_test

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
)

type bytesOnlyManager struct {
	assets map[string]map[string][]byte
	err    error
}

func (m *bytesOnlyManager) Sources(_ string) ([]string, []string, error) {
	return nil, nil, nil
}

func (m *bytesOnlyManager) Asset(pkg, filename string) ([]byte, error) {
	if m.err != nil {
		return nil, m.err
	}
	if byPkg, ok := m.assets[pkg]; ok {
		if data, ok := byPkg[filename]; ok {
			return data, nil
		}
	}
	return nil, nil
}

type streamingManager struct {
	assets    map[string]map[string][]byte
	paths     map[string]map[string]string
	openErr   error
	pathErr   error
	assetUsed bool
}

func (m *streamingManager) Sources(_ string) ([]string, []string, error) {
	return nil, nil, nil
}

func (m *streamingManager) Asset(_, _ string) ([]byte, error) {
	m.assetUsed = true
	return nil, errors.New("unexpected fallback to Asset")
}

func (m *streamingManager) OpenAsset(pkg, filename string) (io.ReadCloser, error) {
	if m.openErr != nil {
		return nil, m.openErr
	}
	if byPkg, ok := m.assets[pkg]; ok {
		if data, ok := byPkg[filename]; ok {
			return io.NopCloser(bytes.NewReader(data)), nil
		}
	}
	return nil, source.ErrAssetNotFound
}

func (m *streamingManager) LocalAssetPath(pkg, filename string) (string, error) {
	if m.pathErr != nil {
		return "", m.pathErr
	}
	if byPkg, ok := m.paths[pkg]; ok {
		if p, ok := byPkg[filename]; ok {
			return p, nil
		}
	}
	return "", source.ErrAssetNotFound
}

func TestOpenAsset(t *testing.T) {
	t.Run("nil manager returns ErrAssetNotFound", func(t *testing.T) {
		rc, err := source.OpenAsset(nil, "pkg", "part.stl")
		if !errors.Is(err, source.ErrAssetNotFound) || rc != nil {
			t.Fatalf("OpenAsset(nil) = (%v, %v), want (nil, ErrAssetNotFound)", rc, err)
		}
	})

	t.Run("uses AssetOpener without calling Asset", func(t *testing.T) {
		mgr := &streamingManager{
			assets: map[string]map[string][]byte{
				"pkg": {"part.stl": []byte("solid part")},
			},
		}
		rc, err := source.OpenAsset(mgr, "pkg", "part.stl")
		if err != nil {
			t.Fatalf("OpenAsset error: %v", err)
		}
		if rc == nil {
			t.Fatal("expected non-nil ReadCloser")
		}
		defer rc.Close()

		got, err := io.ReadAll(rc)
		if err != nil {
			t.Fatalf("ReadAll error: %v", err)
		}
		if string(got) != "solid part" {
			t.Fatalf("got %q, want %q", string(got), "solid part")
		}
		if mgr.assetUsed {
			t.Fatal("expected AssetOpener path without calling Manager.Asset")
		}
	})

	t.Run("falls back to Manager.Asset when AssetOpener is not implemented", func(t *testing.T) {
		mgr := &bytesOnlyManager{
			assets: map[string]map[string][]byte{
				"pkg": {
					"mesh.stl":  []byte("stl-payload"),
					"empty.vdb": {},
				},
			},
		}
		rc, err := source.OpenAsset(mgr, "pkg", "mesh.stl")
		if err != nil || rc == nil {
			t.Fatalf("OpenAsset fallback = (%v, %v), want non-nil reader", rc, err)
		}
		defer rc.Close()

		got, err := io.ReadAll(rc)
		if err != nil || string(got) != "stl-payload" {
			t.Fatalf("ReadAll = (%q, %v), want (\"stl-payload\", nil)", string(got), err)
		}

		// Empty 0-byte asset still returns a valid non-nil reader.
		emptyRC, err := source.OpenAsset(mgr, "pkg", "empty.vdb")
		if err != nil || emptyRC == nil {
			t.Fatalf("OpenAsset(empty.vdb) = (%v, %v), want non-nil reader", emptyRC, err)
		}
		defer emptyRC.Close()

		// Missing asset returns (nil, ErrAssetNotFound).
		missRC, err := source.OpenAsset(mgr, "pkg", "missing.stl")
		if !errors.Is(err, source.ErrAssetNotFound) || missRC != nil {
			t.Fatalf("OpenAsset(missing.stl) = (%v, %v), want (nil, ErrAssetNotFound)", missRC, err)
		}
	})

	t.Run("propagates I/O errors and ErrPkgNotFound", func(t *testing.T) {
		ioErr := errors.New("read failed")
		mgr := &streamingManager{openErr: ioErr}
		if _, err := source.OpenAsset(mgr, "pkg", "part.stl"); !errors.Is(err, ioErr) {
			t.Fatalf("expected ioErr, got %v", err)
		}

		legacyMgr := &bytesOnlyManager{err: fmt.Errorf("missing: %w", source.ErrPkgNotFound)}
		rc, err := source.OpenAsset(legacyMgr, "pkg", "part.stl")
		if !errors.Is(err, source.ErrPkgNotFound) || rc != nil {
			t.Fatalf("expected ErrPkgNotFound, got (%v, %v)", rc, err)
		}
	})
}

func TestLocalAssetPath(t *testing.T) {
	if p, err := source.LocalAssetPath(nil, "pkg", "part.step"); !errors.Is(err, source.ErrAssetNotFound) || p != "" {
		t.Fatalf("LocalAssetPath(nil) = (%q, %v), want (\"\", ErrAssetNotFound)", p, err)
	}

	nonLocal := &bytesOnlyManager{
		assets: map[string]map[string][]byte{"pkg": {"part.step": []byte("ISO-10303")}},
	}
	if p, err := source.LocalAssetPath(nonLocal, "pkg", "part.step"); err != nil || p != "" {
		t.Fatalf("LocalAssetPath(nonLocal) = (%q, %v), want (\"\", nil)", p, err)
	}

	localMgr := &streamingManager{
		paths: map[string]map[string]string{
			"pkg": {"part.step": "/tmp/pkg/part.step"},
		},
	}
	p, err := source.LocalAssetPath(localMgr, "pkg", "part.step")
	if err != nil || p != "/tmp/pkg/part.step" {
		t.Fatalf("LocalAssetPath = (%q, %v), want (\"/tmp/pkg/part.step\", nil)", p, err)
	}
	if p, err := source.LocalAssetPath(localMgr, "pkg", "missing.step"); !errors.Is(err, source.ErrAssetNotFound) || p != "" {
		t.Fatalf("LocalAssetPath(missing) = (%q, %v), want (\"\", ErrAssetNotFound)", p, err)
	}

	ioErr := errors.New("stat failed")
	localMgr.pathErr = ioErr
	if _, err := source.LocalAssetPath(localMgr, "pkg", "part.step"); !errors.Is(err, ioErr) {
		t.Fatalf("expected ioErr, got %v", err)
	}
}

func TestMissLookupsZeroAllocs(t *testing.T) {
	mgr := &streamingManager{
		assets: map[string]map[string][]byte{},
		paths:  map[string]map[string]string{},
	}
	allocsOpen := testing.AllocsPerRun(100, func() {
		rc, err := source.OpenAsset(mgr, "missing/pkg", "part.stl")
		if err != source.ErrAssetNotFound || rc != nil {
			t.Fatalf("unexpected (%v, %v)", rc, err)
		}
	})
	if allocsOpen != 0 {
		t.Fatalf("expected 0 allocs on OpenAsset miss, got %v", allocsOpen)
	}

	allocsPath := testing.AllocsPerRun(100, func() {
		p, err := source.LocalAssetPath(mgr, "missing/pkg", "part.stl")
		if err != source.ErrAssetNotFound || p != "" {
			t.Fatalf("unexpected (%q, %v)", p, err)
		}
	})
	if allocsPath != 0 {
		t.Fatalf("expected 0 allocs on LocalAssetPath miss, got %v", allocsPath)
	}
}

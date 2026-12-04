package source

import (
	"bytes"
	"errors"
	"io"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
)

// MultiSourceManager delegates package source and asset lookups across an ordered list of Managers.
type MultiSourceManager struct {
	// Read-only immutable fields set at construction
	managers []source.Manager
}

var (
	_ source.Manager            = (*MultiSourceManager)(nil)
	_ source.AssetOpener        = (*MultiSourceManager)(nil)
	_ source.LocalAssetResolver = (*MultiSourceManager)(nil)
)

// NewMultiSourceManager creates a Manager that queries each non-nil Manager in order.
func NewMultiSourceManager(managers ...source.Manager) *MultiSourceManager {
	var filtered []source.Manager
	for _, mgr := range managers {
		if mgr != nil {
			filtered = append(filtered, mgr)
		}
	}
	return &MultiSourceManager{managers: filtered}
}

func isAssetNotFound(err error) bool {
	return errors.Is(err, source.ErrAssetNotFound) || errors.Is(err, source.ErrPkgNotFound)
}

// Sources queries each Manager in order until a package is found or an I/O error occurs.
// Returns (nil, nil, source.ErrPkgNotFound) when no Manager contains the package.
func (m *MultiSourceManager) Sources(path string) ([]string, []string, error) {
	for _, mgr := range m.managers {
		srcs, assets, err := mgr.Sources(path)
		if err != nil {
			if errors.Is(err, source.ErrPkgNotFound) {
				continue
			}
			return nil, nil, err
		}
		if len(srcs) > 0 {
			return srcs, assets, nil
		}
	}
	return nil, nil, source.ErrPkgNotFound
}

// Asset queries each Manager in order until the asset is found or an I/O error occurs.
// Returns (nil, source.ErrAssetNotFound) when no Manager contains the asset.
func (m *MultiSourceManager) Asset(pkg, filename string) ([]byte, error) {
	for _, mgr := range m.managers {
		data, err := mgr.Asset(pkg, filename)
		if err != nil {
			if isAssetNotFound(err) {
				continue
			}
			return nil, err
		}
		if data != nil {
			return data, nil
		}
	}
	return nil, source.ErrAssetNotFound
}

// OpenAsset queries each Manager in order to open a streaming reader for the asset.
// Managers implementing source.AssetOpener stream directly without copying into a
// byte slice; other Managers fall back to wrapping their Asset slice.
// Returns (nil, source.ErrAssetNotFound) when no Manager contains the asset.
func (m *MultiSourceManager) OpenAsset(pkg, filename string) (io.ReadCloser, error) {
	for _, mgr := range m.managers {
		if opener, ok := mgr.(source.AssetOpener); ok {
			rc, err := opener.OpenAsset(pkg, filename)
			if err != nil {
				if isAssetNotFound(err) {
					continue
				}
				return nil, err
			}
			if rc != nil {
				return rc, nil
			}
			continue
		}
		data, err := mgr.Asset(pkg, filename)
		if err != nil {
			if isAssetNotFound(err) {
				continue
			}
			return nil, err
		}
		if data != nil {
			return io.NopCloser(bytes.NewReader(data)), nil
		}
	}
	return nil, source.ErrAssetNotFound
}

// LocalAssetPath queries each Manager in order for a local filesystem path to the asset.
// If an earlier non-local Manager owns the asset (shadowing any later local Manager),
// LocalAssetPath returns ("", nil) so callers fall back to streaming via OpenAsset.
// Returns ("", source.ErrAssetNotFound) when no Manager contains the asset.
func (m *MultiSourceManager) LocalAssetPath(pkg, filename string) (string, error) {
	path, shadowed, err := m.resolveLocalAssetPath(pkg, filename)
	if err != nil {
		return "", err
	}
	if shadowed {
		return "", nil
	}
	if path == "" {
		return "", source.ErrAssetNotFound
	}
	return path, nil
}

func (m *MultiSourceManager) resolveLocalAssetPath(pkg, filename string) (string, bool, error) {
	for _, mgr := range m.managers {
		switch typed := mgr.(type) {
		case *MultiSourceManager:
			path, shadowed, err := typed.resolveLocalAssetPath(pkg, filename)
			if err != nil {
				return "", false, err
			}
			if path != "" {
				return path, false, nil
			}
			if shadowed {
				return "", true, nil
			}
		case *LocalManager:
			path, err := typed.LocalAssetPath(pkg, filename)
			if err != nil {
				if isAssetNotFound(err) {
					continue
				}
				return "", false, err
			}
			if path != "" {
				return path, false, nil
			}
		case *StdLibManager:
			continue
		default:
			if resolver, ok := mgr.(source.LocalAssetResolver); ok {
				path, err := resolver.LocalAssetPath(pkg, filename)
				if err != nil {
					if isAssetNotFound(err) {
						continue
					}
					return "", false, err
				}
				if path != "" {
					return path, false, nil
				}
			}
			rc, err := source.OpenAsset(mgr, pkg, filename)
			if err != nil {
				if isAssetNotFound(err) {
					continue
				}
				return "", false, err
			}
			if rc != nil {
				_ = rc.Close()
				return "", true, nil
			}
		}
	}
	return "", false, nil
}

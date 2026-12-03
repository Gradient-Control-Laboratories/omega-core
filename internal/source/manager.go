package source

import (
	"io"
	"os"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
)

// LocalManager searches local filesystem root directories
// for package sources and assets.
type LocalManager struct {
	// Read-only immutable fields set at construction
	rootPaths []string
}

var (
	_ source.Manager            = (*LocalManager)(nil)
	_ source.AssetOpener        = (*LocalManager)(nil)
	_ source.LocalAssetResolver = (*LocalManager)(nil)
)

// NewLocalManager creates a new instance of the source manager searching rootPaths.
func NewLocalManager(rootPaths ...string) *LocalManager {
	return &LocalManager{rootPaths: rootPaths}
}

// Sources searches the root paths for the given package.
// Returns (nil, nil, source.ErrPkgNotFound) when the package is not found in any root path.
func (m *LocalManager) Sources(path string) ([]string, []string, error) {
	if path == "" {
		return nil, nil, source.ErrPkgNotFound
	}
	if !isValidLocalSubpath(path) {
		return nil, nil, wrapError(path, errInvalidSubpath(path))
	}
	for _, rootPath := range m.rootPaths {
		sources, assetNames, err := loadLocalPackage(rootPath, path)
		if err != nil {
			return nil, nil, wrapError(path, err)
		}
		if len(sources) > 0 {
			return sources, assetNames, nil
		}
	}
	return nil, nil, source.ErrPkgNotFound
}

// LocalAssetPath searches root paths for the named asset file in the package
// and returns its clean filesystem path without reading file contents into memory.
// Returns ("", source.ErrAssetNotFound) when the asset is not found in any root path.
func (m *LocalManager) LocalAssetPath(pkg, filename string) (string, error) {
	cand, err := resolveLocalAssetPath(m.rootPaths, pkg, filename)
	if err != nil {
		return "", wrapError(pkg, err)
	}
	if cand == "" {
		return "", source.ErrAssetNotFound
	}
	return cand, nil
}

// OpenAsset opens the named asset file in the package for streaming reads
// without copying its contents into a heap byte slice.
// Returns (nil, source.ErrAssetNotFound) when the asset is not found in any root path.
func (m *LocalManager) OpenAsset(pkg, filename string) (io.ReadCloser, error) {
	cand, err := resolveLocalAssetPath(m.rootPaths, pkg, filename)
	if err != nil {
		return nil, wrapError(pkg, err)
	}
	if cand == "" {
		return nil, source.ErrAssetNotFound
	}
	f, err := os.Open(cand)
	if err != nil {
		return nil, wrapError(pkg, err)
	}
	return f, nil
}

// Asset searches root paths for the given asset file in the package.
// Returns (nil, source.ErrAssetNotFound) when the asset is not found in any root path.
func (m *LocalManager) Asset(pkg, filename string) ([]byte, error) {
	cand, err := resolveLocalAssetPath(m.rootPaths, pkg, filename)
	if err != nil {
		return nil, wrapError(pkg, err)
	}
	if cand == "" {
		return nil, source.ErrAssetNotFound
	}
	data, err := os.ReadFile(cand)
	if err != nil {
		return nil, wrapError(pkg, err)
	}
	return data, nil
}

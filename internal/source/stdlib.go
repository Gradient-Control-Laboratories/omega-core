package source

import (
	"io"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/stdpkg"
	_ "github.com/Gradient-Control-Laboratories/omega-core/stdlib"
)

// StdLibManager provides access to embedded standard library packages.
type StdLibManager struct{}

var (
	_ source.Manager     = (*StdLibManager)(nil)
	_ source.AssetOpener = (*StdLibManager)(nil)
)

// NewStdLibManager creates a new instance of the embedded standard library source manager.
func NewStdLibManager() *StdLibManager {
	return &StdLibManager{}
}

// Sources searches the embedded standard library for the given package path.
// Returns (nil, nil, source.ErrPkgNotFound) when the package is not part of the standard library.
func (m *StdLibManager) Sources(path string) ([]string, []string, error) {
	if srcs, ok := embeddedSources(path); ok {
		return srcs, nil, nil
	}
	return nil, nil, source.ErrPkgNotFound
}

// Asset returns (nil, source.ErrAssetNotFound) because standard library packages do not contain binary assets.
func (m *StdLibManager) Asset(_, _ string) ([]byte, error) {
	return nil, source.ErrAssetNotFound
}

// OpenAsset returns (nil, source.ErrAssetNotFound) because standard library packages do not contain binary assets.
func (m *StdLibManager) OpenAsset(_, _ string) (io.ReadCloser, error) {
	return nil, source.ErrAssetNotFound
}

func embeddedSources(path string) ([]string, bool) {
	srcs, ok := stdpkg.StdLibRegistry.Sources(path)
	if !ok {
		return nil, false
	}
	copied := make([]string, len(srcs))
	copy(copied, srcs)
	return copied, true
}

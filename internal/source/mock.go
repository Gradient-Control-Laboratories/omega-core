package source

import (
	"bytes"
	"io"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
)

type MockManager struct {
	PkgSources map[string][]string
	AssetNames map[string][]string
	Assets     map[string]map[string][]byte
}

var (
	_ source.Manager     = (*MockManager)(nil)
	_ source.AssetOpener = (*MockManager)(nil)
)

func (m *MockManager) Sources(path string) ([]string, []string, error) {
	srcs, ok := m.PkgSources[path]
	if ok {
		return srcs, m.AssetNames[path], nil
	}

	if srcs, ok := embeddedSources(path); ok {
		return srcs, nil, nil
	}

	return nil, nil, source.ErrPkgNotFound
}

func (m *MockManager) Asset(pkg, filename string) ([]byte, error) {
	if byPkg, ok := m.Assets[pkg]; ok {
		if data, ok := byPkg[filename]; ok {
			if data == nil {
				return []byte{}, nil
			}
			return data, nil
		}
	}
	return nil, source.ErrAssetNotFound
}

func (m *MockManager) OpenAsset(pkg, filename string) (io.ReadCloser, error) {
	if byPkg, ok := m.Assets[pkg]; ok {
		if data, ok := byPkg[filename]; ok {
			return io.NopCloser(bytes.NewReader(data)), nil
		}
	}
	return nil, source.ErrAssetNotFound
}

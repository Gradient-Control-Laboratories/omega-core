package source

import (
	"bytes"
	"errors"
	"io"
)

// ErrPkgNotFound is returned by Manager.Sources when a requested package does not exist.
//
// Manager implementations return ErrPkgNotFound directly (unwrapped) on misses
// so lookup chains like MultiSourceManager incur zero heap allocations while
// callers can still match misses via errors.Is(err, source.ErrPkgNotFound).
var ErrPkgNotFound = errors.New("package not found")

// ErrAssetNotFound is returned by Asset, OpenAsset, and LocalAssetPath when a
// requested asset file does not exist.
//
// Implementations return ErrAssetNotFound directly (unwrapped) on misses so
// lookup chains incur zero heap allocations while callers can match misses via
// errors.Is(err, source.ErrAssetNotFound).
var ErrAssetNotFound = errors.New("asset not found")

// Manager provides access to package sources and assets.
type Manager interface {
	// Sources returns the package's source files in parse order alongside its
	// asset file names, or (nil, nil, ErrPkgNotFound) when the package does not exist.
	Sources(path string) ([]string, []string, error)

	// Asset returns the binary content of the named asset file in the package,
	// or (nil, ErrAssetNotFound) when the asset does not exist.
	//
	// Deprecated: implement AssetOpener.OpenAsset and call source.OpenAsset
	// instead; Manager.Asset will be replaced by OpenAsset in a future release.
	Asset(pkg, filename string) ([]byte, error)
}

// AssetOpener is an optional extension implemented by Managers that can stream
// asset contents without copying the entire file into a heap byte slice.
type AssetOpener interface {
	// OpenAsset opens the named asset file in the package for streaming reads,
	// or returns (nil, ErrAssetNotFound) when the asset does not exist.
	OpenAsset(pkg, filename string) (io.ReadCloser, error)
}

// LocalAssetResolver is an optional extension implemented by Managers backed by
// the local filesystem that can resolve an asset directly to an OS file path.
type LocalAssetResolver interface {
	// LocalAssetPath returns the local filesystem path to the named asset file,
	// ("", nil) when the asset exists in a non-local backing store (not a local file),
	// or ("", ErrAssetNotFound) when the asset does not exist.
	LocalAssetPath(pkg, filename string) (string, error)
}

// OpenAsset opens the named asset from mgr via AssetOpener when supported,
// falling back to wrapping Manager.Asset in a bytes.Reader otherwise.
// Returns (nil, ErrAssetNotFound) when mgr is nil or the asset does not exist.
func OpenAsset(mgr Manager, pkg, filename string) (io.ReadCloser, error) {
	if mgr == nil {
		return nil, ErrAssetNotFound
	}
	if opener, ok := mgr.(AssetOpener); ok {
		rc, err := opener.OpenAsset(pkg, filename)
		if err != nil {
			return nil, err
		}
		if rc == nil {
			return nil, ErrAssetNotFound
		}
		return rc, nil
	}
	data, err := mgr.Asset(pkg, filename)
	if err != nil {
		return nil, err
	}
	if data == nil {
		return nil, ErrAssetNotFound
	}
	return io.NopCloser(bytes.NewReader(data)), nil
}

// LocalAssetPath returns the local filesystem path for the named asset when mgr
// implements LocalAssetResolver, ("", nil) when mgr is not backed by local files
// (or the asset is shadowed by a non-local manager), or ("", ErrAssetNotFound)
// when mgr is nil or the asset does not exist.
func LocalAssetPath(mgr Manager, pkg, filename string) (string, error) {
	if mgr == nil {
		return "", ErrAssetNotFound
	}
	if resolver, ok := mgr.(LocalAssetResolver); ok {
		return resolver.LocalAssetPath(pkg, filename)
	}
	return "", nil
}

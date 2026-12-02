package source

import "fmt"

type PackageError struct {
	Path string
	Err  error
}

// Invariant: err is guaranteed non-nil by all callers.
func wrapError(path string, err error) error {
	return &PackageError{
		Path: path,
		Err:  err,
	}
}

func (e *PackageError) Error() string {
	return fmt.Sprintf("package %q: %s", e.Path, e.Err.Error())
}

func (e *PackageError) Unwrap() error {
	return e.Err
}

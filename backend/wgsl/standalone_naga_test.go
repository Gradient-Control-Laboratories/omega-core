//go:build cgo

package wgsl

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/fidget"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

// A standalone module is a shader naga parses and validates as it stands,
// sliders and all: GLSLES300 transpiles only what naga has validated.
func TestStandalone_Validates(t *testing.T) {
	for name, src := range map[string]string{
		"sphere":  "return length(p) - 5.0;",
		"sliders": standaloneSliders,
	} {
		t.Run(name, func(t *testing.T) {
			text, err := standaloneOf(t, src, &source.MockManager{})
			require.NoError(t, err)
			_, err = fidget.GLSLES300(text, "fs_main")
			require.NoError(t, err)
		})
	}
}

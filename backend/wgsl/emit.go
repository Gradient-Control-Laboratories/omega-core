package wgsl

import (
	"github.com/Gradient-Control-Laboratories/omega-core/program"
	"github.com/Gradient-Control-Laboratories/omega-core/program/progress"
)

// Option configures WGSL shader rendering.
type Option func(*config)

type config struct {
	standalone bool
	progressFn progress.Callback
}

// WithStandalone makes the WGSL a shader of its own: the field at the values
// its source gives its sliders, marched over the @scene box, with the entry
// points vs_main and fs_main, which read CameraUniforms at @group(0)
// @binding(0). A field that reads a texture is refused.
func WithStandalone(standalone bool) Option {
	return func(c *config) {
		c.standalone = standalone
	}
}

// Standalone is WithStandalone.
//
// Deprecated: use WithStandalone; Standalone will be removed after a release.
func Standalone(standalone bool) Option {
	return WithStandalone(standalone)
}

// WithProgress supplies a progress callback during WGSL emission.
func WithProgress(fn progress.Callback) Option {
	return func(c *config) {
		c.progressFn = fn
	}
}

// Render emits WebGPU shader code from the given GSL source and assembled program AST.
func Render(source string, prog *program.Program, opts ...Option) (*Result, error) {
	var cfg config
	for _, opt := range opts {
		if opt != nil {
			opt(&cfg)
		}
	}
	if cfg.progressFn != nil {
		cfg.progressFn("Emitting WGSL shader", 1, 1)
	}
	res, err := render(source, prog)
	if err != nil {
		return nil, err
	}
	if cfg.standalone {
		if res.WGSL, err = standalone(source, prog, res); err != nil {
			return nil, err
		}
	}
	return res, nil
}

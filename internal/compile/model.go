package compile

import (
	"regexp"
	"strings"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/claims"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/wgsl"
)

// Model is a document's interface model, for the Claims panel, and the shader
// that draws its quilts and tells its faces and edges apart.
type Model struct {
	*claims.Graph
	Overlay *ModelOverlay `json:"overlay,omitempty"`
	// Error says why there is no overlay, or why the numbers have no values. The
	// document itself compiled.
	Error string `json:"error,omitempty"`
}

// ModelOverlay is the overlay's shader: ovl_shape(p, time, ...), the nearest
// quilt, and ovl_numbers(p, time, index, ...), what claims.Overlay's returns
// carry. Every name it declares starts with ovl_, so it goes into one module with
// the document's own; the host declares gsl_shape and ovl_min.
type ModelOverlay struct {
	WGSL string `json:"wgsl"`
	// Quilts, Claims and Attachments are what its returns are (claims.Overlay): the
	// quilts, the claims twice over, then the attachments.
	Quilts      []string `json:"quilts"`
	Claims      []string `json:"claims"`
	Attachments []string `json:"attachments"`
	// Params are the uniforms ovl_shape and ovl_numbers take after the clock, in
	// order, by the names the document's sliders have.
	Params []string `json:"params"`
}

// readModel is the interface model of a document that has compiled, or nil when
// it has none. shapes are the names of the document's returns.
func readModel(source string, sourcePaths, shapes []string) *Model {
	if !strings.Contains(source, "@quilt") && !strings.Contains(source, "@claim") {
		return nil
	}
	graph, err := claims.Read(source)
	if err != nil {
		return &Model{Graph: claims.NewGraph(), Error: err.Error()}
	}
	if graph == nil {
		return nil
	}
	m := &Model{Graph: graph}
	var opts []assembler.Option
	if len(sourcePaths) > 0 {
		opts = append(opts, assembler.WithSourcePaths(sourcePaths...))
	}
	if err := graph.Evaluate(source, opts...); err != nil {
		m.Error = "the model's numbers have no values: " + err.Error()
	}
	overlay, err := renderOverlay(source, graph, shapes, opts)
	if err != nil {
		m.Error = "the quilts cannot be drawn: " + err.Error()
	}
	m.Overlay = overlay
	return m
}

func renderOverlay(source string, graph *claims.Graph, shapes []string, opts []assembler.Option) (*ModelOverlay, error) {
	text, names, ok := claims.Overlay(source, graph, shapes)
	if !ok {
		return nil, nil
	}
	// With the sliders, so the overlay's uniforms are the document's.
	res, err := assembler.Assemble([]string{text}, append(opts, assembler.WithExtractUI())...)
	if err != nil {
		return nil, err
	}
	render, err := wgsl.Render(text, res.Program)
	if err != nil {
		return nil, err
	}
	out := &ModelOverlay{
		WGSL: overlayNames(render.WGSL), Quilts: names.Quilts, Claims: names.Claims, Attachments: names.Attachments, Params: []string{},
	}
	if m := overlayParams.FindStringSubmatch(out.WGSL); m != nil {
		for _, param := range strings.Split(m[1], ",") {
			if name, _, ok := strings.Cut(param, ":"); ok {
				out.Params = append(out.Params, strings.TrimSpace(name))
			}
		}
	}
	return out, nil
}

var (
	overlayParams = regexp.MustCompile(`fn ovl_shape\(p: vec3<f32>, time: f32((?:, \w+: \w+)*)\)`)
	wgslDeclared  = regexp.MustCompile(`(?m)^(?:fn|struct|alias|const|override|var<\w+>)\s+(\w+)`)
	wgslWord      = regexp.MustCompile(`\b[A-Za-z_]\w*\b`)
)

// overlayNames gives everything a generated module declares a name of its own,
// and gsl_min with it: the document's skips the bodies that are hidden, and the
// overlay's returns are not those bodies.
func overlayNames(module string) string {
	names := map[string]string{"gsl_min": "ovl_min"}
	for _, m := range wgslDeclared.FindAllStringSubmatch(module, -1) {
		names[m[1]] = "ovl_" + m[1]
	}
	names["sdShape"] = "ovl_shape"
	names["gsl_colorField"] = "ovl_numbers"
	return wgslWord.ReplaceAllStringFunc(module, func(word string) string {
		if name, ok := names[word]; ok {
			return name
		}
		return word
	})
}

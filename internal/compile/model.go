package compile

import (
	"errors"
	"regexp"
	"slices"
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

// ModelOverlay is the overlay's shader: ovl_numbers(p, time, index, ...), what
// claims.Overlay's returns carry. Every name it declares starts with ovl_, so it goes
// into one module with the document's own.
type ModelOverlay struct {
	WGSL string `json:"wgsl"`
	// Quilts, Claims and Attachments are what its returns are (claims.Overlay): the
	// quilts, the claims twice over, the attachments, then the quilts again.
	Quilts      []string `json:"quilts"`
	Claims      []string `json:"claims"`
	Attachments []string `json:"attachments"`
	// Flat are the quilts that are planes, which a ray meets once.
	Flat []string `json:"flat"`
	// Params are the uniforms ovl_numbers takes after the index, in order, by the names
	// the document's sliders have.
	Params []string `json:"params"`
}

// readModel is the interface model of a document that has compiled, or nil when
// it has none. shapes are the names of the document's returns.
func readModel(source string, sourcePaths, shapes []string) *Model {
	if !modelAnnotation.MatchString(source) {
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
	// Each is a compile of its own, as long as the document's, so they run together. The
	// overlay's text is taken first, since the other writes on the graph.
	text, names, ok := claims.Overlay(source, graph, shapes)
	valued := make(chan error, 1)
	go func() { valued <- graph.Evaluate(source, opts...) }()
	if ok {
		if m.Overlay, err = renderOverlay(text, names, opts); err != nil {
			m.Error = "the quilts cannot be drawn: " + err.Error()
		}
	}
	if err := <-valued; err != nil && m.Error == "" {
		m.Error = "the model's numbers have no values: " + err.Error()
	}
	return m
}

func renderOverlay(text string, names claims.Returns, opts []assembler.Option) (*ModelOverlay, error) {
	// With the sliders, so the overlay's uniforms are the document's.
	res, err := assembler.Assemble([]string{text}, append(slices.Clone(opts), assembler.WithExtractUI())...)
	if err != nil {
		return nil, err
	}
	render, err := wgsl.Render(text, res.Program)
	if err != nil {
		return nil, err
	}
	module := reached(render.WGSL)
	if wgslNoise.MatchString(module) {
		return nil, errors.New("one of its surfaces reads noise, which only the document has")
	}
	out := &ModelOverlay{
		WGSL: overlayNames(module), Quilts: names.Quilts, Claims: names.Claims, Attachments: names.Attachments, Flat: names.Flat, Params: []string{},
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
	modelAnnotation = regexp.MustCompile(`@(quilt|claim|part)\b`)

	overlayParams = regexp.MustCompile(`fn ovl_numbers\(p: vec3<f32>, time: f32, \w+: u32((?:, \w+: \w+)*)\)`)
	wgslDeclared  = regexp.MustCompile(`(?m)^(?:fn|struct|alias|const|override|var<\w+>)\s+(\w+)`)
	wgslWord      = regexp.MustCompile(`\b[A-Za-z_]\w*\b`)
	wgslNoise     = regexp.MustCompile(`\b` + noiseArg + `\b`)
	wgslFunction  = regexp.MustCompile(`(?ms)^fn (\w+)\(.*?^\}\n?`)
)

// noiseParam is the noise texture, which every function of a module takes when any of
// them reads it, and noiseArg is how it is passed on.
const (
	noiseParam = "noiseTex: texture_3d<f32>"
	noiseArg   = "noiseTex"
)

// reached is a generated module with only the functions gsl_colorField calls.
// A document's finishes are compiled into its overlay though nothing there wears them, and
// they read what only the viewer's main shader has: the size of a pixel, the noise. Where
// none of what is left reads the noise, it is no longer passed along either.
func reached(module string) string {
	spans := wgslFunction.FindAllStringSubmatchIndex(module, -1)
	bodies := map[string]string{}
	for _, at := range spans {
		bodies[module[at[2]:at[3]]] = module[at[0]:at[1]]
	}
	keep := map[string]bool{}
	for next := []string{"gsl_colorField"}; len(next) > 0; {
		name := next[0]
		next = next[1:]
		if keep[name] {
			continue
		}
		keep[name] = true
		for _, word := range wgslWord.FindAllString(bodies[name], -1) {
			if bodies[word] != "" && !keep[word] {
				next = append(next, word)
			}
		}
	}
	var b strings.Builder
	from := 0
	for _, at := range spans {
		b.WriteString(module[from:at[0]])
		if keep[module[at[2]:at[3]]] {
			b.WriteString(module[at[0]:at[1]])
		}
		from = at[1]
	}
	b.WriteString(module[from:])
	out := b.String()

	passed := strings.NewReplacer(", "+noiseParam, "", noiseParam+", ", "", noiseParam, "", ", "+noiseArg+")", ")", "("+noiseArg+")", "()").Replace(out)
	if !wgslNoise.MatchString(passed) {
		return passed
	}
	return out
}

// overlayNames gives everything a generated module declares a name of its own.
func overlayNames(module string) string {
	names := map[string]string{}
	for _, m := range wgslDeclared.FindAllStringSubmatch(module, -1) {
		names[m[1]] = "ovl_" + m[1]
	}
	names["gsl_colorField"] = "ovl_numbers"
	return wgslWord.ReplaceAllStringFunc(module, func(word string) string {
		if name, ok := names[word]; ok {
			return name
		}
		return word
	})
}

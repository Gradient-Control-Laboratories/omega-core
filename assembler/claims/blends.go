package claims

import (
	"fmt"
	"slices"
	"sort"
	"strings"
	"sync"
	"unicode"

	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// A Blend is a way two sides can meet: a pair of library booleans, intersectX
// for a convex edge and unionX for a concave one, that take two fields and then
// the same numbers.
type Blend struct {
	// Name is the X of intersectX with a small first letter: "round".
	Name string `json:"name"`
	// Params names the numbers after the two fields: "radius".
	Params []string `json:"params"`
}

// function is the library boolean for an edge of a claim that is inside all
// of its rows, or any of them.
func (b Blend) function(op string) string {
	suffix := strings.ToUpper(b.Name[:1]) + b.Name[1:]
	if op == opAny {
		return "union" + suffix
	}
	return "intersect" + suffix
}

// blendSizes are the parameter names that are plain numbers sizing a blend. An
// overload that also takes normals, a step count or another blend is a tool for
// writing code with, not a choice in a menu.
var blendSizes = map[string]bool{
	"radius": true, "offset": true, "width": true, "exponent": true, "band": true, "depth": true,
}

// Blends are the library's blends: every X with both an intersectX(a, b, ...)
// and a unionX(a, b, ...) that take the same numbers. They are found in the
// builtin package rather than listed here, so a blend added there is offered.
var Blends = sync.OnceValue(func() []Blend {
	pkg := program.GetStdPackage("builtin")
	if pkg == nil {
		return nil
	}
	sizes := map[string][]string{}
	for _, file := range pkg.Files {
		for _, fnType := range file.FnTypes {
			for _, group := range fnType.Groups {
				for _, fn := range group.Functions {
					if params, ok := pairBlendParams(fn); ok {
						sizes[fnType.Name] = params
					}
				}
			}
		}
	}
	var out []Blend
	for name, params := range sizes {
		suffix, ok := strings.CutPrefix(name, "intersect")
		if !ok || suffix == "" || strings.Join(sizes["union"+suffix], ",") != strings.Join(params, ",") {
			continue
		}
		first := []rune(suffix)
		first[0] = unicode.ToLower(first[0])
		out = append(out, Blend{Name: string(first), Params: params})
	}
	// Round first, as the default; then by how few numbers a blend takes.
	sort.Slice(out, func(i, j int) bool {
		a, b := out[i], out[j]
		if (a.Name == defaultBlend) != (b.Name == defaultBlend) {
			return a.Name == defaultBlend
		}
		if len(a.Params) != len(b.Params) {
			return len(a.Params) < len(b.Params)
		}
		return a.Name < b.Name
	})
	return out
})

const defaultBlend = "round"

// pairBlendParams is the sizes a blend of two fields takes, if fn is one:
// (a, b, size, ...).
func pairBlendParams(fn *program.Function) ([]string, bool) {
	if fn.Deprecated != "" || len(fn.Parameters) < 3 ||
		fn.Parameters[0].Name != "a" || fn.Parameters[1].Name != "b" {
		return nil, false
	}
	var out []string
	for _, p := range fn.Parameters[2:] {
		if !blendSizes[p.Name] {
			return nil, false
		}
		out = append(out, p.Name)
	}
	return out, true
}

func blendNamed(name string) (Blend, bool) {
	for _, b := range Blends() {
		if b.Name == name {
			return b, true
		}
	}
	return Blend{}, false
}

// blendOfSuffix is the blend that intersect and unionX have, by X.
func blendOfSuffix(suffix string) (Blend, bool) {
	if suffix == "" {
		return Blend{}, false
	}
	return blendNamed(strings.ToLower(suffix[:1]) + suffix[1:])
}

// The claim library's booleans, which take an operator (stdlib/claim).
const (
	intersectBlend = "claim.intersectBlend"
	unionBlend     = "claim.unionBlend"
)

// blendCall reads text as the operator a library intersection makes of its numbers
// alone, such as intersectRound(2). Anything else is only its text.
func blendCall(text string) BlendCall {
	text = strings.Join(strings.Fields(text), " ")
	name, args, _ := callOf(text)
	suffix, ok := strings.CutPrefix(name, "intersect")
	blend, found := blendOfSuffix(suffix)
	if !ok || !found || len(args) != len(blend.Params) {
		return BlendCall{Text: text}
	}
	if _, isList := listOf(args[0]); isList {
		return BlendCall{Text: text}
	}
	return newCall(blend, args)
}

// newCall is a library blend with its numbers.
func newCall(b Blend, params []string) BlendCall {
	c := BlendCall{Blend: b.Name}
	for i, p := range params {
		params[i] = strings.TrimSpace(p)
		c.Params = append(c.Params, Number{Text: params[i]})
	}
	c.Text = b.function(opAll) + "(" + strings.Join(params, ", ") + ")"
	return c
}

// checkedCall is a library blend with numbers typed into the panel.
func checkedCall(name string, params []string) (*BlendCall, error) {
	blend, ok := blendNamed(name)
	if !ok {
		return nil, fmt.Errorf("no blend is named %q", name)
	}
	if len(params) != len(blend.Params) {
		return nil, fmt.Errorf("%s takes %s", blend.Name, strings.Join(blend.Params, " and "))
	}
	for _, p := range params {
		if err := checkNumber(p); err != nil {
			return nil, err
		}
	}
	call := newCall(blend, slices.Clone(params))
	return &call, nil
}

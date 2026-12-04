package identifier2

import (
	"fmt"
	"strings"
	"unicode"

	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func Validate(name string) error {
	if err := validateStructure(name); err != nil {
		return err
	}
	if program.IsReservedWord(name) || program.IsPrimitive(name) {
		if name == "auto" {
			return fmt.Errorf("\"auto\" is reserved and only permitted within .box property assignments")
		}
		if name == "atan2" {
			return fmt.Errorf("identifier 'atan2' is a reserved word; use 2-argument atan(y, x) instead")
		}
		return fmt.Errorf("identifier '%s' is a reserved word; try '%s' or another descriptive name", name, suggestRename(name))
	}
	if program.BuiltinNamed(name) != nil {
		return fmt.Errorf("identifier '%s' is a builtin function; try '%s' or another descriptive name", name, suggestRename(name))
	}
	return nil
}

// callReplacements names what to write in place of a reserved name that a
// reader calls expecting the function from another language: the operator
// forms of the comparison and modulo operations, and the GLSL/WGSL
// constructors and casts.
var callReplacements = map[string]string{
	"atan2": "atan(y, x)",

	"add": "a + b (or run 'gsl fix')",
	"sub": "a - b (or run 'gsl fix')",
	"mul": "a * b (or run 'gsl fix')",
	"div": "a / b (or run 'gsl fix')",
	"mod": "a % b (or run 'gsl fix')",
	"neg": "-x (or run 'gsl fix')",
	"and": "a && b (or run 'gsl fix')",
	"or":  "a || b (or run 'gsl fix')",
	"not": "!x (or run 'gsl fix')",

	"eq":     "a == b",
	"ne":     "a != b",
	"gt":     "a > b",
	"ge":     "a >= b",
	"lt":     "a < b",
	"le":     "a <= b",
	"modulo": "a % b",

	"vec2": "a list, [x, y]",
	"vec3": "a list, [x, y, z]",
	"vec4": "a list, [x, y, z, w]",

	"float":  "the value itself: every GSL number is a float",
	"double": "the value itself: every GSL number is a float",
	"f32":    "the value itself: every GSL number is a float",
	"f16":    "the value itself: every GSL number is a float",
	"int":    "floor(x), round(x) or trunc(x)",
	"uint":   "floor(x), round(x) or trunc(x)",
	"i32":    "floor(x), round(x) or trunc(x)",
	"u32":    "floor(x), round(x) or trunc(x)",
}

// ValidateCall validates the name of a called function. Renaming does not
// help a call, so a reserved name is reported as not callable, with what to
// write instead when there is a GSL equivalent.
func ValidateCall(name string) error {
	if err := validateStructure(name); err != nil {
		return err
	}
	if program.IsReservedWord(name) && !program.IsPrimitive(name) {
		msg := fmt.Sprintf("'%s' is a reserved word, not a GSL function", name)
		if alt, ok := callReplacements[name]; ok {
			msg += "; use " + alt
		}
		return fmt.Errorf("%s", msg)
	}
	return Validate(name)
}

// ValidatePackageName validates an import prefix / package name. Unlike
// Validate, it permits names that are reserved words, primitives, or builtins
// — e.g. a package named "map". A package qualifier appears only in
// `pkg.member` position, which the parser distinguishes from a bare `map(...)`
// primitive call (the primitive/builtin check keys off the member name, not
// the prefix), so there is no ambiguity. The structural rules still apply,
// including the reserved gcl_/gsl_ codegen prefixes.
func ValidatePackageName(name string) error {
	return validateStructure(name)
}

func validateStructure(name string) error {
	if name == "" {
		return fmt.Errorf("identifier cannot be empty")
	}
	firstRune := rune(name[0])
	if !unicode.IsLetter(firstRune) && firstRune != '_' {
		return fmt.Errorf("identifier '%s' must start with a letter or underscore", name)
	}
	for i, r := range name {
		if !unicode.IsLetter(r) && !unicode.IsDigit(r) && r != '_' {
			return fmt.Errorf("identifier '%s' contains invalid character '%c' at position %d", name, r, i)
		}
	}
	if strings.HasPrefix(name, "gcl_") {
		return fmt.Errorf("identifier '%s' cannot start with the reserved prefix 'gcl_'", name)
	}
	if strings.Contains(name, "_gcl") {
		return fmt.Errorf("identifier '%s' cannot contain the reserved substring '_gcl'", name)
	}
	if strings.HasPrefix(name, "gsl_") {
		return fmt.Errorf("identifier '%s' cannot start with the reserved prefix 'gsl_'", name)
	}
	if strings.Contains(name, "_gsl") {
		return fmt.Errorf("identifier '%s' cannot contain the reserved substring '_gsl'", name)
	}
	return nil
}

// suggestRename returns a concrete replacement for a reserved or builtin
// name. The map covers names we've watched the LLM repeatedly trip on;
// anything else falls through to a trailing-underscore form so the model
// always has *something* concrete to copy in the follow-up turn.
func suggestRename(name string) string {
	if alt, ok := commonRenames[name]; ok {
		return alt
	}
	return name + "_"
}

var commonRenames = map[string]string{
	// Future-GSL keywords the model often grabs as the obvious noun.
	"shape":    "myShape",
	"out":      "result",
	"oneof":    "choice",
	"closest":  "nearest",
	"furthest": "farthest",

	// Builtin functions / primitives that read as nice nouns.
	"length":    "lenVal",
	"distance":  "dist",
	"dot":       "dotVal",
	"cross":     "crossVec",
	"normalize": "normVec",
	"clamp":     "clamped",
	"mix":       "mixVal",
	"step":      "stepVal",
	"sign":      "signVal",
	"min":       "minVal",
	"max":       "maxVal",
	"abs":       "absVal",
	"floor":     "floorVal",
	"ceil":      "ceilVal",
	"round":     "rounded",
	"sqrt":      "sqrtVal",
	"square":    "sq",
	"pow":       "powVal",
	"exp":       "expVal",
	"ln":        "lnVal",
	"sin":       "sinVal",
	"cos":       "cosVal",
	"tan":       "tanVal",
	"asin":      "asinVal",
	"acos":      "acosVal",
	"atan":      "atanVal",
	"mesh":      "meshOut",
	"remap":     "remapped",

	// Globals.
	"time": "t",
	"p":    "pt",

	// Type tags from WGSL/Rust/etc.
	"f32": "value",
	"f16": "halfVal",
	"u8":  "byteVal",
	"u32": "uintVal",
	"i32": "intVal",
	"i64": "longVal",
}

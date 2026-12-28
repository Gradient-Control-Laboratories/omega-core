package preamble

import (
	"strings"
	"testing"
)

// A function marked @deprecated on the line above it is still documented: the
// annotation sits between the doc comment and the declaration, and the
// library pages read past it.
func TestLookupDocumentsDeprecatedFunctions(t *testing.T) {
	for _, tc := range []struct {
		name string
		want []string
	}{
		{"domain.rotateXY", []string{"### `domain`", "`rotateXY(v, angle)`", "Deprecated"}},
		{"domain.eulerAngles", []string{"`eulerAngles(v, angles)`", "Deprecated"}},
		{"matrix.compose", []string{"`compose(position, euler)`", "`compose(position, euler, scale)`"}},
		{"matrix.rotation", []string{"`rotation(spin, orient)`", "`rotation(axisOrigin, axisDirection, angle)`"}},
	} {
		got, err := Lookup(tc.name)
		if err != nil {
			t.Errorf("Lookup(%q): %v", tc.name, err)
			continue
		}
		for _, w := range tc.want {
			if !strings.Contains(got, w) {
				t.Errorf("Lookup(%q) lacks %q", tc.name, w)
			}
		}
		if strings.Contains(got, "@deprecated") {
			t.Errorf("Lookup(%q) shows the annotation in a signature:\n%s", tc.name, got)
		}
	}
}

func TestIsAnnotationLine(t *testing.T) {
	for line, want := range map[string]bool{
		`@deprecated("use transform.rotateZ(shape, angle)")`:  true,
		`@deprecated("use x") // soon`:                        true,
		`@treatment turned(baseMaterial, @color baseColor) {`: false,
		`@material brass() {`:                                 false,
		`@finish matte = make(0.9, 0, 1.5);`:                  false,
		`rotateXY(v, angle) {`:                                false,
		`  @deprecated("indented, so not a top-level line")`:  false,
	} {
		if got := isAnnotationLine(line); got != want {
			t.Errorf("isAnnotationLine(%q) = %v, want %v", line, got, want)
		}
	}
}

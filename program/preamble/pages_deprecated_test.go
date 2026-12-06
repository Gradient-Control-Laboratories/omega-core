package preamble

import (
	"strings"
	"testing"
)

// The library pages show what to use. A function marked @deprecated is left
// out of them, and out of a search, while its replacement stays.
func TestLibraryPagesOmitDeprecatedFunctions(t *testing.T) {
	gone := []string{
		"`rotateXY(v, angle)`", "`eulerAngles(v, angles)`", "`patternPolarXY(count)`",
		"`remapCylindrical(circumference)`", "`checkerXY(cellSize)`\n\n  Deprecated",
		"`rotationEuler(angles)`", "`compose(position, euler)`", "`rotation(spin, orient)`",
		"`gradientBump4(size, timeScale)`", "`openProfileXY(points)`",
		"`bcc(cellSize, beamRadius)`",
	}
	kept := []string{
		"`rotateAxis(v, axisOrigin, axisDirection, angle)`", "`repeatPolarXY(count)`",
		"`unrollCylinderZ(circumference)`", "`rotation(axisOrigin, axisDirection, angle)`",
		"`gradientTimeBump(size, timeScale)`", "`profileOpenXY(points)`", "`checkerXY(cellSize)`",
	}
	for name, text := range map[string]string{
		"LibrariesDescriptiveText": LibrariesDescriptiveText(),
		"LibraryPagesText":         LibraryPagesText(),
	} {
		for _, g := range gone {
			if strings.Contains(text, g) {
				t.Errorf("%s still documents the deprecated %s", name, g)
			}
		}
		for _, k := range kept {
			if !strings.Contains(text, k) {
				t.Errorf("%s lacks %s", name, k)
			}
		}
		if strings.Contains(text, "@deprecated") {
			t.Errorf("%s shows an annotation", name)
		}
	}

	if hits := Grep("patternPolarXY"); hits != "" {
		t.Errorf("a search finds the deprecated patternPolarXY:\n%s", hits)
	}
	if hits := Grep("repeatPolarXY"); !strings.Contains(hits, "repeatPolarXY") {
		t.Errorf("a search does not find repeatPolarXY:\n%s", hits)
	}
}

// One overload of a name can be retired while the others stay: the pages keep
// the current overloads of that name.
func TestLibraryEntriesOmitOnlyTheDeprecatedOverload(t *testing.T) {
	src := "/// Turn about an axis.\nturn(v, axis, angle) {\n  return v;\n}\n\n" +
		"/// Deprecated: use turn(v, axis, angle).\n@deprecated(\"use turn(v, axis, angle)\")\nturn(v, angle) {\n  return v;\n}\n\n" +
		"/// Stays.\nkeep(v) {\n  return v;\n}\n"
	got := extractLibraryEntries(src)
	var sigs []string
	for _, d := range got.preamble {
		sigs = append(sigs, d.signature)
	}
	if strings.Join(sigs, "; ") != "turn(v, axis, angle); keep(v)" {
		t.Errorf("got %q", sigs)
	}
	all := extractAllLibraryEntries(src)
	if len(all.preamble) != 3 {
		t.Errorf("extractAllLibraryEntries kept %d entries, want 3", len(all.preamble))
	}
}

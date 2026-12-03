package preamble

import (
	"strings"
	"testing"
)

// LibraryPagesText gives builtin one section per .gsl file, in package.yaml's
// order, and every other package its single section, as
// LibrariesDescriptiveText does.
func TestLibraryPagesText_BuiltinPerFile(t *testing.T) {
	out := LibraryPagesText()
	if strings.Contains(out, "### `builtin`\n") {
		t.Errorf("builtin should be split per file, not one section")
	}
	pages := []string{
		"### `builtin/base`",
		"### `builtin/booleans_basic`",
		"### `builtin/booleans_advanced`",
		"### `builtin/util`",
		"### `builtin/offsets`",
		"### `builtin/2d`",
		"### `builtin/3d`",
		"### `builtin/quad_bezier_curves`",
		"### `builtin/sweep`",
		"### `builtin/conics`",
	}
	last := -1
	for _, page := range pages {
		i := strings.Index(out, page+"\n")
		if i < 0 {
			t.Errorf("missing %s", page)
			continue
		}
		if i < last {
			t.Errorf("%s out of package.yaml order", page)
		}
		last = i
	}
	// Constants stay with the file that declares them.
	base := out[strings.Index(out, "### `builtin/base`"):strings.Index(out, "### `builtin/booleans_basic`")]
	if !strings.Contains(base, "**`pi = atan(1) * 4`**") {
		t.Errorf("pi not on the builtin/base page")
	}
	basic := out[strings.Index(out, "### `builtin/booleans_basic`"):strings.Index(out, "### `builtin/booleans_advanced`")]
	advanced := out[strings.Index(out, "### `builtin/booleans_advanced`"):strings.Index(out, "### `builtin/util`")]
	for _, name := range []string{"intersectSharp", "unionRound", "differenceLp", "intersectExponential", "unionChamfer", "intersectChamferRound", "differenceChamferBlend"} {
		if !strings.Contains(basic, "`"+name+"`") && !strings.Contains(basic, "`"+name+"(") {
			t.Errorf("%s not on the builtin/booleans_basic page", name)
		}
	}
	for _, name := range []string{"nested", "intersectRoundExact", "unionRoundExactSteps", "intersectChamferNormalized", "intersectChamferSetbacks", "edgeDistance", "intersectRvachev", "differenceRvachev"} {
		if !strings.Contains(advanced, "`"+name+"`") && !strings.Contains(advanced, "`"+name+"(") {
			t.Errorf("%s not on the builtin/booleans_advanced page", name)
		}
		if strings.Contains(basic, "`"+name+"(") {
			t.Errorf("%s also on the builtin/booleans_basic page", name)
		}
	}
	for _, other := range []string{"### `lattice`\n", "### `lattice/beam`\n", "### `material/bulk/metal`\n", "### `ease`\n"} {
		if !strings.Contains(out, other) {
			t.Errorf("missing %q", strings.TrimSpace(other))
		}
	}
}

// Every package section of LibrariesDescriptiveText appears verbatim in
// LibraryPagesText but builtin's, so the two differ only in builtin's split.
func TestLibraryPagesText_OtherPackagesUnchanged(t *testing.T) {
	full := LibrariesDescriptiveText()
	pages := LibraryPagesText()
	for _, sec := range strings.Split(full, "\n### `")[1:] {
		if strings.HasPrefix(sec, "builtin`") {
			continue
		}
		if !strings.Contains(pages, "\n### `"+sec) {
			t.Errorf("section %q differs", strings.SplitN(sec, "`", 2)[0])
		}
	}
}

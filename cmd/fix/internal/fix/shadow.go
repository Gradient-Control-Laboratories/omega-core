package fix

import (
	"fmt"
	"strings"
)

// bareNameLine returns the 1-based line of the first use of name as a bare
// identifier, outside comments and strings. A qualifier (name.member) and a
// member (x.name) are not bare: they are how a package is reached, not a
// binding that hides it.
func bareNameLine(src string, toks []gslToken, name string) (int, bool) {
	for i, t := range toks {
		if t.kind != tokIdent || t.text != name {
			continue
		}
		if i+1 < len(toks) && toks[i+1].kind == tokDot && toks[i+1].start == t.end {
			continue
		}
		if i > 0 && toks[i-1].kind == tokDot && toks[i-1].end == t.start {
			continue
		}
		return 1 + strings.Count(src[:t.start], "\n"), true
	}
	return 0, false
}

// shadowNote reports that a fixer left the file unchanged because rewriting
// its references to newPrefix would land on a name the file already binds: a
// call through a variable named like a package is not a call into the package.
func shadowNote(fixer, oldPrefix, newPrefix string, line int) Note {
	return Note{
		Line: line,
		Message: fmt.Sprintf(
			"the %s fixer left this file unchanged: %s.* now lives in the %s package, and this file uses the name %q for something else, which would hide it. Rename that, then run gsl fix again",
			fixer, oldPrefix, newPrefix, newPrefix),
	}
}

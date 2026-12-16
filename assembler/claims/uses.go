package claims

import (
	"regexp"
	"slices"
	"strings"
)

// A Use is a place a quilt is used: a statement of the document that names it, or a
// fastener that stands on the datum it shows.
type Use struct {
	// Name is what the statement makes, as it is written: a variable, a property of one
	// such as jaw.material, a function, or "return". For an annotation it is the
	// Attachment's.
	Name string `json:"name"`
	Line int    `json:"line"`
	// Kind is what that is in the model: "quilt", "attachment", "fastener" or a Claim's
	// role, and "" for what is not in it.
	Kind string `json:"kind"`
	// Into is what of the model comes of one that is not in it, through any others that
	// are not.
	Into []string `json:"into,omitempty"`
}

const (
	useAttachment = "attachment"
	useFastener   = "fastener"
)

// A statement is one of a document's own: what it makes, and all that it reads.
type statement struct {
	target string
	// names are the variables it makes or, of jaw.material, has a property of.
	names []string
	// text is what it reads: the far side of its equals sign, or a function's body.
	text string
	line int
}

var functionHead = regexp.MustCompile(`^([A-Za-z_]\w*)\s*\(`)

// statementsOf are the statements of a document, its comments blanked. Annotations
// are passed over.
func statementsOf(blank string) []statement {
	var out []statement
	for at := 0; at < len(blank); {
		if strings.IndexByte(" \t\r\n;", blank[at]) >= 0 {
			at++
			continue
		}
		if blank[at] == '@' {
			for at++; at < len(blank) && isWord(blank[at]); at++ {
			}
			if rest := strings.TrimLeft(blank[at:], " \t"); strings.HasPrefix(rest, "(") {
				open := len(blank) - len(rest)
				end := closes(blank, open)
				if end < 0 {
					return out
				}
				at = end + 1
			}
			continue
		}
		s := statement{line: strings.Count(blank[:at], "\n") + 1}
		if m := functionHead.FindStringSubmatchIndex(blank[at:]); m != nil {
			// A function ends with its body and has no semicolon.
			if end := closes(blank, at+m[1]-1); end >= 0 {
				if rest := strings.TrimLeft(blank[end+1:], " \t\r\n"); strings.HasPrefix(rest, "{") {
					open := len(blank) - len(rest)
					if last := closes(blank, open); last >= 0 {
						s.target = blank[at+m[2] : at+m[3]]
						s.names = []string{s.target}
						s.text = withoutParams(blank[open:last+1], blank[at+m[1]:end])
						out = append(out, s)
						at = last + 1
						continue
					}
				}
			}
		}
		end := statementEnd(blank, at)
		if end < 0 {
			return out
		}
		text := blank[at:end]
		at = end + 1
		if rest, ok := strings.CutPrefix(text, "return"); ok && (rest == "" || !isWord(rest[0])) {
			s.target, s.text = "return", rest
			out = append(out, s)
			continue
		}
		eq := strings.IndexByte(text, '=')
		if eq < 0 {
			continue // an import
		}
		for _, name := range splitArgs(text[:eq]) {
			owner, _, _ := strings.Cut(name, ".")
			s.names = append(s.names, strings.TrimSpace(owner))
		}
		s.target, s.text = oneLine(text[:eq]), text[eq+1:]
		out = append(out, s)
	}
	return out
}

// withoutParams is a function's body with its parameters' names blanked: there they are
// not the document's variables.
func withoutParams(body, params string) string {
	for _, p := range splitArgs(params) {
		if identifier.MatchString(p) {
			body = regexp.MustCompile(`\b`+p+`\b`).ReplaceAllString(body, "0")
		}
	}
	return body
}

// reads reports whether the statement reads a variable.
func (s statement) reads(name string) bool {
	for _, m := range word.FindAllStringIndex(s.text, -1) {
		if s.text[m[0]:m[1]] == name && !strings.HasSuffix(strings.TrimRight(s.text[:m[0]], " \t\r\n"), ".") {
			return true
		}
	}
	return false
}

// kindOf is what a name is in the model, as a Use has it.
func (g *Graph) kindOf(name string) string {
	if c := g.claim(name); c != nil {
		return c.Role
	}
	if g.fastener(name) != nil {
		return useFastener
	}
	return g.kind(name)
}

// usesOf are the places a surface is used, as the document has them.
func (g *Graph) usesOf(name string, all []statement) []Use {
	out := []Use{}
	for _, s := range all {
		if !s.reads(name) {
			continue
		}
		u := Use{Name: s.target, Line: s.line, Kind: g.kindOf(s.target)}
		if u.Kind == "" {
			u.Into = g.into(s, all, map[string]bool{name: true})
		}
		out = append(out, u)
	}
	for _, a := range g.Attachments {
		if a.Surfaces[0].Name == name || a.Surfaces[1].Name == name {
			out = append(out, Use{Name: a.Name, Line: a.Line, Kind: useAttachment})
		}
	}
	for _, f := range g.Fasteners {
		if slices.Contains(f.Quilts, name) && !slices.ContainsFunc(out, func(u Use) bool { return u.Name == f.Name }) {
			out = append(out, Use{Name: f.Name, Line: f.Line, Kind: useFastener})
		}
	}
	slices.SortStableFunc(out, func(a, b Use) int { return a.Line - b.Line })
	return out
}

// into is what of the model a statement's variables end up in. seen are the ones
// already followed.
func (g *Graph) into(s statement, all []statement, seen map[string]bool) []string {
	var out []string
	add := func(names ...string) {
		for _, n := range names {
			if !slices.Contains(out, n) {
				out = append(out, n)
			}
		}
	}
	for _, name := range s.names {
		if seen[name] {
			continue
		}
		seen[name] = true
		if g.kindOf(name) != "" {
			add(name)
			continue
		}
		for _, next := range all {
			if next.reads(name) {
				add(g.into(next, all, seen)...)
			}
		}
	}
	return out
}

package claims

import (
	"regexp"
	"strings"
)

// The panel edits a document's text, so the claims are read from it: an AST
// keeps neither the parentheses nor the spelling of an offset such as
// `seam / 2`, which a rewritten claim has to give back as it was. The document
// has compiled by then, so the splitting below only has to be right for
// well-formed GSL.

// blankComments replaces comments and the contents of strings with spaces,
// keeping every offset, so a bracket or a semicolon inside one is not syntax.
func blankComments(src string) string {
	out := []byte(src)
	for i := 0; i < len(out); i++ {
		switch {
		case out[i] == '"':
			for i++; i < len(out) && out[i] != '"' && out[i] != '\n'; i++ {
				if out[i] == '\\' && i+1 < len(out) {
					out[i] = ' '
					i++
				}
				out[i] = ' '
			}
		case out[i] == '/' && i+1 < len(out) && out[i+1] == '/':
			for ; i < len(out) && out[i] != '\n'; i++ {
				out[i] = ' '
			}
		}
	}
	return string(out)
}

// statementEnd is the offset of the semicolon that ends the statement starting
// at from, or -1.
func statementEnd(blank string, from int) int {
	depth := 0
	for i := from; i < len(blank); i++ {
		switch blank[i] {
		case '(', '[', '{':
			depth++
		case ')', ']', '}':
			depth--
		case ';':
			if depth == 0 {
				return i
			}
		}
	}
	return -1
}

// returnStatement is the span of the document's own return, from the keyword
// through the semicolon.
func returnStatement(blank string) (start, end int, ok bool) {
	depth := 0
	start = -1
	for i := 0; i < len(blank); i++ {
		switch blank[i] {
		case '(', '[', '{':
			depth++
		case ')', ']', '}':
			depth--
		case 'r':
			if depth == 0 && strings.HasPrefix(blank[i:], "return") &&
				(i == 0 || !isWord(blank[i-1])) && (i+6 >= len(blank) || !isWord(blank[i+6])) {
				start = i
			}
		}
	}
	if start < 0 {
		return 0, 0, false
	}
	end = statementEnd(blank, start)
	if end < 0 {
		return 0, 0, false
	}
	return start, end + 1, true
}

func isWord(c byte) bool {
	return c == '_' || ('0' <= c && c <= '9') || ('a' <= c && c <= 'z') || ('A' <= c && c <= 'Z')
}

// splitArgs splits s at its top-level commas, dropping an empty last part (a
// trailing comma).
func splitArgs(s string) []string {
	var out []string
	depth, from := 0, 0
	for i := 0; i < len(s); i++ {
		switch s[i] {
		case '(', '[', '{':
			depth++
		case ')', ']', '}':
			depth--
		case ',':
			if depth == 0 {
				out = append(out, strings.TrimSpace(s[from:i]))
				from = i + 1
			}
		}
	}
	if last := strings.TrimSpace(s[from:]); last != "" {
		out = append(out, last)
	}
	return out
}

// closes is the offset of the bracket that closes the one at open, or -1.
func closes(s string, open int) int {
	depth := 0
	for i := open; i < len(s); i++ {
		switch s[i] {
		case '(', '[', '{':
			depth++
		case ')', ']', '}':
			depth--
			if depth == 0 {
				return i
			}
		}
	}
	return -1
}

// unwrap drops the parentheses around all of s.
func unwrap(s string) string {
	s = strings.TrimSpace(s)
	for strings.HasPrefix(s, "(") && closes(s, 0) == len(s)-1 {
		s = strings.TrimSpace(s[1 : len(s)-1])
	}
	return s
}

var callHead = regexp.MustCompile(`^([A-Za-z_]\w*(?:\s*\.\s*[A-Za-z_]\w*)?)\s*\(`)

// callOf reads s as one call: its name and its arguments.
func callOf(s string) (name string, args []string, ok bool) {
	s = unwrap(s)
	m := callHead.FindStringSubmatchIndex(s)
	if m == nil || closes(s, m[1]-1) != len(s)-1 {
		return "", nil, false
	}
	return strings.ReplaceAll(s[m[2]:m[3]], " ", ""), splitArgs(s[m[1] : len(s)-1]), true
}

// listOf reads s as one list literal: its elements.
func listOf(s string) ([]string, bool) {
	s = unwrap(s)
	if !strings.HasPrefix(s, "[") || closes(s, 0) != len(s)-1 {
		return nil, false
	}
	return splitArgs(s[1 : len(s)-1]), true
}

// A term is one of the things a sum adds or, with neg, takes away.
type term struct {
	neg  bool
	text string
}

var exponent = regexp.MustCompile(`(^|[^\w.])[0-9.]+[eE]$`)

// termsOf splits s at its top-level plus and minus signs. An expression whose
// outermost operator binds more loosely than those (a comparison, a ternary) is
// one term.
func termsOf(s string) []term {
	s = unwrap(s)
	var out []term
	depth, from := 0, 0
	neg := false
	operand := false // an operand has been read since the last operator
	flush := func(to int) {
		if text := strings.TrimSpace(s[from:to]); text != "" {
			out = append(out, term{neg, text})
		}
	}
	for i := 0; i < len(s); i++ {
		c := s[i]
		switch {
		case c == '(' || c == '[' || c == '{':
			depth++
		case c == ')' || c == ']' || c == '}':
			depth--
			operand = true
		case depth > 0 || c == ' ' || c == '\t' || c == '\n' || c == '\r':
		case c == '?' || c == ':' || c == '<' || c == '>' || c == '=' || c == '&' || c == '|' || c == '!':
			return []term{{text: s}}
		case c == '*' || c == '/' || c == '%':
			operand = false
		case c == '+' || c == '-':
			if exponent.MatchString(s[from:i]) {
				continue
			}
			if operand {
				flush(i)
				neg, from, operand = c == '-', i+1, false
			} else if strings.TrimSpace(s[from:i]) == "" {
				neg, from = neg != (c == '-'), i+1
			}
		default:
			operand = true
		}
	}
	flush(len(s))
	return out
}

// sumText writes terms as an expression of their own; no terms is "0".
func sumText(terms []term) string {
	if len(terms) == 0 {
		return "0"
	}
	var b strings.Builder
	for i, t := range terms {
		switch {
		case i == 0 && t.neg:
			b.WriteString("-")
		case i > 0 && t.neg:
			b.WriteString(" - ")
		case i > 0:
			b.WriteString(" + ")
		}
		b.WriteString(t.text)
	}
	return b.String()
}

func negated(terms []term) []term {
	out := make([]term, len(terms))
	for i, t := range terms {
		out[i] = term{!t.neg, t.text}
	}
	return out
}

// offsetTerms reads an offset typed into the panel; a zero adds nothing.
func offsetTerms(s string) []term {
	var out []term
	for _, t := range termsOf(s) {
		if strings.Trim(t.text, "0.") == "" {
			continue
		}
		out = append(out, t)
	}
	return out
}

package fix

import (
	"strings"
)

var logicalFixer = Fixer{
	Name: "logical",
	Doc:  "replace legacy not(...), and(...), and or(...) calls with !, &&, and || operators",
	Help: `The logical fixer replaces legacy functional logical calls "not(x)",
"and(a, b, ...)", and "or(a, b, ...)" with GSL's "!", "&&", and "||"
operators, adding parentheses only where required to preserve operator
precedence and GSL grammar rules.

Before:
  mask = not(and(p.x > 0, or(p.y > 0, p.z > 0)));

After:
  mask = !(p.x > 0 && (p.y > 0 || p.z > 0));
`,
	Apply: applyLogicalFix,
}

// Operator precedence levels for parenthesization when rewriting functional
// logical calls. Kept local so cmd/fix does not depend on backend codegen
// (internal/build); keep in sync with parser/internal/parser2/grammar.go and
// internal/build/expression.go (build.Precedence).
const (
	precNone           = 0
	precTernary        = 1 // ? :, @annotation expr
	precOr             = 2 // ||
	precAnd            = 3 // &&
	precEquality       = 4 // ==, !=
	precComparison     = 5 // <, <=, >, >=, <=>
	precAdditive       = 6 // +, - (binary)
	precMultiplicative = 7 // *, /, %
	precPrefix         = 8 // !, - (unary)
	precPostfix        = 9 // .field, [index]
	precPrimary        = 10
)

type tokKind uint8

const (
	logicalTokIdent tokKind = iota
	tokNumber
	logicalTokString
	tokPunct
	tokLineComment
	tokBlockComment
)

type token struct {
	Kind  tokKind
	Start int
	End   int
	Text  string
}

type replacement struct {
	Start int
	End   int
	Text  string
}

type logicalCall struct {
	Name       string
	CallIdx    int // index in codeToks of "not" / "and" / "or"
	OpenIdx    int // index in codeToks of "("
	CloseIdx   int // index in codeToks of matching ")"
	Args       [][2]int
	RawArgSpan [][2]int // byte span [slotStart, slotEnd] for each arg inside "(" ... ")"
}

func applyLogicalFix(src string) (string, bool, error) {
	if !containsLogicalIdentCandidate(src) {
		return src, false, nil
	}

	useCRLF := strings.Contains(src, "\r\n")
	curr := src
	if useCRLF {
		curr = strings.ReplaceAll(src, "\r\n", "\n")
	}

	anyChanged := false
	const maxPasses = 128
	for range maxPasses {
		allToks := tokenizeGSL(curr)
		codeToks := extractCodeTokens(allToks)
		calls := findValidLogicalCalls(codeToks)
		if len(calls) == 0 {
			break
		}

		leafCalls := filterInnermostCalls(calls)
		if len(leafCalls) == 0 {
			break
		}

		reps := make([]replacement, 0, len(leafCalls))
		for _, c := range leafCalls {
			rewritten := formatLogicalCall(curr, allToks, codeToks, c)
			reps = append(reps, replacement{
				Start: codeToks[c.CallIdx].Start,
				End:   codeToks[c.CloseIdx].End,
				Text:  rewritten,
			})
		}

		next := applyReplacements(curr, reps)
		if next == curr {
			break
		}
		curr = next
		anyChanged = true
	}

	if !anyChanged {
		return src, false, nil
	}
	if useCRLF {
		curr = strings.ReplaceAll(curr, "\n", "\r\n")
	}
	return curr, curr != src, nil
}

func containsLogicalIdentCandidate(s string) bool {
	return strings.Contains(s, "not") || strings.Contains(s, "and") || strings.Contains(s, "or")
}

func tokenizeGSL(src string) []token {
	var toks []token
	n := len(src)
	i := 0
	for i < n {
		ch := src[i]
		if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
			i++
			continue
		}

		// Line comment
		if ch == '/' && i+1 < n && src[i+1] == '/' {
			start := i
			i += 2
			for i < n && src[i] != '\n' && src[i] != '\r' {
				i++
			}
			toks = append(toks, token{Kind: tokLineComment, Start: start, End: i, Text: src[start:i]})
			continue
		}

		// Block comment
		if ch == '/' && i+1 < n && src[i+1] == '*' {
			start := i
			i += 2
			for i < n {
				if src[i] == '*' && i+1 < n && src[i+1] == '/' {
					i += 2
					break
				}
				i++
			}
			toks = append(toks, token{Kind: tokBlockComment, Start: start, End: i, Text: src[start:i]})
			continue
		}

		// String literal
		if ch == '"' {
			start := i
			i++
			for i < n {
				if src[i] == '\\' && i+1 < n {
					i += 2
					continue
				}
				if src[i] == '"' {
					i++
					break
				}
				i++
			}
			toks = append(toks, token{Kind: logicalTokString, Start: start, End: i, Text: src[start:i]})
			continue
		}

		// Number literal (int or float, with optional scientific exponent)
		if isDigit(ch) || (ch == '.' && i+1 < n && isDigit(src[i+1])) {
			start := i
			for i < n && isDigit(src[i]) {
				i++
			}
			if i < n && src[i] == '.' {
				i++
				for i < n && isDigit(src[i]) {
					i++
				}
			}
			if i < n && (src[i] == 'e' || src[i] == 'E') {
				exp := i + 1
				if exp < n && (src[exp] == '+' || src[exp] == '-') {
					exp++
				}
				if exp < n && isDigit(src[exp]) {
					i = exp + 1
					for i < n && isDigit(src[i]) {
						i++
					}
				}
			}
			toks = append(toks, token{Kind: tokNumber, Start: start, End: i, Text: src[start:i]})
			continue
		}

		// Identifier
		if isIdentStart(ch) {
			start := i
			i++
			for i < n && isIdentCont(src[i]) {
				i++
			}
			toks = append(toks, token{Kind: logicalTokIdent, Start: start, End: i, Text: src[start:i]})
			continue
		}

		// 3-character comparator
		if i+3 <= n && src[i:i+3] == "<=>" {
			toks = append(toks, token{Kind: tokPunct, Start: i, End: i + 3, Text: "<=>"})
			i += 3
			continue
		}

		// 2-character operators
		if i+2 <= n {
			two := src[i : i+2]
			switch two {
			case "||", "&&", "==", "!=", "<=", ">=":
				toks = append(toks, token{Kind: tokPunct, Start: i, End: i + 2, Text: two})
				i += 2
				continue
			}
		}

		// Single-character punctuation/operator
		toks = append(toks, token{Kind: tokPunct, Start: i, End: i + 1, Text: src[i : i+1]})
		i++
	}
	return toks
}

func extractCodeTokens(allToks []token) []token {
	out := make([]token, 0, len(allToks))
	for _, t := range allToks {
		if t.Kind == tokLineComment || t.Kind == tokBlockComment {
			continue
		}
		out = append(out, t)
	}
	return out
}

func findValidLogicalCalls(codeToks []token) []logicalCall {
	var calls []logicalCall
	n := len(codeToks)
	for i := range n {
		tok := codeToks[i]
		if tok.Kind != logicalTokIdent {
			continue
		}
		if tok.Text != "not" && tok.Text != "and" && tok.Text != "or" {
			continue
		}
		// Must be followed immediately by "("
		if i+1 >= n || codeToks[i+1].Kind != tokPunct || codeToks[i+1].Text != "(" {
			continue
		}
		// Skip qualified calls (`pkg.not(...)`) and annotations (`@not(...)`)
		if i > 0 && codeToks[i-1].Kind == tokPunct && (codeToks[i-1].Text == "." || codeToks[i-1].Text == "@") {
			continue
		}

		openIdx := i + 1
		closeIdx := findMatchingCloseParen(codeToks, openIdx)
		if closeIdx < 0 {
			continue
		}

		// Skip function declarations (`not(x) { return x; }`)
		if closeIdx+1 < n && codeToks[closeIdx+1].Kind == tokPunct && codeToks[closeIdx+1].Text == "{" {
			continue
		}

		args, rawSpans, ok := splitCallArguments(codeToks, openIdx, closeIdx)
		if !ok {
			continue
		}

		switch tok.Text {
		case "not":
			if len(args) != 1 {
				continue
			}
		case "and", "or":
			if len(args) < 2 || len(args) > 100 {
				continue
			}
		}

		calls = append(calls, logicalCall{
			Name:       tok.Text,
			CallIdx:    i,
			OpenIdx:    openIdx,
			CloseIdx:   closeIdx,
			Args:       args,
			RawArgSpan: rawSpans,
		})
	}
	return calls
}

func findMatchingCloseParen(codeToks []token, openIdx int) int {
	depth := 0
	for i := openIdx; i < len(codeToks); i++ {
		if codeToks[i].Kind != tokPunct {
			continue
		}
		switch codeToks[i].Text {
		case "(", "[", "{":
			depth++
		case ")", "]", "}":
			depth--
			if depth == 0 {
				if codeToks[i].Text == ")" {
					return i
				}
				return -1
			}
			if depth < 0 {
				return -1
			}
		}
	}
	return -1
}

// splitCallArguments splits codeToks[openIdx+1 : closeIdx] into top-level argument
// token index pairs [firstIdx, lastIdx] (inclusive) and raw byte slot spans.
// Returns ok=false if any non-trailing argument is empty.
func splitCallArguments(codeToks []token, openIdx, closeIdx int) ([][2]int, [][2]int, bool) {
	if openIdx+1 == closeIdx {
		return nil, nil, true
	}

	var args [][2]int
	var rawSpans [][2]int
	depth := 0
	argStartIdx := openIdx + 1
	slotStartByte := codeToks[openIdx].End

	for i := openIdx + 1; i < closeIdx; i++ {
		if codeToks[i].Kind == tokPunct {
			switch codeToks[i].Text {
			case "(", "[", "{":
				depth++
			case ")", "]", "}":
				depth--
				if depth < 0 {
					return nil, nil, false
				}
			case ",":
				if depth == 0 {
					if i == argStartIdx {
						// Empty argument before comma, e.g. `and(, b)` or `and(a, , b)`.
						return nil, nil, false
					}
					args = append(args, [2]int{argStartIdx, i - 1})
					rawSpans = append(rawSpans, [2]int{slotStartByte, codeToks[i].Start})
					argStartIdx = i + 1
					slotStartByte = codeToks[i].End
				}
			}
		}
	}
	if depth != 0 {
		return nil, nil, false
	}

	// Trailing comma is allowed in GSL (`and(a, b,)`).
	if argStartIdx < closeIdx {
		args = append(args, [2]int{argStartIdx, closeIdx - 1})
		rawSpans = append(rawSpans, [2]int{slotStartByte, codeToks[closeIdx].Start})
	}

	return args, rawSpans, true
}

func filterInnermostCalls(calls []logicalCall) []logicalCall {
	out := make([]logicalCall, 0, len(calls))
	for i, c := range calls {
		hasNested := false
		for j, other := range calls {
			if i == j {
				continue
			}
			if other.CallIdx > c.OpenIdx && other.CloseIdx < c.CloseIdx {
				hasNested = true
				break
			}
		}
		if !hasNested {
			out = append(out, c)
		}
	}
	return out
}

func formatLogicalCall(src string, allToks, codeToks []token, c logicalCall) string {
	openByte := codeToks[c.OpenIdx].End
	closeByte := codeToks[c.CloseIdx].Start
	hasComments := hasCommentInSpan(allToks, openByte, closeByte)

	var expr string
	var myPrec int

	switch c.Name {
	case "not":
		myPrec = precPrefix
		argRange := c.Args[0]
		argToks := codeToks[argRange[0] : argRange[1]+1]
		if hasComments {
			rawEnd := c.RawArgSpan[0][1]
			rawInner := src[openByte:rawEnd]
			if endsWithLineComment(allToks, openByte, rawEnd) && !strings.HasSuffix(rawInner, "\n") {
				rawInner += "\n"
			}
			expr = "!(" + rawInner + ")"
		} else {
			core := src[argToks[0].Start:argToks[len(argToks)-1].End]
			if topLevelExprPrec(argToks) >= precPostfix {
				expr = "!" + core
			} else {
				expr = "!(" + core + ")"
			}
		}

	case "and", "or":
		opStr := " && "
		myPrec = precAnd
		if c.Name == "or" {
			opStr = " || "
			myPrec = precOr
		}
		parts := make([]string, len(c.Args))
		for i, argRange := range c.Args {
			argToks := codeToks[argRange[0] : argRange[1]+1]
			core := src[argToks[0].Start:argToks[len(argToks)-1].End]
			if topLevelExprPrec(argToks) < myPrec {
				core = "(" + core + ")"
			}
			if !hasComments {
				parts[i] = core
				continue
			}

			slotStart, slotEnd := c.RawArgSpan[i][0], c.RawArgSpan[i][1]
			prefix := ""
			if hasCommentInSpan(allToks, slotStart, argToks[0].Start) {
				prefix = strings.TrimLeft(src[slotStart:argToks[0].Start], " \t")
			}
			suffix := ""
			lastEnd := argToks[len(argToks)-1].End
			if hasCommentInSpan(allToks, lastEnd, slotEnd) {
				suffix = src[lastEnd:slotEnd]
				if endsWithLineComment(allToks, lastEnd, slotEnd) && !strings.HasSuffix(suffix, "\n") {
					suffix += "\n"
				}
			}
			parts[i] = prefix + core + suffix
		}
		expr = strings.Join(parts, opStr)
	}

	if needsOuterParens(codeToks, c.CallIdx, c.CloseIdx, c.Name, myPrec) {
		return "(" + expr + ")"
	}
	return expr
}

func needsOuterParens(codeToks []token, callIdx, closeIdx int, name string, myPrec int) bool {
	leftPrec := leftBoundPrec(codeToks, callIdx)
	rightPrec := rightBoundPrec(codeToks, closeIdx)

	if name == "not" {
		// GSL Factor grammar allows at most one `!` and places `!` before `-`,
		// so `!(!x)` and `-(!x)` require parens when `leftPrec >= precPrefix`.
		return leftPrec >= precPrefix || rightPrec > precPrefix
	}
	return leftPrec > myPrec || rightPrec > myPrec
}

func leftBoundPrec(codeToks []token, callIdx int) int {
	if callIdx <= 0 {
		return precNone
	}
	prev := codeToks[callIdx-1]
	if prev.Kind == logicalTokIdent {
		if prev.Text == "return" {
			return precNone
		}
		return precPostfix
	}
	if prev.Kind != tokPunct {
		return precPostfix
	}
	switch prev.Text {
	case ";", "{", "}", "=", ",", "(", "[":
		return precNone
	case "?", ":":
		return precTernary
	case "||":
		return precOr
	case "&&":
		return precAnd
	case "==", "!=":
		return precEquality
	case "<", "<=", ">", ">=", "<=>":
		return precComparison
	case "+":
		return precAdditive
	case "-":
		if callIdx >= 2 && isValueEndToken(codeToks[callIdx-2]) {
			return precAdditive
		}
		return precPrefix
	case "*", "/", "%":
		return precMultiplicative
	case "!":
		return precPrefix
	default:
		return precPostfix
	}
}

func rightBoundPrec(codeToks []token, closeIdx int) int {
	if closeIdx+1 >= len(codeToks) {
		return precNone
	}
	next := codeToks[closeIdx+1]
	if next.Kind != tokPunct {
		return precPostfix
	}
	switch next.Text {
	case ";", ",", ")", "]", "}":
		return precNone
	case "?", ":":
		return precTernary
	case "||":
		return precOr
	case "&&":
		return precAnd
	case "==", "!=":
		return precEquality
	case "<", "<=", ">", ">=", "<=>":
		return precComparison
	case "+", "-":
		return precAdditive
	case "*", "/", "%":
		return precMultiplicative
	case ".", "[":
		return precPostfix
	default:
		return precPostfix
	}
}

func topLevelExprPrec(argToks []token) int {
	if len(argToks) == 0 {
		return precPrimary
	}
	if argToks[0].Kind == tokPunct && argToks[0].Text == "(" {
		if findMatchingCloseParen(argToks, 0) == len(argToks)-1 {
			return precPrimary
		}
	}

	minPrec := precPrimary
	depth := 0
	var prevAtDepth0 *token

	for i := range argToks {
		tok := &argToks[i]
		if depth > 0 {
			if tok.Kind == tokPunct {
				switch tok.Text {
				case "(", "[", "{":
					depth++
				case ")", "]", "}":
					depth--
					if depth == 0 {
						prevAtDepth0 = tok
					}
				}
			}
			continue
		}

		if tok.Kind == tokPunct {
			switch tok.Text {
			case "(":
				depth++
				continue
			case "[":
				if prevAtDepth0 != nil && isValueEndToken(*prevAtDepth0) {
					minPrec = min(minPrec, precPostfix)
				}
				depth++
				continue
			case "{":
				minPrec = min(minPrec, precTernary)
				depth++
				continue
			case "@", "?", ":":
				minPrec = min(minPrec, precTernary)
			case "||":
				minPrec = min(minPrec, precOr)
			case "&&":
				minPrec = min(minPrec, precAnd)
			case "==", "!=":
				minPrec = min(minPrec, precEquality)
			case "<", "<=", ">", ">=", "<=>":
				minPrec = min(minPrec, precComparison)
			case "+":
				minPrec = min(minPrec, precAdditive)
			case "-":
				if prevAtDepth0 != nil && isValueEndToken(*prevAtDepth0) {
					minPrec = min(minPrec, precAdditive)
				} else {
					minPrec = min(minPrec, precPrefix)
				}
			case "*", "/", "%":
				minPrec = min(minPrec, precMultiplicative)
			case "!":
				minPrec = min(minPrec, precPrefix)
			case ".":
				minPrec = min(minPrec, precPostfix)
			}
		}
		prevAtDepth0 = tok
	}

	return minPrec
}

func isValueEndToken(tok token) bool {
	switch tok.Kind {
	case logicalTokIdent:
		switch tok.Text {
		case "return", "import", "importStep", "importMesh", "importWarp":
			return false
		}
		return true
	case tokNumber, logicalTokString:
		return true
	case tokPunct:
		return tok.Text == ")" || tok.Text == "]"
	default:
		return false
	}
}

func hasCommentInSpan(allToks []token, startByte, endByte int) bool {
	for _, t := range allToks {
		if t.Start >= endByte {
			break
		}
		if t.Start >= startByte && (t.Kind == tokLineComment || t.Kind == tokBlockComment) {
			return true
		}
	}
	return false
}

func endsWithLineComment(allToks []token, startByte, endByte int) bool {
	lastKind := logicalTokIdent
	found := false
	for _, t := range allToks {
		if t.Start >= endByte {
			break
		}
		if t.Start >= startByte {
			lastKind = t.Kind
			found = true
		}
	}
	return found && lastKind == tokLineComment
}

func applyReplacements(src string, reps []replacement) string {
	var sb strings.Builder
	prev := 0
	for _, r := range reps {
		sb.WriteString(src[prev:r.Start])
		sb.WriteString(r.Text)
		prev = r.End
	}
	sb.WriteString(src[prev:])
	return sb.String()
}

func isIdentCont(b byte) bool {
	return isIdentStart(b) || isDigit(b)
}

package fix

import (
	"strings"
)

var operatorsFixer = Fixer{
	Name: "operators",
	Doc:  "replace legacy neg(...), add(...), sub(...), mul(...), div(...), and mod(...) calls with -, +, -, *, /, and % operators",
	Help: `The operators fixer replaces legacy functional arithmetic, negation, and
modulo calls ("neg(x)", "add(a, b, ...)", "sub(a, b, ...)", "mul(a, b, ...)",
"div(a, b, ...)", and "mod(a, b, ...)") with GSL's "-", "+", "-", "*", "/",
and "%" operators, adding parentheses only where required to preserve operator
precedence and associativity.

Before:
  d = add(mul(p.x, neg(scale)), mod(time, 1));

After:
  d = p.x * -scale + time % 1;
`,
	Apply: applyOperatorsFix,
}

func applyOperatorsFix(src string) (string, bool, error) {
	if !containsOperatorIdentCandidate(src) {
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
		calls := findValidOperatorCalls(codeToks)
		if len(calls) == 0 {
			break
		}

		leafCalls := filterInnermostCalls(calls)
		if len(leafCalls) == 0 {
			break
		}

		reps := make([]replacement, 0, len(leafCalls))
		for _, c := range leafCalls {
			rewritten := formatOperatorCall(curr, allToks, codeToks, c)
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

func containsOperatorIdentCandidate(s string) bool {
	return strings.Contains(s, "neg") ||
		strings.Contains(s, "add") ||
		strings.Contains(s, "sub") ||
		strings.Contains(s, "mul") ||
		strings.Contains(s, "div") ||
		strings.Contains(s, "mod")
}

func findValidOperatorCalls(codeToks []token) []logicalCall {
	var calls []logicalCall
	n := len(codeToks)
	for i := range n {
		tok := codeToks[i]
		if tok.Kind != logicalTokIdent {
			continue
		}
		switch tok.Text {
		case "neg", "add", "sub", "mul", "div", "mod":
		default:
			continue
		}
		// Must be followed immediately by "("
		if i+1 >= n || codeToks[i+1].Kind != tokPunct || codeToks[i+1].Text != "(" {
			continue
		}
		// Skip qualified calls (`pkg.neg(...)`) and annotations (`@neg(...)`)
		if i > 0 && codeToks[i-1].Kind == tokPunct && (codeToks[i-1].Text == "." || codeToks[i-1].Text == "@") {
			continue
		}

		openIdx := i + 1
		closeIdx := findMatchingCloseParen(codeToks, openIdx)
		if closeIdx < 0 {
			continue
		}

		// Skip function declarations (`neg(x) { return x; }`)
		if closeIdx+1 < n && codeToks[closeIdx+1].Kind == tokPunct && codeToks[closeIdx+1].Text == "{" {
			continue
		}

		args, rawSpans, ok := splitCallArguments(codeToks, openIdx, closeIdx)
		if !ok {
			continue
		}

		switch tok.Text {
		case "neg":
			if len(args) != 1 {
				continue
			}
		case "add", "sub", "mul", "div", "mod":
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

func formatOperatorCall(src string, allToks, codeToks []token, c logicalCall) string {
	openByte := codeToks[c.OpenIdx].End
	closeByte := codeToks[c.CloseIdx].Start
	hasComments := hasCommentInSpan(allToks, openByte, closeByte)

	var expr string
	var myPrec int

	switch c.Name {
	case "neg":
		myPrec = precPrefix
		argRange := c.Args[0]
		argToks := codeToks[argRange[0] : argRange[1]+1]
		if hasComments {
			rawEnd := c.RawArgSpan[0][1]
			rawInner := src[openByte:rawEnd]
			if endsWithLineComment(allToks, openByte, rawEnd) && !strings.HasSuffix(rawInner, "\n") {
				rawInner += "\n"
			}
			expr = "-(" + rawInner + ")"
		} else {
			core := src[argToks[0].Start:argToks[len(argToks)-1].End]
			if topLevelExprPrec(argToks) >= precPostfix {
				expr = "-" + core
			} else {
				expr = "-(" + core + ")"
			}
		}

	case "add", "sub", "mul", "div", "mod":
		var opStr string
		var nonAssocRight bool
		switch c.Name {
		case "add":
			opStr = " + "
			myPrec = precAdditive
		case "sub":
			opStr = " - "
			myPrec = precAdditive
			nonAssocRight = true
		case "mul":
			opStr = " * "
			myPrec = precMultiplicative
		case "div":
			opStr = " / "
			myPrec = precMultiplicative
			nonAssocRight = true
		case "mod":
			opStr = " % "
			myPrec = precMultiplicative
			nonAssocRight = true
		}

		parts := make([]string, len(c.Args))
		for i, argRange := range c.Args {
			argToks := codeToks[argRange[0] : argRange[1]+1]
			core := src[argToks[0].Start:argToks[len(argToks)-1].End]
			argPrec := topLevelExprPrec(argToks)
			wrap := argPrec < myPrec ||
				(nonAssocRight && i > 0 && argPrec <= myPrec) ||
				(c.Name == "sub" && i > 0 && argToks[0].Kind == tokPunct && argToks[0].Text == "-")
			if wrap {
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

	if needsOperatorOuterParens(codeToks, c.CallIdx, c.CloseIdx, c.Name, myPrec) {
		return "(" + expr + ")"
	}
	return expr
}

func needsOperatorOuterParens(codeToks []token, callIdx, closeIdx int, name string, myPrec int) bool {
	leftPrec := leftBoundPrec(codeToks, callIdx)
	rightPrec := rightBoundPrec(codeToks, closeIdx)

	if name == "neg" {
		// Wrap when preceded by another prefix operator (`-`, `!`), binary `-`
		// (avoiding `a - -b`), or followed by a postfix operator (`.x`, `[0]`).
		if callIdx > 0 && codeToks[callIdx-1].Kind == tokPunct && codeToks[callIdx-1].Text == "-" {
			return true
		}
		return leftPrec >= precPrefix || rightPrec > precPrefix
	}

	if callIdx > 0 && codeToks[callIdx-1].Kind == tokPunct {
		switch codeToks[callIdx-1].Text {
		case "-", "/", "%":
			if leftPrec >= myPrec {
				return true
			}
		}
	}
	return leftPrec > myPrec || rightPrec > myPrec
}

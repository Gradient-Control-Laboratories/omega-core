package fix

import (
	"strings"
)

var uiControlsFixer = Fixer{
	Name: "uicontrol",
	Doc:  "replace legacy uiPoint, uiTransform, uiDirection, uiSpline, and uiColor calls with @point, @transform, @direction, @spline, and @color annotations",
	Help: `The uicontrol fixer replaces legacy uiPoint(x), uiTransform(x), uiDirection(x[, anchor]),
uiSpline(x), and uiColor(x) calls with GSL's @point, @transform, @direction, @spline, and
@color annotations.

Before:
  pt = uiPoint([1, 2, 3]);
  axis = uiDirection([0, 0, 1], pt);

After:
  @point pt = [1, 2, 3];
  @direction(pt) axis = [0, 0, 1];
`,
	Apply: applyUIControlsFix,
}

func applyUIControlsFix(src string) (string, bool, error) {
	if !containsUIControlCandidate(src) {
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
		calls := findValidUIControlCalls(codeToks)
		if len(calls) == 0 {
			break
		}

		leafCalls := filterInnermostCalls(calls)
		if len(leafCalls) == 0 {
			break
		}

		reps := make([]replacement, 0, len(leafCalls))
		for _, c := range leafCalls {
			reps = append(reps, formatUIControlCall(curr, codeToks, c))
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

func containsUIControlCandidate(s string) bool {
	return strings.Contains(s, "uiPoint") ||
		strings.Contains(s, "uiTransform") ||
		strings.Contains(s, "uiDirection") ||
		strings.Contains(s, "uiSpline") ||
		strings.Contains(s, "uiColor")
}

func uiControlAnnotationName(fnName string) (string, bool) {
	switch fnName {
	case "uiPoint":
		return "point", true
	case "uiTransform":
		return "transform", true
	case "uiDirection":
		return "direction", true
	case "uiSpline":
		return "spline", true
	case "uiColor":
		return "color", true
	default:
		return "", false
	}
}

func findValidUIControlCalls(codeToks []token) []logicalCall {
	var calls []logicalCall
	n := len(codeToks)
	for i := range n {
		tok := codeToks[i]
		if tok.Kind != logicalTokIdent {
			continue
		}
		if _, ok := uiControlAnnotationName(tok.Text); !ok {
			continue
		}
		if i+1 >= n || codeToks[i+1].Kind != tokPunct || codeToks[i+1].Text != "(" {
			continue
		}
		// Skip qualified calls (`pkg.uiPoint(...)`) and annotations (`@uiPoint(...)`)
		if i > 0 && codeToks[i-1].Kind == tokPunct && (codeToks[i-1].Text == "." || codeToks[i-1].Text == "@") {
			continue
		}

		openIdx := i + 1
		closeIdx := findMatchingCloseParen(codeToks, openIdx)
		if closeIdx < 0 {
			continue
		}

		// Skip function declarations (`uiPoint(x) { return x; }`)
		if closeIdx+1 < n && codeToks[closeIdx+1].Kind == tokPunct && codeToks[closeIdx+1].Text == "{" {
			continue
		}

		args, rawSpans, ok := splitCallArguments(codeToks, openIdx, closeIdx)
		if !ok {
			continue
		}
		if tok.Text == "uiDirection" {
			if len(args) < 1 || len(args) > 2 {
				continue
			}
		} else if len(args) != 1 {
			continue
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

func formatUIControlCall(src string, codeToks []token, c logicalCall) replacement {
	annName, _ := uiControlAnnotationName(c.Name)
	valRange := c.Args[0]
	valText := src[codeToks[valRange[0]].Start:codeToks[valRange[1]].End]

	prefix := "@" + annName
	if c.Name == "uiDirection" && len(c.Args) == 2 {
		anchorRange := c.Args[1]
		anchorText := src[codeToks[anchorRange[0]].Start:codeToks[anchorRange[1]].End]
		prefix = "@" + annName + "(" + anchorText + ")"
	}

	// Hoist to declaration-level annotation when this call is the entire RHS
	// of a plain single-variable assignment: `name = uiPoint(expr);` -> `@point name = expr;`.
	if isWholeAssignmentRHS(codeToks, c) {
		nameTok := codeToks[c.CallIdx-2]
		assignText := src[nameTok.Start:codeToks[c.CallIdx].Start] + valText
		return replacement{
			Start: nameTok.Start,
			End:   codeToks[c.CloseIdx].End,
			Text:  prefix + " " + assignText,
		}
	}

	// Inline expression: wrap in parentheses when followed by a postfix modifier
	// or binary operator so `@kind` binds tightly to just the original call.
	inline := prefix + " " + valText
	if needsParensAfterAnnotation(codeToks, c.CloseIdx) {
		inline = "(" + inline + ")"
	}
	return replacement{
		Start: codeToks[c.CallIdx].Start,
		End:   codeToks[c.CloseIdx].End,
		Text:  inline,
	}
}

func isWholeAssignmentRHS(codeToks []token, c logicalCall) bool {
	if c.CallIdx < 2 || c.CloseIdx+1 >= len(codeToks) {
		return false
	}
	if codeToks[c.CallIdx-1].Kind != tokPunct || codeToks[c.CallIdx-1].Text != "=" {
		return false
	}
	if codeToks[c.CallIdx-2].Kind != logicalTokIdent {
		return false
	}
	if codeToks[c.CloseIdx+1].Kind != tokPunct || codeToks[c.CloseIdx+1].Text != ";" {
		return false
	}
	if c.CallIdx-2 == 0 {
		return true
	}
	prev := codeToks[c.CallIdx-3]
	return prev.Kind == tokPunct && (prev.Text == ";" || prev.Text == "{" || prev.Text == "}")
}

func needsParensAfterAnnotation(codeToks []token, closeIdx int) bool {
	if closeIdx+1 >= len(codeToks) {
		return false
	}
	next := codeToks[closeIdx+1]
	if next.Kind == tokPunct {
		switch next.Text {
		case ",", ")", "]", ";", "}":
			return false
		}
	}
	return true
}

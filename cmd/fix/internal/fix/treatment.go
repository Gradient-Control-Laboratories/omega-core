package fix

import "strings"

var treatmentFixer = Fixer{
	Name: "treatment",
	Doc:  "rename legacy @surface annotations on function declarations to @treatment",
	Help: `The treatment fixer renames legacy "@surface" annotations on top-level
function declarations to "@treatment", freeing "@surface" for interface-model
variable assignments.

Top-level "@surface" variable assignments (e.g. "@surface low = p.z + 10;"),
comments, string literals, and nested declarations are left untouched.

Before:
  @surface turned(baseMaterial, @color baseColor, @frame frame) {
    return baseMaterial;
  }

After:
  @treatment turned(baseMaterial, @color baseColor, @frame frame) {
    return baseMaterial;
  }
`,
	Apply: applyTreatmentFix,
}

func applyTreatmentFix(src string) (string, bool, error) {
	if !strings.Contains(src, "@surface") {
		return src, false, nil
	}

	useCRLF := strings.Contains(src, "\r\n")
	curr := src
	if useCRLF {
		curr = strings.ReplaceAll(src, "\r\n", "\n")
	}

	codeToks := extractCodeTokens(tokenizeGSL(curr))
	reps := findLegacySurfaceAnnotations(codeToks)
	if len(reps) == 0 {
		return src, false, nil
	}

	out := applyReplacements(curr, reps)
	if out == curr {
		return src, false, nil
	}
	if useCRLF {
		out = strings.ReplaceAll(out, "\n", "\r\n")
	}
	return out, out != src, nil
}

func findLegacySurfaceAnnotations(codeToks []token) []replacement {
	var reps []replacement
	n := len(codeToks)
	braceDepth := 0

	for i := 0; i < n; i++ {
		tok := codeToks[i]
		if tok.Kind == tokPunct {
			switch tok.Text {
			case "{":
				braceDepth++
				continue
			case "}":
				if braceDepth > 0 {
					braceDepth--
				}
				continue
			}
		}

		if braceDepth != 0 || tok.Kind != tokPunct || tok.Text != "@" {
			continue
		}
		if i+1 >= n {
			continue
		}
		nameTok := codeToks[i+1]
		if nameTok.Kind != logicalTokIdent || nameTok.Text != "surface" || tok.End != nameTok.Start {
			continue
		}

		// Legacy @surface takes no arguments; skip @surface(...).
		nextIdx := i + 2
		if nextIdx < n && codeToks[nextIdx].Kind == tokPunct && codeToks[nextIdx].Text == "(" {
			continue
		}

		// Skip any stacked annotations (e.g. @deprecated("...")) before the target declaration.
		declIdx := skipStackedAnnotations(codeToks, nextIdx)
		if isNamedFunctionHeader(codeToks, declIdx) {
			reps = append(reps, replacement{
				Start: nameTok.Start,
				End:   nameTok.End,
				Text:  "treatment",
			})
		}
	}

	return reps
}

func skipStackedAnnotations(codeToks []token, idx int) int {
	n := len(codeToks)
	for idx+1 < n {
		atTok := codeToks[idx]
		nameTok := codeToks[idx+1]
		if atTok.Kind != tokPunct || atTok.Text != "@" || nameTok.Kind != logicalTokIdent || atTok.End != nameTok.Start {
			break
		}
		idx += 2
		if idx < n && codeToks[idx].Kind == tokPunct && codeToks[idx].Text == "(" {
			closeIdx := findMatchingCloseParen(codeToks, idx)
			if closeIdx < 0 {
				return n
			}
			idx = closeIdx + 1
		}
	}
	return idx
}

func isNamedFunctionHeader(codeToks []token, idx int) bool {
	n := len(codeToks)
	if idx+2 >= n {
		return false
	}
	nameTok := codeToks[idx]
	if nameTok.Kind != logicalTokIdent || isGSLKeyword(nameTok.Text) {
		return false
	}
	openIdx := idx + 1
	if codeToks[openIdx].Kind != tokPunct || codeToks[openIdx].Text != "(" {
		return false
	}
	closeIdx := findMatchingCloseParen(codeToks, openIdx)
	if closeIdx < 0 || closeIdx+1 >= n {
		return false
	}
	braceTok := codeToks[closeIdx+1]
	return braceTok.Kind == tokPunct && braceTok.Text == "{"
}

func isGSLKeyword(ident string) bool {
	return ident == "return" || ident == "audio" || ident == "import"
}

package fix

import (
	"strings"
)

// patternSymbols are the functions moved from stdlib "texture" to "pattern".
var patternSymbols = map[string]bool{
	"bands":            true,
	"coverageDisc":     true,
	"coverageLine":     true,
	"domainWarp":       true,
	"fadeDetail":       true,
	"fadeTo":           true,
	"flow":             true,
	"flowMix":          true,
	"flowPoints":       true,
	"herringbone":      true,
	"hexCells":         true,
	"mask":             true,
	"rings":            true,
	"squareWave":       true,
	"tiles":            true,
	"triplanarWeights": true,
	"weave":            true,
}

// materialTextureSymbols are the functions kept in stdlib "material/texture"
// (still qualified as texture.*).
var materialTextureSymbols = map[string]bool{
	"grainRelief":     true,
	"grainShade":      true,
	"grainSpecks":     true,
	"paint":           true,
	"paintMaterial":   true,
	"reliefRoughness": true,
}

var textureFixer = Fixer{
	Name: "texture",
	Doc:  `rewrite references and imports after splitting stdlib "texture" into "pattern" and "material/texture"`,
	Help: `The texture fixer follows the split of the standard library's "texture" package
into "pattern" (field patterns and pixel filtering) and "material/texture"
(material/color painting and grain helpers, still qualified as texture.*).

It rewrites, outside comments and strings:
  - pattern symbols on texture.*:   texture.mask(...)        ->  pattern.mask(...)
                                    texture.fadeDetail(...)  ->  pattern.fadeDetail(...)
  - material/texture symbols stay:  texture.paint(...)       ->  texture.paint(...)
  - explicit imports of "texture":  import "texture";        ->  import "pattern";
                                                                 and/or import "material/texture";

If the file imports another package under the explicit name texture, its
texture.* references are left unchanged.

Before:
  m = texture.mask(d, 0, 0.5);
  c = texture.paint(d, 0, 0.5, a, b);

After:
  m = pattern.mask(d, 0, 0.5);
  c = texture.paint(d, 0, 0.5, a, b);
`,
	Apply: func(src string) (string, bool, error) {
		out, changed, _, err := applyTextureFix(src)
		return out, changed, err
	},
	ApplyWithNotes: applyTextureFix,
}

func applyTextureFix(src string) (string, bool, []Note, error) {
	if !strings.Contains(src, "texture") {
		return src, false, nil, nil
	}

	var toks []gslToken
	for pos := 0; ; {
		t, ok := nextGSLToken(src, pos)
		if !ok {
			break
		}
		toks = append(toks, t)
		pos = t.end
	}

	// Track explicit imports of "texture" and detect if another package shadows
	// the name "texture".
	type textureImport struct {
		strIdx   int    // index of `"texture"` token
		importAt int    // index of `import` keyword token
		alias    string // "", ".", or explicit identifier
		aliasIdx int    // token index of alias, or -1
	}
	var texImports []textureImport
	shadowedTexture := false
	for i := 0; i < len(toks); i++ {
		if toks[i].kind != tokIdent || toks[i].text != "import" {
			continue
		}
		if i+2 < len(toks) && toks[i+1].kind == tokIdent && toks[i+1].text == "texture" &&
			toks[i+2].kind == tokString && toks[i+2].text != `"texture"` && toks[i+2].text != `"material/texture"` {
			shadowedTexture = true
		}
		if i+1 < len(toks) && toks[i+1].kind == tokString && toks[i+1].text == `"texture"` {
			texImports = append(texImports, textureImport{strIdx: i + 1, importAt: i, aliasIdx: -1})
		} else if i+2 < len(toks) && (toks[i+1].kind == tokIdent || toks[i+1].kind == tokDot) &&
			toks[i+2].kind == tokString && toks[i+2].text == `"texture"` {
			texImports = append(texImports, textureImport{
				strIdx:   i + 2,
				importAt: i,
				alias:    toks[i+1].text,
				aliasIdx: i + 1,
			})
		}
	}

	// Determine which qualifiers refer to the legacy "texture" package.
	qualifiers := map[string]bool{}
	if !shadowedTexture {
		qualifiers["texture"] = true
	}
	for _, imp := range texImports {
		if imp.alias != "" && imp.alias != "." {
			qualifiers[imp.alias] = true
		}
	}

	// Count pattern vs material/texture member uses per qualifier.
	usesPattern := map[string]bool{}
	usesMatTex := map[string]bool{}
	type memberRef struct {
		qualIdx int
		qual    string
		member  string
	}
	var refs []memberRef
	for i, t := range toks {
		if t.kind != tokIdent || !qualifiers[t.text] {
			continue
		}
		if i+2 >= len(toks) || toks[i+1].kind != tokDot || toks[i+1].start != t.end ||
			toks[i+2].kind != tokIdent || toks[i+2].start != toks[i+1].end {
			continue
		}
		if i > 0 && toks[i-1].kind == tokDot && toks[i-1].end == t.start {
			continue
		}
		member := toks[i+2].text
		if patternSymbols[member] {
			usesPattern[t.text] = true
			refs = append(refs, memberRef{qualIdx: i, qual: t.text, member: member})
		} else if materialTextureSymbols[member] {
			usesMatTex[t.text] = true
		}
	}

	// If an alias (other than "texture") only uses pattern symbols, we rewrite
	// its import path to "pattern" and keep its alias at call sites.
	keepAlias := map[string]bool{}
	for _, imp := range texImports {
		if imp.alias != "" && imp.alias != "." && imp.alias != "texture" {
			if usesPattern[imp.alias] && !usesMatTex[imp.alias] {
				keepAlias[imp.alias] = true
			}
		}
	}

	// The rewrite makes `pattern` a name the file reaches the package by when
	// it renames a qualifier, dot-imports, or adds an unaliased pattern import.
	// A file that already uses that name for a variable would call into the
	// variable, not the package: report it and leave the file alone.
	introducesPattern := false
	for _, r := range refs {
		if !keepAlias[r.qual] {
			introducesPattern = true
		}
	}
	for _, imp := range texImports {
		switch imp.alias {
		case ".":
			introducesPattern = true
		case "", "texture":
		default:
			if usesPattern[imp.alias] && usesMatTex[imp.alias] {
				introducesPattern = true
			}
		}
	}
	if introducesPattern {
		if line, ok := bareNameLine(src, toks, "pattern"); ok {
			return src, false, []Note{shadowNote("texture", "texture", "pattern", line)}, nil
		}
	}

	nl := "\n"
	if strings.Contains(src, "\r\n") {
		nl = "\r\n"
	}

	var edits []textEdit
	for _, r := range refs {
		if keepAlias[r.qual] {
			continue
		}
		t := toks[r.qualIdx]
		edits = append(edits, textEdit{start: t.start, end: t.end, text: "pattern"})
	}

	for _, imp := range texImports {
		strTok := toks[imp.strIdx]
		indent := lineIndent(src, toks[imp.importAt].start)
		semi := ""
		if imp.strIdx+1 < len(toks) && toks[imp.strIdx+1].text == ";" {
			semi = ";"
		}

		switch imp.alias {
		case ".":
			// Dot import could expose symbols from either split package.
			end := strTok.end
			if semi != "" {
				end = toks[imp.strIdx+1].end
			}
			edits = append(edits, textEdit{
				start: strTok.start,
				end:   end,
				text:  `"pattern"` + semi + nl + indent + `import . "material/texture"` + semi,
			})
		case "", "texture":
			needPat := usesPattern["texture"]
			needMat := usesMatTex["texture"]
			switch {
			case needPat && needMat:
				end := strTok.end
				if semi != "" {
					end = toks[imp.strIdx+1].end
				}
				if imp.alias == "texture" {
					edits = append(edits, textEdit{
						start: toks[imp.aliasIdx].start,
						end:   end,
						text:  `pattern "pattern"` + semi + nl + indent + `import texture "material/texture"` + semi,
					})
				} else {
					edits = append(edits, textEdit{
						start: strTok.start,
						end:   end,
						text:  `"pattern"` + semi + nl + indent + `import "material/texture"` + semi,
					})
				}
			case needPat:
				edits = append(edits, textEdit{start: strTok.start, end: strTok.end, text: `"pattern"`})
				if imp.alias == "texture" {
					edits = append(edits, textEdit{start: toks[imp.aliasIdx].start, end: toks[imp.aliasIdx].end, text: "pattern"})
				}
			default:
				edits = append(edits, textEdit{start: strTok.start, end: strTok.end, text: `"material/texture"`})
			}
		default:
			needPat := usesPattern[imp.alias]
			needMat := usesMatTex[imp.alias]
			switch {
			case needPat && needMat:
				end := strTok.end
				if semi != "" {
					end = toks[imp.strIdx+1].end
				}
				edits = append(edits, textEdit{
					start: strTok.start,
					end:   end,
					text:  `"material/texture"` + semi + nl + indent + `import "pattern"` + semi,
				})
			case needPat:
				edits = append(edits, textEdit{start: strTok.start, end: strTok.end, text: `"pattern"`})
			default:
				edits = append(edits, textEdit{start: strTok.start, end: strTok.end, text: `"material/texture"`})
			}
		}
	}

	if len(edits) == 0 {
		return src, false, nil, nil
	}
	out := applyNonOverlappingEdits(src, edits)
	return out, out != src, nil, nil
}

func lineIndent(src string, offset int) string {
	lineStart := strings.LastIndexByte(src[:offset], '\n') + 1
	i := lineStart
	for i < offset && (src[i] == ' ' || src[i] == '\t') {
		i++
	}
	return src[lineStart:i]
}

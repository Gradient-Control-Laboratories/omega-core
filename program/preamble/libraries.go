package preamble

import (
	"fmt"
	"regexp"
	"strings"

	gsllibs "github.com/Gradient-Control-Laboratories/omega-core/stdlib"
)

// librariesLead opens the library docs, full or indexed.
const librariesLead = "**Call these rather than writing the same code yourself.** " +
	"The library's versions are SDF-correct, consistently named, and " +
	"tested. If you need a helper the library doesn't provide, name it " +
	"in the library's style (e.g. `cylinderHelical`, not `helicalCyl`) " +
	"so it composes cleanly with the rest.\n\n"

// LibrariesDescriptiveText scans every embedded GSL library, extracts each
// top-level declaration along with any leading /// doc block, and emits a
// markdown section for the AI preamble. Authors get a single source of
// truth: edit a library's .gsl, and the description an AI sees follows.
//
// Doc convention (Rust-style):
//
//   - `///` lines are public docs — extracted into the preamble and the
//     Libraries panel.
//   - Plain `//` lines are internal notes — they stay in the source for
//     library authors but never reach the preamble.
//   - A blank line ends a doc block; an internal `//` line in the
//     middle of one is ignored (doesn't break or appear).
//
// What's extracted from each library:
//   - Section headers framed as `// =====` / `// TITLE` / `// =====` —
//     used as sub-headings to group the entries that follow. (Sections
//     use plain `//` because they're visual structure, not documentation.)
//   - Top-level constants (`name = expr;` at column 0) — the right-hand
//     side is shown so a reader can tell at a glance that pi ≈ 3.14.
//   - Top-level function signatures (`name(args) { ... }` at column 0)
//     that carry a leading `///` doc block. Functions WITHOUT a `///`
//     block are treated as internal helpers and skipped — that's how a
//     library marks something as "implementation, not API." A generator
//     like cxf2gsl uses this to keep hundreds of per-glyph helpers out
//     of the user-facing docs while still exposing its `text()` entry
//     points.
//
// Indented declarations (function bodies) and stray `//` lines outside
// sections are skipped; they're either internal or pure visual structure.
//
// The domains argument is ignored and will be removed: no library sets a
// domain.
func LibrariesDescriptiveText(domains ...string) string {
	var sb strings.Builder
	writeLibrariesHead(&sb)

	for _, lib := range gsllibs.All() {
		entries := extractLibraryEntries(strings.Join(lib.Sources, "\n"))
		if len(entries.constants) == 0 && len(entries.preamble) == 0 && len(entries.sections) == 0 {
			continue
		}
		fmt.Fprintf(&sb, "### `%s`\n\n", lib.ImportPath)
		writeLibraryEntries(&sb, entries)
	}

	return sb.String()
}

// LibraryPagesText is the library docs as the viewer's Libraries menu pages
// them: LibrariesDescriptiveText's intro and per-package sections, except that
// a package of several .gsl files (builtin) gets one section per file, headed
// `<import path>/<file name without .gsl>` (`builtin/booleans`), in parse
// order. The menu groups sections by path, so each file is its own page under
// the package. The skill and preamble keep LibrariesDescriptiveText's one
// section per package.
func LibraryPagesText() string {
	var sb strings.Builder
	writeLibrariesHead(&sb)
	for _, lib := range gsllibs.All() {
		files, err := gsllibs.SourceFiles(lib.ImportPath)
		if err != nil || len(files) < 2 {
			sb.WriteString(SourceLibraryDescriptiveText(lib.ImportPath, strings.Join(lib.Sources, "\n")))
			continue
		}
		for _, f := range files {
			page := lib.ImportPath + "/" + strings.TrimSuffix(f.Name, ".gsl")
			sb.WriteString(SourceLibraryDescriptiveText(page, f.Source))
		}
	}
	return sb.String()
}

// writeLibrariesHead writes what opens the library docs, before the first
// package: the heading, the lead and the intro.
func writeLibrariesHead(sb *strings.Builder) {
	sb.WriteString("\n---\n\n## **Library Packages**\n\n")
	sb.WriteString(librariesLead)
	writeLibrariesIntro(sb)
	sb.WriteString("---\n\n")
}

// writeLibrariesIntro writes how packages are imported and referenced: the
// part of the library docs every reader needs, whether it reads the full
// docs or the package index.
func writeLibrariesIntro(sb *strings.Builder) {
	sb.WriteString("### Core & Standard Packages\n\n")
	// The auto-imported set is read from the library registry rather than
	// listed here, so this text cannot drift from what the assembler resolves.
	prefixes := gsllibs.Prefixes()
	quoted := make([]string, len(prefixes))
	for i, prefix := range prefixes {
		quoted[i] = "`" + prefix + "`"
	}
	sb.WriteString("The core package `builtin` is implicitly dot-imported for every " +
		"file, exposing basic shapes and operations (like `sphere(1)`, `mix(a, b, t)`) " +
		"without any import statement. All other standard GSL packages (" +
		strings.Join(quoted, ", ") + ") " +
		"are automatically imported, allowing you to reference their members directly " +
		"using the package prefix (e.g. `color.red`, `ease.quadOut(t)`). A nested " +
		"package is referenced by the last segment of its path alone — write " +
		"`beam.bcc(10)`, not `lattice.beam.bcc(10)`.\n\n")
	sb.WriteString("To import a custom or product-specific library, put an `import` " +
		"line at the top of the file. Two forms:\n\n")
	sb.WriteString("```gsl-fragment\n" +
		"import \"path/to/pkg\";      // qualified: call as `pkg.func(1)` (prefix = last path segment)\n" +
		"import alias \"path/to/pkg\";  // aliased:   call as `alias.func(1)`\n" +
		"```\n\n")
}

// SourceLibraryDescriptiveText renders the same per-library documentation
// section that LibrariesDescriptiveText emits, but for a library source
// supplied by the caller — e.g. product libraries that live in
// a documents tree rather than the embedded set. Returns "" when the source
// has no documented API.
func SourceLibraryDescriptiveText(importPath, source string) string {
	entries := extractLibraryEntries(source)
	if len(entries.constants) == 0 && len(entries.preamble) == 0 && len(entries.sections) == 0 {
		return ""
	}
	var sb strings.Builder
	fmt.Fprintf(&sb, "### `%s`\n\n", importPath)
	writeLibraryEntries(&sb, entries)
	return sb.String()
}

// libraryEntries is what we collect for one .gsl file before rendering.
type libraryEntries struct {
	constants []declEntry      // top-level constants, in source order
	sections  []sectionEntries // function sections, in source order
	// preamble holds function-section entries that appeared before any
	// section header. Usually empty for our libraries; kept here so a
	// function declared above any divider doesn't silently disappear.
	preamble []declEntry
}

type sectionEntries struct {
	title string
	decls []declEntry
}

type declEntry struct {
	signature string // e.g. "mix(a, b, t)" or "pi"
	value     string // assignment RHS for constants; empty for functions
	doc       string // leading // block, joined with spaces; empty if none
}

var (
	// Section headers are framed by lines that look like `// ====...`.
	// The title between them is treated as the section name.
	dividerRE = regexp.MustCompile(`^//\s*=+\s*$`)
	// A top-level declaration starts at column 0 with an identifier.
	declStartRE = regexp.MustCompile(`^([a-zA-Z_][a-zA-Z0-9_]*)\s*([(=])`)
	// A declaration-level annotation sits in front of the declaration it
	// marks (`@material steel() {`). It is stripped before the line is read
	// as a declaration, so an annotated member is documented like any other
	// — without this, annotating a library silently removes it from these
	// docs.
	annotationPrefixRE = regexp.MustCompile(`^@[a-zA-Z_][a-zA-Z0-9_]*(\([^)]*\))?\s+`)
	// Strip trailing inline comments (only handles `//`, which is what
	// our libraries use today).
	inlineCommentRE = regexp.MustCompile(`\s*//.*$`)
)

func extractLibraryEntries(src string) libraryEntries {
	return extractEntries(src, false)
}

// extractAllLibraryEntries is extractLibraryEntries with the functions marked
// @deprecated kept. The library pages leave them out, so that what a reader
// finds there is what to use; a lookup of one by name still answers, since
// that is how its replacement is found.
func extractAllLibraryEntries(src string) libraryEntries {
	return extractEntries(src, true)
}

func extractEntries(src string, withDeprecated bool) libraryEntries {
	// deprecated is set by an @deprecated annotation on a line of its own and
	// holds until the declaration below it has been read.
	deprecated := false
	var out libraryEntries
	var current *sectionEntries
	var docBuf []string
	var i int

	lines := strings.Split(src, "\n")
	for i < len(lines) {
		line := lines[i]
		trimmed := strings.TrimSpace(line)

		// Section header: divider, single comment line (the title), divider.
		if dividerRE.MatchString(trimmed) && i+2 < len(lines) {
			titleLine := strings.TrimSpace(lines[i+1])
			closer := strings.TrimSpace(lines[i+2])
			if isCommentLine(titleLine) && dividerRE.MatchString(closer) {
				title := commentText(titleLine)
				out.sections = append(out.sections, sectionEntries{title: title})
				current = &out.sections[len(out.sections)-1]
				docBuf = nil
				i += 3
				continue
			}
		}

		// Lone divider line that isn't part of a header — skip it.
		if dividerRE.MatchString(trimmed) {
			docBuf = nil
			i++
			continue
		}

		// Blank line resets the doc buffer (so comments far above don't
		// stick to a later declaration).
		if trimmed == "" {
			docBuf = nil
			i++
			continue
		}

		// Public doc line — append to the buffer.
		if isPublicDocLine(trimmed) {
			docBuf = append(docBuf, publicDocText(trimmed))
			i++
			continue
		}

		// Internal comment line — skip without resetting the doc buffer
		// so a `///` block above can still attach to the function below
		// even if there's an internal `//` note in between.
		if isCommentLine(trimmed) {
			i++
			continue
		}

		// An annotation on a line of its own, above the declaration it marks
		// (`@deprecated("use ...")`), is read past like an internal comment:
		// the `///` block above it still belongs to the declaration below.
		if isAnnotationLine(line) {
			if strings.HasPrefix(line, "@deprecated") {
				deprecated = true
			}
			i++
			continue
		}

		// Top-level declaration at column 0? An annotation in front of it is
		// not part of the declaration, so read past it.
		declLine := line
		if !strings.HasPrefix(declLine, " ") && !strings.HasPrefix(declLine, "\t") {
			declLine = annotationPrefixRE.ReplaceAllString(declLine, "")
		}
		if m := declStartRE.FindStringSubmatch(declLine); m != nil && !strings.HasPrefix(line, " ") && !strings.HasPrefix(line, "\t") {
			name := m[1]
			kind := m[2]
			doc := strings.Join(docBuf, " ")
			docBuf = nil
			retired := deprecated || strings.HasPrefix(line, "@deprecated")
			deprecated = false
			if retired && !withDeprecated {
				i++
				continue
			}
			switch kind {
			case "=":
				entry := declEntry{
					signature: name,
					value:     extractAssignmentValue(declLine),
					doc:       doc,
				}
				out.constants = append(out.constants, entry)
			case "(":
				// No `///` block above it → internal helper. Skip; the
				// docs only show functions a library author marked as
				// public API.
				if doc == "" {
					break
				}
				sig := annotationPrefixRE.ReplaceAllString(extractSignatureUpToBrace(lines, i), "")
				entry := declEntry{signature: sig, doc: doc}
				if current == nil {
					out.preamble = append(out.preamble, entry)
				} else {
					current.decls = append(current.decls, entry)
				}
			}
		} else {
			// Function body, indented line, or something we don't model.
			docBuf = nil
			deprecated = false
		}
		i++
	}

	return out
}

// isAnnotationLine reports a top-level line that holds an annotation and
// nothing else: it starts with '@' at column 0 and opens neither a function
// body nor an assignment, as the declaration it marks is on the next line.
func isAnnotationLine(line string) bool {
	if !strings.HasPrefix(line, "@") {
		return false
	}
	end := strings.TrimSpace(inlineCommentRE.ReplaceAllString(line, ""))
	return !strings.HasSuffix(end, "{") && !strings.HasSuffix(end, ";")
}

// isCommentLine returns true for any `//`-prefixed line (including `///`
// public docs). Used by section header detection where the title line
// is a plain `//` comment.
func isCommentLine(s string) bool {
	return strings.HasPrefix(s, "//")
}

// isPublicDocLine returns true only for `///`-prefixed public docs. A
// fourth slash (`////`) is treated as a divider-ish internal line so
// authors can still draw separators inside doc blocks without leaking
// them into the preamble.
func isPublicDocLine(s string) bool {
	return strings.HasPrefix(s, "///") && !strings.HasPrefix(s, "////")
}

// publicDocText strips the `///` prefix and any leading space.
func publicDocText(s string) string {
	s = strings.TrimPrefix(s, "///")
	return strings.TrimSpace(s)
}

// commentText strips the `// ` (or `//`) prefix from a comment line and
// trims surrounding space.
func commentText(s string) string {
	s = strings.TrimPrefix(s, "//")
	return strings.TrimSpace(s)
}

// extractAssignmentValue returns the right-hand side of `name = value;`
// with any trailing semicolon and inline comment stripped.
func extractAssignmentValue(line string) string {
	idx := strings.Index(line, "=")
	if idx < 0 {
		return ""
	}
	rhs := strings.TrimSpace(line[idx+1:])
	rhs = inlineCommentRE.ReplaceAllString(rhs, "")
	rhs = strings.TrimSuffix(rhs, ";")
	return strings.TrimSpace(rhs)
}

// extractSignatureUpToBrace joins the function's `name(args)` signature,
// handling the case where it wraps across lines before the `{`. Stops at
// the first `{`.
func extractSignatureUpToBrace(lines []string, start int) string {
	var sb strings.Builder
	for i := start; i < len(lines); i++ {
		line := lines[i]
		if idx := strings.Index(line, "{"); idx >= 0 {
			sb.WriteString(strings.TrimSpace(line[:idx]))
			break
		}
		if i > start {
			sb.WriteByte(' ')
		}
		sb.WriteString(strings.TrimSpace(line))
	}
	return strings.TrimSpace(sb.String())
}

func writeLibraryEntries(sb *strings.Builder, e libraryEntries) {
	if len(e.constants) > 0 {
		sb.WriteString("#### Constants\n\n")
		for _, c := range e.constants {
			if c.doc != "" {
				fmt.Fprintf(sb, "- **`%s = %s`** — %s\n", c.signature, c.value, c.doc)
			} else {
				fmt.Fprintf(sb, "- **`%s = %s`**\n", c.signature, c.value)
			}
		}
		sb.WriteString("\n")
	}
	if len(e.preamble) > 0 {
		writeDecls(sb, e.preamble)
		sb.WriteString("\n")
	}
	for _, s := range e.sections {
		if len(s.decls) == 0 {
			continue
		}
		fmt.Fprintf(sb, "#### %s\n\n", s.title)
		writeDecls(sb, s.decls)
		sb.WriteString("\n")
	}
}

// declName is the name a declaration's signature declares: "unionRound" for
// "unionRound(a, b, radius)".
func declName(signature string) string {
	if i := strings.Index(signature, "("); i >= 0 {
		return strings.TrimSpace(signature[:i])
	}
	return strings.TrimSpace(signature)
}

// groupByName gathers a list's overloads under their name, in the order each
// name first appears.
func groupByName(decls []declEntry) (order []string, groups map[string][]declEntry) {
	groups = make(map[string][]declEntry)
	for _, d := range decls {
		name := declName(d.signature)
		if _, seen := groups[name]; !seen {
			order = append(order, name)
		}
		groups[name] = append(groups[name], d)
	}
	return order, groups
}

// writeDecls writes a list of function entries. A name with one form keeps
// one line; a name with several is one entry, each form below it with its own
// doc, so no form's doc is lost.
func writeDecls(sb *strings.Builder, decls []declEntry) {
	order, groups := groupByName(decls)
	for _, name := range order {
		forms := groups[name]
		if len(forms) == 1 {
			d := forms[0]
			if d.doc != "" {
				fmt.Fprintf(sb, "- **`%s`** — %s\n", d.signature, d.doc)
			} else {
				fmt.Fprintf(sb, "- **`%s`**\n", d.signature)
			}
			continue
		}
		fmt.Fprintf(sb, "- **`%s`**\n", name)
		for _, d := range forms {
			if d.doc != "" {
				fmt.Fprintf(sb, "  - `%s` — %s\n", d.signature, d.doc)
			} else {
				fmt.Fprintf(sb, "  - `%s`\n", d.signature)
			}
		}
	}
}

// compactLibraryText renders a library in brief: one line per constant and
// one per function name, its forms and the first sentence of its doc.
func compactLibraryText(lib gsllibs.PkgInfo) string {
	e := extractLibraryEntries(strings.Join(lib.Sources, "\n"))
	var sb strings.Builder
	if len(e.constants) > 0 {
		sb.WriteString("#### Constants\n\n")
		sb.WriteString(compactEntriesText(libraryEntries{constants: e.constants}))
	}
	if len(e.preamble) > 0 {
		sb.WriteString(compactEntriesText(libraryEntries{preamble: e.preamble}))
	}
	for _, s := range e.sections {
		if len(s.decls) == 0 {
			continue
		}
		fmt.Fprintf(&sb, "#### %s\n\n", s.title)
		sb.WriteString(compactEntriesText(libraryEntries{preamble: s.decls}))
	}
	return sb.String()
}

// builtinBriefText is the skill index's compact `builtin`: every file sees it
// without an import, so nearly every program calls it.
func builtinBriefText() string {
	for _, lib := range gsllibs.All() {
		if lib.ImportPath != "builtin" {
			continue
		}
		return "\n---\n\n## **The `builtin` Package, in Brief**\n\n" +
			"Every file sees these without an import or a prefix. One line per function: its forms " +
			"and what it does. `gsl skill builtin` has each form's full doc, and `gsl skill NAME` one function's.\n\n" +
			compactLibraryText(lib)
	}
	return ""
}

// firstSentence returns text up to and including its first full stop that is
// followed by a space, or all of it when there is none.
func firstSentence(text string) string {
	text = strings.TrimSpace(text)
	if i := strings.Index(text, ". "); i >= 0 {
		return text[:i+1]
	}
	return text
}

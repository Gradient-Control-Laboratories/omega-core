package parser2

import (
	"errors"
	"regexp"
	"strconv"
	"strings"

	participle "github.com/alecthomas/participle/v2"
	"github.com/alecthomas/participle/v2/lexer"

	"github.com/Gradient-Control-Laboratories/omega-core/internal"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/scope"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

var gslLexer = lexer.MustSimple([]lexer.SimpleRule{
	{Name: "Comment", Pattern: `//.*|/\*[\s\S]*?\*/`},
	{Name: "Float", Pattern: `(?:\d+\.\d*|\.\d+)(?:[eE][+-]?\d+)?|\d+[eE][+-]?\d+`},
	{Name: "Int", Pattern: `\d+`},
	{Name: "Ident", Pattern: `[a-zA-Z_]\w*`},
	{Name: "Dot", Pattern: `\.`},
	{Name: "String", Pattern: `"(?:\\.|[^"])*"`},
	{Name: "Punct", Pattern: `[-+*/%,;:=><!&|?(){}\[\]@]`},
	{Name: "Whitespace", Pattern: `[ \t\n\r]+`},
})
var gslIdent = gslLexer.Symbols()["Ident"]
var gslInt = gslLexer.Symbols()["Int"]
var gslFloat = gslLexer.Symbols()["Float"]
var gslDot = gslLexer.Symbols()["Dot"]
var gslString = gslLexer.Symbols()["String"]

var parser = participle.MustBuild[TopLevel](options...)
var importsParser = participle.MustBuild[Imports](options...)
var declarationsParser = participle.MustBuild[Declarations](options...)
var returnExpressionsParser = participle.MustBuild[ReturnExpressions](options...)
var expressionParser = participle.MustBuild[Expression](options...)
var options = []participle.Option{
	participle.Lexer(gslLexer),
	participle.Elide("Whitespace", "Comment"),
	// Lookahead 3 for distinguishing between qualified function calls and qualified references
	participle.UseLookahead(3),
	// CaptionDirective precedes AnnotatedDeclaration: both begin with '@', and
	// a caption answers NextMatch for any other name.
	participle.Union[Declaration](&NamedFunction{}, &PropertyAssignment{}, &Assignment{}, &CaptionDirective{}, &AnnotatedDeclaration{}),
	// Order is important here. ImportRef is first so the `importStep`/`importMesh`
	// keywords are matched before they could be consumed as a plain Reference.
	participle.Union[Value](&ImportRef{}, &Number{}, &FunctionCall{}, &QualifiedRef{}, &Reference{}, &AnonCall{}, &SubExpression{}, &Collection{}, &String{}, &AnnotatedExpr{}),
}

// Parse parses all source files in a package into a program.Package
// along with any non-fatal parser diagnostics.
//
// Invariants:
//   - The returned *program.Package is never nil.
//   - Package.Files always contains at least one non-nil *program.PackageFile
//     (len(pkg.Files) >= 1 and pkg.Files[0] != nil).
//   - If a syntax or semantic error occurs, Parse returns the *program.Error and
//     pkg preserves all files, scene metadata, imports, and declarations
//     completed prior to the error.
func Parse(sources []string) (*program.Package, []program.Diagnostic, error) {
	pkg := &program.Package{
		VersionMajor: program.VersionMajor,
		VersionMinor: program.VersionMinor,
		Files:        make([]*program.PackageFile, 0, max(1, len(sources))),
	}
	if len(sources) == 0 {
		pkgFile := &program.PackageFile{}
		pkg.Files = append(pkg.Files, pkgFile)
		p, err := recordFileError(pkg, pkgFile, "", errors.New("no sources provided to parse"))
		return p, nil, err
	}

	prog := &program.Program{
		Primary: pkg,
	}
	progScope, err := scope.Init(prog)
	if err != nil {
		pkgFile := &program.PackageFile{}
		pkg.Files = append(pkg.Files, pkgFile)
		p, err := recordFileError(pkg, pkgFile, "", err)
		return p, nil, err
	}
	pkgScope := progScope.Primary

	var diags []program.Diagnostic
	for i, source := range sources {
		pkgFile := &program.PackageFile{}
		pkg.Files = append(pkg.Files, pkgFile)
		pkgFileScope := pkgScope.NewPkgFileScope(pkgFile)

		topLevel, perr := parser.ParseString("", source)
		if topLevel == nil {
			if perr == nil {
				perr = internal.Err(errors.New("nil AST with no parse error"))
			}
			p, err := recordFileError(pkg, pkgFile, source, perr)
			return p, diags, err
		}

		if i == 0 {
			if topLevel.Scene != nil {
				sc, err := newScene(topLevel.Scene.Size, topLevel.Scene.Grid,
					posToLocation(topLevel.Scene.Pos), posToLocation(topLevel.Scene.EndPos))
				if err != nil {
					p, err := recordFileError(pkg, pkgFile, source, participle.Errorf(topLevel.Scene.Pos, "%s", err.Error()))
					return p, diags, err
				}
				pkg.Scene = sc
			} else {
				sc, diag := fromLegacyCommentsWithDiag(source)
				pkg.Scene = sc
				if diag != nil {
					diags = append(diags, *diag)
				}
			}
		} else if topLevel.Scene != nil {
			p, err := recordFileError(pkg, pkgFile, source, participle.Errorf(topLevel.Scene.Pos, "@scene directive is only allowed in the first source file"))
			return p, diags, err
		}

<<<<<<< HEAD
		fileScope := diagBuilderScope{
			BuilderScope: pkgFileScope,
			source:       source,
			diags:        &diags,
		}
		if berr := buildPkgFile(&fileScope, topLevel); berr != nil {
=======
		if topLevel.Duration != nil {
			if i != 0 {
				p, err := recordFileError(pkg, pkgFile, source, participle.Errorf(topLevel.Duration.Pos, "@duration directive is only allowed in the first source file"))
				return p, diags, err
			}
			dur, err := newDuration(topLevel.Duration.Seconds,
				posToLocation(topLevel.Duration.Pos), posToLocation(topLevel.Duration.EndPos))
			if err != nil {
				p, err := recordFileError(pkg, pkgFile, source, participle.Errorf(topLevel.Duration.Pos, "%s", err.Error()))
				return p, diags, err
			}
			pkg.Duration = dur
		}

		pkg.Captions = append(pkg.Captions, takeCaptions(topLevel)...)

		impDiags, berr := buildPkgFile(pkgFileScope, source, topLevel)
		diags = append(diags, impDiags...)
		if berr != nil {
>>>>>>> main
			p, err := recordFileError(pkg, pkgFile, source, berr)
			return p, diags, err
		}

		if perr != nil {
			p, err := recordFileError(pkg, pkgFile, source, perr)
			return p, diags, err
		}

		if i < len(sources)-1 && len(topLevel.Return) > 0 {
			p, err := recordFileError(pkg, pkgFile, source, participle.Errorf(topLevel.Return[0].Pos, "return statement is only allowed in the last source file"))
			return p, diags, err
		}
	}

	return pkg, diags, nil
}

func recordFileError(pkg *program.Package, pkgFile *program.PackageFile, source string, err error) (*program.Package, error) {
	pkgFile.Source = source
	pErr := ParseError(source, err)
	return pkg, &pErr
}

func ParseError(source string, err error) program.Error {
	lines := strings.Split(source, "\n")
	lineNum, column, msg := 0, 0, err.Error()
	if pErr, ok := err.(participle.Error); ok {
		errPos := pErr.Position()
		lineNum, column, msg = errPos.Line, errPos.Column, pErr.Message()
	}
	lineNum, column, msg = innermostPosition(lineNum, column, msg, len(lines))

	if 1 <= lineNum && lineNum <= len(lines) {
		line := lines[lineNum-1]

		// GSL's ?: branches are LogicOr, not Expression — so nested
		// ternaries are illegal inline, and the bare participle error
		// ("unexpected token ?") doesn't tell the model how to fix it.
		// When the failing token is a ?, append a decomposition hint so
		// the Fix-error follow-up turn has actionable guidance.
		if column >= 1 && column <= len(line) && line[column-1] == '?' {
			msg += " — nested ternaries cannot be inlined; assign the inner conditional to a variable first, e.g. `inner = (b > 0) ? y : z; result = (a > 0) ? x : inner;`"
		}

		return program.Error{
			Line:    line,
			LineNum: lineNum,
			Column:  column,
			Length:  1,
			Message: msg,
		}
	}
	return program.Error{
		LineNum: 1,
		Column:  1,
		Message: err.Error(),
	}
}

// positionPrefix matches the "line:col: " participle.FormatError puts before a
// message when the position has no filename, as every GSL parse does.
var positionPrefix = regexp.MustCompile(`(?s)^(\d+):(\d+): (.*)$`)

// innermostPosition finds where a parse error really is. When a root
// Parseable's Parse fails, participle flattens the error to text and re-raises
// it at the lexer's current token, usually where the statement began, so each
// level stacks another "line:col: " onto the message ("2:14: 3:1: unexpected
// token"). The last prefix is the token that failed. It is taken while it
// names a line of the source, and the message is returned without the
// prefixes.
func innermostPosition(lineNum, column int, msg string, nLines int) (int, int, string) {
	for {
		m := positionPrefix.FindStringSubmatch(msg)
		if m == nil {
			return lineNum, column, msg
		}
		l, lErr := strconv.Atoi(m[1])
		c, cErr := strconv.Atoi(m[2])
		if lErr != nil || cErr != nil || l < 1 || l > nLines {
			return lineNum, column, msg
		}
		lineNum, column, msg = l, c, m[3]
	}
}

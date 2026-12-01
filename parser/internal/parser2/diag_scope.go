package parser2

import (
	"strings"
	"unicode/utf8"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/scope"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
	"github.com/alecthomas/participle/v2/lexer"
)

// diagBuilderScope wraps a scope.BuilderScope during AST construction so
// non-fatal parser diagnostics can be recorded across top-level, named-function,
// and anonymous-function scopes without allocating line slices on clean files.
type diagBuilderScope struct {
	scope.BuilderScope
	source string
	diags  *[]program.Diagnostic
}

func (s *diagBuilderScope) NewFnScope(fnName string, params []string) (scope.BuilderScope, error) {
	inner, err := s.BuilderScope.NewFnScope(fnName, params)
	if err != nil {
		return nil, err
	}
	return &diagBuilderScope{
		BuilderScope: inner,
		source:       s.source,
		diags:        s.diags,
	}, nil
}

func unwrapScope(s scope.Scope) scope.Scope {
	if ds, ok := s.(*diagBuilderScope); ok {
		return ds.BuilderScope
	}
	return s
}

func warnSpan(buildScope scope.BuilderScope, pos, endPos lexer.Position, msg string) {
	ds, ok := buildScope.(*diagBuilderScope)
	if !ok || ds.diags == nil {
		return
	}

	var line string
	length := 1
	if 0 <= pos.Offset && pos.Offset <= len(ds.source) {
		lineStart := strings.LastIndexByte(ds.source[:pos.Offset], '\n') + 1
		lineEnd := len(ds.source)
		if rel := strings.IndexByte(ds.source[pos.Offset:], '\n'); rel >= 0 {
			lineEnd = pos.Offset + rel
		}
		line = strings.TrimRight(ds.source[lineStart:lineEnd], "\r")
		if endPos.Line == pos.Line && endPos.Offset > pos.Offset && endPos.Offset <= len(ds.source) {
			length = max(utf8.RuneCountInString(ds.source[pos.Offset:endPos.Offset]), 1)
		} else {
			lineOffset := min(pos.Offset-lineStart, len(line))
			length = max(utf8.RuneCountInString(line[lineOffset:]), 1)
		}
	}

	*ds.diags = append(*ds.diags, program.Diagnostic{
		Severity: program.SeverityWarning,
		Line:     line,
		LineNum:  pos.Line,
		Column:   pos.Column,
		Length:   length,
		Message:  msg,
	})
}

func deprecatedLogicalCallWarning(name string) (string, bool) {
	switch name {
	case "not":
		return "functional `not(...)` is deprecated; use `!x` instead (or run `gsl fix`)", true
	case "and":
		return "functional `and(...)` is deprecated; use `&&` instead (or run `gsl fix`)", true
	case "or":
		return "functional `or(...)` is deprecated; use `||` instead (or run `gsl fix`)", true
	default:
		return "", false
	}
}

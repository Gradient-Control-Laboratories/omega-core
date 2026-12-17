package parser2

import (
	"fmt"

	participle "github.com/alecthomas/participle/v2"
	"github.com/alecthomas/participle/v2/lexer"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/scope"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// AttachmentDirective is @edge(a, b[, blend]) or @attachment(a, b[, blend]): where
// two surfaces of an interface model meet, which of them stops there, and the
// operator the parts that take that edge blend it with.
//
// Like @caption it is a directive rather than an annotation: it marks no
// declaration, stands among the top-level ones, and ends without a semicolon. Its
// arguments are expressions. Nothing is lowered for it.
type AttachmentDirective struct {
	Pos    lexer.Position
	Name   string           `parser:"'@' @( 'edge' | 'attachment' )"`
	Args   []*AnnotationArg `parser:"'(' ( @@ ( ',' @@ )* ','? )? ')'"`
	EndPos lexer.Position
}

func (*AttachmentDirective) isDeclaration() {}

func buildAttachment(buildScope scope.BuilderScope, d *AttachmentDirective) error {
	pkgFileScope, ok := unwrapScope(buildScope).(*scope.PkgFileScope)
	if !ok {
		return participle.Errorf(d.Pos, "@%s is a top-level directive and cannot appear inside a function", d.Name)
	}
	if len(d.Args) < 2 || len(d.Args) > 3 {
		return &participle.ParseError{
			Pos: d.Pos,
			Msg: fmt.Sprintf("@%s takes the two fields that meet, then the operator that blends them: @%s(a, b[, intersectRound(2)])", d.Name, d.Name),
		}
	}
	a := &program.Attachment{
		Start: posToLocation(d.Pos),
		End:   posToLocation(d.EndPos),
		Kind:  program.AttachmentKind_ATTACHMENT_FIRST_STOPS,
	}
	if d.Name == "edge" {
		a.Kind = program.AttachmentKind_ATTACHMENT_BOTH_STOP
	}
	for i, arg := range d.Args {
		built, err := buildExpression(buildScope, arg.Expr)
		if err != nil {
			return err
		}
		if i == 2 {
			a.Blend = built
			continue
		}
		a.Surfaces = append(a.Surfaces, built)
	}
	pkgFileScope.File.Attachments = append(pkgFileScope.File.Attachments, a)
	return nil
}

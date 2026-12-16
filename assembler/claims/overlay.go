package claims

import (
	"fmt"
	"strings"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
)

// The overlay is a second document made from the first: its returns are the
// quilts, and its colour fields carry numbers for the viewer's overlay pass
// rather than colours. It has a shader of its own, so the document's is the one
// it would have without a model.
//
//   - A quilt's colour is [trim, item, 0]: it is drawn where trim is negative, and
//     item is which of its rows or edges is there (see Row.ID), 0 for a quilt that
//     is not made of others.
//   - After the quilts comes one return per claim the document returns, at a
//     distance nothing reaches. Its colour is [item, edge, distance]: the claim's
//     item that makes the part's surface there (see Row.ID), and the nearest sharp
//     edge's ID with how far it is, for picking an edge that has no area.
//   - Then one more per claim, in the same order, whose colour is [distance, 0, 0]:
//     the claim itself, for finding its surface where the model's pass has lost it.
//   - Then one per attachment, whose colour is [a, b, trim]: its two fields, which
//     are both zero on the curve where the surfaces meet, drawn where trim is
//     negative.

// far is a distance nothing is at. It reads p, as a lone edge's ID does, because a
// colour's constants are held to 0..1, and these are not colours.
const far = "(p.x * 0.0 + 1000000.0)"

// untrimmed is the trim of a quilt no attachment stops: negative everywhere.
const untrimmed = "-" + far

// ownerTolerance is how closely a row's value has to be the claim's own for the
// row to make the surface there. They are compared with each other, not with
// zero, since a march stops short of the surface; on a face they are the same
// sum, so this is for rounding alone.
const ownerTolerance = "0.0005"

// Returns are the names of what an overlay's returns stand for, in order: the
// quilts, the claims twice over, and the attachments.
type Returns struct {
	Quilts, Claims, Attachments []string
}

// Overlay is the second document. returned are the names the document returns.
func Overlay(source string, g *Graph, returned []string) (overlay string, names Returns, ok bool) {
	blank := blankComments(source)
	start, end, found := returnStatement(blank)
	if !found {
		return "", names, false
	}
	names = Returns{Quilts: []string{}, Claims: []string{}, Attachments: []string{}}
	var b strings.Builder
	b.WriteString(source[:start])
	// The text before the return is as it was, so a slider keeps the place its
	// uniform is named by.
	b.WriteString("\n")
	var returns, bodies []string
	for _, c := range g.Claims {
		fmt.Fprintf(&b, "overlayItem_%s = %s;\n", c.Name, g.itemText(c))
	}
	for i, q := range g.Quilts {
		name, item := fmt.Sprintf("overlayQuilt%d", i+1), "0.0"
		if g.claim(q.Name) != nil {
			item = "overlayItem_" + q.Name
		}
		fmt.Fprintf(&b, "%s = %s + 0.0;\n%s.color = [%s, %s, 0.0];\n", name, q.Name, name, g.trimText(q.Name), item)
		names.Quilts = append(names.Quilts, q.Name)
		returns = append(returns, name)
	}
	for i, name := range returned {
		c := g.claim(name)
		if c == nil {
			continue
		}
		owner := fmt.Sprintf("overlayClaim%d", i+1)
		edge, distance := g.sharpEdgeText(c)
		fmt.Fprintf(&b, "%s = %s;\n%s.color = [overlayItem_%s, %s, %s];\n", owner, far, owner, name, edge, distance)
		body := fmt.Sprintf("overlayBody%d", i+1)
		fmt.Fprintf(&b, "%s = %s;\n%s.color = [%s, 0.0, 0.0];\n", body, far, body, name)
		names.Claims = append(names.Claims, name)
		returns = append(returns, owner)
		bodies = append(bodies, body)
	}
	returns = append(returns, bodies...)
	for i, a := range g.Attachments {
		curve := fmt.Sprintf("overlayCurve%d", i+1)
		fmt.Fprintf(&b, "%s = %s;\n%s.color = [%s, %s, %s];\n", curve, far, curve, a.Surfaces[0].Field, a.Surfaces[1].Field, g.curveTrimText(a))
		names.Attachments = append(names.Attachments, a.Name)
		returns = append(returns, curve)
	}
	if len(returns) == 0 {
		return "", names, false
	}
	b.WriteString("return " + strings.Join(returns, ", ") + ";")
	b.WriteString(source[end:])
	return b.String(), names, true
}

// trimText is a field that is negative where a quilt is drawn: where every field
// an attachment stops it at is, as the annotations have them (Quilt.Stops).
func (g *Graph) trimText(quilt string) string { return insideText(g.stopsAt(quilt, nil)) }

// curveTrimText is a field that is negative where an attachment's curve is drawn:
// on both surfaces, as far as whatever else stops them.
func (g *Graph) curveTrimText(a *Attachment) string {
	return insideText(append(g.stopsAt(a.Surfaces[0].Name, a), g.stopsAt(a.Surfaces[1].Name, a)...))
}

// stopsAt are the fields a quilt is stopped at, by any attachment but one.
func (g *Graph) stopsAt(quilt string, but *Attachment) []string {
	var sides []string
	for _, a := range g.Attachments {
		for i, s := range a.Surfaces {
			if a != but && s.Name == quilt && a.stops(i) {
				sides = append(sides, a.Surfaces[1-i].Field)
			}
		}
	}
	return sides
}

// insideText is a field that is negative where all of them are, or everywhere for
// none.
func insideText(sides []string) string {
	switch len(sides) {
	case 0:
		return untrimmed
	case 1:
		return sides[0]
	default:
		return "max(" + strings.Join(sides, ", ") + ")"
	}
}

// itemText is the number of the claim's item that makes its surface at p, or 0.
func (g *Graph) itemText(c *Claim) string {
	var b strings.Builder
	depth := 0
	test := func(field, item string) {
		fmt.Fprintf(&b, "abs(%s - (%s)) < %s ? %s : (", c.Name, field, ownerTolerance, item)
		depth++
	}
	for _, r := range c.Rows {
		item := fmt.Sprintf("%d.0", r.ID)
		if r.Kind == kindMade {
			item = fmt.Sprintf("%d.0 + overlayItem_%s", r.ID, r.Surface)
		}
		test(rowText(r), item)
	}
	for _, e := range c.Edges {
		if e.Mode != modeSharp {
			test(c.madeText(e), fmt.Sprintf("%d.0", e.ID))
		}
	}
	b.WriteString("0.0")
	b.WriteString(strings.Repeat(")", depth))
	return b.String()
}

// madeText is the field of a blended edge alone. A call that blends more than its two
// rows offsets them all by one average.
func (c *Claim) madeText(e Edge) string {
	if !e.many || e.Offset == nil {
		return c.edgeText(e)
	}
	by, a, b := e.Offset.Text, rowText(c.Rows[e.A]), rowText(c.Rows[e.B])
	if c.Op == opAny {
		return fmt.Sprintf("%s - %s([%s - (%s), %s - (%s)])", by, e.Operator, by, a, by, b)
	}
	return fmt.Sprintf("%s([%s - %s, %s - %s]) + %s", e.Operator, a, by, b, by, by)
}

// sharpEdgeText is the ID of the claim's nearest sharp edge, and the distance to
// it: how far the farther of its two rows is from making the surface.
func (g *Graph) sharpEdgeText(c *Claim) (id, distance string) {
	id, distance = "0.0", far
	for _, e := range c.Edges {
		if e.Mode != modeSharp {
			continue
		}
		d := fmt.Sprintf("max(abs(%s - (%s)), abs(%s - (%s)))", c.Name, rowText(c.Rows[e.A]), c.Name, rowText(c.Rows[e.B]))
		if distance == far {
			id, distance = fmt.Sprintf("(p.x * 0.0 + %d.0)", e.ID), d
			continue
		}
		id = fmt.Sprintf("((%s) < (%s) ? %d.0 : (%s))", d, distance, e.ID, id)
		distance = fmt.Sprintf("min(%s, %s)", d, distance)
	}
	return id, distance
}

// Evaluate gives the model's numbers their values, with every slider where the
// document starts it. A number that depends on the clock, or on anything else
// without one value, is left without.
func (g *Graph) Evaluate(source string, opts ...assembler.Option) error {
	var numbers []*Number
	blend := func(call *BlendCall) {
		if call != nil {
			for i := range call.Params {
				numbers = append(numbers, &call.Params[i])
			}
		}
	}
	for _, o := range g.Operators {
		blend(&o.BlendCall)
	}
	for _, a := range g.Attachments {
		blend(a.Own)
	}
	for _, c := range g.Claims {
		for i := range c.Rows {
			if c.Rows[i].Kind != kindOther {
				numbers = append(numbers, &c.Rows[i].Offset)
			}
		}
		for i := range c.Edges {
			blend(c.Edges[i].Own)
			if n := c.Edges[i].Offset; n != nil {
				numbers = append(numbers, n)
			}
		}
	}
	if len(numbers) == 0 {
		return nil
	}
	start, end, ok := returnStatement(blankComments(source))
	if !ok {
		return nil
	}
	var b strings.Builder
	b.WriteString(withoutRanges(source[:start]))
	returns := make([]string, len(numbers))
	for i, n := range numbers {
		returns[i] = fmt.Sprintf("modelNumber%d", i+1)
		fmt.Fprintf(&b, "\n%s = %s;", returns[i], n.Text)
	}
	b.WriteString("\nreturn " + strings.Join(returns, ", ") + ";" + withoutRanges(source[end:]))
	res, err := assembler.Assemble([]string{b.String()}, opts...)
	if err != nil {
		return err
	}
	for i, op := range res.Program.Returns() {
		if i >= len(numbers) {
			break
		}
		switch {
		case len(op.ConstValues) == 1:
			v := op.ConstValues[0]
			numbers[i].Value = &v
		case op.GetReference() == nil && op.GetExpression() == nil && op.GetFnCall() == nil && op.GetPropRef() == nil:
			v := op.GetValue()
			numbers[i].Value = &v
		}
	}
	return nil
}

// withoutRanges blanks the @range annotations, so a slider is the number it
// starts at.
func withoutRanges(source string) string {
	blank := blankComments(source)
	out := []byte(source)
	for from := 0; ; {
		i := strings.Index(blank[from:], "@range")
		if i < 0 {
			return string(out)
		}
		i += from
		open := i + len("@range")
		for open < len(blank) && blank[open] == ' ' {
			open++
		}
		from = open
		if open >= len(blank) || blank[open] != '(' {
			continue
		}
		end := closes(blank, open)
		if end < 0 {
			return string(out)
		}
		for j := i; j <= end; j++ {
			if out[j] != '\n' {
				out[j] = ' '
			}
		}
		from = end
	}
}

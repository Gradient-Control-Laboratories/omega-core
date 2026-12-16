// Package claims reads and edits a document's interface model: the nominal
// surfaces its parts are designed from (@quilt), those made of others (@claim), where
// two of them meet (@edge, @attachment), and the parts (@part).
//
// A quilt is a field shown as the surface where it is zero. The signs of the
// quilts divide space into cells, and a claim selects cells, as a selective
// geometric complex does (Rossignac and O'Connor, 1989): it is inside all of its
// rows, or any of them, where a row is a surface, a side of it, and how far the
// claim stands off it. Its own boundary is a surface again, so a claim is a compound
// quilt, as a stepped parting surface is of three planes. A part is a claim too, one
// that is made and goes in the bill of materials rather than one to design from.
//
// Where two surfaces meet, an annotation says which of them stops there, and that is
// both what is drawn of them and which edges there can be. With @edge(a, b) each
// stops at the other: there is one, the edge of what is inside both fields, and a
// claim is inside it or is everything else. With @attachment(a, b) a stops at b,
// and there are two, inside b on either side of a. Both are Attachments here.
//
// An annotation's third argument is the blend an edge there has: an operator on the
// fields that meet, such as intersectRound(2), and ordinarily a variable that is
// one. A claim takes the edge by calling that variable on its own two sides, so what
// it makes is in its code and nowhere else. An edge can have a blend of its own.
//
// What either is made of on the way needs no annotation: a variable that joins
// surfaces is a piece of whatever names it.
//
// The model is the document's text: Read finds it, Apply writes a change back as
// the GSL an author would write, and nothing is kept anywhere else. What Read
// cannot take apart it reports as a row with its text alone.
package claims

import (
	"fmt"
	"regexp"
	"slices"
	"strings"

	"github.com/Gradient-Control-Laboratories/omega-core/parser"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// The operations a claim joins its rows with.
const (
	opAll = "all" // inside every row: max, intersectX
	opAny = "any" // inside any row: min, unionX
)

// What an edge's blend comes from.
const (
	modeShared  = "shared"  // an operator the claim calls by name
	modeSpecial = "special" // numbers of the claim's own
	modeSharp   = "sharp"   // none
)

// What stops where two surfaces meet, by the annotation that says so.
const (
	kindEdge       = "edge"       // each stops at the other: an L
	kindAttachment = "attachment" // the first stops at the second, which runs through: a T
)

// Kinds of row.
const (
	kindQuilt = "quilt" // a quilt that is a field of its own
	kindMade  = "made"  // a surface with rows of its own: a Claim, whatever its role
	kindRole  = "role"  // a fastener, in the part of it the claim has (Row.Role)
	kindOther = "other" // an expression Read does not take apart
)

// What a Claim is in the document.
const (
	rolePart  = "part"  // a part: @part
	roleClaim = "claim" // a compound quilt, a surface made of others: @claim
	rolePiece = "piece" // a step toward one of those, with no annotation
)

// A Number is a number of the model as the document writes it, with its value
// when it has one without a slider being moved.
type Number struct {
	Text  string   `json:"text"`
	Value *float64 `json:"value,omitempty"`
}

// A Quilt is a surface that shows: a nominal one, or one made of others, which has a
// Claim of its name.
type Quilt struct {
	Name   string   `json:"name"`
	Line   int      `json:"line"`
	Text   string   `json:"text"`
	UsedBy []string `json:"usedBy"`
	// Uses are all the places it is used, where UsedBy is the claims with a row of it.
	Uses []Use `json:"uses"`
	// Stops are where it stops: it is drawn where all of them hold, and runs to
	// the edge of the scene when it has none.
	Stops []Stop `json:"stops"`
}

// A Stop is one attachment a quilt stops at: the side of the other surface it is
// drawn on, as a condition.
type Stop struct {
	Attachment string `json:"attachment"`
	Where      string `json:"where"`
}

// A Surface is one of an attachment's two fields: a surface or, with Flip, its
// negative, and an offset added to that. Whatever stops there is kept where the
// field is negative.
type Surface struct {
	Name   string `json:"name"`
	Flip   bool   `json:"flip"`
	Offset string `json:"offset"`
	// Field is the field as the annotation has it.
	Field string `json:"field"`
	// Side is where the field is negative, as a condition on the surface, and
	// Beyond is where it is not.
	Side   string `json:"side"`
	Beyond string `json:"beyond"`

	offset []term
}

// A BlendCall is a blend as the document writes it: one of the library's with its
// numbers, or, with no Blend, whatever its Text is.
type BlendCall struct {
	Blend  string   `json:"blend,omitempty"`
	Params []Number `json:"params,omitempty"`
	Text   string   `json:"text"`
}

// An Operator is a blend the document names: a variable, or a function of its own,
// that is called on the list of fields that meet.
type Operator struct {
	Name string `json:"name"`
	Line int    `json:"line"`
	BlendCall
	UsedBy []string `json:"usedBy"`

	start, end int // the assignment's span, to its semicolon; none for a function
}

// An Attachment is where two surfaces meet: which of them stops there, the edges
// that makes, and the blend of the claims that take one.
type Attachment struct {
	// Name tells it from the others: its two surfaces, whichever stops.
	Name     string     `json:"name"`
	Line     int        `json:"line"`
	Kind     string     `json:"kind"`
	Surfaces [2]Surface `json:"surfaces"`
	// Operator is the variable its blend is. Without one, Own is a blend written in
	// the annotation, which a claim has no name to call, or nil for none at all.
	Operator string     `json:"operator,omitempty"`
	Own      *BlendCall `json:"own,omitempty"`
	UsedBy   []string   `json:"usedBy"`

	start, end int
}

// A Claim is what is made of sides of surfaces: a part, a compound quilt, or a piece of
// either. Role says which.
type Claim struct {
	Name string `json:"name"`
	Line int    `json:"line"`
	Role string `json:"role"`
	// Op is how the rows join: inside "all" of them or "any" of them.
	Op    string `json:"op"`
	Rows  []Row  `json:"rows"`
	Edges []Edge `json:"edges"`
	// Items is how many numbers the rows and edges take, theirs and those of what
	// they name (see Row.ID).
	Items  int      `json:"items"`
	UsedBy []string `json:"usedBy"`

	start, end int
}

// A Row is a surface a claim names: which side of it, and how far off.
type Row struct {
	// ID is the number of the row among its claim's items: the overlay shader
	// answers with it for a pixel of the part this row makes. A row whose surface
	// is made of others is followed by that one's items, so ID+n is item n of it.
	ID      int    `json:"id"`
	Kind    string `json:"kind"`
	Surface string `json:"surface"`
	// Flip is true on the far side of the surface, where its field is positive.
	Flip bool `json:"flip"`
	// Offset is added to the side's field: positive takes material off the part.
	Offset Number `json:"offset"`
	// Role is what the claim is to the fastener Surface names.
	Role string `json:"role,omitempty"`

	offset []term
	call   string // a role as it is written
}

// isSurface reports whether the row is a side of a surface of the model.
func (r Row) isSurface() bool { return r.Kind == kindQuilt || r.Kind == kindMade }

// An Edge is where two of a claim's rows meet.
type Edge struct {
	ID   int    `json:"id"`
	A    int    `json:"a"`
	B    int    `json:"b"`
	Mode string `json:"mode"`
	// Operator is what a shared edge calls, and Attachment the one that has it there.
	Operator   string `json:"operator,omitempty"`
	Attachment string `json:"attachment,omitempty"`
	// Offers are the attachments with an edge between the two rows, on the claim's
	// side of them.
	Offers []string `json:"offers,omitempty"`
	// Own is a special edge's blend.
	Own *BlendCall `json:"own,omitempty"`
	// Offset is how far a shared blend is offset with the part, when it is.
	Offset *Number `json:"offset,omitempty"`
	// Warning says that the attachment has no such edge.
	Warning string `json:"warning,omitempty"`

	// follows is whether the blend is offset as the rows are, as an @edge's is.
	follows bool
	// base is what of rows A's and B's offsets is the attachment's own rather than
	// the claim's, so the blend is not offset for it.
	base [2][]term
	// many is whether the edge's call blends more than its two rows.
	many bool
	// swapped is an edge whose boolean names row B first.
	swapped bool
}

// A Graph is a document's interface model.
type Graph struct {
	Quilts      []*Quilt      `json:"quilts"`
	Operators   []*Operator   `json:"operators"`
	Attachments []*Attachment `json:"attachments"`
	Claims      []*Claim      `json:"claims"`
	Fasteners   []*Fastener   `json:"fasteners"`
	// Blends are the choices for an edge.
	Blends []Blend `json:"blends"`

	// datums are the cylinders fasteners are placed on, by the variable.
	datums map[string]*datum
}

// NewGraph is a model with nothing in it.
func NewGraph() *Graph {
	return &Graph{Quilts: []*Quilt{}, Operators: []*Operator{}, Attachments: []*Attachment{}, Claims: []*Claim{}, Fasteners: []*Fastener{}, Blends: Blends(), datums: map[string]*datum{}}
}

func (g *Graph) claim(name string) *Claim {
	for _, c := range g.Claims {
		if c.Name == name {
			return c
		}
	}
	return nil
}

func (g *Graph) attachment(name string) *Attachment {
	for _, a := range g.Attachments {
		if a.Name == name {
			return a
		}
	}
	return nil
}

func (g *Graph) operator(name string) *Operator {
	for _, o := range g.Operators {
		if o.Name == name {
			return o
		}
	}
	return nil
}

func (g *Graph) kind(name string) string {
	if g.claim(name) != nil {
		return kindMade
	}
	for _, q := range g.Quilts {
		if q.Name == name {
			return kindQuilt
		}
	}
	return ""
}

// Read is the interface model of a document that compiles, or nil when it
// annotates none.
func Read(source string) (*Graph, error) {
	res, err := parser.ParsePackage([]string{source})
	if err != nil {
		return nil, err
	}
	g := NewGraph()
	blank := blankComments(source)
	file := res.Package.Files[0]
	// A blend an annotation names is an operator whatever it is written as.
	named := map[string]bool{}
	for _, a := range file.Attachments {
		if r := a.Blend.GetReference(); r != nil {
			named[r.Name] = true
		}
	}
	for _, fn := range file.FnTypes {
		if named[fn.Name] {
			g.Operators = append(g.Operators, &Operator{Name: fn.Name, Line: functionLine(blank, fn.Name), BlendCall: BlendCall{Text: fn.Name}})
		}
	}
	for _, assign := range file.Assignments {
		if len(assign.Variables) != 1 {
			continue
		}
		name := assign.Variables[0].Name
		line := int(assign.Start.Line)
		start := int(assign.Start.Offset)
		end := statementEnd(blank, start)
		if end < 0 {
			return nil, fmt.Errorf("line %d: %s has no end", line, name)
		}
		eq := strings.IndexByte(blank[start:end], '=')
		text := strings.TrimSpace(blank[start+eq+1 : end])
		made := &Claim{Name: name, Line: line, Role: rolePiece, Edges: []Edge{}, start: start, end: end}
		switch assign.GetModelRole().GetKind() {
		case program.ModelRoleKind_MODEL_ROLE_QUILT, program.ModelRoleKind_MODEL_ROLE_CLAIM:
			// Either is a surface that shows. One made of others has rows as well,
			// whichever it is marked.
			g.Quilts = append(g.Quilts, &Quilt{Name: name, Line: line, Text: strings.Join(strings.Fields(text), " ")})
			made.Role = roleClaim
			g.addMade(made, text)
		case program.ModelRoleKind_MODEL_ROLE_PART:
			made.Role = rolePart
			g.readClaim(made, text)
			g.Claims = append(g.Claims, made)
		default:
			if f := fastenerOf(text); f != nil {
				f.Name, f.Line, f.start, f.end = name, line, start, end
				g.Fasteners = append(g.Fasteners, f)
				continue
			}
			if datum := datumOf(text); datum != nil {
				datum.start, datum.end = start, end
				g.datums[name] = datum
				continue
			}
			if call := blendCall(text); call.Blend != "" || named[name] {
				g.Operators = append(g.Operators, &Operator{Name: name, Line: line, BlendCall: call, start: start, end: end})
				continue
			}
			g.addMade(made, text)
		}
	}
	for _, role := range file.Attachments {
		a := &Attachment{Line: int(role.Start.Line), Kind: kindAttachment, start: int(role.Start.Offset), end: int(role.End.Offset)}
		if role.Kind == program.AttachmentKind_ATTACHMENT_BOTH_STOP {
			a.Kind = kindEdge
		}
		if err := g.readAttachment(a, blank[a.start:a.end]); err != nil {
			return nil, fmt.Errorf("line %d: %w", a.Line, err)
		}
		g.Attachments = append(g.Attachments, a)
	}
	g.dropLoosePieces()
	if len(g.Quilts)+len(g.Attachments)+len(g.Claims) == 0 {
		return nil, nil
	}
	for _, c := range g.Claims {
		g.findAttachments(c)
	}
	g.number()
	g.noteUses(blank)
	return g, nil
}

// functionLine is the line a document declares a function on.
func functionLine(blank, name string) int {
	at := regexp.MustCompile(`(?m)^[ \t]*` + name + `\s*\(`).FindStringIndex(blank)
	if at == nil {
		return 1
	}
	return strings.Count(blank[:at[1]], "\n") + 1
}

// addMade adds c, read from text, if it is made of the model's surfaces.
func (g *Graph) addMade(c *Claim, text string) {
	g.readClaim(c, text)
	if slices.ContainsFunc(c.Rows, Row.isSurface) {
		g.Claims = append(g.Claims, c)
	}
}

// dropLoosePieces leaves out the pieces no claim, quilt or attachment comes to:
// variables that read a surface for a reason of their own.
func (g *Graph) dropLoosePieces() {
	used := map[string]bool{}
	for _, c := range g.Claims {
		if c.Role != rolePiece {
			g.surfacesOf(c.Name, used)
		}
	}
	for _, a := range g.Attachments {
		for _, s := range a.Surfaces {
			g.surfacesOf(s.Name, used)
		}
	}
	kept := g.Claims[:0]
	for _, c := range g.Claims {
		if used[c.Name] {
			kept = append(kept, c)
		}
	}
	g.Claims = kept
}

// readAttachment reads an annotation: its two fields, then its blend.
func (g *Graph) readAttachment(a *Attachment, text string) error {
	_, args, _ := callOf(strings.TrimPrefix(text, "@"))
	for i := range a.Surfaces {
		name, flip, offset, ok := g.side(args[i])
		if !ok {
			return fmt.Errorf("@%s is given %s, which is not a quilt or a claim with a sign and an offset at most", a.Kind, args[i])
		}
		a.Surfaces[i].set(name, flip, offset)
	}
	names := []string{a.Surfaces[0].Name, a.Surfaces[1].Name}
	slices.Sort(names)
	a.Name = strings.Join(names, " × ")
	for n := 2; g.attachment(a.Name) != nil; n++ {
		a.Name = fmt.Sprintf("%s × %s (%d)", names[0], names[1], n)
	}
	if len(args) < 3 {
		return nil
	}
	blend := args[2]
	if identifier.MatchString(blend) {
		o := g.operator(blend)
		if o == nil {
			return fmt.Errorf("no blend is named %s", blend)
		}
		a.Operator, blend = blend, o.Text
	} else {
		call := blendCall(blend)
		a.Own = &call
	}
	if name, _, ok := callOf(blend); ok && strings.HasPrefix(name, "union") {
		return fmt.Errorf("%s is for what is inside either field, and an edge's blend is for what is inside both: an intersection, such as intersectRound(2)", blend)
	}
	return nil
}

func (s *Surface) set(name string, flip bool, offset []term) {
	*s = Surface{Name: name, Flip: flip, Offset: sumText(offset), offset: offset}
	s.Field = sumText(append([]term{{flip, name}}, offset...))
	// -s + offset < 0 is s > offset, and s + offset < 0 is s < -offset.
	if flip {
		s.Side, s.Beyond = name+" > "+sumText(offset), name+" < "+sumText(offset)
	} else {
		s.Side, s.Beyond = name+" < "+sumText(negated(offset)), name+" > "+sumText(negated(offset))
	}
}

// stops reports whether the attachment's surface i stops at the other.
func (a *Attachment) stops(i int) bool {
	return a.Kind == kindEdge || i == 0
}

// A boolean is a call that joins fields: which way, and with which blend. That is a
// library blend's numbers, an operator the call names, or neither where the fields
// meet sharp.
type boolean struct {
	op       string
	fields   []string
	own      *BlendCall
	operator string
	// offsets are the fields' own where the blend is offset with them, as the claim
	// library's booleans do.
	offsets []string
}

// booleanOf reads text as a call to a boolean.
func (g *Graph) booleanOf(text string) (b boolean, ok bool) {
	if terms := termsOf(text); len(terms) == 1 && terms[0].neg {
		// What is not inside all of them is outside any of them.
		if b, ok = g.booleanOf(terms[0].text); !ok || b.operator == "" || b.op != opAll || b.offsets != nil {
			return b, false
		}
		b.op, b.fields = opAny, negatedFields(b.fields)
		return b, true
	}
	name, args, isCall := callOf(text)
	if !isCall || len(args) == 0 {
		return b, false
	}
	if g.operator(name) != nil {
		b.op, b.operator = opAll, name
		b.fields, ok = listOf(args[0])
		return b, ok && len(args) == 1
	}
	switch name {
	case intersectBlend, unionBlend:
		return g.claimBoolean(name, args)
	case "max", "intersectSharp":
		b.op, b.fields = opAll, args
	case "min", "unionSharp":
		b.op, b.fields = opAny, args
	case "differenceSharp":
		b.op, b.fields = opAll, append(args[:1:1], negatedFields(args[1:])...)
	default:
		var suffix string
		difference := false
		if s, found := strings.CutPrefix(name, "intersect"); found {
			b.op, suffix = opAll, s
		} else if s, found := strings.CutPrefix(name, "union"); found {
			b.op, suffix = opAny, s
		} else if s, found := strings.CutPrefix(name, "difference"); found {
			b.op, suffix, difference = opAll, s, true
		}
		blend, found := blendOfSuffix(suffix)
		if !found || len(args) <= len(blend.Params) {
			return b, false
		}
		cut := len(args) - len(blend.Params)
		own := newCall(blend, args[cut:])
		b.own, b.fields = &own, args[:cut]
		if difference {
			b.fields = append(args[:1:1], negatedFields(args[1:cut])...)
		}
	}
	if len(b.fields) == 1 {
		if b.fields, ok = listOf(b.fields[0]); !ok {
			return b, false
		}
	}
	return b, len(b.fields) > 0
}

// claimBoolean reads a call to one of the claim library's booleans: the fields, the
// offset of each where there are any, and the operator.
func (g *Graph) claimBoolean(name string, args []string) (b boolean, ok bool) {
	b.op = opAll
	if name == unionBlend {
		b.op = opAny
	}
	if len(args) != 2 && len(args) != 3 {
		return b, false
	}
	if b.fields, ok = listOf(args[0]); !ok {
		return b, false
	}
	last := args[len(args)-1]
	if len(args) == 3 {
		if b.offsets, ok = listOf(args[1]); !ok || len(b.offsets) != len(b.fields) {
			return b, false
		}
	}
	if g.operator(last) != nil {
		b.operator = last
		return b, true
	}
	own := blendCall(last)
	b.own = &own
	return b, own.Blend != "" && b.offsets == nil
}

func (g *Graph) readClaim(c *Claim, text string) {
	c.Op = opAll
	b, ok := g.booleanOf(text)
	if !ok {
		c.addRow(g.readRow(text))
		return
	}
	c.Op = b.op
	g.readFields(c, b)
}

func (g *Graph) readFields(c *Claim, b boolean) {
	if b.own == nil && b.operator == "" {
		for _, field := range b.fields {
			if inner, ok := g.booleanOf(field); ok && inner.op == c.Op {
				g.readFields(c, inner)
				continue
			}
			c.addRow(g.readRow(field))
		}
		return
	}
	rows := make([]int, len(b.fields))
	written := make([][]term, len(b.fields)) // the offset in each field, apart from b.offsets
	for i, field := range b.fields {
		r := g.readRow(field)
		written[i] = r.offset
		if b.offsets != nil {
			r.setOffset(sumText(append(slices.Clone(r.offset), offsetTerms(b.offsets[i])...)))
		}
		rows[i] = c.addRow(r)
	}
	for i, ra := range rows {
		for j, rb := range rows[i+1:] {
			// Two offsets of one surface are parallel: they meet nowhere, so
			// a blend of many rows makes no edge of them.
			same := c.Rows[ra].isSurface() && c.Rows[ra].Surface == c.Rows[rb].Surface
			if ra == rb || c.edge(ra, rb) != nil || (same && len(rows) > 2) {
				continue
			}
			e := Edge{A: min(ra, rb), B: max(ra, rb), swapped: ra > rb, Mode: modeSpecial, Own: b.own, Operator: b.operator, follows: b.offsets != nil, many: len(rows) > 2}
			if b.operator != "" {
				e.Mode = modeShared
			}
			if e.follows {
				e.Offset = averageOf(b.offsets)
				e.base = [2][]term{written[i], written[i+1+j]}
				if e.swapped {
					e.base[0], e.base[1] = e.base[1], e.base[0]
				}
			}
			c.Edges = append(c.Edges, e)
		}
	}
}

var identifier = regexp.MustCompile(`^[A-Za-z_]\w*$`)

// averageOf is how far the claim library offsets a blend for those offsets, or nil
// for not at all.
func averageOf(offsets []string) *Number {
	sum, moved := make([]string, len(offsets)), false
	for i, o := range offsets {
		sum[i] = "(" + o + ")"
		moved = moved || len(offsetTerms(o)) > 0
	}
	if !moved {
		return nil
	}
	return &Number{Text: fmt.Sprintf("(%s) / %d", strings.Join(sum, " + "), len(sum))}
}

// readRow reads a field as a side of a surface.
func (g *Graph) readRow(text string) Row {
	if r, ok := g.roleOf(text); ok {
		return r
	}
	if surface, flip, offset, ok := g.side(text); ok {
		return Row{Kind: g.kind(surface), Surface: surface, Flip: flip, Offset: Number{Text: sumText(offset)}, offset: offset}
	}
	surface, flip := strings.Join(strings.Fields(unwrap(text)), " "), false
	if terms := termsOf(text); len(terms) == 1 && terms[0].neg && strings.HasPrefix(terms[0].text, "(") {
		surface, flip = strings.Join(strings.Fields(unwrap(terms[0].text)), " "), true
	}
	return Row{Kind: kindOther, Surface: surface, Flip: flip, Offset: Number{Text: "0"}}
}

// negatedFields are fields with the sign of each the other way.
func negatedFields(fields []string) []string {
	out := make([]string, len(fields))
	for i, f := range fields {
		if terms := termsOf(f); len(terms) == 1 && terms[0].neg {
			out[i] = terms[0].text
		} else {
			out[i] = "-(" + f + ")"
		}
	}
	return out
}

// side reads text as plus or minus one surface, plus an offset.
func (g *Graph) side(text string) (surface string, flip bool, offset []term, ok bool) {
	text = unwrap(text)
	if identifier.MatchString(text) {
		return text, false, nil, g.kind(text) != ""
	}
	terms := termsOf(text)
	if len(terms) == 1 && !terms[0].neg {
		return "", false, nil, false
	}
	for _, t := range terms {
		s, f, o, isSide := g.side(t.text)
		if !isSide {
			if g.mentions(t.text) {
				return "", false, nil, false
			}
			offset = append(offset, t)
			continue
		}
		if ok {
			return "", false, nil, false
		}
		surface, flip, ok = s, f != t.neg, true
		if t.neg {
			o = negated(o)
		}
		offset = append(offset, o...)
	}
	return surface, flip, offsetTerms(sumText(offset)), ok
}

var word = regexp.MustCompile(`[A-Za-z_]\w*`)

// mentions reports whether text reads one of the model's surfaces.
func (g *Graph) mentions(text string) bool {
	for _, w := range word.FindAllString(text, -1) {
		if g.kind(w) != "" {
			return true
		}
	}
	return false
}

// addRow is the index of r among the claim's rows, added if it is new.
func (c *Claim) addRow(r Row) int {
	for i, have := range c.Rows {
		if rowText(have) == rowText(r) {
			return i
		}
	}
	c.Rows = append(c.Rows, r)
	return len(c.Rows) - 1
}

func (c *Claim) edge(a, b int) *Edge {
	for i := range c.Edges {
		if e := &c.Edges[i]; (e.A == a && e.B == b) || (e.A == b && e.B == a) {
			return e
		}
	}
	return nil
}

// surfacesOf is name and every surface it is made of, added to into.
func (g *Graph) surfacesOf(name string, into map[string]bool) map[string]bool {
	if into == nil {
		into = map[string]bool{}
	}
	if into[name] {
		return into
	}
	into[name] = true
	if c := g.claim(name); c != nil {
		for _, r := range c.Rows {
			if r.isSurface() {
				g.surfacesOf(r.Surface, into)
			}
		}
	}
	return into
}

// standsFor reports whether a row is a surface, itself or through what the row's
// own is made of, and which side of it the row is on. A quilt is a surface in its
// own right, so it stands for what it is made of only when into is set.
func (g *Graph) standsFor(r Row, surface string, into bool) (flip, ok bool) {
	if !r.isSurface() {
		return false, false
	}
	if r.Surface == surface {
		return r.Flip, true
	}
	c := g.claim(r.Surface)
	if c == nil || (c.Role == roleClaim && !into) {
		return false, false
	}
	for _, inner := range c.Rows {
		if flip, ok := g.standsFor(inner, surface, into); ok {
			return flip != r.Flip, true
		}
	}
	return false, false
}

// A corner is a claim's edge as one of an attachment's: flip says on which side of
// each of its surfaces, and row which of the claim's two rows each is.
type corner struct {
	flip [2]bool
	row  [2]int
}

// cornerOf finds an attachment's surfaces in two rows of a claim: the rows' own, or
// what those are made of. An edge inside any of its rows is all that is not in
// the corner across from it, which is the one it is told by.
func (g *Graph) cornerOf(at *Attachment, op string, a, b Row, into bool) (k corner, direct, ok bool) {
	for _, order := range [][2]int{{0, 1}, {1, 0}} {
		rows := [2]Row{a, b}
		first, second := rows[order[0]], rows[order[1]]
		flipA, okA := g.standsFor(first, at.Surfaces[0].Name, into)
		flipB, okB := g.standsFor(second, at.Surfaces[1].Name, into)
		if !okA || !okB {
			continue
		}
		found := first.Surface == at.Surfaces[0].Name && second.Surface == at.Surfaces[1].Name
		if !ok || (found && !direct) {
			k = corner{flip: [2]bool{flipA != (op == opAny), flipB != (op == opAny)}, row: order}
			direct, ok = found, true
		}
	}
	return k, direct, ok
}

// has reports whether an attachment has the edge at a corner: each surface that
// another stops at has to be on the side where that one is.
func (a *Attachment) has(k corner) bool {
	for i, s := range a.Surfaces {
		if a.stops(1-i) && k.flip[i] != s.Flip {
			return false
		}
	}
	return true
}

// offers are the attachments with an edge between two rows of a claim. Those of
// the rows' own surfaces come before those of what they are made of.
func (g *Graph) offers(op string, a, b Row) []string {
	var own, inner []string
	for _, at := range g.Attachments {
		k, direct, ok := g.cornerOf(at, op, a, b, false)
		switch {
		case !ok || !at.has(k):
		case direct:
			own = append(own, at.Name)
		default:
			inner = append(inner, at.Name)
		}
	}
	if own != nil {
		return own
	}
	return inner
}

// baseOf is what of two rows' offsets is in the attachment's own fields.
func (g *Graph) baseOf(at *Attachment, a, b Row) (base [2][]term) {
	k, _, ok := g.cornerOf(at, opAll, a, b, true)
	if !ok {
		return base
	}
	for i, s := range at.Surfaces {
		row := [2]Row{a, b}[k.row[i]]
		switch {
		case row.Surface != s.Name:
		case row.Flip == s.Flip:
			base[k.row[i]] = s.offset
		default:
			base[k.row[i]] = negated(s.offset)
		}
	}
	return base
}

// findAttachments finds which attachment each of a claim's edges is one of, and adds
// the edges an attachment has that the claim does not take: those are sharp.
func (g *Graph) findAttachments(c *Claim) {
	for i := range c.Rows {
		for j := i + 1; j < len(c.Rows); j++ {
			offers := g.offers(c.Op, c.Rows[i], c.Rows[j])
			e := c.edge(i, j)
			if e == nil {
				if len(offers) > 0 {
					c.Edges = append(c.Edges, Edge{A: i, B: j, Mode: modeSharp, Offers: offers})
				}
				continue
			}
			e.Offers = offers
			if e.Mode == modeShared {
				g.takeAttachment(c, e)
			}
		}
	}
}

// takeAttachment finds the attachment a shared edge is of: the one whose blend it
// calls that has an edge there. Where there is one between those surfaces that does
// not, the edge is warned about. Where there is none it is only a blend.
func (g *Graph) takeAttachment(c *Claim, e *Edge) {
	a, b := c.Rows[e.A], c.Rows[e.B]
	var not *Attachment
	for _, into := range []bool{false, true} {
		for _, at := range g.Attachments {
			k, _, ok := g.cornerOf(at, c.Op, a, b, into)
			if !ok || at.Operator != e.Operator {
				continue
			}
			if at.has(k) {
				e.Attachment = at.Name
				if !e.follows {
					e.base = g.baseOf(at, a, b)
					offA, offB := c.offsets(*e)
					e.follows = at.Kind == kindEdge && len(offA)+len(offB) == 0
				}
				return
			}
			if not == nil && !into {
				not = at
			}
		}
	}
	if not != nil {
		e.Attachment, e.Warning = not.Name, g.warning(c, not, a, b)
	}
}

// Warnings are the edges' warnings, each where the claim names the attachment.
func (g *Graph) Warnings(source string) []program.Error {
	var out []program.Error
	blank := blankComments(source)
	for _, c := range g.Claims {
		for _, e := range c.Edges {
			if e.Warning == "" {
				continue
			}
			at := c.start
			if m := regexp.MustCompile(`\b` + e.Operator + `\b`).FindStringIndex(blank[c.start:c.end]); m != nil {
				at += m[0]
			}
			first := strings.LastIndexByte(source[:at], '\n') + 1
			line, _, _ := strings.Cut(source[first:], "\n")
			out = append(out, program.Error{
				Line: line, LineNum: strings.Count(source[:at], "\n") + 1, Column: at - first + 1,
				Length: len(e.Operator), Message: e.Warning,
			})
		}
	}
	return out
}

func (g *Graph) warning(c *Claim, at *Attachment, a, b Row) string {
	k, _, _ := g.cornerOf(at, c.Op, a, b, false)
	var have, takes []string
	for i, s := range at.Surfaces {
		if !at.stops(1 - i) {
			continue
		}
		have = append(have, s.Side)
		if k.flip[i] == s.Flip {
			takes = append(takes, s.Side)
		} else {
			takes = append(takes, s.Beyond)
		}
	}
	return fmt.Sprintf("%s has no such edge: it is where %s, and %s takes one where %s",
		attachmentText(at), strings.Join(have, " and "), c.Name, strings.Join(takes, " and "))
}

// number gives the rows and edges their IDs. A claim is declared after what it
// is made of, so the items of those are counted first.
func (g *Graph) number() {
	for _, c := range g.Claims {
		next := 1
		for i := range c.Rows {
			c.Rows[i].ID = next
			next++
			if c.Rows[i].Kind == kindMade {
				next += g.claim(c.Rows[i].Surface).Items
			}
		}
		for i := range c.Edges {
			c.Edges[i].ID = next
			next++
		}
		c.Items = next - 1
	}
}

func (g *Graph) noteUses(blank string) {
	for _, q := range g.Quilts {
		q.UsedBy = g.namedBy(q.Name)
		q.Stops = []Stop{}
		for _, a := range g.Attachments {
			for i, s := range a.Surfaces {
				if s.Name == q.Name && a.stops(i) {
					q.Stops = append(q.Stops, Stop{a.Name, a.Surfaces[1-i].Side})
				}
			}
		}
	}
	for _, c := range g.Claims {
		c.UsedBy = g.namedBy(c.Name)
	}
	for _, a := range g.Attachments {
		a.UsedBy = g.claimsWith(func(e Edge) bool { return e.Attachment == a.Name })
	}
	g.noteFasteners()
	all := statementsOf(blank)
	for _, q := range g.Quilts {
		q.Uses = g.usesOf(q.Name, all)
	}
	for _, o := range g.Operators {
		o.UsedBy = g.claimsWith(func(e Edge) bool { return e.Operator == o.Name })
	}
}

// claimsWith are the claims that have an edge like that.
func (g *Graph) claimsWith(like func(Edge) bool) []string {
	out := []string{}
	for _, c := range g.Claims {
		if slices.ContainsFunc(c.Edges, like) {
			out = append(out, c.Name)
		}
	}
	return out
}

func (g *Graph) namedBy(surface string) []string {
	out := []string{}
	for _, c := range g.Claims {
		for _, r := range c.Rows {
			if r.Surface == surface {
				out = append(out, c.Name)
				break
			}
		}
	}
	return out
}

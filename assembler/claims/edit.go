package claims

import (
	"errors"
	"fmt"
	"slices"
	"sort"
	"strings"
)

// What an Edit does.
const (
	doOffset    = "offset"    // Claim, Row, Text
	doSide      = "side"      // Claim, Row, Flip
	doEdge      = "edge"      // Claim, A, B, Mode; Attachment for a shared one, Blend and Params for a special one
	doBlend     = "blend"     // Operator, or Attachment for one written there; Blend, Params
	doAddRow    = "addRow"    // Claim, Surface, Flip, Text
	doRemoveRow = "removeRow" // Claim, Row
	doStops     = "stops"     // Attachment, Kind; Surface, the one that stops when only one does
	doKeeps     = "keeps"     // Attachment, Surface, Flip: the side of Surface that what stops at it is kept on
	doFastener  = "fastener"  // Fastener; Head, or Text, about what size its datum is
)

// An Edit is one change to the model. Rows are named by their index in the
// graph the edits were made from, which they keep through a list of edits.
type Edit struct {
	Do         string   `json:"do"`
	Claim      string   `json:"claim,omitempty"`
	Row        int      `json:"row,omitempty"`
	A          int      `json:"a,omitempty"`
	B          int      `json:"b,omitempty"`
	Text       string   `json:"text,omitempty"`
	Flip       bool     `json:"flip,omitempty"`
	Mode       string   `json:"mode,omitempty"`
	Blend      string   `json:"blend,omitempty"`
	Params     []string `json:"params,omitempty"`
	Surface    string   `json:"surface,omitempty"`
	Attachment string   `json:"attachment,omitempty"`
	Operator   string   `json:"operator,omitempty"`
	Fastener   string   `json:"fastener,omitempty"`
	Head       string   `json:"head,omitempty"`
	Kind       string   `json:"kind,omitempty"`
}

// A span is a part of the source, and the text to put in its place.
type span struct {
	start, end int
	text       string
}

// Apply makes edits to the document's model and returns its new source. A
// changed claim's statement is written again; the rest of the document is left
// as it is.
func Apply(source string, edits []Edit) (string, error) {
	g, err := Read(source)
	if err != nil {
		return "", err
	}
	if g == nil {
		return "", errors.New("the document has no quilts, attachments or claims")
	}
	changed := map[*Claim]bool{}
	attachments := map[*Attachment]bool{}
	operators := map[*Operator]bool{}
	removed := map[*Claim]map[int]bool{}
	var spans []span
	for _, e := range edits {
		if e.Do == doFastener {
			changes, err := g.editFastener(e)
			if err != nil {
				return "", err
			}
			spans = append(spans, changes...)
			continue
		}
		if e.Do == doBlend && e.Operator != "" {
			o := g.operator(e.Operator)
			if o == nil || o.end == 0 {
				return "", fmt.Errorf("no variable named %s is a blend", e.Operator)
			}
			call, err := checkedCall(e.Blend, e.Params)
			if err != nil {
				return "", err
			}
			o.BlendCall = *call
			operators[o] = true
			continue
		}
		if e.Do == doBlend || e.Do == doStops || e.Do == doKeeps {
			a := g.attachment(e.Attachment)
			if a == nil {
				return "", fmt.Errorf("nothing attaches %s", e.Attachment)
			}
			if err := a.edit(e); err != nil {
				return "", err
			}
			attachments[a] = true
			continue
		}
		c := g.claim(e.Claim)
		if c == nil {
			return "", fmt.Errorf("no claim is named %s", e.Claim)
		}
		if err := g.editClaim(c, e, removed); err != nil {
			return "", err
		}
		changed[c] = true
	}
	for c := range changed {
		c.dropRows(removed[c])
		if len(c.Rows) == 0 {
			return "", fmt.Errorf("%s would have no rows left", c.Name)
		}
	}

	for c := range changed {
		spans = append(spans, span{c.start, c.end, c.Name + " = " + c.text()})
	}
	for a := range attachments {
		spans = append(spans, span{a.start, a.end, attachmentText(a)})
	}
	for o := range operators {
		spans = append(spans, span{o.start, o.end, o.Name + " = " + o.Text})
	}
	sort.Slice(spans, func(i, j int) bool { return spans[i].start > spans[j].start })
	for _, s := range spans {
		source = source[:s.start] + s.text + source[s.end:]
	}
	return source, nil
}

// edit changes which of the two surfaces stops at the other, which side of one the
// other is kept on, or the blend where the annotation has it.
func (a *Attachment) edit(e Edit) error {
	i := slices.IndexFunc(a.Surfaces[:], func(s Surface) bool { return s.Name == e.Surface })
	switch {
	case e.Do == doBlend && a.Operator != "":
		return fmt.Errorf("the blend of %s is %s", a.Name, a.Operator)
	case e.Do == doBlend:
		call, err := checkedCall(e.Blend, e.Params)
		if err != nil {
			return err
		}
		a.Own = call
	case e.Do == doKeeps && i >= 0:
		if s := &a.Surfaces[i]; s.Flip != e.Flip {
			s.set(s.Name, e.Flip, negated(s.offset))
		}
	case e.Do == doKeeps:
		return fmt.Errorf("%s is not where %s is", a.Name, e.Surface)
	case e.Kind == kindEdge:
		a.Kind = kindEdge
	case e.Kind == kindAttachment && i >= 0:
		a.Kind = kindAttachment
		if i == 1 {
			a.Surfaces[0], a.Surfaces[1] = a.Surfaces[1], a.Surfaces[0]
		}
	default:
		return fmt.Errorf("%s cannot be %q of %q", a.Name, e.Kind, e.Surface)
	}
	return nil
}

func (g *Graph) editClaim(c *Claim, e Edit, removed map[*Claim]map[int]bool) error {
	row := func(i int) (*Row, error) {
		if i < 0 || i >= len(c.Rows) {
			return nil, fmt.Errorf("%s has no row %d", c.Name, i)
		}
		return &c.Rows[i], nil
	}
	switch e.Do {
	case doOffset:
		r, err := row(e.Row)
		if err != nil {
			return err
		}
		if !r.isSurface() {
			return fmt.Errorf("%s is not a quilt or a claim, so it has no offset to set", r.Surface)
		}
		if err := checkNumber(e.Text); err != nil {
			return err
		}
		r.setOffset(e.Text)
	case doSide:
		r, err := row(e.Row)
		if err != nil {
			return err
		}
		if r.Flip == e.Flip {
			return nil
		}
		r.Flip = e.Flip
		// What was the attachment's offset on one side is the claim's on the other.
		for i := range c.Edges {
			for j, at := range [2]int{c.Edges[i].A, c.Edges[i].B} {
				if at == e.Row {
					c.Edges[i].base[j] = nil
				}
			}
		}
	case doAddRow:
		kind := g.kind(e.Surface)
		if kind == "" {
			return fmt.Errorf("no quilt or claim is named %s", e.Surface)
		}
		if g.surfacesOf(e.Surface, nil)[c.Name] {
			return fmt.Errorf("%s is made from %s", e.Surface, c.Name)
		}
		if at := g.claim(e.Surface); at != nil && at.start > c.start {
			return fmt.Errorf("%s is declared after %s", e.Surface, c.Name)
		}
		r := Row{Kind: kind, Surface: e.Surface, Flip: e.Flip}
		if err := checkNumber(e.Text); e.Text != "" && err != nil {
			return err
		}
		r.setOffset(e.Text)
		before := len(c.Rows)
		added := c.addRow(r)
		if added < before {
			return fmt.Errorf("%s already has that side of %s", c.Name, e.Surface)
		}
		// An edge there is one attachment for is taken from it.
		for i := range c.Rows[:added] {
			offers := g.offers(c.Op, c.Rows[i], r)
			if len(offers) != 1 || g.attachment(offers[0]).Operator == "" {
				continue
			}
			edge := Edge{A: i, B: added}
			g.share(c, &edge, g.attachment(offers[0]))
			c.Edges = append(c.Edges, edge)
		}
	case doRemoveRow:
		if _, err := row(e.Row); err != nil {
			return err
		}
		if removed[c] == nil {
			removed[c] = map[int]bool{}
		}
		removed[c][e.Row] = true
	case doEdge:
		if _, err := row(e.A); err != nil {
			return err
		}
		if _, err := row(e.B); err != nil {
			return err
		}
		return g.editEdge(c, e)
	default:
		return fmt.Errorf("unknown edit %q", e.Do)
	}
	return nil
}

func (g *Graph) editEdge(c *Claim, e Edit) error {
	if e.A == e.B {
		return errors.New("an edge is between two rows")
	}
	a, b := min(e.A, e.B), max(e.A, e.B)
	edge := c.edge(a, b)
	if edge == nil {
		c.Edges = append(c.Edges, Edge{A: a, B: b})
		edge = &c.Edges[len(c.Edges)-1]
	}
	switch e.Mode {
	case modeSharp:
	case modeShared:
		if !slices.Contains(g.offers(c.Op, c.Rows[a], c.Rows[b]), e.Attachment) {
			return fmt.Errorf("%q has no edge between %s and %s on this side of them", e.Attachment, c.Rows[a].Surface, c.Rows[b].Surface)
		}
		at := g.attachment(e.Attachment)
		if at.Operator == "" {
			return fmt.Errorf("%s has no blend a claim can call: make it a variable, and name that in the annotation", at.Name)
		}
		g.share(c, edge, at)
	case modeSpecial:
		call, err := checkedCall(e.Blend, e.Params)
		if err != nil {
			return err
		}
		edge.Own = call
	default:
		return fmt.Errorf("an edge is not %q", e.Mode)
	}
	edge.Mode = e.Mode
	return nil
}

// share has an edge be an attachment's: its blend, offset with the claim's rows where
// each of its surfaces stops at the other.
func (g *Graph) share(c *Claim, e *Edge, at *Attachment) {
	e.Mode, e.Operator, e.Attachment = modeShared, at.Operator, at.Name
	e.follows, e.base = at.Kind == kindEdge, g.baseOf(at, c.Rows[e.A], c.Rows[e.B])
}

// checkNumber refuses what typed text must not do to the statement it goes
// into: end it, open a bracket in it, or leave it empty. What the text means is
// the compiler's to say.
func checkNumber(text string) error {
	text = strings.TrimSpace(text)
	if text == "" {
		return errors.New("a number is needed")
	}
	if strings.ContainsRune("+-*/%.,", rune(text[len(text)-1])) {
		return fmt.Errorf("%q is not finished", text)
	}
	depth := 0
	for _, c := range text {
		switch c {
		case '(', '[':
			depth++
		case ')', ']':
			depth--
		case ';', '{', '}', '"', '@', '\n':
			return fmt.Errorf("%q is not a number or an expression", text)
		case ',':
			if depth == 0 {
				return fmt.Errorf("%q is not one number", text)
			}
		}
		if depth < 0 {
			break
		}
	}
	if depth != 0 || strings.Contains(text, "//") {
		return fmt.Errorf("%q is not a number or an expression", text)
	}
	return nil
}

func (r *Row) setOffset(text string) {
	r.offset = offsetTerms(text)
	r.Offset = Number{Text: sumText(r.offset)}
}

func (c *Claim) dropRows(gone map[int]bool) {
	if len(gone) == 0 {
		return
	}
	to := make([]int, len(c.Rows))
	var rows []Row
	for i := range c.Rows {
		to[i] = -1
		if !gone[i] {
			to[i] = len(rows)
			rows = append(rows, c.Rows[i])
		}
	}
	var edges []Edge
	for _, e := range c.Edges {
		if to[e.A] >= 0 && to[e.B] >= 0 {
			e.A, e.B = to[e.A], to[e.B]
			edges = append(edges, e)
		}
	}
	c.Rows, c.Edges = rows, edges
}

// rowText writes a row as the field it is.
func rowText(r Row) string { return fieldText(r, r.offset) }

// fieldText writes a row's side of its surface with offset added.
func fieldText(r Row, offset []term) string {
	surface := r.Surface
	if r.Kind == kindRole {
		surface = r.call
	}
	if r.Kind == kindOther && (r.Flip || len(offset) > 0) {
		surface = "(" + surface + ")"
	}
	return sumText(append([]term{{r.Flip, surface}}, offset...))
}

// less is what is left to add of total after base.
func less(total, base []term) []term {
	out := slices.Clone(total)
	for _, t := range base {
		if i := slices.Index(out, t); i >= 0 {
			out = slices.Delete(out, i, i+1)
		} else {
			out = append(out, term{!t.neg, t.text})
		}
	}
	return out
}

// offsets are what a shared edge's blend is moved for: how far its rows A and B
// stand off the attachment's own fields.
func (c *Claim) offsets(e Edge) (a, b []term) {
	return less(c.Rows[e.A].offset, e.base[0]), less(c.Rows[e.B].offset, e.base[1])
}

// edgeText writes a blended edge as the boolean of its two rows.
func (c *Claim) edgeText(e Edge) string {
	rows, base := []Row{c.Rows[e.A], c.Rows[e.B]}, [][]term{e.base[0], e.base[1]}
	if e.swapped {
		slices.Reverse(rows)
		slices.Reverse(base)
	}
	return c.callText(e, rows, base)
}

// callText writes one call that blends rows as e has it. base is what of each row's
// offset is the attachment's.
func (c *Claim) callText(e Edge, rows []Row, base [][]term) string {
	fields, offsets, stays := make([]string, len(rows)), make([]string, len(rows)), make([]string, len(rows))
	moved := false
	for i, r := range rows {
		own := less(r.offset, base[i])
		moved = moved || len(own) > 0
		fields[i], offsets[i], stays[i] = rowText(r), sumText(own), fieldText(r, base[i])
	}
	list := func(of []string) string { return "[" + strings.Join(of, ", ") + "]" }
	if e.Mode == modeSpecial {
		blend, _ := blendNamed(e.Own.Blend)
		args := strings.Join(fields, ", ")
		if len(rows) > 2 {
			args = list(fields)
		}
		for _, p := range e.Own.Params {
			args += ", " + p.Text
		}
		return blend.function(c.Op) + "(" + args + ")"
	}
	name := intersectBlend
	if c.Op == opAny {
		name = unionBlend
	}
	switch {
	case e.follows && moved:
		return name + "(" + list(stays) + ", " + list(offsets) + ", " + e.Operator + ")"
	case c.Op == opAny:
		return name + "(" + list(fields) + ", " + e.Operator + ")"
	default:
		return e.Operator + "(" + list(fields) + ")"
	}
}

// text writes a claim as GSL: its blended edges, each of which holds its
// two rows, and the rows no edge holds. Where that would lose the order of the
// rows, every row is written first.
func (c *Claim) text() string {
	if text, ok := c.oneBlendText(); ok {
		return text
	}
	held := make([]bool, len(c.Rows))
	for _, e := range c.Edges {
		if e.Mode != modeSharp {
			held[e.A], held[e.B] = true, true
		}
	}
	var parts []string
	var order []int
	seen := make([]bool, len(c.Rows))
	see := func(i int) {
		if !seen[i] {
			seen[i] = true
			order = append(order, i)
		}
	}
	for i, r := range c.Rows {
		if !held[i] {
			parts = append(parts, rowText(r))
			see(i)
		}
		for _, e := range c.Edges {
			if e.A == i && e.Mode != modeSharp {
				parts = append(parts, c.edgeText(e))
				first, second := e.A, e.B
				if e.swapped {
					first, second = second, first
				}
				see(first)
				see(second)
			}
		}
	}
	if !sort.IntsAreSorted(order) {
		parts = nil
		for _, r := range c.Rows {
			parts = append(parts, rowText(r))
		}
		for _, e := range c.Edges {
			if e.Mode != modeSharp {
				parts = append(parts, c.edgeText(e))
			}
		}
	}
	if len(parts) == 1 {
		return parts[0]
	}
	name := "max"
	if c.Op == opAny {
		name = "min"
	}
	if line := name + "(" + strings.Join(parts, ", ") + ")"; len(c.Name)+len(line) < 100 {
		return line
	}
	indent := strings.Repeat(" ", len(c.Name)+len(" = ")+len(name)+1)
	return name + "(" + strings.Join(parts, ",\n"+indent) + ")"
}

// oneBlendText writes a claim of three or more surfaces that all meet with the
// same blend as one call on them all, which rounds the corners where three edges
// meet as well. Blended in pairs, those corners are mitred. A blend offset in pairs
// stays in pairs, since the offset is the average of what one call has.
func (c *Claim) oneBlendText() (string, bool) {
	n := len(c.Rows)
	if n < 3 || len(c.Edges) != n*(n-1)/2 {
		return "", false
	}
	first := c.Edges[0]
	base, known := make([][]term, n), make([]bool, n)
	for _, e := range c.Edges {
		if e.Mode == modeSharp || e.swapped || c.Rows[e.A].Surface == c.Rows[e.B].Surface ||
			e.Mode != first.Mode || e.Operator != first.Operator || e.follows != first.follows ||
			(e.Mode == modeSpecial && e.Own.Text != first.Own.Text) {
			return "", false
		}
		if a, b := c.offsets(e); e.follows && !e.many && len(a)+len(b) > 0 {
			return "", false
		}
		for i, row := range [2]int{e.A, e.B} {
			if known[row] && e.follows && !slices.Equal(base[row], e.base[i]) {
				return "", false
			}
			base[row], known[row] = e.base[i], true
		}
	}
	return c.callText(first, c.Rows, base), true
}

// attachmentText writes an attachment's annotation.
func attachmentText(a *Attachment) string {
	args := []string{a.Surfaces[0].Field, a.Surfaces[1].Field}
	if a.Operator != "" {
		args = append(args, a.Operator)
	} else if a.Own != nil {
		args = append(args, a.Own.Text)
	}
	return "@" + a.Kind + "(" + strings.Join(args, ", ") + ")"
}

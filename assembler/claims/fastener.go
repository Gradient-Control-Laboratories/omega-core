package claims

import (
	"fmt"
	"slices"
	"strings"
)

// A FASTENER IS PLACED ON A DATUM CYLINDER, and a part meets it in a role rather than on a
// side (stdlib/mechanical/joint). The datum is joint.cylindrical's, a point on its axis, a
// direction and about what size; joint.screwInto or joint.boltThrough makes the fastener of
// it and the two faces it runs between; and each part takes what its role needs, the
// screw itself, the hole a clamped part has or the one a threaded part has.

// The calls that make a fastener, by what they make.
var fastenerCalls = map[string]string{"joint.screwInto": "screw", "joint.boltThrough": "bolt"}

// roles are the calls a part takes a fastener by, and what the part is to it.
var roles = map[string]string{
	"joint.clearanceHole": "clamped", "joint.tappedHole": "threaded", "joint.screw": "screw", "joint.washer": "washer", "joint.nut": "nut",
}

// Heads are a fastener's choices of head, as the joint library names them.
var Heads = []string{"joint.socketHead", "joint.flatHead", "joint.hexHead"}

const datumCall = "joint.cylindrical"

// A Fastener is one the document places, or a pattern of it.
type Fastener struct {
	Name string `json:"name"`
	Line int    `json:"line"`
	// Kind is "screw" for one threaded into a part, "bolt" for one through them all.
	Kind string `json:"kind"`
	Head string `json:"head"`
	// Datum is the variable its cylinder is, and About the size the cylinder is drawn at:
	// the fastener's is the standard size nearest it.
	Datum string  `json:"datum"`
	About *Number `json:"about,omitempty"`
	// Seat and Face are the fields of the face its head bears on, and of the one its thread
	// or its washer starts at.
	Seat string `json:"seat"`
	Face string `json:"face"`
	// Size, Grip and Length are what those come to.
	Size   Number `json:"size"`
	Grip   Number `json:"grip"`
	Length Number `json:"length"`
	// Quilts are the quilts that show its datum, and Roles the claims that meet it.
	Quilts []string  `json:"quilts"`
	Roles  []RoleUse `json:"roles"`

	args       []string
	call       string
	start, end int
}

// A RoleUse is a claim and what it is to a fastener.
type RoleUse struct {
	Claim string `json:"claim"`
	Role  string `json:"role"`
}

// A datum is a fastener's cylinder, as the document writes it.
type datum struct {
	args       []string
	start, end int
}

// fastenerOf reads text as the call that makes a fastener, or is nil.
func fastenerOf(text string) *Fastener {
	name, args, ok := callOf(text)
	kind := fastenerCalls[name]
	if !ok || kind == "" || len(args) != 4 {
		return nil
	}
	return &Fastener{Kind: kind, Datum: args[0], Head: args[1], Seat: oneLine(args[2]), Face: oneLine(args[3]), args: args, call: name, Quilts: []string{}, Roles: []RoleUse{}}
}

// datumOf reads text as the call that makes a fastener's datum, or is nil.
func datumOf(text string) *datum {
	name, args, ok := callOf(text)
	if !ok || name != datumCall || len(args) != 4 {
		return nil
	}
	return &datum{args: args}
}

func oneLine(text string) string { return strings.Join(strings.Fields(text), " ") }

func (g *Graph) fastener(name string) *Fastener {
	for _, f := range g.Fasteners {
		if f.Name == name {
			return f
		}
	}
	return nil
}

// roleOf reads a field as what a part takes of a fastener: the fastener itself, or the
// hole for it, cut away.
func (g *Graph) roleOf(text string) (Row, bool) {
	terms := termsOf(text)
	if len(terms) != 1 {
		return Row{}, false
	}
	name, args, ok := callOf(terms[0].text)
	role := roles[name]
	hole := role == "clamped" || role == "threaded"
	if !ok || role == "" || len(args) == 0 || hole != terms[0].neg || g.fastener(args[0]) == nil {
		return Row{}, false
	}
	return Row{Kind: kindRole, Surface: args[0], Flip: terms[0].neg, Role: role, Offset: Number{Text: "0"}, call: oneLine(unwrap(terms[0].text))}, true
}

// noteFasteners finds what each fastener meets, and the quilts that show where it is.
func (g *Graph) noteFasteners() {
	for _, f := range g.Fasteners {
		if d := g.datums[f.Datum]; d != nil {
			f.About = &Number{Text: oneLine(d.args[2])}
		}
		f.Size, f.Grip, f.Length = Number{Text: "joint.size(" + f.Name + ")"}, Number{Text: "joint.grip(" + f.Name + ")"}, Number{Text: "joint.nominalLength(" + f.Name + ")"}
		for _, q := range g.Quilts {
			if strings.Contains(q.Text, "joint.datum("+f.Datum+")") {
				f.Quilts = append(f.Quilts, q.Name)
			}
		}
		for _, c := range g.Claims {
			for _, r := range c.Rows {
				if use := (RoleUse{c.Name, r.Role}); r.Kind == kindRole && r.Surface == f.Name && !slices.Contains(f.Roles, use) {
					f.Roles = append(f.Roles, use)
				}
			}
		}
	}
}

// editFastener changes a fastener's head, or about what size its datum is.
func (g *Graph) editFastener(e Edit) (spans []span, err error) {
	f := g.fastener(e.Fastener)
	if f == nil {
		return nil, fmt.Errorf("no fastener is named %s", e.Fastener)
	}
	if e.Head != "" {
		if !slices.Contains(Heads, e.Head) {
			return nil, fmt.Errorf("no head is named %q", e.Head)
		}
		f.args[1] = e.Head
		spans = append(spans, span{f.start, f.end, f.Name + " = " + f.call + "(" + strings.Join(f.args, ", ") + ")"})
	}
	if e.Text != "" {
		d := g.datums[f.Datum]
		if d == nil {
			return nil, fmt.Errorf("the size of %s is not written in a %s of its own", f.Name, datumCall)
		}
		if err := checkNumber(e.Text); err != nil {
			return nil, err
		}
		d.args[2] = strings.TrimSpace(e.Text)
		spans = append(spans, span{d.start, d.end, f.Datum + " = " + datumCall + "(" + strings.Join(d.args, ", ") + ")"})
	}
	return spans, nil
}

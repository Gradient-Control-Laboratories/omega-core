package property

import (
	"crypto/sha256"
	"encoding/binary"
	"hash"
	"strings"

	"github.com/Gradient-Control-Laboratories/omega-core/program"
	"google.golang.org/protobuf/proto"
)

// SHARING WHAT A PART'S BOX REPEATS. The box domain builds a box's corners as
// trees, and a tree holds every copy of what it reads: a profile's bounds are
// a min and a max over all its points, read again in an arc profile's bulge,
// and a rule such as swept reads one bound in several corners. MarkParts
// writes the six corners into the part's shrinkToVanish, and the codegen writes
// each out whole, evaluated per point for the viewer's culling. So before a
// part is wrapped, each subtree its corners repeat is declared once, as a
// value of its own just before the part, and read by name:
//
//	part = shrinkToVanish(shape, [lo(b(c)), …], [hi(b(c)), …], 1)
//	becomes
//	gslBox = b(c);   part = shrinkToVanish(shape, [lo(gslBox), …], [hi(gslBox), …], 1)
//
// It is a rewrite of the corners' trees and nothing else, so the box is the
// same box; inlining the declared values back gives the corners as they were.
// A subtree is shared only when it prints to at least boxShareMinLength
// characters: a short one, a reference or a sum of two, costs more as a
// declaration than its copies do. Among those, the one that saves the most,
// its copies past the first times its length, goes first; a later one can
// read an earlier one's name, and the values are declared in the order they
// read each other.
//
// Measured 2026-11-18 (backlog M17): profile/cylinder.gsl's WGSL from 190 KB
// to 83 KB, about half its time per point on the GPU; of the example goldens,
// CoreXY Printer's alone moves, 0.5% smaller.

// boxShareMinLength is the least printed length of a subtree that is shared.
const boxShareMinLength = 48

// shareBoxes turns the sharing off, for tests that compare against it.
var shareBoxes = true

// shareBoxRepeats is the declarations of what bx's corners repeat, in the
// order they read each other, and bx with its corners reading them; names are
// drawn fresh from taken. A box with nothing to share comes back as it was,
// with no declarations.
//
// The box domain builds corners as a graph: a turned box reads each of the
// previous box's bounds in several of its own (turned), so a chain of turns
// reads the first box's bounds a number of times that grows by a factor at
// every turn, while the graph in memory stays small. Everything here works on
// that graph and visits a node once: the copy keeps what is shared
// (cloneShared), a subtree is keyed from its children's keys, its copies are
// counted as the paths that reach it, and its printed length is summed from
// its children's. Written out as trees, the same work grew by about ten times
// a turn (three nested transform.affine calls driven by a slider: 3 minutes).
func shareBoxRepeats(bx *bbox, taken map[string]bool) ([]*program.Assignment, *bbox) {
	if !shareBoxes || bx == nil || bx.empty {
		return nil, bx
	}
	corners := make([]*program.Operand, 0, 6)
	copies := map[*program.Operand]*program.Operand{}
	for _, c := range append(bx.lo[:], bx.hi[:]...) {
		if c == nil {
			return nil, bx
		}
		corners = append(corners, cloneShared(c, copies))
	}
	var shared []*program.Assignment
	for {
		trees := append([]*program.Operand{}, corners...)
		for _, s := range shared {
			trees = append(trees, s.Expression)
		}
		keys := newSubtreeKeys()
		key, found := mostSavedRepeat(trees, keys)
		if !found {
			break
		}
		name := freshName("gslBox", taken)
		var expr *program.Operand
		done := map[*program.Operand]*program.Operand{}
		for i := range corners {
			corners[i] = replaceSubtree(corners[i], key, name, &expr, keys, done)
		}
		for _, s := range shared {
			s.Expression = replaceSubtree(s.Expression, key, name, &expr, keys, done)
		}
		shared = append(shared, &program.Assignment{Variables: []*program.Variable{{Name: name}}, Expression: expr})
	}
	if len(shared) == 0 {
		return nil, bx
	}
	// What is left reads the declarations by name and is small; plain copies
	// share no node, so a later pass that edits one cannot edit another.
	for i := range corners {
		corners[i] = proto.Clone(corners[i]).(*program.Operand)
	}
	for _, s := range shared {
		s.Expression = proto.Clone(s.Expression).(*program.Operand)
	}
	out := &bbox{}
	copy(out.lo[:], corners[:3])
	copy(out.hi[:], corners[3:])
	return inReadOrder(shared), out
}

// cloneShared copies op as a graph: a node read in several places is copied
// once and read in the same places of the copy. proto.Clone would copy it once
// per place.
func cloneShared(op *program.Operand, copies map[*program.Operand]*program.Operand) *program.Operand {
	if op == nil {
		return nil
	}
	if c, ok := copies[op]; ok {
		return c
	}
	var c *program.Operand
	switch t := op.T.(type) {
	case *program.Operand_Expression:
		e := proto.Clone(withoutChildren(op)).(*program.Operand)
		ce := e.T.(*program.Operand_Expression).Expression
		ce.Operands = make([]*program.Operand, len(t.Expression.Operands))
		for i, o := range t.Expression.Operands {
			ce.Operands[i] = cloneShared(o, copies)
		}
		c = e
	case *program.Operand_FnCall:
		e := proto.Clone(withoutChildren(op)).(*program.Operand)
		cf := e.T.(*program.Operand_FnCall).FnCall
		cf.Arguments = make([]*program.Operand, len(t.FnCall.Arguments))
		for i, o := range t.FnCall.Arguments {
			cf.Arguments[i] = cloneShared(o, copies)
		}
		c = e
	default:
		c = proto.Clone(op).(*program.Operand)
	}
	copies[op] = c
	return c
}

// withoutChildren is a copy of op with its operands or arguments left out,
// for what op holds besides its children.
func withoutChildren(op *program.Operand) *program.Operand {
	switch t := op.T.(type) {
	case *program.Operand_Expression:
		kept := t.Expression.Operands
		t.Expression.Operands = nil
		c := proto.Clone(op).(*program.Operand)
		t.Expression.Operands = kept
		return c
	case *program.Operand_FnCall:
		kept := t.FnCall.Arguments
		t.FnCall.Arguments = nil
		c := proto.Clone(op).(*program.Operand)
		t.FnCall.Arguments = kept
		return c
	}
	return op
}

// children is every operand of op, a swizzle's selectors included; eachChild
// is the ones sharing looks inside.
func children(op *program.Operand) []*program.Operand {
	switch t := op.T.(type) {
	case *program.Operand_Expression:
		return t.Expression.Operands
	case *program.Operand_FnCall:
		return t.FnCall.Arguments
	}
	return nil
}

// subtreeKeys identifies subtrees by their structure, so equal trees share
// one key, and remembers each node's key and printed length. A node's key is
// a digest of what it holds besides its children and of its children's keys,
// so two nodes have one key exactly when their trees encode alike, and a node
// is keyed once however often it is read.
type subtreeKeys struct {
	key    map[*program.Operand]string
	length map[*program.Operand]int
}

func newSubtreeKeys() *subtreeKeys {
	return &subtreeKeys{key: map[*program.Operand]string{}, length: map[*program.Operand]int{}}
}

func (k *subtreeKeys) of(op *program.Operand) string {
	if s, ok := k.key[op]; ok {
		return s
	}
	h := sha256.New()
	own, _ := proto.MarshalOptions{Deterministic: true}.Marshal(withoutChildren(op))
	writeChunk(h, own)
	for _, c := range children(op) {
		if c == nil {
			writeChunk(h, nil)
			continue
		}
		writeChunk(h, []byte(k.of(c)))
	}
	s := string(h.Sum(nil))
	k.key[op] = s
	return s
}

// writeChunk writes b to h after its length, so chunks cannot run together.
func writeChunk(h hash.Hash, b []byte) {
	var n [8]byte
	binary.LittleEndian.PutUint64(n[:], uint64(len(b)))
	h.Write(n[:])
	h.Write(b)
}

// printedLength is len(op.PrettyPrint(0)), without printing op: a node prints
// its children's text verbatim, so its length is what it prints around them
// plus theirs. A node the printer does not know prints whole.
func (k *subtreeKeys) printedLength(op *program.Operand) int {
	k.of(op)
	if n, ok := k.length[op]; ok {
		return n
	}
	var n int
	cs := children(op)
	if len(cs) == 0 {
		n = len(op.PrettyPrint(0))
	} else {
		bare := withoutChildren(op)
		blanks := make([]*program.Operand, len(cs))
		for i := range blanks {
			blanks[i] = blankOperand
		}
		switch t := bare.T.(type) {
		case *program.Operand_Expression:
			t.Expression.Operands = blanks
		case *program.Operand_FnCall:
			t.FnCall.Arguments = blanks
		}
		around := bare.PrettyPrint(0)
		if strings.Contains(around, "operation:") {
			n = len(op.PrettyPrint(0))
		} else {
			n = len(around)
			for _, c := range cs {
				n += k.printedLength(c)
			}
		}
	}
	k.length[op] = n
	return n
}

// blankOperand prints as nothing: it stands in for a child while a node
// prints what it writes around its children.
var blankOperand = &program.Operand{T: &program.Operand_Reference{Reference: &program.Reference{}}}

// subtreeKey identifies a subtree by its structure (subtreeKeys), for one
// subtree on its own.
func subtreeKey(op *program.Operand) string {
	return newSubtreeKeys().of(op)
}

// shareable reports whether op is a tree that can be declared on its own: an
// expression or a call. A reference or a number is already as short as a
// name.
func shareable(op *program.Operand) bool {
	switch op.T.(type) {
	case *program.Operand_Expression, *program.Operand_FnCall:
		return true
	}
	return false
}

// eachChild calls f on each operand of op that is a value: an expression's
// operands, but of a swizzle only what it reads, and a call's arguments.
func eachChild(op *program.Operand, f func(i int, child *program.Operand)) {
	switch t := op.T.(type) {
	case *program.Operand_Expression:
		for i, c := range t.Expression.Operands {
			if t.Expression.Operation == program.Operation_ACCESS && i > 0 {
				break
			}
			f(i, c)
		}
	case *program.Operand_FnCall:
		for i, c := range t.FnCall.Arguments {
			f(i, c)
		}
	}
}

// setChild replaces op's i-th child.
func setChild(op *program.Operand, i int, child *program.Operand) {
	switch t := op.T.(type) {
	case *program.Operand_Expression:
		t.Expression.Operands[i] = child
	case *program.Operand_FnCall:
		t.FnCall.Arguments[i] = child
	}
}

// mostSavedRepeat is the key of the subtree of trees that sharing would save
// the most characters of, among those that occur more than once and print to
// at least boxShareMinLength, and whether there is one. A subtree occurs once
// for every path from a tree's root to it.
func mostSavedRepeat(trees []*program.Operand, keys *subtreeKeys) (string, bool) {
	// Each shareable node once, every node after all that read it.
	var order []*program.Operand
	seen := map[*program.Operand]bool{}
	var visit func(op *program.Operand)
	visit = func(op *program.Operand) {
		if op == nil || !shareable(op) || seen[op] {
			return
		}
		seen[op] = true
		eachChild(op, func(_ int, c *program.Operand) { visit(c) })
		order = append(order, op)
	}
	for _, t := range trees {
		visit(t)
	}
	paths := map[*program.Operand]int{}
	for _, t := range trees {
		if t != nil && shareable(t) {
			paths[t] = satAdd(paths[t], 1)
		}
	}
	counts := map[string]int{}
	nodes := map[string]*program.Operand{}
	for i := len(order) - 1; i >= 0; i-- {
		op := order[i]
		n := paths[op]
		eachChild(op, func(_ int, c *program.Operand) {
			if c != nil && shareable(c) {
				paths[c] = satAdd(paths[c], n)
			}
		})
		k := keys.of(op)
		counts[k] = satAdd(counts[k], n)
		if _, ok := nodes[k]; !ok {
			nodes[k] = op
		}
	}
	var best *program.Operand
	bestKey, bestSaving := "", 0
	for k, n := range counts {
		length := keys.printedLength(nodes[k])
		if n < 2 || length < boxShareMinLength {
			continue
		}
		saving := satMul(n-1, length)
		if best == nil || saving > bestSaving || (saving == bestSaving && encodingLess(nodes[k], best)) {
			best, bestKey, bestSaving = nodes[k], k, saving
		}
	}
	return bestKey, best != nil
}

// encodingLess orders two subtrees of equal saving by their encodings, as
// sharing always has, so which is shared first does not depend on map order.
func encodingLess(a, b *program.Operand) bool {
	ea, _ := proto.MarshalOptions{Deterministic: true}.Marshal(a)
	eb, _ := proto.MarshalOptions{Deterministic: true}.Marshal(b)
	return string(ea) < string(eb)
}

// satAdd and satMul add and multiply counts that can grow exponentially with
// a box's nesting, stopping at satMax.
const satMax = 1 << 60

func satAdd(a, b int) int {
	if a > satMax-b {
		return satMax
	}
	return a + b
}

func satMul(a, b int) int {
	if a != 0 && b > satMax/a {
		return satMax
	}
	return a * b
}

// replaceSubtree is op with every subtree whose key is key read as name; the
// first such subtree it meets is kept in *found, as the declared value. done
// holds what each node it has met became, so a node read in several places is
// replaced once.
func replaceSubtree(op *program.Operand, key, name string, found **program.Operand, keys *subtreeKeys, done map[*program.Operand]*program.Operand) *program.Operand {
	if op == nil || !shareable(op) {
		return op
	}
	if r, ok := done[op]; ok {
		return r
	}
	if keys.of(op) == key {
		if *found == nil {
			*found = op
		}
		r := ref(name)
		done[op] = r
		return r
	}
	done[op] = op
	eachChild(op, func(i int, c *program.Operand) {
		setChild(op, i, replaceSubtree(c, key, name, found, keys, done))
	})
	return op
}

// inReadOrder orders declarations so each follows every other it reads.
func inReadOrder(decls []*program.Assignment) []*program.Assignment {
	byName := make(map[string]*program.Assignment, len(decls))
	for _, d := range decls {
		byName[d.Variables[0].Name] = d
	}
	var out []*program.Assignment
	placed := map[string]bool{}
	var place func(d *program.Assignment)
	place = func(d *program.Assignment) {
		name := d.Variables[0].Name
		if placed[name] {
			return
		}
		placed[name] = true
		reads := map[string]int{}
		countRefs(d.Expression, reads)
		for _, other := range decls {
			if n := other.Variables[0].Name; reads[n] > 0 {
				place(byName[n])
			}
		}
		out = append(out, d)
	}
	for _, d := range decls {
		place(d)
	}
	return out
}

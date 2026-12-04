package compile_test

import (
	"encoding/base64"
	"encoding/binary"
	"math"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/compile"
)

// The spinodoid block of examples/spinodoid_box.gsl: a graded fast spinodoid
// solidified inside a 30 mm box.
const spinodoidBlock = `@scene(50)
import "lattice";
import "lattice/spinodoid";
block = box([-15, -15, -15], [15, 15, 15]);
refine = 1 - 0.5 * clamp((p.z + 15) / 30, 0, 1);
upright = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
isotropic = spinodoid.fastGaborGraded(6, [pi / 2, pi / 2, pi / 2], refine, upright, [[-15, -15, -15], [15, 15, 15]]);
return max(block, lattice.solidify(isotropic, 0, 0.6));
`

// A document that reads a spinodoid table compiles with the texture its shader
// binds as spinodoidTex: without it the shader reads an empty table and draws
// the block solid. The table's header names a non-empty size and its box, and
// a request that already holds the texture gets its hash without the texels.
func TestCompile_SpinodoidBinding(t *testing.T) {
	resp := compile.Process(compile.Request{ID: "spin", Source: spinodoidBlock}, nil, nil)
	if len(resp.Errors) > 0 {
		t.Fatalf("errors: %v", resp.Errors)
	}
	b := resp.SpinodoidBinding
	if b == nil || b.Hash == "" || b.TexelsB64 == "" {
		t.Fatalf("no spinodoid binding: %+v", b)
	}
	if b.Dims[1] < 2 {
		t.Fatalf("binding holds no table rows past its header: dims %v", b.Dims)
	}
	raw, err := base64.StdEncoding.DecodeString(b.TexelsB64)
	if err != nil {
		t.Fatal(err)
	}
	if len(raw) != b.Dims[0]*b.Dims[1]*16 {
		t.Fatalf("%d bytes for dims %v", len(raw), b.Dims)
	}
	texel := func(i int) [4]float32 {
		var v [4]float32
		for c := range v {
			v[c] = math.Float32frombits(binary.LittleEndian.Uint32(raw[(i*4+c)*4:]))
		}
		return v
	}
	// Slot 0's header: origin and row, size and periodicity, the box's corners.
	size, lo, hi := texel(1), texel(2), texel(3)
	if size[0] < 1 || size[1] < 1 || size[2] < 1 {
		t.Errorf("slot 0 table size %v, want every axis at least 1", size)
	}
	for axis := 0; axis < 3; axis++ {
		if lo[axis] > -15 || hi[axis] < 15 {
			t.Errorf("slot 0 table box [%v, %v] does not hold the block on axis %d", lo, hi, axis)
		}
	}

	held := compile.Process(compile.Request{ID: "spin", Source: spinodoidBlock, SpinodoidHash: b.Hash}, nil, nil)
	if held.SpinodoidBinding == nil || held.SpinodoidBinding.Hash != b.Hash || held.SpinodoidBinding.TexelsB64 != "" {
		t.Errorf("held texture resent or renamed: %+v", held.SpinodoidBinding)
	}
}

// A document without a spinodoid gets no binding.
func TestCompile_NoSpinodoidNoBinding(t *testing.T) {
	resp := compile.Process(compile.Request{ID: "plain", Source: "return sphere(5);\n"}, nil, nil)
	if resp.SpinodoidBinding != nil {
		t.Errorf("binding for a document without a spinodoid: %+v", resp.SpinodoidBinding)
	}
}

//go:build cgo

package eval_test

import (
	"context"
	"math"
	"math/rand"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"

	"github.com/Gradient-Control-Laboratories/omega-core/eval"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
)

// evalScalarsAt evaluates exprs at every point with one compile: [expr][point].
func evalScalarsAt(t *testing.T, doc string, exprs []string, points [][3]float64) [][]float64 {
	t.Helper()
	groups, err := eval.New(&source.MockManager{}, nil).EvalGsl(context.Background(), nil, doc, "", exprs, points)
	require.NoError(t, err)
	out := make([][]float64, len(exprs))
	for i := range exprs {
		require.Len(t, groups[i].Samples[0], len(points))
		for _, s := range groups[i].Samples[0] {
			out[i] = append(out[i], float64(s.Value))
		}
	}
	return out
}

// TestHoneycombHexagonalRows: with regular cells, the edges of the rows are walls
// of honeycomb.hexagonal moved by one row, and solid and open rows alternate.
func TestHoneycombHexagonalRows(t *testing.T) {
	rng := rand.New(rand.NewSource(1))
	for _, setback := range []string{"1.0 / 3.0", "0.5", "0.65"} {
		doc := `
cell = [2, sqrt(3)];
rows = honeycomb.hexagonalRows(cell, ` + setback + `);
next = remap(rows, p + [cell.x / 2, cell.y, 0]);
walls = remap(honeycomb.hexagonal(2, ` + setback + `, unionSharp), p + [0, cell.y, 0]);
foot = remap(walls, p - rows * rows.dp);
steep = length(rows.dp);
return rows;
`
		// Near the middle of an open row, where the field has a crease, and of the
		// solid one above it, then others.
		points := [][3]float64{{0.5, 0.1, 0}, {0.5, math.Sqrt(3) + 0.1, 0}}
		for range 400 {
			points = append(points, [3]float64{rng.Float64()*12 - 6, rng.Float64()*12 - 6, 0})
		}
		got := evalScalarsAt(t, doc, []string{"rows", "next", "foot", "steep"}, points)
		rows, next, foot, steep := got[0], got[1], got[2], got[3]
		if rows[0] <= 0 || rows[1] >= 0 {
			t.Errorf("setback %s: open row %v, solid row %v", setback, rows[0], rows[1])
		}
		near := 0
		for i := range points {
			// Moved by a row and half a cell, solid and open trade places.
			assertNear(t, "next row", next[i], -rows[i])
			assertNear(t, "gradient", steep[i], 1)
			// Close to an edge of a row, a step along the gradient lands on a wall.
			if math.Abs(rows[i]) < 0.05 {
				near++
				assertNear(t, "wall at the foot", foot[i], 0)
			}
		}
		if near < 10 {
			t.Errorf("setback %s: only %d points near an edge", setback, near)
		}
	}
}

// TestHoneycombHexagonalTiles: a wall in the open rows, and a gap in the solid
// ones, each as wide as asked.
func TestHoneycombHexagonalTiles(t *testing.T) {
	doc := `
tiles = honeycomb.hexagonalTiles([2, 3], 0.5, 0.2);
return tiles;
`
	cases := []struct {
		name string
		x, y float64
		want float64
	}{
		{"middle of a wall", 0, 0, -0.1},
		{"edge of a wall", 0.1, 0, 0},
		{"open cell", 1, 0, 0.9},
		{"middle of a tile", 0, 3, -0.9},
		{"edge of a gap", 0.9, 3, 0},
		{"middle of a gap", 1, 3, 0.1},
		{"next tile", 2, 3, -0.9},
		{"wall two rows up", 2, 6, -0.1},
	}
	var points [][3]float64
	for _, c := range cases {
		points = append(points, [3]float64{c.x, c.y, 0})
	}
	got := evalScalarsAt(t, doc, []string{"tiles"}, points)[0]
	for i, c := range cases {
		assertNear(t, c.name, got[i], c.want)
	}
}

// TestHoneycombHexagonalBlock: the edge of the block does not cross a solid
// tile of the larger cells, and sits where reach says.
func TestHoneycombHexagonalBlock(t *testing.T) {
	doc := `
small = [1, sqrt(3) / 2];
block = honeycomb.hexagonalBlock(small, 1.0 / 3.0, [4, 4.5 * small.y]);
solid = honeycomb.hexagonalRows(2 * small, 1.0 / 3.0);
return block;
`
	rowHeight := math.Sqrt(3) / 2
	zigzag := rowHeight / 6 // at x = 0, for a setback of 1/3
	points := [][3]float64{{4, 0, 0}, {0, 4.5*rowHeight - zigzag, 0}}
	for x := -3.9; x < 4; x += 0.1 {
		for y := 0.0; y < 8*rowHeight; y += 0.05 {
			points = append(points, [3]float64{x, y, 0})
		}
	}
	got := evalScalarsAt(t, doc, []string{"block", "solid"}, points)
	block, solid := got[0], got[1]
	assertNear(t, "x edge", block[0], 0)
	assertNear(t, "y edge", block[1], 0)
	// Solid rows of large tiles lie at odd multiples of their height, which is
	// 2 small.y. The one at 2 small.y is inside and the next, at 6, outside.
	for i, pt := range points[2:] {
		if solid[i+2] > -1e-4 {
			continue
		}
		if inside := pt[1] < 4*rowHeight; inside != (block[i+2] < 1e-4) {
			t.Errorf("solid row cut at (%.2f, %.2f): block %v", pt[0], pt[1], block[i+2])
		}
	}
}

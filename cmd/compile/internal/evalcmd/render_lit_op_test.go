package evalcmd_test

import (
	"encoding/binary"
	"math"
	"os"
	"path/filepath"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

// orthoFromFront looks along +y at the origin from 100 mm out, its image 40 mm high: the ball's front is 90 mm
// from the image plane at the centre.
var orthoFromFront = map[string]any{"pos": []float64{0, -100, 0}, "right": []float64{1, 0, 0}, "up": []float64{0, 0, 1},
	"fwd": []float64{0, 1, 0}, "tanFov": []float64{20 * 40.0 / 30, 20}, "ortho": true}

// buffer is the raw file a render response's buffers list under name, read whole, with its size.
func buffer(t *testing.T, r map[string]any, view int, name string) ([]byte, int, int) {
	t.Helper()
	for _, b := range r["buffers"].([]any) {
		m := b.(map[string]any)
		if m["name"] == name && int(number(t, m["view"])) == view {
			data, err := os.ReadFile(m["path"].(string))
			require.NoError(t, err)
			size := m["size"].([]any)
			return data, int(number(t, size[0])), int(number(t, size[1]))
		}
	}
	t.Fatalf("no %s buffer for view %d in %v", name, view, r["buffers"])
	return nil, 0, 0
}

// A render through a camera with buffers writes each linear image beside the PNG: at the centre the ball, body 1,
// its front 90 mm along the camera's axis; in the corner nothing, every buffer 0.
func TestRender_CameraWritesTheLinearBuffers(t *testing.T) {
	out := filepath.Join(t.TempDir(), "ball.png")
	r, code := ask(t, document(t, ball), map[string]any{"op": "render", "out": out, "width": 40, "height": 30,
		"camera": orthoFromFront, "extent": 40, "buffers": []string{"depth", "body", "glass", "rgb", "radiance"}})
	require.Equal(t, 0, code, r)
	assert.Equal(t, []any{map[string]any{"name": "ball", "index": 1.0}}, r["bodies"])
	require.Len(t, r["buffers"].([]any), 5)

	depth, w, h := buffer(t, r, 1, "depth")
	require.Equal(t, 40, w)
	require.Equal(t, 30, h)
	require.Len(t, depth, 4*w*h)
	at := func(data []byte, size, i int) []byte { return data[size*i : size*(i+1)] }
	centre, corner := (h/2)*w+w/2, 0
	f32 := func(b []byte) float64 { return float64(math.Float32frombits(binary.LittleEndian.Uint32(b))) }
	near(t, 90, f32(at(depth, 4, centre)), 0.5)
	assert.Equal(t, 0.0, f32(at(depth, 4, corner)))

	body, _, _ := buffer(t, r, 1, "body")
	require.Len(t, body, 4*w*h)
	assert.Equal(t, uint32(1), binary.LittleEndian.Uint32(at(body, 4, centre)))
	assert.Equal(t, uint32(0), binary.LittleEndian.Uint32(at(body, 4, corner)))

	glass, _, _ := buffer(t, r, 1, "glass")
	require.Len(t, glass, w*h)
	assert.Equal(t, byte(0), glass[centre])

	for _, name := range []string{"rgb", "radiance"} {
		data, _, _ := buffer(t, r, 1, name)
		require.Len(t, data, 3*4*w*h)
		lit := at(data, 12, centre)
		assert.True(t, f32(lit[0:4]) > 0 && f32(lit[4:8]) > 0 && f32(lit[8:12]) > 0, "%s at the centre is lit", name)
		assert.Equal(t, make([]byte, 12), at(data, 12, corner))
	}
}

// With several views, each view's buffers carry its number.
func TestRender_BuffersOfSeveralViewsAreNumbered(t *testing.T) {
	dir := t.TempDir()
	r, code := ask(t, document(t, ball), map[string]any{"op": "render", "out": filepath.Join(dir, "two.png"),
		"views": "iso,top", "width": 24, "height": 16, "buffers": []string{"body"}})
	require.Equal(t, 0, code, r)
	for _, name := range []string{"two.1.body.raw", "two.2.body.raw"} {
		_, err := os.Stat(filepath.Join(dir, name))
		assert.NoError(t, err)
	}
	data, _, _ := buffer(t, r, 2, "body")
	assert.Len(t, data, 4*24*16)
}

// The render options reach the renderer: the fidget device, colours without materials, an environment turned,
// more glass samples. Each draws.
func TestRender_DeviceColoursEnvironmentAndGlass(t *testing.T) {
	source := document(t, ball)
	for _, extra := range []map[string]any{
		{"device": "fidget"},
		{"colors": [][3]float64{{1, 0, 0}}, "noMaterials": true},
		{"environment": "Softbox", "environmentTurn": 90},
		{"glassSamples": 8},
	} {
		req := map[string]any{"op": "render", "out": filepath.Join(t.TempDir(), "ball.png"), "width": 32, "height": 24}
		for k, v := range extra {
			req[k] = v
		}
		r, code := ask(t, source, req)
		require.Equal(t, 0, code, "%v: %v", extra, r)
		assert.True(t, number(t, r["bytes"]) > 0, "%v drew", extra)
	}
}

// A camera with views, a camera without its extent, a buffer render cannot write or one named twice, and a
// negative glassSamples are malformed requests, and nothing is written.
func TestRender_MalformedLitRequests(t *testing.T) {
	source := document(t, ball)
	out := filepath.Join(t.TempDir(), "ball.png")
	for _, c := range []struct {
		req  map[string]any
		says string
	}{
		{map[string]any{"op": "render", "out": out, "camera": orthoFromFront, "extent": 40, "views": "top"}, "views or a camera"},
		{map[string]any{"op": "render", "out": out, "camera": orthoFromFront}, "needs extent"},
		{map[string]any{"op": "render", "out": out, "buffers": []string{"normal"}}, "buffer \"normal\""},
		{map[string]any{"op": "render", "out": out, "buffers": []string{"depth", "depth"}}, "named twice"},
		{map[string]any{"op": "render", "out": out, "glassSamples": -1}, "glassSamples"},
	} {
		r, code := ask(t, source, c.req)
		assert.Equal(t, 2, code, "%v: %v", c.req, r)
		msg, _ := r["error"].(string)
		assert.Contains(t, msg, c.says)
	}
	_, err := os.Stat(out)
	assert.True(t, os.IsNotExist(err), "no file from a malformed request")
}

package wgsl

import (
	"fmt"
	"strings"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler/slider"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/ui"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

// standalone is res's module made a shader of its own, for a page with no
// host behind it: Host's module, its block a private variable holding each
// slider and UI control at the value the source gives it, marched over the
// @scene box, with a vertex and a fragment entry point. The page binds one
// uniform, CameraUniforms at @group(0) @binding(0), and draws three vertices.
// A field that reads a texture needs a host to bind it and is refused.
func standalone(source string, prog *program.Program, res *Result) (string, error) {
	values := map[string]float64{}
	for _, s := range slider.Extract(source, prog.Primary) {
		values[s.ParamName] = s.InitialValue
	}
	controls, _ := ui.ExtractWithOperands(prog)
	for _, c := range controls {
		for _, p := range c.Params {
			values[p.ParamName] = p.Value
		}
	}
	extent := prog.Primary.Scene.ResolveWorldExtent(0)
	mod, err := host(res, extent, func(uniforms []HostUniform) (string, error) {
		args := make([]string, len(uniforms))
		for i, u := range uniforms {
			v, ok := values[u.Name]
			switch {
			case u.Name == "time":
				v = 0
			case !ok || u.Type != "f32":
				return "", fmt.Errorf("wgsl standalone: the field takes %s (%s), which only a host can give a value", u.Name, u.Type)
			}
			args[i] = wgslFloat(v)
		}
		// The block's time is the camera's, set at the top of fs_main.
		return fmt.Sprintf("var<private> %s: %s = %s(%s);\n", HostBlockVar, HostBlockType, HostBlockType, strings.Join(args, ", ")), nil
	})
	if err != nil {
		return "", err
	}
	if len(mod.Textures) > 0 {
		return "", fmt.Errorf("wgsl standalone: the field reads %s, a texture only a host can bind", mod.Textures[0].Name)
	}
	return mod.WGSL + fmt.Sprintf(standaloneHarness, wgslFloat(extent)), nil
}

// standaloneHarness is the camera, the entry points and a plain shade, its
// one format verb the half-width of the box marched.
const standaloneHarness = `
struct CameraUniforms {
  viewProj: mat4x4<f32>,
  invViewProj: mat4x4<f32>,
  eyePos: vec3<f32>,
  time: f32,
};

@group(0) @binding(0) var<uniform> camera: CameraUniforms;

struct VertexOutput {
  @builtin(position) position: vec4<f32>,
  @location(0) uv: vec2<f32>,
};

@vertex
fn vs_main(@builtin(vertex_index) vertexIndex: u32) -> VertexOutput {
  var pos = array<vec2<f32>, 3>(
    vec2<f32>(-1.0, -1.0),
    vec2<f32>( 3.0, -1.0),
    vec2<f32>(-1.0,  3.0)
  );
  var out: VertexOutput;
  out.position = vec4<f32>(pos[vertexIndex], 0.0, 1.0);
  out.uv = pos[vertexIndex] * 0.5 + vec2<f32>(0.5, 0.5);
  return out;
}

// The half-width of the box marched: the @scene box's.
const gsl_standaloneExtent: f32 = %s;

@fragment
fn fs_main(in: VertexOutput) -> @location(0) vec4<f32> {
  gsl_host.time = camera.time;
  let ndc = vec4<f32>(in.uv * 2.0 - 1.0, 1.0, 1.0);
  let worldTarget = camera.invViewProj * ndc;
  let rayDir = normalize(worldTarget.xyz / worldTarget.w - camera.eyePos);
  // A pixel's width one unit from the eye, from how far the ray turns to the
  // next pixel.
  let pixelScale = max(length(dpdx(rayDir)), length(dpdy(rayDir)));

  // Where the ray enters and leaves the box.
  let dir = select(rayDir, vec3<f32>(1e-8), abs(rayDir) < vec3<f32>(1e-8));
  let t0 = (vec3<f32>(-gsl_standaloneExtent) - camera.eyePos) / dir;
  let t1 = (vec3<f32>(gsl_standaloneExtent) - camera.eyePos) / dir;
  let tNear = min(t0, t1);
  let tFar = max(t0, t1);
  let tEntry = max(max(tNear.x, tNear.y), tNear.z);
  let tExit = min(min(tFar.x, tFar.y), tFar.z);

  let hit = gsl_march(camera.eyePos, rayDir, tEntry, tExit, pixelScale, 0.0, 1.0, vec4<f32>(0.0));
  if (hit.hit) {
    let normal = normalize(hit.gradient);
    let lightDir = normalize(vec3<f32>(1.0, 2.0, 3.0));
    let diff = max(dot(normal, lightDir), 0.1);
    return vec4<f32>(vec3<f32>(0.8, 0.8, 0.9) * diff, 1.0);
  }
  return vec4<f32>(0.05, 0.05, 0.08, 1.0);
}
`

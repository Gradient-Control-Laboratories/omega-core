// Package compile compiles a GSL document into the field bundle a viewer
// draws: the WGSL shader and what goes with it (shapes, parts, sliders, UI
// controls, the @scene, placed meshes, imported meshes' preview grids, audio,
// warnings), or the document's errors, each with its line and column.
//
// It is the one implementation behind gsl serve's POST /api/compile
// (cmd/serve/internal/server) and gsl compile -t field, so a viewer that reads
// a bundle from either gets the same bytes for the same document.
package compile

import (
	"encoding/base64"
	"errors"
	"fmt"
	"strings"
	"sync"

	"github.com/Gradient-Control-Laboratories/omega-core/assembler"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/meshplan"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/slider"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/ui"
	"github.com/Gradient-Control-Laboratories/omega-core/assembler/variation"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/audio"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/mesh"
	"github.com/Gradient-Control-Laboratories/omega-core/backend/wgsl"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/build"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/meshimport"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
	"github.com/Gradient-Control-Laboratories/omega-core/program/noise/spinodoid"
)

// ProgressFunc reports compilation or meshing progress milestones.
type ProgressFunc func(stage, label string, completed, total uint32)

// Request describes an interactive GSL compilation request.
type Request struct {
	ID       string `json:"id"`
	ClientID string `json:"clientId"`
	Source   string `json:"source"`
	// Meshes finds the STL files the source's importMesh declarations name;
	// nil when the server has none to offer.
	Meshes meshimport.Finder `json:"-"`
	// AnalyticNormals asks for each return's analytic gradient to be emitted
	// as gsl_gradField, for the Render panel's Analytic normals.
	AnalyticNormals bool `json:"analyticNormals,omitempty"`
	// SpinodoidHash is the hash of the spinodoid texture the viewer holds, so an
	// unchanged texture is not sent again.
	SpinodoidHash string `json:"spinodoidHash,omitempty"`
}

// GradientNote is a return whose analytic normal is not available, so the
// viewer takes central differences for it. Return is 1-based, as shapeIndex is;
// 0 means the whole program.
type GradientNote struct {
	Return int    `json:"return"`
	Reason string `json:"reason"`
}

// Audio contains compiled Web Audio synthesis JavaScript and duration.
type Audio struct {
	JSCode   string `json:"jsCode"`
	Duration int    `json:"duration"`
}

// Response contains the compiled WGSL shader, UI metadata, optional audio, or structured diagnostics.
type Response struct {
	ID             string                `json:"id"`
	WGSL           string                `json:"wgsl,omitempty"`
	ShapeCount     int                   `json:"shapeCount,omitempty"`
	ShapeNames     []string              `json:"shapeNames,omitempty"`
	ShapeLocations []wgsl.ShapeLocations `json:"shapeLocations,omitempty"`
	MeshSdfSlots   []wgsl.MeshSdfSlot    `json:"meshSdfSlots,omitempty"`
	Parts          []wgsl.Part           `json:"parts,omitempty"`
	Sliders        []slider.SliderInfo   `json:"sliders,omitempty"`
	UIControls     []ui.Control          `json:"uiControls,omitempty"`
	Scene          *program.Scene        `json:"scene,omitempty"`
	Captions       []*program.Caption    `json:"captions,omitempty"`
	Duration       *program.Duration     `json:"duration,omitempty"`
	MeshDecls      any                   `json:"meshDecls,omitempty"`
	Audio          *Audio                `json:"audio,omitempty"`
	Warnings       []program.Error       `json:"warnings,omitempty"`
	Errors         []program.Error       `json:"errors,omitempty"`

	// MeshSdfBindings carries the preview grid the shader samples for each of
	// MeshSdfSlots.
	MeshSdfBindings []wgsl.MeshSdfBinding `json:"meshSdfBindings,omitempty"`

	// SpinodoidBinding carries the spinodoid tables the shader reads as
	// spinodoidTex. Its texels are left out when the request's SpinodoidHash
	// already names them.
	SpinodoidBinding *wgsl.SpinodoidBinding `json:"spinodoidBinding,omitempty"`

	// GradientNotes lists the returns without an analytic normal, when the
	// request asked for AnalyticNormals.
	GradientNotes []GradientNote `json:"gradientNotes,omitempty"`

	// Model is the document's interface model (@quilt, @claim, @part, @edge, @attachment),
	// when it annotates one.
	Model *Model `json:"model,omitempty"`

	// UsesTime is false when the animation clock changes nothing the document
	// shows, and the viewer hides its Time slider and transport. It is always
	// written, so a bundle without it (an older export) still shows them.
	UsesTime bool `json:"usesTime"`
}

// Process executes the in-process GSL compilation pipeline (AST assembly, WGSL codegen, and audio JS codegen).
func Process(req Request, sourcePaths []string, progressFn ProgressFunc) *Response {
	resp := &Response{ID: req.ID}

	if strings.TrimSpace(req.Source) == "" {
		resp.Errors = []program.Error{
			{
				LineNum: 1,
				Column:  1,
				Length:  1,
				Message: "source is empty",
			},
		}
		return resp
	}

	// The mesh plan lists the meshes the program places (mesh(i, placement)),
	// which the viewer draws itself, as omega's canvas does.
	asmOpts := append(AssemblerOptions(sourcePaths, progressFn), assembler.WithExtractMeshPlan("leaf-"))
	if req.AnalyticNormals {
		asmOpts = append(asmOpts, assembler.WithAnalyticGradient())
	}

	asmRes, err := assembler.Assemble([]string{req.Source}, asmOpts...)
	if err != nil {
		resp.Errors = UnwrapProgramErrors(req.Source, err)
		return resp
	}

	resp.Sliders = asmRes.Sliders
	resp.UIControls = asmRes.UIControls
	resp.Scene = asmRes.Scene
	resp.Captions = asmRes.Captions
	resp.Duration = asmRes.Duration
	resp.Warnings = collectWarnings(req.Source, asmRes.Program, asmRes.Diagnostics)

	if len(asmRes.Program.Returns()) > 0 {
		// With placed meshes, the shader draws only the program's SDF parts.
		renderProg := asmRes.Program
		previewed := false
		if plan := asmRes.MeshPlan; plan != nil && plan.Root != nil {
			if decls := plan.MeshDecls(); len(decls) > 0 {
				resp.MeshDecls = decls
			}
			renderProg = meshplan.PreviewProgram(renderProg, plan, asmRes.SdfSubtrees)
			previewed = renderProg != asmRes.Program
		} else if len(asmRes.AudioReturns) > 0 {
			renderProg = variation.PrunePrimary(renderProg)
		}
		if req.AnalyticNormals {
			if previewed {
				// The preview program's returns are the plan's SDF parts, not
				// the returns the gradients were taken of, and it carries no
				// lowered return fields, so the shader gets no gsl_gradField.
				resp.GradientNotes = append(resp.GradientNotes, GradientNote{Return: 0,
					Reason: "the program places meshes; its preview shader has no analytic gradient"})
			} else {
				for _, n := range asmRes.GradientNotes {
					resp.GradientNotes = append(resp.GradientNotes, GradientNote{Return: n.Return + 1, Reason: n.Reason})
				}
			}
		}

		wgslOpts := []wgsl.Option{}
		if progressFn != nil {
			wgslOpts = append(wgslOpts, wgsl.WithProgress(func(stage string, completed, total uint32) {
				progressFn("wgsl-build", stage, completed, total)
			}))
		}

		renderRes, err := wgsl.Render(req.Source, renderProg, wgslOpts...)
		if err != nil {
			resp.Errors = UnwrapProgramErrors(req.Source, err)
			return resp
		}

		resp.WGSL = renderRes.WGSL
		resp.ShapeCount = renderRes.ShapeCount
		resp.ShapeNames = renderRes.ShapeNames
		resp.ShapeLocations = renderRes.ShapeLocations
		resp.MeshSdfSlots = renderRes.MeshSdfSlots
		if len(renderRes.MeshSdfSlots) > 0 {
			bindings, err := meshBindings(asmRes, renderRes.MeshSdfSlots, req.Meshes)
			if err != nil {
				resp.Errors = UnwrapProgramErrors(req.Source, err)
				return resp
			}
			resp.MeshSdfBindings = bindings
		}
		if len(renderRes.SpinodoidSlots) > 0 {
			binding, err := spinodoidBinding(renderProg, renderRes.SpinodoidSlots, req.SpinodoidHash)
			if err != nil {
				resp.Errors = UnwrapProgramErrors(req.Source, err)
				return resp
			}
			resp.SpinodoidBinding = binding
		}
		resp.Parts = renderRes.Parts
	}

	if len(asmRes.AudioReturns) > 0 {
		audioOps := make([]*program.Operand, len(asmRes.AudioReturns))
		for i, ar := range asmRes.AudioReturns {
			audioOps[i] = ar.Return
		}
		audioProg := variation.Program(asmRes.Program, audioOps...)
		jsCode, duration, err := audio.AudioToJs(audioProg)
		if err != nil {
			resp.Errors = UnwrapProgramErrors(req.Source, err)
			return resp
		}
		resp.Audio = &Audio{
			JSCode:   jsCode,
			Duration: duration,
		}
	}

	resp.Model = readModel(req.Source, sourcePaths, resp.ShapeNames)
	if resp.Model != nil {
		resp.Warnings = append(resp.Warnings, resp.Model.Warnings(req.Source)...)
	}
	resp.UsesTime = asmRes.UsesTime
	return resp
}

// MeshesMu serializes the requests that put imported meshes in fidget's
// oracle table and read them back: the preview grids' bakes here, and
// gsl serve's meshing (cmd/serve/internal/compiler), which holds the same lock.
var MeshesMu sync.Mutex

var ErrNoMeshFolder = errors.New("this program reads imported meshes (bvhSdf, vdbSdf), and the server has no folder to load them from")

// meshBindings bakes the preview grid of every mesh the program's bvhSdf and
// vdbSdf calls read and packs them as the textures the viewer binds to slots.
func meshBindings(asmRes *assembler.Result, slots []wgsl.MeshSdfSlot, find meshimport.Finder) ([]wgsl.MeshSdfBinding, error) {
	if find == nil {
		return nil, ErrNoMeshFolder
	}
	uses, err := meshimport.Resolve(asmRes.Program, asmRes.Slots, find)
	if err != nil {
		return nil, err
	}
	MeshesMu.Lock()
	grids, err := meshimport.Grids(uses)
	MeshesMu.Unlock()
	if err != nil {
		return nil, err
	}
	for _, s := range slots {
		if grids[s.AssetIndex] == nil {
			return nil, fmt.Errorf("mesh slot %d: no preview grid was baked for it", s.AssetIndex)
		}
	}
	return wgsl.BuildMeshSdfBindings(slots, grids), nil
}

// spinodoidBinding bakes the table each of prog's spinodoid calls reads and
// packs them as the texture the viewer binds as spinodoidTex. Without it the
// shader reads an empty table, where every spinodoid is 0. held is the hash of
// the texture the viewer already has; when it matches, no texels are sent.
func spinodoidBinding(prog *program.Program, slots []wgsl.SpinodoidSlot, held string) (*wgsl.SpinodoidBinding, error) {
	// The bake builds the program in fidget and clears its oracle table after,
	// so it waits for any mesh bake or meshing in progress.
	MeshesMu.Lock()
	bakes, err := mesh.BakeSpinodoids(prog)
	MeshesMu.Unlock()
	if err != nil {
		return nil, err
	}
	tables := make(map[string]spinodoid.BakedTable, len(bakes))
	texels := make(map[string][]byte, len(bakes))
	for key, baked := range bakes {
		table := baked.GPUTable(key)
		raw, err := base64.StdEncoding.DecodeString(table.TexelsB64)
		if err != nil {
			return nil, fmt.Errorf("spinodoid table %s: %w", key, err)
		}
		tables[key] = table
		texels[table.ContentID] = raw
	}
	return wgsl.PackSpinodoidBinding(slots, tables, texels, held)
}

// AssemblerOptions are the assembler options a viewer compile uses: UI
// extraction, sourcePaths, and progressFn's parse milestones.
func AssemblerOptions(sourcePaths []string, progressFn ProgressFunc) []assembler.Option {
	opts := []assembler.Option{
		assembler.WithExtractUI(),
	}
	if len(sourcePaths) > 0 {
		opts = append(opts, assembler.WithSourcePaths(sourcePaths...))
	}
	if progressFn != nil {
		opts = append(opts, assembler.WithProgress(func(stage string, completed, total uint32) {
			progressFn("ast-parse", stage, completed, total)
		}))
	}
	return opts
}

// UnwrapProgramErrors enriches and flattens an error tree into structured program.Error values.
func UnwrapProgramErrors(src string, err error) []program.Error {
	enriched := build.ErrWithSrc(src, err)
	var out []program.Error
	collectErrors(src, enriched, &out)
	if len(out) == 0 && err != nil {
		out = append(out, program.Error{
			LineNum: 1,
			Column:  1,
			Length:  1,
			Message: err.Error(),
		})
	}
	return out
}

// tokenWidth is how many characters of line, from the 1-based column, an error
// there should underline: the whole word or number when the column starts one
// (a dotted name like lib.fn counts as one), else the single character.
func tokenWidth(line string, column int) int {
	start := column - 1
	if start < 0 || start >= len(line) || !isWordByte(line[start]) {
		return 1
	}
	end := start
	for end < len(line) && (isWordByte(line[end]) || line[end] == '.') {
		end++
	}
	return end - start
}

func isWordByte(b byte) bool {
	return b == '_' || ('0' <= b && b <= '9') || ('a' <= b && b <= 'z') || ('A' <= b && b <= 'Z')
}

func collectErrors(src string, err error, out *[]program.Error) {
	if err == nil {
		return
	}
	if multi, ok := err.(interface{ Unwrap() []error }); ok {
		for _, sub := range multi.Unwrap() {
			collectErrors(src, sub, out)
		}
		return
	}
	var pErr *program.Error
	if errors.As(err, &pErr) && pErr != nil {
		cp := *pErr
		if cp.Line == "" && cp.LineNum > 0 {
			cp.Line = build.LineFromSource(src, cp.LineNum)
		}
		if cp.Length <= 1 {
			cp.Length = tokenWidth(cp.Line, cp.Column)
		}
		*out = append(*out, cp)
		return
	}
	*out = append(*out, program.Error{
		LineNum: 1,
		Column:  1,
		Length:  1,
		Message: err.Error(),
	})
}

// collectWarnings converts non-blocking warning diagnostics into structured
// editor spans without allocating on clean compiles.
// Invariant: prog and prog.Primary are non-nil from assembler.Assemble.
func collectWarnings(src string, prog *program.Program, diags []program.Diagnostic) []program.Error {
	if len(diags) == 0 {
		return nil
	}
	primaryPath := prog.Primary.Path
	var out []program.Error
	for _, d := range diags {
		if d.Severity != program.SeverityWarning {
			continue
		}
		line := d.Line
		if line == "" && d.LineNum > 0 {
			diagSrc := src
			if d.PackagePath != primaryPath {
				diagSrc = dependencySource(prog, d.PackagePath, d.FilePath)
			}
			if diagSrc != "" {
				line = build.LineFromSource(diagSrc, d.LineNum)
			}
		}
		length := d.Length
		if length <= 1 && line != "" && d.Column >= 1 {
			length = tokenWidth(line, d.Column)
		} else if length < 1 && d.LineNum > 0 {
			length = 1
		}
		out = append(out, program.Error{
			PackagePath: d.PackagePath,
			FilePath:    d.FilePath,
			Line:        line,
			LineNum:     d.LineNum,
			Column:      d.Column,
			Length:      length,
			Message:     d.Message,
		})
	}
	return out
}

// Invariant: every collected dependency package has at least one parsed PackageFile.
func dependencySource(prog *program.Program, pkgPath, filePath string) string {
	for _, dep := range prog.Dependencies {
		if dep.Path != pkgPath {
			continue
		}
		if filePath != "" {
			for _, f := range dep.Files {
				if f.Path == filePath {
					return f.Source
				}
			}
		}
		return dep.Files[0].Source
	}
	return ""
}

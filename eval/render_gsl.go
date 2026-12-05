//go:build cgo

package eval

import (
	"context"
	"fmt"
	"slices"
	"strings"
)

// Render draws the document's returns — or, when expr is set, that one
// expression in the document's scope — from each named view preset, shaded
// the way the viewer shades it, and tiles the panels two across into one PNG.
// It backs the chat's render tool. `defs` is optional GSL statements in the
// document's scope, as for EvalGsl. An empty view list draws the iso view.
func (e *Evaluator) Render(ctx context.Context, manifest map[string]string, code, defs, expr string, views []string, width, height int) ([]byte, error) {
	if strings.TrimSpace(expr) == "" && len(TopLevelReturnExprs(code)) == 0 {
		return nil, fmt.Errorf("the document returns nothing to render")
	}
	if len(views) == 0 {
		views = []string{"iso"}
	}
	litViews := make([]LitView, 0, len(views))
	for _, name := range views {
		if !slices.Contains(ViewPresetNames(), name) {
			return nil, fmt.Errorf("view %q: not a preset (%s)", name, strings.Join(ViewPresetNames(), ", "))
		}
		v, err := ParseView(name)
		if err != nil {
			return nil, err
		}
		litViews = append(litViews, v)
	}
	return e.render(ctx, manifest, code, defs, expr, litViews, views, width, height, 0, 0)
}

// RenderViews is Render from any cameras -- presets or x,y,z directions, each with its own ground (ParseViews,
// LitView.Light) -- over a scene of half-size extent (0 frames the geometry) at animation time timeAt: what
// `compile -t png` draws, with defs and expr as for Render. An empty view list draws the iso view.
func (e *Evaluator) RenderViews(ctx context.Context, manifest map[string]string, code, defs, expr string, views []LitView, width, height int, extent, timeAt float64) ([]byte, error) {
	if len(views) == 0 {
		views = []LitView{{Dir: [3]float64{1, 1, 1}}}
	}
	if width < 1 || height < 1 {
		return nil, fmt.Errorf("a panel of %dx%d pixels: each side is at least 1", width, height)
	}
	if extent < 0 {
		return nil, fmt.Errorf("extent %g: 0 frames the geometry, or a half-size in mm", extent)
	}
	names := make([]string, len(views))
	for i := range views {
		names[i] = fmt.Sprint(i + 1)
	}
	return e.render(ctx, manifest, code, defs, expr, views, names, width, height, extent, timeAt)
}

// RenderPanels is RenderViews with each panel's LitOptions given whole -- device, camera, colours, materials,
// environment, glass samples -- tiled two across into one PNG. A panel's Progress is called as for RenderLit. An
// empty panel list draws the iso view.
func (e *Evaluator) RenderPanels(ctx context.Context, manifest map[string]string, code, defs, expr string, panels []LitOptions) ([]byte, error) {
	panels, names := namedPanels(panels)
	png, _, err := e.renderPanels(ctx, manifest, code, defs, expr, panels, names, false)
	return png, err
}

// RenderPanelsWithLinear is RenderPanels that also returns each panel's image before display encoding
// (RenderLitWithLinear), from the same render: the body each pixel shows, its depth, and its colour and radiance in
// linear light. Simple is refused, as by RenderLitWithLinear.
func (e *Evaluator) RenderPanelsWithLinear(ctx context.Context, manifest map[string]string, code, defs, expr string, panels []LitOptions) ([]byte, []*LitLinear, error) {
	panels, names := namedPanels(panels)
	return e.renderPanels(ctx, manifest, code, defs, expr, panels, names, true)
}

// namedPanels gives an empty panel list the iso view, and names each panel from 1 for errors.
func namedPanels(panels []LitOptions) ([]LitOptions, []string) {
	if len(panels) == 0 {
		panels = []LitOptions{LitView{Dir: [3]float64{1, 1, 1}}.Options(0, 0, 0, 0)}
	}
	names := make([]string, len(panels))
	for i := range panels {
		names[i] = fmt.Sprint(i + 1)
	}
	return panels, names
}

// render draws expr (or the document's returns) from each view, named in errors by names, tiled two across.
func (e *Evaluator) render(ctx context.Context, manifest map[string]string, code, defs, expr string, litViews []LitView, names []string, width, height int, extent, timeAt float64) ([]byte, error) {
	panels := make([]LitOptions, len(litViews))
	for i, v := range litViews {
		panels[i] = v.Options(width, height, extent, timeAt)
	}
	png, _, err := e.renderPanels(ctx, manifest, code, defs, expr, panels, names, false)
	return png, err
}

// renderPanels draws expr (or the document's returns) with each panel's options, named in errors by names, tiled
// two across, and, with linear, each panel's linear image.
func (e *Evaluator) renderPanels(ctx context.Context, manifest map[string]string, code, defs, expr string, panels []LitOptions, names []string, linear bool) ([]byte, []*LitLinear, error) {
	exprs := []string{expr}
	if strings.TrimSpace(expr) == "" {
		exprs = TopLevelReturnExprs(code)
		if len(exprs) == 0 {
			return nil, nil, fmt.Errorf("the document returns nothing to render")
		}
	}

	if err := startQuery(ctx); err != nil {
		return nil, nil, err
	}
	defer endQuery()
	prog, err := e.prepareQuery(ctx, manifest, code, defs, exprs)
	if err != nil {
		return nil, nil, err
	}

	pngs := make([][]byte, 0, len(panels))
	var lins []*LitLinear
	for i, opts := range panels {
		var png []byte
		var lin *LitLinear
		if linear {
			if opts.Simple != nil {
				return nil, nil, fmt.Errorf("view %s: the Simple frame is drawn through RenderLitLinear only", names[i])
			}
			png, lin, err = RenderLitWithLinear(prog, opts)
		} else {
			png, err = RenderLit(prog, opts)
		}
		if err != nil {
			return nil, nil, fmt.Errorf("view %s: %w", names[i], err)
		}
		if len(png) == 0 {
			return nil, nil, fmt.Errorf("view %s: renderer returned no image", names[i])
		}
		pngs = append(pngs, png)
		if linear {
			lins = append(lins, lin)
		}
	}
	if len(pngs) == 1 {
		return pngs[0], lins, nil
	}
	sheet, err := ComposeSheet(pngs, 2)
	return sheet, lins, err
}

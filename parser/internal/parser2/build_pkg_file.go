package parser2

import (
	"github.com/Gradient-Control-Laboratories/omega-core/internal/scope"
)

func buildPkgFile(pkgFileScope scope.BuilderScope, topLevel *TopLevel) error {
	if err := buildImports(pkgFileScope, topLevel.Imports); err != nil {
		return err
	}

	if err := buildMeshImports(pkgFileScope, topLevel.MeshImports); err != nil {
		return err
	}

	if err := buildStepImports(pkgFileScope, topLevel.StepImports); err != nil {
		return err
	}

	if err := buildWarpImports(pkgFileScope, topLevel.WarpImports); err != nil {
		return err
	}

	if err := buildDeclarations(pkgFileScope, topLevel.Declarations); err != nil {
		return err
	}

	if err := buildReturnExpressions(pkgFileScope, topLevel.Return); err != nil {
		return err
	}

	return nil
}

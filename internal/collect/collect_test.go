package collect

import (
	"errors"
	"fmt"
	"strings"
	"testing"

	pubsource "github.com/Gradient-Control-Laboratories/omega-core/assembler/source"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/source"
	"github.com/Gradient-Control-Laboratories/omega-core/parser"
	"github.com/Gradient-Control-Laboratories/omega-core/program"
)

func parseMockPackage(sources []string) (*parser.Result, error) {
	if len(sources) == 0 {
		return &parser.Result{
			Package: &program.Package{Files: []*program.PackageFile{{}}},
		}, fmt.Errorf("empty sources")
	}
	files := make([]*program.PackageFile, 0, len(sources))
	for _, src := range sources {
		var imports []*program.Import
		if strings.Contains(src, `import "dep1"`) {
			imports = append(imports, &program.Import{Path: "dep1"})
		}
		if strings.Contains(src, `import "dep2"`) {
			imports = append(imports, &program.Import{Path: "dep2"})
		}
		if strings.Contains(src, `import "dep3"`) {
			imports = append(imports, &program.Import{Path: "dep3"})
		}
		files = append(files, &program.PackageFile{
			Source:  src,
			Imports: imports,
			Returns: []*program.Operand{
				{T: &program.Operand_Value{Value: 1.0}},
			},
		})
	}
	return &parser.Result{Package: &program.Package{Files: files}}, nil
}

func TestCollect_Ordering(t *testing.T) {
	// Setup dependency package sources:
	// primary imports dep1, dep2
	// dep1 imports dep3
	// dep2 imports dep3
	// dep3 has no imports

	dep3Source := `return 3.0;`
	dep1Source := `import "dep3"; return 1.0;`
	dep2Source := `import "dep3"; return 2.0;`
	primarySource := `import "dep1"; import "dep2"; return 42.0;`

	srcMgr := &source.MockManager{
		PkgSources: map[string][]string{
			"dep1": {dep1Source},
			"dep2": {dep2Source},
			"dep3": {dep3Source},
		},
	}

	prog, diags, err := Program([]string{primarySource}, srcMgr, parseMockPackage)
	if err != nil {
		t.Fatalf("Collect failed: %v", err)
	}
	if len(diags) != 0 {
		t.Fatalf("unexpected diagnostics: %+v", diags)
	}

	// Verify order constraint:
	// "a package earlier in the list cannot be imported by a package later in the list"
	// This means that for any i < j, dependencies[j] cannot import dependencies[i].
	deps := prog.Dependencies
	var customDeps []*program.Package
	for _, dep := range deps {
		if dep.Path == "dep1" || dep.Path == "dep2" || dep.Path == "dep3" {
			customDeps = append(customDeps, dep)
		}
	}
	if len(customDeps) != 3 {
		t.Fatalf("expected 3 custom dependencies, got %d", len(customDeps))
	}

	// Build a map of paths to their indices in the returned dependencies list
	indices := make(map[string]int)
	for i, dep := range deps {
		indices[dep.Path] = i
	}

	// Check importing relations:
	// dep1 imports dep3 -> index(dep1) < index(dep3)
	// dep2 imports dep3 -> index(dep2) < index(dep3)
	idx1, ok1 := indices["dep1"]
	idx2, ok2 := indices["dep2"]
	idx3, ok3 := indices["dep3"]

	if !ok1 || !ok2 || !ok3 {
		t.Fatalf("missing one or more packages in dependencies: dep1=%t, dep2=%t, dep3=%t", ok1, ok2, ok3)
	}

	if idx1 >= idx3 {
		t.Errorf("expected dep1 to be earlier than dep3, but index(dep1)=%d >= index(dep3)=%d", idx1, idx3)
	}
	if idx2 >= idx3 {
		t.Errorf("expected dep2 to be earlier than dep3, but index(dep2)=%d >= index(dep3)=%d", idx2, idx3)
	}
}

func TestCollect_PrimaryWithoutReturnsAndErrorPaths(t *testing.T) {
	t.Run("primary without returns succeeds", func(t *testing.T) {
		pkg := &program.Package{
			Path: "lib/module",
			Files: []*program.PackageFile{
				{Source: "fn helper() { return 1; }"},
			},
		}
		prog, diags, err := Package(pkg, &source.MockManager{}, parseMockPackage)
		if err != nil {
			t.Fatalf("expected primary package without returns to succeed, got: %v", err)
		}
		if len(diags) != 0 {
			t.Fatalf("unexpected diagnostics: %+v", diags)
		}
		if len(prog.Returns()) != 0 {
			t.Fatalf("expected 0 returns, got %d", len(prog.Returns()))
		}
	})

	t.Run("missing primary sources and empty package errors", func(t *testing.T) {
		_, diags, err := Program(nil, &source.MockManager{}, parseMockPackage)
		if err == nil {
			t.Fatal("expected error for empty primarySources")
		}
		if len(diags) != 0 {
			t.Fatalf("unexpected diagnostics: %+v", diags)
		}
		_, diags, err = Package(nil, &source.MockManager{}, parseMockPackage)
		if err == nil {
			t.Fatal("expected error for nil primaryPkg")
		}
		if len(diags) != 0 {
			t.Fatalf("unexpected diagnostics: %+v", diags)
		}
		_, diags, err = Package(&program.Package{}, &source.MockManager{}, parseMockPackage)
		if err == nil {
			t.Fatal("expected error for primaryPkg with no files")
		}
		if len(diags) != 0 {
			t.Fatalf("unexpected diagnostics: %+v", diags)
		}
	})

	t.Run("self import and cyclic import errors", func(t *testing.T) {
		selfPkg := &program.Package{
			Path: "dep1",
			Files: []*program.PackageFile{
				{Imports: []*program.Import{{Path: "dep1"}}},
			},
		}
		_, diags, err := Package(selfPkg, &source.MockManager{}, parseMockPackage)
		if err == nil || !strings.Contains(err.Error(), "cannot import itself") {
			t.Fatalf("expected self-import error, got: %v", err)
		}
		if len(diags) != 0 {
			t.Fatalf("unexpected diagnostics: %+v", diags)
		}

		srcMgr := &source.MockManager{
			PkgSources: map[string][]string{
				"dep1": {`import "dep2"; return 1.0;`},
				"dep2": {`import "dep1"; return 2.0;`},
			},
		}
		_, diags, err = Program([]string{`import "dep1"; return 0.0;`}, srcMgr, parseMockPackage)
		if err == nil || !strings.Contains(err.Error(), "cyclic package import") {
			t.Fatalf("expected cyclic import error, got: %v", err)
		}
		if len(diags) != 0 {
			t.Fatalf("unexpected diagnostics: %+v", diags)
		}
	})

	t.Run("missing imported package wraps ErrPkgNotFound", func(t *testing.T) {
		_, diags, err := Program([]string{`import "dep1"; return 0.0;`}, &source.MockManager{}, parseMockPackage)
		if !errors.Is(err, pubsource.ErrPkgNotFound) {
			t.Fatalf("expected ErrPkgNotFound for missing import, got: %v", err)
		}
		if len(diags) != 0 {
			t.Fatalf("unexpected diagnostics: %+v", diags)
		}
		_, diags, err = Program([]string{`import "dep1"; return 0.0;`}, nil, parseMockPackage)
		if !errors.Is(err, pubsource.ErrPkgNotFound) {
			t.Fatalf("expected ErrPkgNotFound for nil Manager, got: %v", err)
		}
		if len(diags) != 0 {
			t.Fatalf("unexpected diagnostics: %+v", diags)
		}
	})

	t.Run("renamed stdlib package returns renamed error with nil-miss managers", func(t *testing.T) {
		for _, tc := range []struct {
			name string
			mgr  pubsource.Manager
		}{
			{name: "MockManager", mgr: &source.MockManager{}},
			{name: "StdLibManager", mgr: source.NewStdLibManager()},
			{name: "MultiSourceManager", mgr: source.NewMultiSourceManager(source.NewLocalManager(t.TempDir()), source.NewStdLibManager())},
		} {
			t.Run(tc.name, func(t *testing.T) {
				_, diags, err := Program([]string{`import "map"; return 0.0;`}, tc.mgr, parser.ParsePackage)
				if !errors.Is(err, pubsource.ErrPkgNotFound) {
					t.Fatalf("expected ErrPkgNotFound for renamed import, got: %v", err)
				}
				if !strings.Contains(err.Error(), "the package was renamed") {
					t.Fatalf("expected renamed-package error for import \"map\", got: %v", err)
				}
				if len(diags) != 0 {
					t.Fatalf("unexpected diagnostics: %+v", diags)
				}
			})
		}
	})
}

func TestProgramWithDiagnostics_TagsImportedPackages(t *testing.T) {
	srcMgr := &source.MockManager{
		PkgSources: map[string][]string{
			"dep1": {"// Scene Size: 20\nreturn 1.0;"},
		},
	}
	parseWithDiag := func(sources []string) (*parser.Result, error) {
		res, err := parseMockPackage(sources)
		if err != nil {
			return nil, err
		}
		if strings.Contains(sources[0], "// Scene Size:") {
			res.Diagnostics = []program.Diagnostic{{
				Severity: program.SeverityWarning,
				LineNum:  1,
				Column:   1,
				Message:  "legacy warning",
			}}
		}
		return res, nil
	}

	_, diags, err := Program([]string{"// Scene Size: 10\nimport \"dep1\"; return 42.0;"}, srcMgr, parseWithDiag)
	if err != nil {
		t.Fatalf("Program failed: %v", err)
	}
	if len(diags) != 2 {
		t.Fatalf("expected 2 diagnostics (primary + dep1), got %d: %+v", len(diags), diags)
	}
	if diags[0].PackagePath != "" {
		t.Errorf("expected empty PackagePath for primary diagnostic, got %q", diags[0].PackagePath)
	}
	if diags[1].PackagePath != "dep1" {
		t.Errorf("expected PackagePath 'dep1' for dependency diagnostic, got %q", diags[1].PackagePath)
	}
}

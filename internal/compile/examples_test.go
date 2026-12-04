package compile_test

import (
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/compile"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/meshimport"
)

// TestExamplesCompile compiles every document under examples/, in its folders,
// as gsl serve compiles one the viewer opens: the examples are a source path
// and their STL files are found beside them and in examples/assets. An example
// that a language or library change left behind fails here.
func TestExamplesCompile(t *testing.T) {
	root := filepath.Join("..", "..", "examples")
	viewer := filepath.Join(root, "viewer")

	var files []string
	err := filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			if path == viewer {
				return filepath.SkipDir
			}
			return nil
		}
		if strings.HasSuffix(d.Name(), ".gsl") {
			files = append(files, path)
		}
		return nil
	})
	if err != nil {
		t.Fatalf("walking %s: %v", root, err)
	}
	if len(files) == 0 {
		t.Fatalf("no examples found under %s", root)
	}

	meshes := meshimport.Dirs(root, filepath.Join(root, "assets"))
	for _, file := range files {
		name, err := filepath.Rel(root, file)
		if err != nil {
			t.Fatal(err)
		}
		t.Run(filepath.ToSlash(name), func(t *testing.T) {
			src, err := os.ReadFile(file)
			if err != nil {
				t.Fatal(err)
			}
			resp := compile.Process(compile.Request{
				ID:     name,
				Source: string(src),
				Meshes: meshes,
			}, []string{root}, nil)
			for _, e := range resp.Errors {
				t.Errorf("%d:%d: %s", e.LineNum, e.Column, e.Message)
			}
		})
	}
}

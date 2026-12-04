package server

import (
	"bytes"
	"encoding/json"
	"io/fs"
	"log"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"sort"
	"strings"

	"github.com/Gradient-Control-Laboratories/omega-core/backend/mesh"
	"github.com/Gradient-Control-Laboratories/omega-core/cmd/serve/internal/compiler"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/compile"
)

// skippedExampleDirs are the folders of the examples directory that hold no
// documents: the viewer's own files and the meshes documents import.
var skippedExampleDirs = map[string]bool{"viewer": true, "assets": true}

// maxExampleFolderDepth is how many folders deep a document may be:
// material/debug/granite.gsl is two.
const maxExampleFolderDepth = 2

// handleExamples lists the documents in the examples directory and its
// folders, each named by its slash path from the directory: "gears.gsl",
// "material/brick.gsl".
func (s *Server) handleExamples(w http.ResponseWriter, r *http.Request) {
	items := make([]ExampleItem, 0)
	err := filepath.WalkDir(s.cfg.ExamplesDir, func(file string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel, err := filepath.Rel(s.cfg.ExamplesDir, file)
		if err != nil {
			return err
		}
		if rel == "." {
			return nil
		}
		name := filepath.ToSlash(rel)
		if d.IsDir() {
			// `gsl viewer part.gsl` serves the file's own folder, which may be a home
			// directory: the walk goes no deeper than a document can be.
			if strings.HasPrefix(d.Name(), ".") || skippedExampleDirs[name] ||
				strings.Count(name, "/")+1 > maxExampleFolderDepth {
				return filepath.SkipDir
			}
			return nil
		}
		if !isValidGSLFilename(name) {
			return nil
		}
		items = append(items, ExampleItem{
			Name:  name,
			Label: strings.TrimSuffix(name, ".gsl"),
		})
		return nil
	})
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, "failed to read examples directory: "+err.Error())
		return
	}

	sort.Slice(items, func(i, j int) bool {
		return items[i].Name < items[j].Name
	})

	writeJSON(w, http.StatusOK, map[string]any{
		"examples": items,
	})
}

func (s *Server) handleExample(w http.ResponseWriter, r *http.Request) {
	name := r.URL.Query().Get("name")
	if !isValidGSLFilename(name) {
		writeJSONError(w, http.StatusBadRequest, "invalid example filename")
		return
	}

	fullPath := filepath.Join(s.cfg.ExamplesDir, filepath.FromSlash(name))
	data, err := os.ReadFile(fullPath)
	if err != nil {
		if os.IsNotExist(err) {
			writeJSONError(w, http.StatusNotFound, "example not found")
			return
		}
		writeJSONError(w, http.StatusInternalServerError, "failed to read example: "+err.Error())
		return
	}

	writeJSON(w, http.StatusOK, map[string]string{
		"name":   name,
		"source": string(data),
	})
}

func (s *Server) handleSave(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Name   string `json:"name"`
		Source string `json:"source"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeJSONError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}

	if !isValidGSLFilename(req.Name) {
		writeJSONError(w, http.StatusBadRequest, "invalid .gsl filename")
		return
	}

	dstPath := filepath.Join(s.cfg.ExamplesDir, filepath.FromSlash(req.Name))
	// A document is saved into a folder that exists; Save As does not make one.
	if info, err := os.Stat(filepath.Dir(dstPath)); err != nil || !info.IsDir() {
		writeJSONError(w, http.StatusBadRequest, "no such folder: "+path.Dir(req.Name))
		return
	}
	tmpFile, err := os.CreateTemp(filepath.Dir(dstPath), ".serve-save-*.tmp")
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, "failed to create temp file: "+err.Error())
		return
	}
	tmpPath := tmpFile.Name()

	if _, err := tmpFile.WriteString(req.Source); err != nil {
		_ = tmpFile.Close()
		_ = os.Remove(tmpPath)
		writeJSONError(w, http.StatusInternalServerError, "failed to write file: "+err.Error())
		return
	}
	if err := tmpFile.Close(); err != nil {
		_ = os.Remove(tmpPath)
		writeJSONError(w, http.StatusInternalServerError, "failed to close file: "+err.Error())
		return
	}
	if err := os.Rename(tmpPath, dstPath); err != nil {
		_ = os.Remove(tmpPath)
		writeJSONError(w, http.StatusInternalServerError, "failed to save file: "+err.Error())
		return
	}

	writeJSON(w, http.StatusOK, map[string]any{
		"ok":   true,
		"name": req.Name,
	})
}

func (s *Server) handleCompile(w http.ResponseWriter, r *http.Request) {
	var req compile.Request
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeJSONError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}

	req.Meshes = s.meshFinder()
	resp := compile.Process(req, s.cfg.SourcePaths, func(stage, label string, completed, total uint32) {
		s.emitProgress(req.ClientID, req.ID, stage, label, completed, total)
	})
	if usesMeshes(req.Source) {
		if len(resp.Errors) > 0 {
			log.Printf("compile: %s", resp.Errors[0].Message)
		} else {
			log.Printf("compile: %d mesh grids, %d placed meshes", len(resp.MeshSdfBindings), meshDeclCount(resp.MeshDecls))
		}
	}

	writeJSON(w, http.StatusOK, resp)
}

func (s *Server) handleMesh(w http.ResponseWriter, r *http.Request) {
	var payload struct {
		ID          string    `json:"id"`
		ClientID    string    `json:"clientId"`
		Source      string    `json:"source"`
		Subdivision int       `json:"subdivision"`
		Bbox        []float32 `json:"bbox"`
		Algo        string    `json:"algo"`
		Time        float64   `json:"time"`
		// Coatings and Relief mesh each surface moved by its materials'
		// coatings and relief (mesh.WithDisplacement).
		Coatings bool `json:"coatings"`
		Relief   bool `json:"relief"`
		// Format is "stl" (the default: one body's STL, or a zip of <name>.stl for
		// several), "3mf" (one file, each body an object in its own color) or
		// "glb" (one binary glTF, each body a node with its own color).
		Format string `json:"format"`
		// Bodies, when set, is the 1-based returns to export (the Bodies
		// panel's visible ones); without it every return is exported.
		Bodies []int `json:"bodies"`
		// Colors gives a 3MF or GLB body's color by its 1-based return index
		// ("#rrggbb", as the Bodies panel shows it); others take the palette.
		Colors map[int]string `json:"colors"`
	}
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		writeJSONError(w, http.StatusBadRequest, "invalid JSON payload")
		return
	}
	format := strings.ToLower(strings.TrimSpace(payload.Format))
	if format != "" && format != "stl" && format != "3mf" && format != "glb" {
		writeJSONError(w, http.StatusBadRequest, "unsupported format "+payload.Format+"; must be stl, 3mf or glb")
		return
	}

	meshReq := compiler.MeshRequest{
		ID:          payload.ID,
		ClientID:    payload.ClientID,
		Source:      payload.Source,
		Subdivision: payload.Subdivision,
		Algo:        payload.Algo,
		Time:        payload.Time,
		Coatings:    payload.Coatings,
		Relief:      payload.Relief,
		Meshes:      s.meshFinder(),
		Bodies:      payload.Bodies,
	}
	if len(payload.Bbox) == 6 {
		meshReq.HasBbox = true
		copy(meshReq.Bbox[:], payload.Bbox)
	}

	bodies, err := compiler.MeshBodies(meshReq, s.cfg.SourcePaths, func(stage, label string, completed, total uint32) {
		s.emitProgress(payload.ClientID, payload.ID, stage, label, completed, total)
	})
	if err != nil {
		writeJSONError(w, http.StatusBadRequest, err.Error())
		return
	}

	// Each top-level return is its own body.
	var data []byte
	contentType, filename := "model/stl", "model.stl"
	switch format {
	case "3mf":
		var buf bytes.Buffer
		if err := mesh.Write3MF(&buf, bodies, payload.Colors); err != nil {
			writeJSONError(w, http.StatusInternalServerError, "writing 3MF: "+err.Error())
			return
		}
		data, contentType, filename = buf.Bytes(), "model/3mf", "model.3mf"
	case "glb":
		var buf bytes.Buffer
		if err := mesh.WriteGLB(&buf, bodies, payload.Colors); err != nil {
			writeJSONError(w, http.StatusInternalServerError, "writing GLB: "+err.Error())
			return
		}
		data, contentType, filename = buf.Bytes(), "model/gltf-binary", "model.glb"
	default:
		packed, zipped, err := mesh.PackSTL(bodies)
		if err != nil {
			writeJSONError(w, http.StatusInternalServerError, "zipping bodies: "+err.Error())
			return
		}
		data = packed
		if zipped {
			contentType, filename = "application/zip", "model.zip"
		}
	}

	w.Header().Set("Content-Type", contentType)
	w.Header().Set("Content-Disposition", `attachment; filename="`+filename+`"`)
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(data)
}

// isValidGSLFilename reports whether name is a document of the examples
// directory: a .gsl file there or in one of its folders, named by its slash
// path ("material/brick.gsl"), at most maxExampleFolderDepth folders deep. No
// segment may be empty, "..", or hidden, the path may not start with "/" or
// hold a backslash, and the viewer's and the assets' folders hold no documents.
func isValidGSLFilename(name string) bool {
	if len(name) <= 4 || !strings.HasSuffix(name, ".gsl") || strings.Contains(name, "\\") {
		return false
	}
	if !fs.ValidPath(name) {
		return false
	}
	segments := strings.Split(name, "/")
	if len(segments) > maxExampleFolderDepth+1 {
		return false
	}
	for _, segment := range segments {
		if strings.HasPrefix(segment, ".") {
			return false
		}
	}
	return len(segments) == 1 || !skippedExampleDirs[segments[0]]
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeJSONError(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]string{"error": msg})
}

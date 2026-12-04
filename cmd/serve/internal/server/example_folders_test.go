package server_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"testing"
)

// writeExample writes source to rel under dir, making its folders.
func writeExample(t *testing.T, dir, rel, source string) {
	t.Helper()
	file := filepath.Join(dir, filepath.FromSlash(rel))
	if err := os.MkdirAll(filepath.Dir(file), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(file, []byte(source), 0o644); err != nil {
		t.Fatal(err)
	}
}

// The examples directory's folders are listed by slash path, two deep at most;
// the viewer's and the assets' folders, hidden folders and deeper ones are not.
func TestExampleFolders_Listed(t *testing.T) {
	srv, examplesDir, _ := setupTestServer(t)
	writeExample(t, examplesDir, "material/brick.gsl", "return sphere(3);\n")
	writeExample(t, examplesDir, "material/debug/granite.gsl", "return sphere(2);\n")
	writeExample(t, examplesDir, "material/debug/deeper/too_deep.gsl", "return sphere(1);\n")
	writeExample(t, examplesDir, "viewer/not_a_document.gsl", "return sphere(1);\n")
	writeExample(t, examplesDir, "assets/not_a_document.gsl", "return sphere(1);\n")
	writeExample(t, examplesDir, ".hidden/secret.gsl", "return sphere(1);\n")
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	res, err := http.Get(ts.URL + "/api/examples")
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	var payload struct {
		Examples []struct{ Name, Label string } `json:"examples"`
	}
	if err := json.NewDecoder(res.Body).Decode(&payload); err != nil {
		t.Fatal(err)
	}
	var names []string
	for _, e := range payload.Examples {
		names = append(names, e.Name)
		if e.Name == "material/brick.gsl" && e.Label != "material/brick" {
			t.Errorf("label %q for %q", e.Label, e.Name)
		}
	}
	want := []string{"box.gsl", "gear.gsl", "material/brick.gsl", "material/debug/granite.gsl"}
	if !slices.Equal(names, want) {
		t.Errorf("listed %v, want %v", names, want)
	}
}

// A document in a folder is read and saved by its slash path; Save As writes
// only into a folder that exists, and paths out of the directory stay refused.
func TestExampleFolders_ReadAndSave(t *testing.T) {
	srv, examplesDir, _ := setupTestServer(t)
	writeExample(t, examplesDir, "material/brick.gsl", "return sphere(3);\n")
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	res, err := http.Get(ts.URL + "/api/example?name=" + url.QueryEscape("material/brick.gsl"))
	if err != nil {
		t.Fatal(err)
	}
	var ex struct{ Name, Source string }
	if err := json.NewDecoder(res.Body).Decode(&ex); err != nil {
		t.Fatal(err)
	}
	res.Body.Close()
	if res.StatusCode != http.StatusOK || ex.Source != "return sphere(3);\n" {
		t.Errorf("GET material/brick.gsl: %d %+v", res.StatusCode, ex)
	}

	save := func(name string) int {
		body, _ := json.Marshal(map[string]string{"name": name, "source": "return sphere(4);\n"})
		res, err := http.Post(ts.URL+"/api/save", "application/json", bytes.NewReader(body))
		if err != nil {
			t.Fatal(err)
		}
		res.Body.Close()
		return res.StatusCode
	}
	if code := save("material/brick_copy.gsl"); code != http.StatusOK {
		t.Errorf("save into material/: %d", code)
	}
	if got, err := os.ReadFile(filepath.Join(examplesDir, "material", "brick_copy.gsl")); err != nil || string(got) != "return sphere(4);\n" {
		t.Errorf("saved file: %q, %v", got, err)
	}
	if code := save("nofolder/part.gsl"); code != http.StatusBadRequest {
		t.Errorf("save into a missing folder: %d, want 400", code)
	}
	if _, err := os.Stat(filepath.Join(examplesDir, "nofolder")); !os.IsNotExist(err) {
		t.Errorf("Save As made a folder: %v", err)
	}
	for _, bad := range []string{"material/../../out.gsl", "/material/brick.gsl", "material//brick.gsl",
		"material/.brick.gsl", "viewer/x.gsl", "a/b/c/d.gsl", `material\brick.gsl`} {
		if code := save(bad); code != http.StatusBadRequest {
			t.Errorf("save %q: %d, want 400", bad, code)
		}
	}
}

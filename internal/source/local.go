package source

import (
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"syscall"

	"gopkg.in/yaml.v3"
)

func isValidLocalSubpath(sub string) bool {
	if sub == "" || sub == "." || strings.Contains(sub, `\`) || strings.Contains(sub, "//") {
		return false
	}
	if strings.HasPrefix(sub, "./") || strings.HasSuffix(sub, "/.") || strings.Contains(sub, "/./") {
		return false
	}
	return filepath.IsLocal(filepath.FromSlash(sub))
}

func errInvalidSubpath(sub string) error {
	return fmt.Errorf("invalid local path %q", sub)
}

func isNotFoundStatErr(err error) bool {
	return errors.Is(err, fs.ErrNotExist) || errors.Is(err, syscall.ENOTDIR)
}

func ensureWithinRoot(rootPath, targetPath string) error {
	absRoot, err := filepath.Abs(rootPath)
	if err != nil {
		return err
	}
	realRoot, err := filepath.EvalSymlinks(absRoot)
	if err != nil {
		return err
	}
	absTarget, err := filepath.Abs(targetPath)
	if err != nil {
		return err
	}
	realTarget, err := filepath.EvalSymlinks(absTarget)
	if err != nil {
		return err
	}
	rel, err := filepath.Rel(realRoot, realTarget)
	if err != nil || rel == "." || !filepath.IsLocal(rel) {
		return fmt.Errorf("path %q escapes root directory %q", targetPath, rootPath)
	}
	return nil
}

func loadLocalPackage(rootPath, pkgPath string) ([]string, []string, error) {
	localPath := filepath.Join(rootPath, pkgPath)
	stat, err := os.Stat(localPath)
	if err != nil {
		if isNotFoundStatErr(err) {
			return nil, nil, nil
		}
		return nil, nil, err
	}
	if !stat.IsDir() {
		return nil, nil, nil
	}
	if err := ensureWithinRoot(rootPath, localPath); err != nil {
		return nil, nil, err
	}
	return loadLocalSources(localPath)
}

func resolveLocalAssetPath(rootPaths []string, pkg, filename string) (string, error) {
	if pkg != "" && !isValidLocalSubpath(pkg) {
		return "", errInvalidSubpath(pkg)
	}
	if !isValidLocalSubpath(filename) {
		return "", errInvalidSubpath(filename)
	}

	for _, rootPath := range rootPaths {
		pkgDir := rootPath
		if pkg != "" {
			pkgDir = filepath.Join(rootPath, pkg)
		}
		dirStat, err := os.Stat(pkgDir)
		if err != nil {
			if isNotFoundStatErr(err) {
				continue
			}
			return "", err
		}
		if !dirStat.IsDir() {
			continue
		}

		for i := 0; i < 2; i++ {
			var cand string
			if i == 0 {
				cand = filepath.Join(pkgDir, filename)
			} else {
				cand = filepath.Join(pkgDir, "assets", filename)
			}
			stat, err := os.Stat(cand)
			if err != nil {
				if isNotFoundStatErr(err) {
					continue
				}
				return "", err
			}
			if stat.IsDir() {
				continue
			}
			if err := ensureWithinRoot(rootPath, cand); err != nil {
				return "", err
			}
			return cand, nil
		}
	}
	return "", nil
}

func loadLocalSources(localPath string) ([]string, []string, error) {
	// If there is a package.yaml file,
	// then use it to determine the source files and asset file names
	pkgYamlFile := filepath.Join(localPath, "package.yaml")
	stat, err := os.Stat(pkgYamlFile)
	if err != nil && !isNotFoundStatErr(err) {
		return nil, nil, err
	}
	if err == nil && !stat.IsDir() {
		return loadLocalPackageYaml(localPath, pkgYamlFile)
	}

	// If there is a <pkgname>.gsl file in the local path, treat it as the primary source
	// and treat all other non *.gsl files as assets.
	pkgName := filepath.Base(localPath)
	pkgFile := filepath.Join(localPath, pkgName+".gsl")
	stat, err = os.Stat(pkgFile)
	if err != nil && !isNotFoundStatErr(err) {
		return nil, nil, err
	}
	if err == nil && !stat.IsDir() {
		return loadLocalSingleSource(localPath, pkgFile)
	}

	// If neither of the above, then package not found here
	return nil, nil, nil
}

// Read the package.yaml file and return the source files and asset file names
//
// The package yaml file must contain:
//
//	sources: ["file1", "file2", ...]
//
// The package yaml file may contain:
//
//	assets: ["file1", "file2", ...]
//
// If assets is present, then all files listed are assets.
// If assets is not present, then all non `*.gsl` files are assets.
func loadLocalPackageYaml(localPath string, pkgYamlFile string) ([]string, []string, error) {
	if err := ensureWithinRoot(localPath, pkgYamlFile); err != nil {
		return nil, nil, err
	}
	yamlBytes, err := os.ReadFile(pkgYamlFile)
	if err != nil {
		return nil, nil, err
	}
	type packageYaml struct {
		Sources []string  `yaml:"sources"`
		Assets  *[]string `yaml:"assets"`
	}
	var config packageYaml
	if err := yaml.Unmarshal(yamlBytes, &config); err != nil {
		return nil, nil, err
	}

	contents := make([]string, 0, len(config.Sources))
	for _, filename := range config.Sources {
		if !isValidLocalSubpath(filename) {
			return nil, nil, errInvalidSubpath(filename)
		}
		filePath := filepath.Join(localPath, filename)
		if _, err := os.Stat(filePath); err != nil {
			return nil, nil, err
		}
		if err := ensureWithinRoot(localPath, filePath); err != nil {
			return nil, nil, err
		}
		content, err := os.ReadFile(filePath)
		if err != nil {
			return nil, nil, err
		}
		contents = append(contents, string(content))
	}

	var assetNames []string
	if config.Assets != nil {
		for _, assetName := range *config.Assets {
			if !isValidLocalSubpath(assetName) {
				return nil, nil, errInvalidSubpath(assetName)
			}
		}
		assetNames = *config.Assets
	} else {
		assetNames, err = collectLocalAssetNames(localPath)
		if err != nil {
			return nil, nil, err
		}
	}

	return contents, assetNames, nil
}

// Treat the GSL file as the primary source and all other non `*.gsl` files as assets.
func loadLocalSingleSource(localPath string, pkgFile string) ([]string, []string, error) {
	if err := ensureWithinRoot(localPath, pkgFile); err != nil {
		return nil, nil, err
	}
	content, err := os.ReadFile(pkgFile)
	if err != nil {
		return nil, nil, err
	}
	assetNames, err := collectLocalAssetNames(localPath)
	if err != nil {
		return nil, nil, err
	}
	return []string{string(content)}, assetNames, nil
}

func collectLocalAssetNames(localPath string) ([]string, error) {
	entries, err := os.ReadDir(localPath)
	if err != nil {
		return nil, err
	}
	var assetNames []string
	for _, entry := range entries {
		if !entry.IsDir() && filepath.Ext(entry.Name()) != ".gsl" && entry.Name() != "package.yaml" {
			assetNames = append(assetNames, entry.Name())
		}
	}
	sort.Strings(assetNames)
	return assetNames, nil
}

package main

import (
	"bufio"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
)

type Match struct {
	FilePath  string
	LineNum   int
	LineText  string
	FixedLine string
}

var (
	// Matches markdown links [text](URL).
	mdLinkRegex = regexp.MustCompile(`\[([^\]]*)\]\(([^)]+)\)`)
	// Matches raw file:/// URLs not inside markdown link parentheses.
	rawFileRegex = regexp.MustCompile(`file:///[^\s'"` + "`" + `<>\)]+`)
	// Matches raw machine-specific paths like /Users/... or /home/....
	rawPathRegex = regexp.MustCompile(`/(?:Users|home)/[A-Za-z0-9_.~!$&'()*+,;=:@/%#-]+`)
)

func isRuleOrExample(line string) bool {
	lower := strings.ToLower(line)
	return strings.Contains(lower, "never use machine-specific absolute paths") ||
		strings.Contains(lower, "never use absolute paths") ||
		strings.Contains(lower, "do not use local `file:///`") ||
		strings.Contains(lower, "file:/// scheme")
}

func findRepoRoot() (string, error) {
	cwd, err := os.Getwd()
	if err != nil {
		return "", err
	}
	dir := cwd
	for {
		if _, err := os.Stat(filepath.Join(dir, "go.mod")); err == nil {
			return dir, nil
		}
		if _, err := os.Stat(filepath.Join(dir, ".git")); err == nil {
			return dir, nil
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			break
		}
		dir = parent
	}
	return cwd, nil
}

func convertToRelPath(docPath, rawTarget, repoRoot string) string {
	if strings.Contains(rawTarget, "...") {
		return rawTarget
	}

	target := strings.TrimPrefix(rawTarget, "file://")

	// Must be an absolute path.
	if !strings.HasPrefix(target, "/") {
		return rawTarget
	}

	cleanTarget, anchor, hasAnchor := strings.Cut(target, "#")
	cleanTarget = filepath.Clean(cleanTarget)
	if cleanTarget == "/" || cleanTarget == "." {
		return rawTarget
	}

	anchorSuffix := ""
	if hasAnchor {
		anchorSuffix = "#" + anchor
	}

	docDir := filepath.Dir(docPath)

	var resolvedTarget string
	if strings.HasPrefix(cleanTarget, repoRoot) {
		resolvedTarget = cleanTarget
	} else if idx := strings.Index(cleanTarget, "/omega-core/"); idx != -1 {
		relFromRepo := cleanTarget[idx+len("/omega-core/"):]
		resolvedTarget = filepath.Join(repoRoot, relFromRepo)
	} else {
		return rawTarget
	}

	rel, err := filepath.Rel(docDir, resolvedTarget)
	if err != nil {
		return rawTarget
	}

	return filepath.ToSlash(rel) + anchorSuffix
}

func inspectLine(docPath, line, repoRoot string) (bool, string) {
	if isRuleOrExample(line) {
		return false, line
	}

	changed := false

	// 1. Markdown links: [text](URL)
	newLine := mdLinkRegex.ReplaceAllStringFunc(line, func(match string) string {
		sub := mdLinkRegex.FindStringSubmatch(match)
		if len(sub) < 3 {
			return match
		}
		text := sub[1]
		link := sub[2]

		if strings.Contains(link, "...") {
			return match
		}

		if strings.HasPrefix(link, "file:///") ||
			strings.HasPrefix(link, "/Users/") ||
			strings.HasPrefix(link, "/home/") {
			fixed := convertToRelPath(docPath, link, repoRoot)
			if fixed != link {
				changed = true
				return fmt.Sprintf("[%s](%s)", text, fixed)
			}
		}
		return match
	})

	// 2. Raw file:/// URLs (not inside markdown link parentheses)
	if strings.Contains(newLine, "file:///") {
		newLine = rawFileRegex.ReplaceAllStringFunc(newLine, func(raw string) string {
			cleanRaw := strings.TrimRight(raw, ".,;:?!)`]")
			trailing := raw[len(cleanRaw):]
			if strings.Contains(cleanRaw, "...") || cleanRaw == "file:///" {
				return raw
			}
			fixed := convertToRelPath(docPath, cleanRaw, repoRoot)
			if fixed != cleanRaw {
				changed = true
				return fixed + trailing
			}
			return raw
		})
	}

	// 3. Raw /Users/... or /home/... paths pointing into repo
	if strings.Contains(newLine, "/Users/") || strings.Contains(newLine, "/home/") {
		newLine = rawPathRegex.ReplaceAllStringFunc(newLine, func(raw string) string {
			cleanRaw := strings.TrimRight(raw, ".,;:?!)`]")
			trailing := raw[len(cleanRaw):]
			if strings.Contains(cleanRaw, "...") {
				return raw
			}
			fixed := convertToRelPath(docPath, cleanRaw, repoRoot)
			if fixed != cleanRaw {
				changed = true
				return fixed + trailing
			}
			return raw
		})
	}

	return changed, newLine
}

func scanMarkdownFiles(repoRoot string) ([]string, error) {
	var files []string
	err := filepath.Walk(repoRoot, func(path string, info os.FileInfo, err error) error {
		if err != nil {
			return nil
		}
		if info.IsDir() {
			name := info.Name()
			if name == ".git" || name == ".terraform" || name == "node_modules" || name == "target" || name == "third_party" || name == "vendor" {
				return filepath.SkipDir
			}
			return nil
		}
		if strings.HasSuffix(info.Name(), ".md") {
			files = append(files, path)
		}
		return nil
	})
	return files, err
}

func main() {
	fixFlag := flag.Bool("fix", false, "Automatically fix absolute paths without prompting")
	promptFlag := flag.Bool("prompt", false, "Prompt to fix absolute paths if detected in an interactive terminal")
	repoFlag := flag.String("repo", "", "Path to repository root")
	flag.Parse()

	repoRoot := *repoFlag
	if repoRoot == "" {
		var err error
		repoRoot, err = findRepoRoot()
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error determining repo root: %v\n", err)
			os.Exit(1)
		}
	}

	files, err := scanMarkdownFiles(repoRoot)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error scanning files: %v\n", err)
		os.Exit(1)
	}

	var allMatches []Match
	fileContents := make(map[string]string)
	fileModes := make(map[string]os.FileMode)

	for _, file := range files {
		info, err := os.Stat(file)
		if err != nil {
			continue
		}
		data, err := os.ReadFile(file)
		if err != nil {
			continue
		}

		lines := strings.Split(string(data), "\n")
		hasFileMatches := false
		var newLines []string

		for i, origLine := range lines {
			lineNum := i + 1
			hasMatch, fixedLine := inspectLine(file, origLine, repoRoot)
			if hasMatch {
				relPath, _ := filepath.Rel(repoRoot, file)
				allMatches = append(allMatches, Match{
					FilePath:  relPath,
					LineNum:   lineNum,
					LineText:  origLine,
					FixedLine: fixedLine,
				})
				newLines = append(newLines, fixedLine)
				hasFileMatches = true
			} else {
				newLines = append(newLines, origLine)
			}
		}

		if hasFileMatches {
			fileContents[file] = strings.Join(newLines, "\n")
			fileModes[file] = info.Mode()
		}
	}

	if len(allMatches) == 0 {
		fmt.Println("All markdown documentation files use relative paths. No issues detected.")
		os.Exit(0)
	}

	fmt.Printf("\n[!] Absolute path(s) detected in %d markdown location(s):\n\n", len(allMatches))
	for _, m := range allMatches {
		fmt.Printf("  %s:%d:\n    - Current:  %s\n    + Relative: %s\n\n",
			m.FilePath, m.LineNum, strings.TrimSpace(m.LineText), strings.TrimSpace(m.FixedLine))
	}

	fmt.Println("-----------------------------------------------------------------")
	fmt.Println("Instructions to fix manually:")
	fmt.Println("  Replace machine-specific absolute paths (/Users/... or file:///) with relative paths.")
	fmt.Println("")
	fmt.Println("Instructions to fix automatically:")
	fmt.Println("  go run ./tool/mdpath --fix")
	fmt.Println("-----------------------------------------------------------------")

	doFix := *fixFlag

	if !doFix && *promptFlag {
		stat, err := os.Stdin.Stat()
		isInteractive := err == nil && (stat.Mode()&os.ModeCharDevice) != 0
		if isInteractive {
			fmt.Print("\nWould you like to automatically convert these paths to relative paths now? [y/N]: ")
			reader := bufio.NewReader(os.Stdin)
			answer, _ := reader.ReadString('\n')
			answer = strings.TrimSpace(strings.ToLower(answer))
			if answer == "y" || answer == "yes" {
				doFix = true
			}
		}
	}

	if doFix {
		var sortedFiles []string
		for filePath := range fileContents {
			sortedFiles = append(sortedFiles, filePath)
		}
		sort.Strings(sortedFiles)

		writeErrors := 0
		count := 0
		for _, filePath := range sortedFiles {
			content := fileContents[filePath]
			mode := fileModes[filePath]
			if err := os.WriteFile(filePath, []byte(content), mode); err != nil {
				fmt.Fprintf(os.Stderr, "Error writing %s: %v\n", filePath, err)
				writeErrors++
			} else {
				relPath, _ := filepath.Rel(repoRoot, filePath)
				fmt.Printf("[✓] Fixed: %s\n", relPath)
				count++
			}
		}
		if writeErrors > 0 {
			fmt.Fprintf(os.Stderr, "\nEncountered %d error(s) while writing files.\n", writeErrors)
			os.Exit(1)
		}
		fmt.Printf("\nSuccessfully converted absolute paths in %d file(s).\n", count)
		os.Exit(0)
	}

	os.Exit(1)
}

package main

import (
	"testing"
)

func TestConvertToRelPath(t *testing.T) {
	repoRoot := "/Users/example/src/omega-core"
	docPath := "/Users/example/src/omega-core/doc/gcp_ci.md"

	tests := []struct {
		name     string
		target   string
		expected string
	}{
		{
			name:     "same repository file with file protocol",
			target:   "file:///Users/example/src/omega-core/tool/check.sh",
			expected: "../tool/check.sh",
		},
		{
			name:     "same repository file with anchor",
			target:   "file:///Users/example/src/omega-core/doc/gcp_ci.md#L10-L20",
			expected: "gcp_ci.md#L10-L20",
		},
		{
			name:     "other user machine pointing into omega-core",
			target:   "file:///Users/alice/github/omega-core/tool/check.sh",
			expected: "../tool/check.sh",
		},
		{
			name:     "ellipsis placeholder unchanged",
			target:   "file:///...",
			expected: "file:///...",
		},
		{
			name:     "root or empty unchanged",
			target:   "file:///",
			expected: "file:///",
		},
		{
			name:     "out of repo path unchanged",
			target:   "/var/log/syslog",
			expected: "/var/log/syslog",
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := convertToRelPath(docPath, tt.target, repoRoot)
			if got != tt.expected {
				t.Errorf("convertToRelPath() = %q, want %q", got, tt.expected)
			}
		})
	}
}

func TestInspectLine(t *testing.T) {
	repoRoot := "/Users/example/src/omega-core"
	docPath := "/Users/example/src/omega-core/doc/gcp_ci.md"

	tests := []struct {
		name        string
		input       string
		wantChanged bool
		wantOutput  string
	}{
		{
			name:        "markdown link with file URL",
			input:       "See [check script](file:///Users/example/src/omega-core/tool/check.sh) for details.",
			wantChanged: true,
			wantOutput:  "See [check script](../tool/check.sh) for details.",
		},
		{
			name:        "markdown link with anchor",
			input:       "See [runbook](file:///Users/example/src/omega-core/doc/gcp_ci.md#L15) here.",
			wantChanged: true,
			wantOutput:  "See [runbook](gcp_ci.md#L15) here.",
		},
		{
			name:        "backtick raw file URL",
			input:       "Run `file:///Users/example/src/omega-core/tool/check.sh` now.",
			wantChanged: true,
			wantOutput:  "Run `../tool/check.sh` now.",
		},
		{
			name:        "raw machine path in backticks",
			input:       "Located at `/Users/example/src/omega-core/tool/check.sh`.",
			wantChanged: true,
			wantOutput:  "Located at `../tool/check.sh`.",
		},
		{
			name:        "rule definition line with placeholder ignored",
			input:       "1. Never use machine-specific absolute paths (such as `/Users/...` or `/home/...`) or `file:///` URLs.",
			wantChanged: false,
			wantOutput:  "1. Never use machine-specific absolute paths (such as `/Users/...` or `/home/...`) or `file:///` URLs.",
		},
		{
			name:        "normal relative link untouched",
			input:       "See [guide](gcp_ci.md) for details.",
			wantChanged: false,
			wantOutput:  "See [guide](gcp_ci.md) for details.",
		},
		{
			name:        "http link untouched",
			input:       "Visit [website](https://example.com) today.",
			wantChanged: false,
			wantOutput:  "Visit [website](https://example.com) today.",
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			changed, got := inspectLine(docPath, tt.input, repoRoot)
			if changed != tt.wantChanged {
				t.Errorf("inspectLine() changed = %v, want %v", changed, tt.wantChanged)
			}
			if got != tt.wantOutput {
				t.Errorf("inspectLine() got = %q, want %q", got, tt.wantOutput)
			}
		})
	}
}

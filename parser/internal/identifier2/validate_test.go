package identifier2

import (
	"strings"
	"testing"
)

func TestValidate(t *testing.T) {
	tests := []struct {
		name    string
		ident   string
		wantErr bool
	}{
		{
			name:    "valid identifier",
			ident:   "my_var",
			wantErr: false,
		},
		{
			name:    "reserved word 'if'",
			ident:   "if",
			wantErr: true,
		},
		{
			name:    "reserved word 'const'",
			ident:   "const",
			wantErr: true,
		},
		{
			name:    "reserved keyword 'auto'",
			ident:   "auto",
			wantErr: true,
		},
		{
			name:    "reserved word 'mod'",
			ident:   "mod",
			wantErr: true,
		},
		{
			name:    "builtin 'clamp'",
			ident:   "clamp",
			wantErr: true,
		},
		{
			name:    "empty",
			ident:   "",
			wantErr: true,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := Validate(tt.ident)
			if (err != nil) != tt.wantErr {
				t.Errorf("Validate(%q) error = %v, wantErr %v", tt.ident, err, tt.wantErr)
			}
		})
	}
}

func TestValidateCall_RemovedFunctionalOperators(t *testing.T) {
	tests := []struct {
		name string
		want string
	}{
		{"add", "a + b (or run 'gsl fix')"},
		{"sub", "a - b (or run 'gsl fix')"},
		{"mul", "a * b (or run 'gsl fix')"},
		{"div", "a / b (or run 'gsl fix')"},
		{"mod", "a % b (or run 'gsl fix')"},
		{"neg", "-x (or run 'gsl fix')"},
		{"and", "a && b (or run 'gsl fix')"},
		{"or", "a || b (or run 'gsl fix')"},
		{"not", "!x (or run 'gsl fix')"},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			err := ValidateCall(tt.name)
			if err == nil {
				t.Fatalf("ValidateCall(%q) = nil, want error", tt.name)
			}
			wantMsg := "'" + tt.name + "' is a reserved word, not a GSL function; use " + tt.want
			if !strings.Contains(err.Error(), wantMsg) {
				t.Errorf("ValidateCall(%q) = %q, want substring %q", tt.name, err.Error(), wantMsg)
			}
		})
	}
}

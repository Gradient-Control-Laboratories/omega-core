package identifier2_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
	"github.com/Gradient-Control-Laboratories/omega-core/parser/internal/identifier2"
)

func TestValidate_Atan2IncludesTwoArgAtanHint(t *testing.T) {
	err := identifier2.Validate("atan2")
	require.Error(t, err)
	assert.Contains(t, err.Error(), "reserved word")
	assert.Contains(t, err.Error(), "atan(y, x)")
}

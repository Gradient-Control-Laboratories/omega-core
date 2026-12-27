package config_test

import (
	"testing"

	"github.com/Gradient-Control-Laboratories/omega-core/cmd/fix/internal/config"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/assert"
	"github.com/Gradient-Control-Laboratories/omega-core/internal/test/require"
)

func TestParseFlags_NoArgs(t *testing.T) {
	cfg, err := config.ParseFlags(nil)
	require.NoError(t, err)
	assert.Equal(t, config.ModeUsage, cfg.Mode)
}

func TestParseFlags_Help(t *testing.T) {
	for _, args := range [][]string{{"help"}, {"-h"}, {"-help"}, {"--help"}} {
		cfg, err := config.ParseFlags(args)
		require.NoError(t, err)
		assert.Equal(t, config.ModeHelp, cfg.Mode)
	}
}

func TestParseFlags_FixerHelp(t *testing.T) {
	for _, topic := range []string{"treatment", "scene", "omegaimport", "texture", "logical", "operators"} {
		cfg, err := config.ParseFlags([]string{"help", topic})
		require.NoError(t, err)
		assert.Equal(t, config.ModeFixerHelp, cfg.Mode)
		assert.Equal(t, topic, cfg.HelpTopic)
	}

	_, err := config.ParseFlags([]string{"help", "unknown_fixer"})
	require.Error(t, err)
}

func TestParseFlags_TargetsAndDiff(t *testing.T) {
	cfg, err := config.ParseFlags([]string{"-range=false", "-stdlib=false", "-domain=false", "-texture=false", "-diff", "a.gsl", "dir"})
	require.NoError(t, err)
	assert.Equal(t, config.ModeRun, cfg.Mode)
	assert.True(t, cfg.Diff)
	assert.Equal(t, []string{"a.gsl", "dir"}, cfg.Paths)
	require.Equal(t, 6, len(cfg.ActiveFixers))
	assert.Equal(t, "treatment", cfg.ActiveFixers[0].Name)
	assert.Equal(t, "omegaimport", cfg.ActiveFixers[1].Name)
	assert.Equal(t, "logical", cfg.ActiveFixers[2].Name)
	assert.Equal(t, "operators", cfg.ActiveFixers[3].Name)
	assert.Equal(t, "uicontrol", cfg.ActiveFixers[4].Name)
	assert.Equal(t, "scene", cfg.ActiveFixers[5].Name)
}

func TestParseFlags_TriStateFixerSelection(t *testing.T) {
	// Explicit -treatment=true enables only treatment
	cfgTreatment, err := config.ParseFlags([]string{"-treatment", "a.gsl"})
	require.NoError(t, err)
	require.Equal(t, 1, len(cfgTreatment.ActiveFixers))
	assert.Equal(t, "treatment", cfgTreatment.ActiveFixers[0].Name)

	// Explicit -scene=true enables only scene
	cfg, err := config.ParseFlags([]string{"-scene", "a.gsl"})
	require.NoError(t, err)
	require.Equal(t, 1, len(cfg.ActiveFixers))
	assert.Equal(t, "scene", cfg.ActiveFixers[0].Name)

	// Explicit -omegaimport=true enables only omegaimport
	cfgOmega, err := config.ParseFlags([]string{"-omegaimport", "a.gsl"})
	require.NoError(t, err)
	require.Equal(t, 1, len(cfgOmega.ActiveFixers))
	assert.Equal(t, "omegaimport", cfgOmega.ActiveFixers[0].Name)

	// Explicit -texture=true enables only texture
	cfgTexture, err := config.ParseFlags([]string{"-texture", "a.gsl"})
	require.NoError(t, err)
	require.Equal(t, 1, len(cfgTexture.ActiveFixers))
	assert.Equal(t, "texture", cfgTexture.ActiveFixers[0].Name)

	// Explicit -logical=true enables only logical
	cfgLogical, err := config.ParseFlags([]string{"-logical", "a.gsl"})
	require.NoError(t, err)
	require.Equal(t, 1, len(cfgLogical.ActiveFixers))
	assert.Equal(t, "logical", cfgLogical.ActiveFixers[0].Name)

	// Explicit -operators=true enables only operators
	cfgOperators, err := config.ParseFlags([]string{"-operators", "a.gsl"})
	require.NoError(t, err)
	require.Equal(t, 1, len(cfgOperators.ActiveFixers))
	assert.Equal(t, "operators", cfgOperators.ActiveFixers[0].Name)

	// Explicit -uicontrol=true enables only uicontrol
	cfgUIControl, err := config.ParseFlags([]string{"-uicontrol", "a.gsl"})
	require.NoError(t, err)
	require.Equal(t, 1, len(cfgUIControl.ActiveFixers))
	assert.Equal(t, "uicontrol", cfgUIControl.ActiveFixers[0].Name)

	// Explicit -scene=false leaves remaining fixers enabled
	cfgSceneOff, err := config.ParseFlags([]string{"-scene=false", "-domain=false", "-texture=false", "a.gsl"})
	require.NoError(t, err)
	require.Equal(t, 7, len(cfgSceneOff.ActiveFixers))
	assert.Equal(t, "treatment", cfgSceneOff.ActiveFixers[0].Name)
	assert.Equal(t, "omegaimport", cfgSceneOff.ActiveFixers[1].Name)
	assert.Equal(t, "logical", cfgSceneOff.ActiveFixers[2].Name)
	assert.Equal(t, "operators", cfgSceneOff.ActiveFixers[3].Name)
	assert.Equal(t, "uicontrol", cfgSceneOff.ActiveFixers[4].Name)
	assert.Equal(t, "range", cfgSceneOff.ActiveFixers[5].Name)
	assert.Equal(t, "stdlib", cfgSceneOff.ActiveFixers[6].Name)

	// Disabling all fixers leaves ActiveFixers empty
	cfgAllOff, err := config.ParseFlags([]string{"-treatment=false", "-scene=false", "-range=false", "-stdlib=false", "-omegaimport=false", "-domain=false", "-texture=false", "-logical=false", "-operators=false", "-uicontrol=false", "a.gsl"})
	require.NoError(t, err)
	assert.Equal(t, 0, len(cfgAllOff.ActiveFixers))
}

func TestParseFlags_FlagsWithoutTargets(t *testing.T) {
	cfg, err := config.ParseFlags([]string{"-diff"})
	require.NoError(t, err)
	assert.Equal(t, config.ModeUsage, cfg.Mode)
}

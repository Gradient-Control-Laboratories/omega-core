package main

import (
	"bytes"
	"fmt"
	"os/exec"
	"strings"
)

// runIn runs one of the skill's scripts from its folder, with env as the whole environment, and returns its
// standard output; a failure carries its standard error.
func runIn(dir string, env []string, args ...string) (string, error) {
	cmd := exec.Command(args[0], args[1:]...)
	cmd.Dir = dir
	cmd.Env = env
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	if err := cmd.Run(); err != nil {
		return stdout.String(), fmt.Errorf("%s: %w\n%s", strings.Join(args, " "), err, stderr.String())
	}
	return stdout.String(), nil
}

package main

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"

	"github.com/sero-lang/sero/testrunner"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestVersionFlags(t *testing.T) {
	for _, flag := range []string{"--version", "-V"} {
		var stdout, stderr bytes.Buffer
		code := runCLI([]string{flag}, &stdout, &stderr)
		assert.Equal(t, 0, code)
		assert.Equal(t, "", stderr.String())
		assert.Contains(t, stdout.String(), "chore ")
	}
}

func TestEmbeddedChoreRunnerEndToEnd(t *testing.T) {
	workDir := t.TempDir()
	require.NoError(t, os.WriteFile(filepath.Join(workDir, "pkg.xdn"), []byte(`package "example.com/demo"
`), 0o644))
	helperDir := filepath.Join(workDir, "helpers")
	require.NoError(t, os.MkdirAll(helperDir, 0o755))
	require.NoError(t, os.WriteFile(filepath.Join(helperDir, "msg.sr"), []byte(`anno make_greeting [Str] Str
defn make_greeting [who]
    format "hello {}" who
`), 0o644))

	choresSrc := `import core/io [println]
import chore [defchore]
import "./helpers" [make_greeting]

;; Greet someone
defchore greet [
    [who Str {:desc "Name to greet" :default "world"}]
    [times Int {:long "times" :short "n" :default 1 :desc "Repeat count"}]
    [loud Bool {:short "l" :desc "Shout greeting"}]]
    println (format "{} x{} loud={}" (make_greeting who) times loud)
    Ok Nil

;; Call greet directly as a function
defchore hi []
    greet "chore" 2 true
`
	require.NoError(t, os.WriteFile(filepath.Join(workDir, "chores.sr"), []byte(choresSrc), 0o644))

	origDir, err := os.Getwd()
	require.NoError(t, err)
	require.NoError(t, os.Chdir(workDir))
	defer func() { _ = os.Chdir(origDir) }()

	t.Run("bare invocation prints help with ;; docs", func(t *testing.T) {
		var stdout, stderr bytes.Buffer
		code := runCLI(nil, &stdout, &stderr)
		assert.Equal(t, 0, code, "stderr=%s", stderr.String())
		assert.Equal(t, "", stderr.String())
		assert.Contains(t, stdout.String(), "chore <name> [args...] [options...]")
		assert.Contains(t, stdout.String(), "Greet someone")
		assert.Contains(t, stdout.String(), "Call greet directly as a function")
	})

	t.Run("help <name> shows derived flags and defaults", func(t *testing.T) {
		var stdout, stderr bytes.Buffer
		code := runCLI([]string{"help", "greet"}, &stdout, &stderr)
		assert.Equal(t, 0, code, "stderr=%s", stderr.String())
		assert.Contains(t, stdout.String(), "greet — Greet someone")
		assert.Contains(t, stdout.String(), "-n, --times")
		assert.Contains(t, stdout.String(), "-l, --loud")
		assert.Contains(t, stdout.String(), "(default: world)")
	})

	t.Run("executes chore with args, flags, and relative helper import", func(t *testing.T) {
		var stdout, stderr bytes.Buffer
		code := runCLI([]string{"greet", "alice", "-n", "3", "--loud"}, &stdout, &stderr)
		assert.Equal(t, 0, code, "stderr=%s", stderr.String())
		assert.Equal(t, "hello alice x3 loud=true\n", stdout.String())
	})

	t.Run("chore calls another chore directly as a function", func(t *testing.T) {
		var stdout, stderr bytes.Buffer
		code := runCLI([]string{"hi"}, &stdout, &stderr)
		assert.Equal(t, 0, code, "stderr=%s", stderr.String())
		assert.Equal(t, "hello chore x2 loud=true\n", stdout.String())
	})
}

func TestEmbeddedChoreShortFlagCollision(t *testing.T) {
	workDir := t.TempDir()
	choresSrc := `import chore [defchore]

;; Colliding derived short flags
defchore deploy [
    [token Str {:long "token"}]
    [tag (Option Str) {:long "tag"}]]
    Ok Nil
`
	require.NoError(t, os.WriteFile(filepath.Join(workDir, "chores.sr"), []byte(choresSrc), 0o644))

	origDir, err := os.Getwd()
	require.NoError(t, err)
	require.NoError(t, os.Chdir(workDir))
	defer func() { _ = os.Chdir(origDir) }()

	var stdout, stderr bytes.Buffer
	code := runCLI([]string{"--list"}, &stdout, &stderr)
	assert.Equal(t, 1, code)
	assert.Equal(t, "", stdout.String())
	assert.Contains(t, stderr.String(), "6:6: chore 'deploy': duplicate short flag '-t' (used by 'token' and 'tag')")
}

func TestEmbeddedChoreCompileTimeMultiMacroErrors(t *testing.T) {
	workDir := t.TempDir()
	choresSrc := `import chore [defchore]

defchore broken [
    [extra (Vec Str)]
    [after Str]
    [ratio Float]
    [loud Bool {:bogus 1 :default true}]
    [host Str {:long "host"}]]
    Ok Nil
`
	require.NoError(t, os.WriteFile(filepath.Join(workDir, "chores.sr"), []byte(choresSrc), 0o644))

	origDir, err := os.Getwd()
	require.NoError(t, err)
	require.NoError(t, os.Chdir(workDir))
	defer func() { _ = os.Chdir(origDir) }()

	var stdout, stderr bytes.Buffer
	code := runCLI([]string{"--list"}, &stdout, &stderr)
	assert.Equal(t, 1, code)
	assert.Equal(t, "", stdout.String())
	out := stderr.String()
	assert.Contains(t, out, "6:12: chore 'broken': unsupported type 'Float' on parameter 'ratio'")
	assert.Contains(t, out, "7:17: chore 'broken': unknown option key :bogus on parameter 'loud'")
	assert.Contains(t, out, "7:35: chore 'broken': Bool flag 'loud' does not accept :default (flags always default to false)")
	assert.Contains(t, out, "8:6: chore 'broken': short flag '-h' on 'host' conflicts with built-in help flag")
	assert.Contains(t, out, "4:5: chore 'broken': variadic argument 'extra' must be the last positional argument")
}

func TestMissingChoresFile(t *testing.T) {
	workDir := t.TempDir()
	origDir, err := os.Getwd()
	require.NoError(t, err)
	require.NoError(t, os.Chdir(workDir))
	defer func() { _ = os.Chdir(origDir) }()

	var stdout, stderr bytes.Buffer
	code := runCLI(nil, &stdout, &stderr)
	assert.Equal(t, 1, code)
	assert.Contains(t, stderr.String(), "chore: chores.sr not found in current directory")
}

func TestSelfHostedSeroSuite(t *testing.T) {
	var stdout, stderr bytes.Buffer
	code := testrunner.RunCLI([]string{"-v", "./..."}, &stdout, &stderr)
	assert.Equal(t, 0, code, "stdout=%s\nstderr=%s", stdout.String(), stderr.String())
}

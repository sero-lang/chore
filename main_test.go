package main

import (
	"bytes"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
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
	require.NoError(t, os.WriteFile(filepath.Join(workDir, "pkg.xdn"), []byte(`name "demo"
uri "https://example.com/demo"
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

func TestCompletionsScriptGenerationWithoutOrWithBrokenChores(t *testing.T) {
	cases := []struct {
		name      string
		choresSrc string
	}{
		{name: "missing chores.sr", choresSrc: ""},
		{name: "broken chores.sr", choresSrc: "defchore broken [[bad Float]]\n    Ok Nil\n"},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			workDir := t.TempDir()
			if tc.choresSrc != "" {
				require.NoError(t, os.WriteFile(filepath.Join(workDir, "chores.sr"), []byte(tc.choresSrc), 0o644))
			}
			origDir, err := os.Getwd()
			require.NoError(t, err)
			require.NoError(t, os.Chdir(workDir))
			defer func() { _ = os.Chdir(origDir) }()

			for _, sh := range []struct {
				name   string
				marker string
			}{
				{"bash", "complete -F _chore_completions chore"},
				{"zsh", "#compdef chore"},
				{"fish", "complete -c chore -f -k -a '(__chore_complete)'"},
			} {
				var stdout, stderr bytes.Buffer
				code := runCLI([]string{"--completions", sh.name}, &stdout, &stderr)
				assert.Equal(t, 0, code, "shell=%s stderr=%s", sh.name, stderr.String())
				assert.Equal(t, "", stderr.String())
				assert.Contains(t, stdout.String(), sh.marker)
			}

			var stdout, stderr bytes.Buffer
			code := runCLI([]string{"--completions", "powershell"}, &stdout, &stderr)
			assert.Equal(t, 2, code)
			assert.Equal(t, "", stdout.String())
			assert.Contains(t, stderr.String(), "unsupported shell 'powershell'")
		})
	}
}

func TestCompleteProtocolValidMissingAndBrokenChores(t *testing.T) {
	t.Run("valid chores.sr", func(t *testing.T) {
		workDir := t.TempDir()
		choresSrc := `import chore [defchore]

;; Build artifact
defchore build [
    [out Str {:short "o" :default "app" :desc "Output binary path"}]]
    Ok Nil

;; Run tests
defchore test []
    Ok Nil
`
		require.NoError(t, os.WriteFile(filepath.Join(workDir, "chores.sr"), []byte(choresSrc), 0o644))
		origDir, err := os.Getwd()
		require.NoError(t, err)
		require.NoError(t, os.Chdir(workDir))
		defer func() { _ = os.Chdir(origDir) }()

		var stdout, stderr bytes.Buffer
		code := runCLI([]string{"--complete", "zsh", "--", ""}, &stdout, &stderr)
		assert.Equal(t, 0, code)
		assert.Equal(t, "", stderr.String())
		assert.Equal(t, "nofiles\nbuild:Build artifact\ntest:Run tests\n", stdout.String())

		stdout.Reset()
		stderr.Reset()
		code = runCLI([]string{"--complete", "fish", "--", "build", ""}, &stdout, &stderr)
		assert.Equal(t, 0, code)
		assert.Equal(t, "", stderr.String())
		assert.Equal(t, "nofiles\n--out\tOutput binary path\n", stdout.String())

		stdout.Reset()
		stderr.Reset()
		code = runCLI([]string{"--complete", "bash", "--", "build", "-o", ""}, &stdout, &stderr)
		assert.Equal(t, 0, code)
		assert.Equal(t, "", stderr.String())
		assert.Equal(t, "files\n", stdout.String())
	})

	for _, tc := range []struct {
		name      string
		choresSrc string
	}{
		{name: "missing chores.sr", choresSrc: ""},
		{name: "broken chores.sr", choresSrc: "import chore [defchore]\ndefchore broken [[x Float]]\n    Ok Nil\n"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			workDir := t.TempDir()
			if tc.choresSrc != "" {
				require.NoError(t, os.WriteFile(filepath.Join(workDir, "chores.sr"), []byte(tc.choresSrc), 0o644))
			}
			origDir, err := os.Getwd()
			require.NoError(t, err)
			require.NoError(t, os.Chdir(workDir))
			defer func() { _ = os.Chdir(origDir) }()

			var stdout, stderr bytes.Buffer
			code := runCLI([]string{"--complete", "bash", "--", ""}, &stdout, &stderr)
			assert.Equal(t, 0, code)
			assert.Equal(t, "", stderr.String())
			assert.Equal(t, "nofiles\n", stdout.String())

			stdout.Reset()
			stderr.Reset()
			code = runCLI([]string{"--complete", "bash", "--", "-"}, &stdout, &stderr)
			assert.Equal(t, 0, code)
			assert.Equal(t, "", stderr.String())
			assert.Equal(t, "nofiles\n--help\n--list\n--version\n--completions\n", stdout.String())
		})
	}
}

func TestBashCompletionLiveIntegration(t *testing.T) {
	bashPath, err := exec.LookPath("bash")
	if err != nil {
		t.Skip("bash not installed")
	}

	binDir := t.TempDir()
	choreBin := filepath.Join(binDir, "chore")
	buildCmd := exec.Command("go", "build", "-o", choreBin, ".")
	out, err := buildCmd.CombinedOutput()
	require.NoError(t, err, "go build failed: %s", string(out))

	workDir := t.TempDir()
	choresSrc := `import chore [defchore]

;; Build artifact
defchore build [
    [out Str {:short "o" :default "app" :desc "Output binary path"}]]
    Ok Nil

;; Greet someone
defchore greet [
    [who Str {:desc "Name to greet"}]
    [times Int {:long "times" :short "n" :default 1 :desc "Repeat count"}]
    [loud Bool {:short "l" :desc "Shout greeting"}]]
    Ok Nil

;; Run tests
defchore test []
    Ok Nil
`
	require.NoError(t, os.WriteFile(filepath.Join(workDir, "chores.sr"), []byte(choresSrc), 0o644))
	require.NoError(t, os.WriteFile(filepath.Join(workDir, "foo.txt"), []byte("hi\n"), 0o644))
	require.NoError(t, os.MkdirAll(filepath.Join(workDir, "fdir"), 0o755))

	runBashComplete := func(compWordsBash string, compCword int) string {
		t.Helper()
		script := `set -euo pipefail
eval "$(chore --completions bash)"
COMP_WORDS=(` + compWordsBash + `)
COMP_CWORD=` + strconv.Itoa(compCword) + `
_chore_completions
for item in "${COMPREPLY[@]}"; do
    printf '%s\n' "$item"
done
`
		cmd := exec.Command(bashPath, "-c", script)
		cmd.Dir = workDir
		cmd.Env = append(os.Environ(), "PATH="+binDir+string(os.PathListSeparator)+os.Getenv("PATH"))
		res, err := cmd.CombinedOutput()
		require.NoError(t, err, "bash failed: %s", string(res))
		return string(res)
	}

	assert.Equal(t, "build\ngreet\ntest\n", runBashComplete(`chore ""`, 1))
	assert.Equal(t, "greet\n", runBashComplete(`chore gr`, 1))
	assert.Equal(t, "--help\n--list\n--version\n--completions\n", runBashComplete(`chore -`, 1))
	assert.Equal(t, "bash\nzsh\nfish\n", runBashComplete(`chore --completions ""`, 2))
	assert.Equal(t, "build\ngreet\ntest\n", runBashComplete(`chore help ""`, 2))
	assert.Equal(t, "--out\n", runBashComplete(`chore build ""`, 2))
	assert.Equal(t, "--out\n--help\n", runBashComplete(`chore build -`, 2))
	assert.Equal(t, "", runBashComplete(`chore test ""`, 2))
	assert.Equal(t, "--help\n", runBashComplete(`chore test -`, 2))
	assert.Equal(t, "--times\n--loud\n", runBashComplete(`chore greet alice ""`, 3))
	assert.Equal(t, "--loud\n--help\n", runBashComplete(`chore greet alice --times = 3 -`, 6))

	// File fallback for option values (including bash's default split on '='):
	fileOut := runBashComplete(`chore build -o f`, 3)
	assert.True(t, strings.Contains(fileOut, "foo.txt"), "got: %q", fileOut)
	assert.True(t, strings.Contains(fileOut, "fdir"), "got: %q", fileOut)

	eqFileOut := runBashComplete(`chore build --out = f`, 4)
	assert.True(t, strings.Contains(eqFileOut, "foo.txt"), "got: %q", eqFileOut)

	eqCurOut := runBashComplete(`chore build --out =`, 3)
	assert.True(t, strings.Contains(eqCurOut, "=foo.txt"), "got: %q", eqCurOut)
	assert.True(t, strings.Contains(eqCurOut, "=fdir/"), "got: %q", eqCurOut)

	inlineEqOut := runBashComplete(`chore build --out=f`, 2)
	assert.True(t, strings.Contains(inlineEqOut, "--out=foo.txt"), "got: %q", inlineEqOut)
	assert.True(t, strings.Contains(inlineEqOut, "--out=fdir/"), "got: %q", inlineEqOut)
}

func TestSelfHostedSeroSuite(t *testing.T) {
	var stdout, stderr bytes.Buffer
	code := testrunner.RunCLI([]string{"-v", "./..."}, &stdout, &stderr)
	assert.Equal(t, 0, code, "stdout=%s\nstderr=%s", stdout.String(), stderr.String())
}

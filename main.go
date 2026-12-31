package main

import (
	"bytes"
	"embed"
	"fmt"
	"io"
	"os"
	"runtime/debug"
	"strings"

	"github.com/sero-lang/sero/evaluator"
	"github.com/sero-lang/sero/runner"
)

//go:embed chore/*.sr
var choreFS embed.FS

// Build metadata injected at link time via -ldflags (e.g. by GoReleaser).
var (
	version = "dev"
	commit  = "none"
	date    = "unknown"
)

const entrypoint = `import chore __chore_mod
__chore_mod/load_and_run "chores.sr"
`

const standaloneEntrypoint = `import chore __chore_mod
__chore_mod/run_standalone
`

func init() {
	evaluator.RegisterEmbeddedModule("chore", choreFS, "chore")
}

func main() {
	os.Exit(runCLI(os.Args[1:], os.Stdout, os.Stderr))
}

func runCLI(args []string, stdout, stderr io.Writer) int {
	if len(args) == 1 && (args[0] == "--version" || args[0] == "-V") {
		printVersion(stdout)
		return 0
	}
	wd, _ := os.Getwd()
	if len(args) >= 1 && (args[0] == "--completions" || strings.HasPrefix(args[0], "--completions=")) {
		return runner.RunSource(standaloneEntrypoint, wd, args, stdout, stderr)
	}
	if len(args) >= 1 && args[0] == "--complete" {
		var buf bytes.Buffer
		if code := runner.RunSource(entrypoint, wd, args, &buf, io.Discard); code == 0 {
			_, _ = io.Copy(stdout, &buf)
			return 0
		}
		return runner.RunSource(standaloneEntrypoint, wd, args, stdout, io.Discard)
	}
	return runner.RunSource(entrypoint, wd, args, stdout, stderr)
}

func resolveBuildInfo() (ver, rev, built string) {
	ver, rev, built = version, commit, date
	if info, ok := debug.ReadBuildInfo(); ok {
		if ver == "dev" && info.Main.Version != "" && info.Main.Version != "(devel)" {
			ver = strings.TrimPrefix(info.Main.Version, "v")
		}
		for _, s := range info.Settings {
			switch s.Key {
			case "vcs.revision":
				if rev == "none" && s.Value != "" {
					if len(s.Value) > 7 {
						rev = s.Value[:7]
					} else {
						rev = s.Value
					}
				}
			case "vcs.time":
				if built == "unknown" && s.Value != "" {
					built = s.Value
				}
			}
		}
	}
	return ver, rev, built
}

func printVersion(w io.Writer) {
	ver, rev, built := resolveBuildInfo()
	var meta []string
	if rev != "" && rev != "none" {
		meta = append(meta, "commit "+rev)
	}
	if built != "" && built != "unknown" {
		meta = append(meta, "built "+built)
	}
	if len(meta) == 0 {
		fmt.Fprintf(w, "chore %s\n", ver)
		return
	}
	fmt.Fprintf(w, "chore %s (%s)\n", ver, strings.Join(meta, "; "))
}

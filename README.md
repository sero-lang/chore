# chore

A `make`-style task runner built with [`sero`](https://github.com/sero-lang/sero). `chore` compiles into a single self-contained binary (no separate `sero` installation required) and executes `./chores.sr` in the current working directory.

> **Supported platforms:** Linux and macOS (`amd64`/`arm64`). Windows is not yet supported.

## Example `chores.sr`

```lisp
import chore [defchore $]

;; Build the executable
defchore build [
    [out Str {:short "o" :default "app" :desc "Output binary path"}]]
    $ go build -o ~out main.go

;; Greet someone
defchore greet [
    [who Str {:desc "Name to greet" :default "world"}]
    [times Int {:long "times" :short "n" :default 1 :desc "Repeat count"}]
    [loud Bool {:short "l" :desc "Shout greeting"}]]
    def greeting (format "Hello, {}!" who)
    def msg (if loud (greeting.upper_case) greeting)
    if (times.<= 0)
        Ok Nil
        try [_ ($ echo ~msg)]
            greet who (times.- 1) loud

;; Run tests
defchore test []
    $ go test "./..."
```

### Parameter rules

- Each parameter is `[name Type]` or `[name Type {:desc :default :long :short}]` (supported types: `Str`, `Int`, `Bool`, `(Option Str)`, `(Option Int)`, `(Vec Str)`, `(Vec Int)`).
- `Bool` parameters are always CLI flags (`--flag` / `-f`, defaulting to `false`).
- Other types become named options (`--opt` / `-o`) when `:long` or `:short` is present, and positional arguments otherwise.
- Named options and flags always expose both `--long` and `-short`, defaulting to kebab-case of `name` (`dry_run` → `--dry-run`) and the first character of `name` (`dry_run` → `-d`). Short/long collisions (including with `-h`/`--help`) are rejected.
- `;;` doc comments directly above `defchore` populate `--list` and `--help`, and each `defchore` also defines a callable top-level `defn` of the same name.

## Install

### Quick install script (Linux & macOS)

Download, SHA-256 verify, and install the latest published `chore` binary (including alpha releases) to `~/.local/bin/chore` (no `sudo` required; downloading via `curl` avoids macOS browser quarantine prompts):

```bash
curl -fsSL https://raw.githubusercontent.com/sero-lang/chore/main/install.sh | sh
```

Optional overrides:

```bash
# Choose a custom install directory (still installs the latest release)
curl -fsSL https://raw.githubusercontent.com/sero-lang/chore/main/install.sh | \
  CHORE_INSTALL_DIR="$HOME/bin" sh

# Pin a specific release tag
curl -fsSL https://raw.githubusercontent.com/sero-lang/chore/main/install.sh | \
  CHORE_VERSION=<tag> sh
```

### Manual prebuilt archives (Linux & macOS)

Download the archive for your OS and architecture (`linux`/`darwin`, `amd64`/`arm64`) from the [GitHub Releases](https://github.com/sero-lang/chore/releases) page, extract `chore`, and place it on your `PATH`:

```bash
tar -xzf chore_<version>_<os>_<arch>.tar.gz
chmod +x chore
mv chore ~/.local/bin/chore
```

Verify the download checksum against `checksums.txt` from the release page:

```bash
sha256sum -c checksums.txt --ignore-missing   # Linux
shasum -a 256 -c checksums.txt --ignore-missing # macOS
```

On macOS, prebuilt alpha binaries are ad-hoc signed (not Apple-notarized). If downloaded through a browser (rather than `curl`), clear the quarantine attribute before running:

```bash
xattr -d com.apple.quarantine ~/.local/bin/chore
```

### Install from source (Go 1.24+)

```bash
# Install directly onto PATH ($(go env GOPATH)/bin)
go install github.com/sero-lang/chore@latest

# Or, from a local checkout:
go install .

# Or build a static, stripped standalone binary:
CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o ~/.local/bin/chore .
```

### Verify

```bash
chore --version
```

### Shell completion

`chore` supports dynamic tab completion for `bash`, `zsh`, and `fish` (completing chore names from `./chores.sr`, per-chore `--options`, `help <chore>`, inline descriptions in `zsh`/`fish`, and file paths for positional arguments and option values).

**zsh** (add to `~/.zshrc`, after `compinit`):

```zsh
eval "$(chore --completions zsh)"
```

Or save to a directory on your `$fpath` as `_chore`:

```zsh
chore --completions zsh > ~/.zsh/completions/_chore
```

**bash** (add to `~/.bashrc`):

```bash
eval "$(chore --completions bash)"
```

Or save to your user bash-completion directory:

```bash
mkdir -p ~/.local/share/bash-completion/completions
chore --completions bash > ~/.local/share/bash-completion/completions/chore
```

**fish** (autoloaded lazily on first Tab):

```fish
mkdir -p ~/.config/fish/completions
chore --completions fish > ~/.config/fish/completions/chore.fish
```

Or load directly in `~/.config/fish/config.fish`:

```fish
chore --completions fish | source
```

## Usage

Run from any directory containing a `chores.sr`:

```bash
chore                       # print help
chore --list                # list available chores
chore --help                # show usage and chores
chore help build            # show detailed help for a chore
chore build -o ./mybin
chore --completions zsh     # print shell completion script (bash, zsh, fish)
chore --version             # print version info
```

## Development

Project tasks are defined in [`chores.sr`](chores.sr):

```bash
chore check         # gofmt + go vet + go test (includes self-hosted chore_test.sr)
chore build         # build standalone binary to dist/chore
chore test-sero     # run self-hosted Sero tests directly
chore --list        # list all available chores
```

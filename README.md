# chore

A `make`-style task runner built as a pure [`sero`](https://github.com/sero-lang/sero) package. `chore` runs `./chores.sr` in the current working directory with typed CLI arguments, flags, automatic `--help` / `--list` docs, and dynamic shell tab completion.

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
- Named options and flags always expose both `--long` and `-short`, defaulting to kebab-case of `name` (`dry_run` → `--dry-run`) and the first character of `name` (`dry_run` → `-d`). Short/long collisions (including with `-h`/`--help`) are rejected at macro-expansion time.
- `;;` doc comments directly above `defchore` populate `--list` and `--help`, and each `defchore` also defines a callable top-level `defn` of the same name.

## Install

Requires [`sero`](https://github.com/sero-lang/sero) installed on your `PATH`.

### Global CLI (`sero install`)

Install the `chore` executable launcher into `~/.local/bin/chore`:

```bash
sero install github.com/sero-lang/chore@latest

# Or from a local checkout:
sero install .
```

When you run `chore` inside a project whose `pkg.xdn` declares `chore` in `dev_deps`, the launcher automatically delegates to the project's pinned version and dependency graph (so relative imports and project `dev_deps` work seamlessly). Outside matching projects, it falls back to the globally installed bundle.

### Project dev dependency (`pkg.xdn`)

For Sero projects, adding `chore` to `dev_deps` pins the version in `pkg.lock.xdn`, gives `sero lsp` (VS Code) full diagnostics, hover, and autocomplete on `chores.sr`, and lets contributors run tasks via `sero run chore` even without a global install:

```bash
sero pkg add --dev github.com/sero-lang/chore@latest
sero run chore --list
sero run chore build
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

Run from any directory containing a `chores.sr` (via `chore` or `sero run chore`):

```bash
chore                       # print help
chore --list                # list available chores
chore --help                # show usage and chores
chore help build            # show detailed help for a chore
chore build -o ./mybin
chore --completions zsh     # print shell completion script (bash, zsh, fish)
```

## Package Layout

```text
chore/
  pkg.xdn       # package manifest (name "chore", uri "https://github.com/sero-lang/chore")
  main.sr       # CLI entrypoint (`sero run`, `sero install`)
  chores.sr     # project chores
  cli_test.sr   # end-to-end CLI, install, delegation, and bash completion tests
  src/          # library modules (`import chore`) and unit tests (`src/chore_test.sr`)
```

## Development

Project tasks are defined in [`chores.sr`](chores.sr):

```bash
sero test -v          # run unit tests (src/chore_test.sr) and CLI tests (cli_test.sr)
sero run -- --list    # run the local entrypoint against this repo's chores.sr
sero install .        # install local checkout to ~/.local/bin/chore
chore check           # run tests and smoke-check the CLI entrypoint
chore --list          # list all available chores
```

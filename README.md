# lake

A `make`-style task runner written in [`sero`](../sero). Running `lake` executes `./tasks.sr` in the current working directory.

## Setup

Build and put `sero` on your `PATH`, then symlink `lake` onto your `PATH`:

```sh
ln -s /home/user/projects/lake/lake ~/.local/bin/lake
```

## Example `tasks.sr`

```lisp
import task [deftask $]

;; Build the executable
deftask build [
    [out Str {:short "o" :default "app" :desc "Output binary path"}]]
    $ go build -o ~out main.go

;; Greet someone
deftask greet [
    [who Str {:desc "Name to greet" :default "world"}]
    [times Int {:long "times" :short "n" :default 1 :desc "Repeat count"}]
    [loud Bool {:short "l" :desc "Shout greeting"}]]
    $ echo ~who

;; Run tests
deftask test []
    $ go test "./..."
```

### Parameter rules

- Each parameter is `[name Type]` or `[name Type {:desc :default :long :short}]` (supported types: `Str`, `Int`, `Bool`, `(Option Str)`, `(Option Int)`, `(Vec Str)`, `(Vec Int)`).
- `Bool` parameters are always CLI flags (`--flag` / `-f`, defaulting to `false`).
- Other types become named options (`--opt` / `-o`) when `:long` or `:short` is present, and positional arguments otherwise.
- Named options and flags always expose both `--long` and `-short`, defaulting to kebab-case of `name` (`dry_run` → `--dry-run`) and the first character of `name` (`dry_run` → `-d`). Short/long collisions (including with `-h`/`--help`) are rejected.
- `;;` doc comments directly above `deftask` populate `--list` and `--help`, and each `deftask` also defines a callable top-level `defn` of the same name.

Run from the project directory:

```sh
lake --list
lake --help
lake help build
lake build -o ./mybin
lake            # prints help
```

## Running `lake`'s own tests

```sh
sero test
```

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

deftask build
    :doc "Build the executable"
    :default
    :kwarg out Str {:long "out" :short "o" :default "app" :desc "Output binary path"}
    $ go build -o ~out main.go

deftask test
    :doc "Run tests"
    $ go test "./..."
```

Run from the project directory:

```sh
lake --list
lake --help
lake help build
lake build -o ./mybin
lake            # runs the task marked :default (or prints help if none)
```

## Running `lake`'s own tests

```sh
sero test
```

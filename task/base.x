; Core data types and constructors for the lake task runner module.

import core [Empty and or cond derive format]

;; Standard return type for lake task bodies (`Ok Nil` on success, `Error msg` on failure).
alias TaskResult (Result Nil Str)

;; Category of a task failure (CLI usage error vs runtime task error).
derive [Eq ToStr]
    enum FailureKind
        UsageFailure
        RuntimeFailure

;; Specification for a positional task argument.
derive [Eq ToStr]
    struct ArgSpec {
        ;; Argument name shown in usage and errors.
        :name Str
        ;; Display name of the argument's type (e.g. "Str", "(Vec Str)").
        :type_name Str
        ;; Short help description.
        :desc Str
        ;; Whether the argument must be supplied on the CLI.
        :required Bool
        ;; Stringified default value for help output, if any.
        :default_doc (Option Str)
        ;; Whether the argument captures all remaining positional tokens.
        :variadic Bool
    }

;; Specification for a key-value task option (`--opt val` / `-o val`).
derive [Eq ToStr]
    struct KwargSpec {
        ;; Internal variable/parameter name.
        :name Str
        ;; Display name of the option's type (e.g. "Int", "(Option Str)").
        :type_name Str
        ;; Optional long flag name without leading `--`.
        :long (Option Str)
        ;; Optional single-character short flag name without leading `-`.
        :short (Option Str)
        ;; Short help description.
        :desc Str
        ;; Whether the option must be supplied on the CLI.
        :required Bool
        ;; Stringified default value for help output, if any.
        :default_doc (Option Str)
        ;; Whether repeated occurrences accumulate into a vector.
        :repeatable Bool
    }

;; Specification for a boolean task flag (`--flag` / `-f`).
derive [Eq ToStr]
    struct FlagSpec {
        ;; Internal variable/parameter name.
        :name Str
        ;; Optional long flag name without leading `--`.
        :long (Option Str)
        ;; Optional single-character short flag name without leading `-`.
        :short (Option Str)
        ;; Short help description.
        :desc Str
    }

;; Raw schema-validated CLI tokens grouped into args, kwargs, and flags.
derive [Eq ToStr]
    struct ParsedInput {
        ;; Positional argument tokens in order of appearance.
        :args (Vec Str)
        ;; `[name value]` option pairs in order of appearance.
        :kwargs (Vec [Str Str])
        ;; Activated boolean flag names.
        :flags (Vec Str)
    }

;; Outcome of parsing task CLI tokens: either help was requested or inputs were parsed.
derive [Eq ToStr]
    enum ParseOutcome
        HelpRequested
        Parsed ParsedInput

;; Structured error from task CLI decoding or task execution.
derive [Eq ToStr]
    struct TaskFailure {
        ;; UsageFailure (exit 2 + task usage) or RuntimeFailure (exit 1).
        :kind FailureKind
        ;; Human-readable error message.
        :message Str
    }

;; Registered task definition with CLI metadata and invocation callback.
struct Task {
    ;; Task name invoked on the CLI.
    :name Str
    ;; Short description shown in --list and --help.
    :doc Str
    ;; Positional argument specifications.
    :args (Vec ArgSpec)
    ;; Key-value option specifications.
    :kwargs (Vec KwargSpec)
    ;; Boolean flag specifications.
    :flags (Vec FlagSpec)
    ;; Decodes ParsedInput and executes the task body.
    :invoke (Fn [ParsedInput] (Result Nil TaskFailure))
}

;; Collection of tasks exposed by a lake task runner application.
struct App {
    ;; Display name used in Usage lines (defaults to "lake" when empty).
    :name Str
    ;; Optional application description printed at the top of --help.
    :desc Str
    ;; Optional name of the task run when invoked with no arguments.
    :default (Option Str)
    ;; Registered tasks in declaration order.
    :tasks (Vec Task)
}

;; Pure output of dispatching a CLI argv vector against an App.
derive [Eq ToStr]
    struct DispatchResult {
        ;; Process exit status (0 = ok, 1 = runtime failure, 2 = usage error).
        :code Int
        ;; Standard output to print.
        :stdout Str
        ;; Standard error to print.
        :stderr Str
    }

; Hygienic constructors used by `deftask` and the `lake` loader.

;; Constructs an ArgSpec record.
anno make_arg_spec [Str Str Str Bool (Option Str) Bool] ArgSpec
defn make_arg_spec [name type_name desc required default_doc variadic]
    ArgSpec {
        :name name
        :type_name type_name
        :desc desc
        :required required
        :default_doc default_doc
        :variadic variadic
    }

;; Constructs a KwargSpec record.
anno make_kwarg_spec [Str Str (Option Str) (Option Str) Str Bool (Option Str) Bool] KwargSpec
defn make_kwarg_spec [name type_name long_name short_name desc required default_doc repeatable]
    KwargSpec {
        :name name
        :type_name type_name
        :long long_name
        :short short_name
        :desc desc
        :required required
        :default_doc default_doc
        :repeatable repeatable
    }

;; Constructs a FlagSpec record.
anno make_flag_spec [Str (Option Str) (Option Str) Str] FlagSpec
defn make_flag_spec [name long_name short_name desc]
    FlagSpec {
        :name name
        :long long_name
        :short short_name
        :desc desc
    }

;; Constructs a Task record.
anno make_task [Str Str (Vec ArgSpec) (Vec KwargSpec) (Vec FlagSpec) (Fn [ParsedInput] (Result Nil TaskFailure))] Task
defn make_task [name doc arg_specs kw_specs fl_specs invoke]
    Task {
        :name name
        :doc doc
        :args arg_specs
        :kwargs kw_specs
        :flags fl_specs
        :invoke invoke
    }

;; Constructs an App record.
anno make_app [Str Str (Option Str) (Vec Task)] App
defn make_app [name desc def_task ts]
    App {
        :name name
        :desc desc
        :default def_task
        :tasks ts
    }

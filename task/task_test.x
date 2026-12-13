import core [Empty format]
import core/cmd [command]
import core/parser [parse]
import core/testing [describe test all eq ok]
import task [deftask $ make_app dispatch format_help format_list format_task_help format_cmd augment_tasks_ast load_tasks_ast]

; Shared helper function (tasks call normal functions rather than each other)
anno greet_helper [Str Int Bool] (Result Nil Str)
defn greet_helper [who _times _loud]
    if (= who "bad")
        Error "refusing to greet bad"
        Ok Nil

; --- Sample tasks defined with deftask ---

deftask greet
    :doc "Greet someone"
    :arg who Str "Name to greet"
    :kwarg times Int {:long "times" :short "n" :default 1 :desc "Repeat count"}
    :flag loud {:long "loud" :short "l" :desc "Shout greeting"}
    greet_helper who times loud

deftask deploy
    :doc "Deploy a service"
    :arg env Str "Target environment"
    :arg extra (Vec Str) "Extra targets"
    :kwarg port Int {:long "port" :short "p" :default 8080 :desc "Port to bind"}
    :kwarg token Str {:long "token" :desc "API token"}
    :kwarg tag (Option Str) {:long "tag" :desc "Optional release tag"}
    :kwarg labels (Vec Str) {:long "label" :short "L" :desc "Labels"}
    :flag dry_run {:long "dry-run" :short "d" :desc "Dry run mode"}
    :flag verbose {:long "verbose" :short "v" :desc "Verbose logs"}
    if (env.empty?)
        Error "empty env"
        Ok Nil

deftask math_task
    :doc "Test Int args and defaults"
    :arg base Int {:default 10 :desc "Base integer"}
    :arg opt (Option Int) "Optional offset"
    :kwarg nums (Vec Int) {:long "num" :desc "Numbers to add"}
    Ok Nil

deftask empty_body
    :doc "No explicit body expression"

deftask fail_step
    :doc "Always fails"
    Error "step exploded"

deftask default_task
    :doc "Default task calling shared helper"
    :default
    greet_helper "world" 2 true

deftask verify_values
    :doc "Returns Error unless decoded values match expected values"
    :arg env Str "Env"
    :arg rest (Vec Str) "Rest"
    :kwarg port Int {:long "port" :short "p" :default 8080 :desc "Port"}
    :kwarg tag (Option Str) {:long "tag" :desc "Tag"}
    :kwarg nums (Vec Int) {:long "num" :short "N" :desc "Nums"}
    :flag dry_run {:long "dry-run" :short "d" :desc "Dry run"}
    let ok_env (= env "prod")
    let ok_rest (= rest ["api" "web"])
    let ok_port (= port 9000)
    let ok_tag (= tag (Some "v2"))
    let ok_nums (= nums [(0.- 1) 42])
    if ok_env
        if ok_rest
            if ok_port
                if ok_tag
                    if ok_nums
                        if dry_run
                            Ok Nil
                            Error "dry_run mismatch"
                        Error (format "nums mismatch: {}" nums)
                    Error (format "tag mismatch: {}" tag)
                Error (format "port mismatch: {}" port)
            Error (format "rest mismatch: {}" rest)
        Error (format "env mismatch: {}" env)

let sample_app
    make_app "lake" "Sample project tasks" (Some "default_task")
        , [__task_greet __task_deploy __task_math_task __task_empty_body __task_fail_step __task_default_task __task_verify_values]

let no_default_app
    make_app "lake" "No default app" None [__task_greet]

describe "lake/task"
    describe "auto-documentation (--help, --list, help <task>, <task> --help)"
        test "--help and -h and bare help print app overview and task list"
            let r1 (dispatch sample_app ["--help"])
            let r2 (dispatch sample_app ["-h"])
            let r3 (dispatch sample_app ["help"])
            let expected (format_help sample_app)
            all
                eq (r1 :code) 0
                eq (r1 :stdout) expected
                eq (r1 :stderr) ""
                eq r2 r1
                eq r3 r1
                ok ((r1 :stdout).includes? "Sample project tasks")
                ok ((r1 :stdout).includes? "lake <task> [args...] [options...]")
                ok ((r1 :stdout).includes? "Greet someone")
                ok ((r1 :stdout).includes? "Default task calling shared helper (default)")

        test "--list and -l print aligned task list"
            let r1 (dispatch sample_app ["--list"])
            let r2 (dispatch sample_app ["-l"])
            all
                eq (r1 :code) 0
                eq (r1 :stdout) (format_list sample_app)
                eq r2 r1
                ok ((r1 :stdout).includes? "greet")
                ok ((r1 :stdout).includes? "deploy")

        test "help <task> and <task> --help document arg, kwarg, and flag types and defaults"
            let r1 (dispatch sample_app ["help" "deploy"])
            let r2 (dispatch sample_app ["deploy" "--help"])
            let r3 (dispatch sample_app ["deploy" "-h"])
            let out (r1 :stdout)
            all
                eq (r1 :code) 0
                eq (r1 :stderr) ""
                eq r2 r1
                eq r3 r1
                ok (out.includes? "deploy — Deploy a service")
                ok (out.includes? "lake deploy <env: Str> [extra...: (Vec Str)] [options...]")
                ok (out.includes? "env")
                ok (out.includes? "Target environment (required)")
                ok (out.includes? "(Vec Str)")
                ok (out.includes? "-p, --port")
                ok (out.includes? "Int")
                ok (out.includes? "Port to bind (default: 8080)")
                ok (out.includes? "--token")
                ok (out.includes? "API token (required)")
                ok (out.includes? "(Option Str)")
                ok (out.includes? "-d, --dry-run")
                ok (out.includes? "Bool")
                ok (out.includes? "Dry run mode (default: false)")

        test "no-arg invocation runs :default when set, or prints help when unset"
            let r_def (dispatch sample_app [])
            let r_no_def (dispatch no_default_app [])
            all
                eq (r_def :code) 0
                eq (r_def :stdout) ""
                eq (r_def :stderr) ""
                eq (r_no_def :code) 0
                eq (r_no_def :stdout) (format_help no_default_app)

    describe "schema-aware CLI parsing"
        test "boolean flag before positional arg does not consume positional"
            let r1 (dispatch sample_app ["greet" "--loud" "alice"])
            let r2 (dispatch sample_app ["greet" "-l" "alice" "-n" "3"])
            let r3 (dispatch sample_app ["greet" "alice" "--times=4"])
            let r4 (dispatch sample_app ["empty_body"])
            all
                eq (r1 :code) 0
                eq (r2 :code) 0
                eq (r3 :code) 0
                eq (r4 :code) 0

        test "supports short flag clusters, repeatable kwargs, optional Options, variadics, and --"
            let r1 (dispatch sample_app ["deploy" "-dv" "--token" "tok" "--label" "a" "-L=b" "prod" "api" "web"])
            let r2 (dispatch sample_app ["deploy" "--token=tok" "--" "--not-a-flag"])
            let r3 (dispatch sample_app ["math_task" "-5" "42" "--num" "-1" "--num=9"])
            let r4 (dispatch sample_app ["math_task"])
            let r5 (dispatch sample_app ["verify_values" "-d" "--port" "1111" "-p" "9000" "--tag=v2" "--num" "-1" "-N=42" "prod" "api" "web"])
            all
                eq (r1 :code) 0
                eq (r2 :code) 0
                eq (r3 :code) 0
                eq (r4 :code) 0
                eq (r5 :code) 0
                eq (r5 :stderr) ""

    describe "strict validation & runtime error propagation"
        test "rejects unknown tasks, unknown options, bad types, missing args, and extra positionals with exit 2"
            let u_task (dispatch sample_app ["nope"])
            let u_global (dispatch sample_app ["--wat"])
            let u_opt (dispatch sample_app ["greet" "alice" "--unknown"])
            let fl_val (dispatch sample_app ["greet" "alice" "--loud=yes"])
            let kw_miss_val (dispatch sample_app ["greet" "alice" "--times"])
            let kw_cluster (dispatch sample_app ["deploy" "-dp" "9000" "--token" "t" "prod"])
            let miss_arg (dispatch sample_app ["greet"])
            let miss_kw (dispatch sample_app ["deploy" "prod"])
            let bad_int (dispatch sample_app ["greet" "alice" "--times" "abc"])
            let extra_arg (dispatch sample_app ["greet" "alice" "extra"])
            all
                eq (u_task :code) 2
                ok ((u_task :stderr).includes? "unknown task: nope")
                eq (u_global :code) 2
                ok ((u_global :stderr).includes? "unknown global option: --wat")
                eq (u_opt :code) 2
                ok ((u_opt :stderr).includes? "unknown option: --unknown")
                eq (fl_val :code) 2
                ok ((fl_val :stderr).includes? "does not take a value")
                eq (kw_miss_val :code) 2
                ok ((kw_miss_val :stderr).includes? "requires a value")
                eq (kw_cluster :code) 2
                ok ((kw_cluster :stderr).includes? "cannot be clustered")
                eq (miss_arg :code) 2
                ok ((miss_arg :stderr).includes? "missing required argument <who>")
                eq (miss_kw :code) 2
                ok ((miss_kw :stderr).includes? "missing required option --token")
                eq (bad_int :code) 2
                ok ((bad_int :stderr).includes? "invalid Int for --times")
                eq (extra_arg :code) 2
                ok ((extra_arg :stderr).includes? "unexpected argument: extra")

        test "runtime Error exits with code 1 without printing usage"
            let r1 (dispatch sample_app ["greet" "bad"])
            let r2 (dispatch sample_app ["fail_step"])
            all
                eq (r1 :code) 1
                eq (r1 :stderr) "error: refusing to greet bad\n"
                eq (r2 :code) 1
                eq (r2 :stderr) "error: step exploded\n"

    describe "command formatting & task $ macro"
        test "format_cmd quotes spaces, empty args, and formats pipelines"
            let c (command "go" ["build" "-ldflags" "-s -w" "" "main.go"])
            let p ((command "printf" ["hi\n"]).pipe (command "wc" ["-l"]))
            all
                eq (format_cmd c) "+ go build -ldflags \"-s -w\" \"\" main.go"
                eq (format_cmd p) "+ printf \"hi\\n\" | wc -l"

        test "task $ maps exit 0 to Ok Nil, non-zero to Error, and supports | pipelines"
            let ok1 ($ true)
            let err1 ($ false)
            let piped ($ printf "hello\n" | grep hello)
            all
                eq ok1 (Ok Nil)
                eq err1 (Error "command 'false' exited with status 1")
                eq piped (Ok Nil)

    describe "AST task discovery & loader"
        test "augment_tasks_ast discovers bare and qualified deftask forms and :default"
            let src "deftask a\n    :doc \"A\"\n    Ok Nil\n\ntask/deftask b\n    :default\n    Ok Nil\n"
            match (parse src)
                (Error _)
                    ok false
                (Ok prog)
                    match (augment_tasks_ast prog)
                        (Error _)
                            ok false
                        (Ok ast_prog)
                            let text (ast_prog.to_str)
                            all
                                ok (text.includes? "__task_a")
                                ok (text.includes? "__task_b")
                                ok (text.includes? "__lake_task/make_app lake  ( Some b ) [ __task_a __task_b ]")

        test "augment_tasks_ast emits None when no :default task is marked"
            let src "deftask only\n    Ok Nil\n"
            match (parse src)
                (Error _)
                    ok false
                (Ok prog)
                    match (augment_tasks_ast prog)
                        (Error _)
                            ok false
                        (Ok ast_prog)
                            ok ((ast_prog.to_str).includes? "__lake_task/make_app lake  None [ __task_only ]")

        test "augment_tasks_ast rejects duplicate :default markers"
            let src "deftask a\n    :default\n    Ok Nil\n\ndeftask b\n    :default\n    Ok Nil\n"
            match (parse src)
                (Error _)
                    ok false
                (Ok prog)
                    match (augment_tasks_ast prog)
                        (Ok _)
                            ok false
                        (Error msg)
                            ok (msg.includes? "multiple tasks marked :default (a and b)")

        test "load_tasks_ast reports missing file cleanly"
            match (load_tasks_ast "__missing_tasks_99999.x")
                (Ok _)
                    ok false
                (Error msg)
                    eq msg "lake: __missing_tasks_99999.x not found in current directory"

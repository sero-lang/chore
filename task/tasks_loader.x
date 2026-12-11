; AST loader, task auto-discovery, and macro-time runner used by the `lake` script.

import core/fs [exists? read_file]
import core/parser [parse]

anno is_deftask_head [Expr] Bool
defn is_deftask_head [node]
    match node
        (Symbol s)
            local [n (s.name)]
                or (= n "deftask") (n.ends_with? "/deftask")
        _
            false

anno is_meta_tag [Expr] Bool
defn is_meta_tag [node]
    match node
        (Keyword k)
            or (= k :doc) (or (= k :default) (or (= k :arg) (or (= k :kwarg) (= k :flag))))
        _
            false

anno has_default_clause [(List Expr)] Bool
defn has_default_clause [clauses]
    match clauses
        (list)
            false
        (list (list :default) .._)
            true
        (list (list :default (Bool b) .._) ..rest)
            if b
                true
                has_default_clause rest
        (list (list :default .._) .._)
            true
        (list (list head .._) ..rest)
            if (is_meta_tag head)
                has_default_clause rest
                false
        _
            false

;; Scans a parsed tasks.x `(do ...)` AST for `deftask` forms and appends a
;; `__lake_task/run_app` dispatch call wiring all discovered tasks and any `:default`.
anno augment_tasks_ast [(List Expr)] (Result (List Expr) Str)
defn augment_tasks_ast [prog]
    anno scan [(List Expr) (List Expr) (Option Str)] (Result (List Expr) Str)
    defn scan [forms task_syms def_name]
        match forms
            (list)
                let def_ast
                    match def_name
                        None
                            'None
                        (Some name)
                            `(Some ~name)
                let dispatch_form `(__lake_task/run_app (__lake_task/make_app "lake" "" ~def_ast [~..task_syms]))
                Ok (prog.concat (list dispatch_form))
            (list (list head (Symbol task_sym) ..body_clauses) ..rest)
                if (is_deftask_head head)
                    local [name_str (task_sym.name)
                           meta_sym (Symbol (concat "__task_" name_str))
                           next_syms (task_syms.concat (list meta_sym))]
                        if (has_default_clause body_clauses)
                            match def_name
                                None
                                    scan rest next_syms (Some name_str)
                                (Some prev)
                                    Error (format "lake: multiple tasks marked :default ({} and {})" prev name_str)
                            scan rest next_syms def_name
                    scan rest task_syms def_name
            (list _ ..rest)
                scan rest task_syms def_name

    scan (prog.rest) '() None

;; Reads and parses the tasks file at path and augments it with auto-discovered task dispatch.
anno load_tasks_ast [Str] (Result (List Expr) Str)
defn load_tasks_ast [path]
    if ((exists? path).not)
        Error (format "lake: {} not found in current directory" path)
        match (read_file path)
            (Error msg)
                Error (format "lake: cannot read {}: {}" path msg)
            (Ok src)
                match (parse src)
                    (Error msg)
                        Error msg
                    (Ok prog)
                        augment_tasks_ast prog

;; Prints an error message to stderr and exits the process with status code 1.
anno fail_and_exit [Str] Nil
defn fail_and_exit [msg]
    eprintln msg
    os/exit 1

;; Macro-time loader invoked by the `lake` executable script.
;; Reads, parses, and augments path during Phase 1 macro expansion, returning the
;; full `(do ...)` program AST directly (or a `fail_and_exit` call on error).
defmacro load_and_run [path]
    match (load_tasks_ast path)
        (Ok ast_prog)
            ast_prog
        (Error msg)
            `(~fail_and_exit ~msg)

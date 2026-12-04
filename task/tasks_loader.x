; AST loader & task auto-discovery used by the `lake` executable script.

import core/fs [exists? read_file]
import core/parser [parse]

struct LoadResult {
    :ok Bool
    :ast (List Expr)
    :err Str
}

anno is_deftask_head [Expr] Bool
defn is_deftask_head [node]
    match node
        (Symbol s)
            = s 'deftask
        ((List Expr) lst)
            and (= (car lst) '.) (= (car (cdr (cdr lst))) 'deftask)
        _
            false

anno is_meta_tag [Expr] Bool
defn is_meta_tag [node]
    match node
        (Keyword k)
            or (= k :doc) (or (= k :default) (or (= k :arg) (or (= k :kwarg) (= k :flag))))
        _
            false

anno is_default_truthy [Expr] Bool
defn is_default_truthy [arg]
    match arg
        Nil
            true
        (Bool b)
            b
        _
            true

anno has_default_clause [(List Expr)] Bool
defn has_default_clause [clauses]
    match (car clauses)
        Nil
            false
        ((List Expr) clause)
            let head (car clause)
            if (is_meta_tag head)
                if (and (= head :default) (is_default_truthy (car (cdr clause))))
                    true
                    has_default_clause (cdr clauses)
                false
        _
            false

anno augment_tasks_ast [(List Expr)] LoadResult
defn augment_tasks_ast [prog]
    anno scan [(List Expr) (List Expr) (Maybe Str)] LoadResult
    defn scan [forms task_syms def_name]
        match (car forms)
            Nil
                let dispatch_form `((. __lake_task run_app) ((. __lake_task make_app) "lake" "" ~def_name [~..task_syms]))
                LoadResult {:ok true :ast (append prog (list dispatch_form)) :err ""}
            ((List Expr) form)
                let rest (cdr forms)
                if (is_deftask_head (car form))
                    match (car (cdr form))
                        (Symbol task_sym)
                            let name_str (str task_sym)
                            let meta_sym (Symbol (concat "__task_" name_str))
                            let next_syms (append task_syms (list meta_sym))
                            if (has_default_clause (cdr (cdr form)))
                                match def_name
                                    Nil
                                        scan rest next_syms name_str
                                    prev
                                        LoadResult {
                                            :ok false
                                            :ast '()
                                            :err (concat "lake: multiple tasks marked :default (" prev " and " name_str ")")
                                        }
                                scan rest next_syms def_name
                        _
                            scan rest task_syms def_name
                    scan rest task_syms def_name
            _
                scan (cdr forms) task_syms def_name

    scan (cdr prog) '() nil

anno load_tasks_ast [Str] LoadResult
defn load_tasks_ast [path]
    if ((exists? path).not)
        LoadResult {:ok false :ast '() :err (concat "lake: " path " not found in current directory")}
        match (read_file path)
            (Err msg)
                LoadResult {:ok false :ast '() :err (concat "lake: cannot read " path ": " msg)}
            src
                match (parse src)
                    (Err msg)
                        LoadResult {:ok false :ast '() :err msg}
                    prog
                        augment_tasks_ast prog

anno fail_and_exit [Str] Nil
defn fail_and_exit [msg]
    os.eprintln msg
    os.exit 1

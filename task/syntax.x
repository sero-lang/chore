; Ergonomic `deftask` macro for lake task files.

defmacro deftask [name ..clauses]
    let lookup
        fn [self entries target]
            match (car entries)
                Nil
                    {:ok false :val nil}
                [k v]
                    if (= k target)
                        {:ok true :val v}
                        self self (cdr entries) target

    let classify_type
        fn [t]
            match t
                (Symbol s)
                    if (= s 'Str)
                        {:kind :str :type_name "Str" :anno 'Str :variadic false :repeatable false :optional false}
                        if (= s 'Int)
                            {:kind :int :type_name "Int" :anno 'Int :variadic false :repeatable false :optional false}
                            {:kind :unknown :type_name (str s) :anno t :variadic false :repeatable false :optional false}
                ((List Any) lst)
                    let head (car lst)
                    let inner (car (cdr lst))
                    if (= head 'Maybe)
                        if (= inner 'Str)
                            {:kind :maybe_str :type_name "(Maybe Str)" :anno `(~Maybe Str) :variadic false :repeatable false :optional true}
                            if (= inner 'Int)
                                {:kind :maybe_int :type_name "(Maybe Int)" :anno `(~Maybe Int) :variadic false :repeatable false :optional true}
                                {:kind :unknown :type_name (str lst) :anno t :variadic false :repeatable false :optional true}
                        if (= head 'Vec)
                            if (= inner 'Str)
                                {:kind :vec_str :type_name "(Vec Str)" :anno '(Vec Str) :variadic true :repeatable true :optional true}
                                if (= inner 'Int)
                                    {:kind :vec_int :type_name "(Vec Int)" :anno '(Vec Int) :variadic true :repeatable true :optional true}
                                    {:kind :unknown :type_name (str lst) :anno t :variadic false :repeatable false :optional false}
                            {:kind :unknown :type_name (str lst) :anno t :variadic false :repeatable false :optional false}
                _
                    {:kind :unknown :type_name (str t) :anno t :variadic false :repeatable false :optional false}

    let is_meta_clause
        fn [node]
            match node
                ((List Any) lst)
                    let h (car lst)
                    or (= h :doc) (or (= h :default) (or (= h :arg) (or (= h :kwarg) (= h :flag))))
                _
                    false

    let in_sym (gensym "in")

    let parse_clauses
        fn [self rest doc_expr arg_idx param_syms param_types arg_specs kwarg_specs flag_specs steps]
            match (car rest)
                Nil
                    {:doc doc_expr
                    ,:param_syms param_syms
                    ,:param_types param_types
                    ,:arg_specs arg_specs
                    ,:kwarg_specs kwarg_specs
                    ,:flag_specs flag_specs
                    ,:steps steps
                    ,:body '()
                    }
                clause
                    if (is_meta_clause clause)
                        do
                            let tag (car clause)
                            let cargs (cdr clause)
                            let tail (cdr rest)
                            if (= tag :doc)
                                self self tail (car cargs) arg_idx param_syms param_types arg_specs kwarg_specs flag_specs steps
                                if (= tag :default)
                                    self self tail doc_expr arg_idx param_syms param_types arg_specs kwarg_specs flag_specs steps
                                    if (= tag :arg)
                                        do
                                            let var_sym (car cargs)
                                            let type_expr (car (cdr cargs))
                                            let third (car (cdr (cdr cargs)))
                                            let var_name (str var_sym)
                                            let tinfo (classify_type type_expr)
                                            let info
                                                match third
                                                    Nil
                                                        {:desc "" :has_def false :def nil}
                                                    (Struct opts)
                                                        let es (opts.entries)
                                                        let d_res (lookup lookup es :desc)
                                                        let def_res (lookup lookup es :default)
                                                        {:desc (if (d_res :ok) (d_res :val) "")
                                                        ,:has_def (def_res :ok)
                                                        ,:def (def_res :val)
                                                        }
                                                    other
                                                        {:desc other :has_def false :def nil}
                                            let desc_expr (info :desc)
                                            let has_def (info :has_def)
                                            let def_expr (info :def)
                                            let kind (tinfo :kind)
                                            let required (and ((tinfo :optional).not) (has_def.not))
                                            let def_doc (if has_def `(~str ~def_expr) nil)
                                            let decoder
                                                if (= kind :str)
                                                    if has_def
                                                        `(~arg_str_default ~in_sym ~arg_idx ~var_name ~def_expr)
                                                        `(~arg_str ~in_sym ~arg_idx ~var_name)
                                                    if (= kind :int)
                                                        if has_def
                                                            `(~arg_int_default ~in_sym ~arg_idx ~var_name ~def_expr)
                                                            `(~arg_int ~in_sym ~arg_idx ~var_name)
                                                        if (= kind :maybe_str)
                                                            `(~arg_maybe_str ~in_sym ~arg_idx)
                                                            if (= kind :maybe_int)
                                                                `(~arg_maybe_int ~in_sym ~arg_idx ~var_name)
                                                                if (= kind :vec_str)
                                                                    `(~arg_vec_str ~in_sym ~arg_idx)
                                                                    `(~arg_vec_int ~in_sym ~arg_idx ~var_name)
                                            let spec_ast
                                                `(~make_arg_spec ~var_name ~(tinfo :type_name) ~desc_expr ~required ~def_doc ~(tinfo :variadic))
                                            let val_sym (gensym var_name)
                                            let step_rec {:mode :decode :val_sym val_sym :expr decoder}
                                            self self tail doc_expr (+ arg_idx 1)
                                                , (append param_syms (list var_sym))
                                                , (append param_types (list (tinfo :anno)))
                                                , (append arg_specs (list spec_ast))
                                                , kwarg_specs
                                                , flag_specs
                                                , (append steps (list step_rec))
                                        if (= tag :kwarg)
                                            do
                                                let var_sym (car cargs)
                                                let type_expr (car (cdr cargs))
                                                let opts_node (car (cdr (cdr cargs)))
                                                let var_name (str var_sym)
                                                let tinfo (classify_type type_expr)
                                                let es
                                                    match opts_node
                                                        (Struct opts)
                                                            opts.entries
                                                        _
                                                            '()
                                                let long_res (lookup lookup es :long)
                                                let short_res (lookup lookup es :short)
                                                let desc_res (lookup lookup es :desc)
                                                let def_res (lookup lookup es :default)
                                                let has_long (long_res :ok)
                                                let long_val (long_res :val)
                                                let has_short (short_res :ok)
                                                let short_val (short_res :val)
                                                let has_def (def_res :ok)
                                                let def_expr (def_res :val)
                                                let long_expr (if has_long long_val nil)
                                                let short_expr (if has_short short_val nil)
                                                let desc_expr (if (desc_res :ok) (desc_res :val) "")
                                                let label_str
                                                    if (and has_long ((= long_val nil).not))
                                                        concat "--" (str long_val)
                                                        if (and has_short ((= short_val nil).not))
                                                            concat "-" (str short_val)
                                                            concat "--" var_name
                                                let kind (tinfo :kind)
                                                let required (and ((tinfo :optional).not) (has_def.not))
                                                let def_doc (if has_def `(~str ~def_expr) nil)
                                                let decoder
                                                    if (= kind :str)
                                                        if has_def
                                                            `(~kwarg_str_default ~in_sym ~var_name ~def_expr)
                                                            `(~kwarg_str ~in_sym ~var_name ~label_str)
                                                        if (= kind :int)
                                                            if has_def
                                                                `(~kwarg_int_default ~in_sym ~var_name ~label_str ~def_expr)
                                                                `(~kwarg_int ~in_sym ~var_name ~label_str)
                                                            if (= kind :maybe_str)
                                                                `(~kwarg_maybe_str ~in_sym ~var_name)
                                                                if (= kind :maybe_int)
                                                                    `(~kwarg_maybe_int ~in_sym ~var_name ~label_str)
                                                                    if (= kind :vec_str)
                                                                        `(~kwarg_vec_str ~in_sym ~var_name)
                                                                        `(~kwarg_vec_int ~in_sym ~var_name ~label_str)
                                                let spec_ast
                                                    `(~make_kwarg_spec ~var_name ~(tinfo :type_name) ~long_expr ~short_expr ~desc_expr ~required ~def_doc ~(tinfo :repeatable))
                                                let val_sym (gensym var_name)
                                                let step_rec {:mode :decode :val_sym val_sym :expr decoder}
                                                self self tail doc_expr arg_idx
                                                    , (append param_syms (list var_sym))
                                                    , (append param_types (list (tinfo :anno)))
                                                    , arg_specs
                                                    , (append kwarg_specs (list spec_ast))
                                                    , flag_specs
                                                    , (append steps (list step_rec))
                                            do
                                                ; :flag
                                                let var_sym (car cargs)
                                                let opts_node (car (cdr cargs))
                                                let var_name (str var_sym)
                                                let es
                                                    match opts_node
                                                        (Struct opts)
                                                            opts.entries
                                                        _
                                                            '()
                                                let long_res (lookup lookup es :long)
                                                let short_res (lookup lookup es :short)
                                                let desc_res (lookup lookup es :desc)
                                                let long_expr (if (long_res :ok) (long_res :val) nil)
                                                let short_expr (if (short_res :ok) (short_res :val) nil)
                                                let desc_expr (if (desc_res :ok) (desc_res :val) "")
                                                let spec_ast
                                                    `(~make_flag_spec ~var_name ~long_expr ~short_expr ~desc_expr)
                                                let val_sym (gensym var_name)
                                                let step_rec {:mode :flag :val_sym val_sym :expr `(~flag_bool ~in_sym ~var_name)}
                                                self self tail doc_expr arg_idx
                                                    , (append param_syms (list var_sym))
                                                    , (append param_types (list 'Bool))
                                                    , arg_specs
                                                    , kwarg_specs
                                                    , (append flag_specs (list spec_ast))
                                                    , (append steps (list step_rec))
                        {:doc doc_expr
                        ,:param_syms param_syms
                        ,:param_types param_types
                        ,:arg_specs arg_specs
                        ,:kwarg_specs kwarg_specs
                        ,:flag_specs flag_specs
                        ,:steps steps
                        ,:body rest
                        }

    let parsed (parse_clauses parse_clauses clauses "" 0 '() '() '() '() '() '())
    let doc_expr (parsed :doc)
    let param_syms (parsed :param_syms)
    let param_types (parsed :param_types)
    let arg_specs (parsed :arg_specs)
    let kwarg_specs (parsed :kwarg_specs)
    let flag_specs (parsed :flag_specs)
    let steps (parsed :steps)
    let body (parsed :body)
    let final_body
        match (car body)
            Nil
                '(nil)
            _
                body

    let collect_val_syms
        fn [self st]
            match (car st)
                Nil
                    '()
                s
                    cons (s :val_sym) (self self (cdr st))

    let val_syms (collect_val_syms collect_val_syms steps)
    let body_fn_sym (gensym "task_body")
    let inner_call `(~wrap_task_result (~body_fn_sym ~..val_syms))

    let build_invoke_body
        fn [self st]
            match (car st)
                Nil
                    inner_call
                s
                    let next_expr (self self (cdr st))
                    let vsym (s :val_sym)
                    let dexpr (s :expr)
                    if (= (s :mode) :flag)
                        `(do (let ~vsym ~dexpr) ~next_expr)
                        `(~bind_decode ~dexpr (fn [~vsym] ~next_expr))

    let invoke_body (build_invoke_body build_invoke_body steps)
    let name_str (str name)
    let meta_sym (Symbol (concat "__task_" name_str))

    `(let ~meta_sym
        (~make_task ~name_str ~doc_expr [~..arg_specs] [~..kwarg_specs] [~..flag_specs]
            (fn [~in_sym]
                (anno ~body_fn_sym [~..param_types] ~TaskResult)
                (defn ~body_fn_sym [~..param_syms] ~..final_body)
                ~invoke_body)))

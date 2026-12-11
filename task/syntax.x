; Ergonomic `deftask` macro for lake task files.

;; Defines a typed CLI task bound to `__task_<name>` with optional `:doc`, `:default`,
;; `:arg`, `:kwarg`, and `:flag` clauses followed by a body returning `(Result Nil Str)`.
defmacro deftask [name ..clauses]
    anno lookup_entry [(List [Keyword Expr]) Keyword] (Option Expr)
    defn lookup_entry [entries target]
        match entries
            (list)
                None
            (list [k v] ..rest)
                if (= k target)
                    Some v
                    lookup_entry rest target
            (list _ ..rest)
                lookup_entry rest target

    anno opt_str_ast [(Option Expr)] Expr
    defn opt_str_ast [opt_val]
        match opt_val
            None
                'None
            (Some v)
                if (= v Nil)
                    'None
                    `(Some ~v)

    anno def_doc_ast [(Option Expr)] Expr
    defn def_doc_ast [def_opt]
        match def_opt
            None
                'None
            (Some def_expr)
                `(Some ((. ToStr to_str) ~def_expr))

    anno extract_opts [(List Expr)] (List [Keyword Expr])
    defn extract_opts [extra]
        match extra
            (list (Struct opts) .._)
                opts.entries
            _
                '()

    anno classify_type [Expr] {:kind Keyword :type_name Str :anno Expr :variadic Bool :repeatable Bool :optional Bool}
    defn classify_type [t]
        match t
            'Str
                {:kind :str :type_name "Str" :anno 'Str :variadic false :repeatable false :optional false}
            'Int
                {:kind :int :type_name "Int" :anno 'Int :variadic false :repeatable false :optional false}
            (list 'Option 'Str)
                {:kind :option_str :type_name "(Option Str)" :anno '(Option Str) :variadic false :repeatable false :optional true}
            (list 'Option 'Int)
                {:kind :option_int :type_name "(Option Int)" :anno '(Option Int) :variadic false :repeatable false :optional true}
            (list 'Vec 'Str)
                {:kind :vec_str :type_name "(Vec Str)" :anno '(Vec Str) :variadic true :repeatable true :optional true}
            (list 'Vec 'Int)
                {:kind :vec_int :type_name "(Vec Int)" :anno '(Vec Int) :variadic true :repeatable true :optional true}
            _
                {:kind :unknown :type_name (t.to_str) :anno t :variadic false :repeatable false :optional false}

    anno is_meta_clause [Expr] Bool
    defn is_meta_clause [node]
        match node
            (list h .._)
                or (= h :doc) (or (= h :default) (or (= h :arg) (or (= h :kwarg) (= h :flag))))
            _
                false

    let in_sym (gensym "in")

    anno arg_decoder [Keyword Int Str (Option Expr)] Expr
    defn arg_decoder [kind arg_idx var_name def_opt]
        cond
            (= kind :str)
                match def_opt
                    (Some def_expr)
                        `(~arg_str_default ~in_sym ~arg_idx ~var_name ~def_expr)
                    None
                        `(~arg_str ~in_sym ~arg_idx ~var_name)
            (= kind :int)
                match def_opt
                    (Some def_expr)
                        `(~arg_int_default ~in_sym ~arg_idx ~var_name ~def_expr)
                    None
                        `(~arg_int ~in_sym ~arg_idx ~var_name)
            (= kind :option_str)
                `(~arg_option_str ~in_sym ~arg_idx)
            (= kind :option_int)
                `(~arg_option_int ~in_sym ~arg_idx ~var_name)
            (= kind :vec_str)
                `(~arg_vec_str ~in_sym ~arg_idx)
            else
                `(~arg_vec_int ~in_sym ~arg_idx ~var_name)

    anno kwarg_decoder [Keyword Str Str (Option Expr)] Expr
    defn kwarg_decoder [kind var_name label_str def_opt]
        cond
            (= kind :str)
                match def_opt
                    (Some def_expr)
                        `(~kwarg_str_default ~in_sym ~var_name ~def_expr)
                    None
                        `(~kwarg_str ~in_sym ~var_name ~label_str)
            (= kind :int)
                match def_opt
                    (Some def_expr)
                        `(~kwarg_int_default ~in_sym ~var_name ~label_str ~def_expr)
                    None
                        `(~kwarg_int ~in_sym ~var_name ~label_str)
            (= kind :option_str)
                `(~kwarg_option_str ~in_sym ~var_name)
            (= kind :option_int)
                `(~kwarg_option_int ~in_sym ~var_name ~label_str)
            (= kind :vec_str)
                `(~kwarg_vec_str ~in_sym ~var_name)
            else
                `(~kwarg_vec_int ~in_sym ~var_name ~label_str)

    anno kwarg_label [(Option Expr) (Option Expr) Str] Str
    defn kwarg_label [long_opt short_opt var_name]
        match long_opt
            (Some (Str l))
                format "--{}" l
            _
                match short_opt
                    (Some (Str s))
                        format "-{}" s
                    _
                        format "--{}" var_name

    anno parse_clauses [(List Expr) Expr Int (Vec Expr) (Vec Expr) (Vec Expr) (Vec Expr) (Vec Expr) (Vec {:mode Keyword :val_sym Symbol :expr Expr})] {:doc Expr :param_syms (Vec Expr) :param_types (Vec Expr) :arg_specs (Vec Expr) :kwarg_specs (Vec Expr) :flag_specs (Vec Expr) :steps (Vec {:mode Keyword :val_sym Symbol :expr Expr}) :body (List Expr)}
    defn parse_clauses [rest doc_expr arg_idx param_syms param_types arg_specs kwarg_specs flag_specs steps]
        match rest
            (list)
                {:doc doc_expr
                 :param_syms param_syms
                 :param_types param_types
                 :arg_specs arg_specs
                 :kwarg_specs kwarg_specs
                 :flag_specs flag_specs
                 :steps steps
                 :body '()}
            (list clause ..tail)
                if (is_meta_clause clause)
                    match clause
                        (list :doc new_doc .._)
                            parse_clauses tail new_doc arg_idx param_syms param_types arg_specs kwarg_specs flag_specs steps
                        (list :default .._)
                            parse_clauses tail doc_expr arg_idx param_syms param_types arg_specs kwarg_specs flag_specs steps
                        (list :arg var_sym type_expr ..extra)
                            let var_name (var_sym.name)
                            let tinfo (classify_type type_expr)
                            let info
                                match extra
                                    (list)
                                        {:desc "" :def_opt None}
                                    (list (Struct opts) .._)
                                        local [es (opts.entries)]
                                            {:desc ((lookup_entry es :desc).unwrap_or "")
                                             :def_opt (lookup_entry es :default)}
                                    (list other .._)
                                        {:desc other :def_opt None}
                            let desc_expr (info :desc)
                            let def_opt (info :def_opt)
                            let required (and ((tinfo :optional).not) ((def_opt.some?).not))
                            let def_doc (def_doc_ast def_opt)
                            let decoder (arg_decoder (tinfo :kind) arg_idx var_name def_opt)
                            let spec_ast `(~make_arg_spec ~var_name ~(tinfo :type_name) ~desc_expr ~required ~def_doc ~(tinfo :variadic))
                            let val_sym (gensym var_name)
                            let step_rec {:mode :decode :val_sym val_sym :expr decoder}
                            parse_clauses tail doc_expr (+ arg_idx 1)
                                , (param_syms.conj var_sym)
                                , (param_types.conj (tinfo :anno))
                                , (arg_specs.conj spec_ast)
                                , kwarg_specs
                                , flag_specs
                                , (steps.conj step_rec)
                        (list :kwarg var_sym type_expr ..extra)
                            let var_name (var_sym.name)
                            let tinfo (classify_type type_expr)
                            let es (extract_opts extra)
                            let long_opt (lookup_entry es :long)
                            let short_opt (lookup_entry es :short)
                            let desc_expr ((lookup_entry es :desc).unwrap_or "")
                            let def_opt (lookup_entry es :default)
                            let long_expr (opt_str_ast long_opt)
                            let short_expr (opt_str_ast short_opt)
                            let label_str (kwarg_label long_opt short_opt var_name)
                            let required (and ((tinfo :optional).not) ((def_opt.some?).not))
                            let def_doc (def_doc_ast def_opt)
                            let decoder (kwarg_decoder (tinfo :kind) var_name label_str def_opt)
                            let spec_ast `(~make_kwarg_spec ~var_name ~(tinfo :type_name) ~long_expr ~short_expr ~desc_expr ~required ~def_doc ~(tinfo :repeatable))
                            let val_sym (gensym var_name)
                            let step_rec {:mode :decode :val_sym val_sym :expr decoder}
                            parse_clauses tail doc_expr arg_idx
                                , (param_syms.conj var_sym)
                                , (param_types.conj (tinfo :anno))
                                , arg_specs
                                , (kwarg_specs.conj spec_ast)
                                , flag_specs
                                , (steps.conj step_rec)
                        (list :flag var_sym ..extra)
                            let var_name (var_sym.name)
                            let es (extract_opts extra)
                            let long_expr (opt_str_ast (lookup_entry es :long))
                            let short_expr (opt_str_ast (lookup_entry es :short))
                            let desc_expr ((lookup_entry es :desc).unwrap_or "")
                            let spec_ast `(~make_flag_spec ~var_name ~long_expr ~short_expr ~desc_expr)
                            let val_sym (gensym var_name)
                            let step_rec {:mode :flag :val_sym val_sym :expr `(~flag_bool ~in_sym ~var_name)}
                            parse_clauses tail doc_expr arg_idx
                                , (param_syms.conj var_sym)
                                , (param_types.conj 'Bool)
                                , arg_specs
                                , kwarg_specs
                                , (flag_specs.conj spec_ast)
                                , (steps.conj step_rec)
                        _
                            parse_clauses tail doc_expr arg_idx param_syms param_types arg_specs kwarg_specs flag_specs steps
                    {:doc doc_expr
                     :param_syms param_syms
                     :param_types param_types
                     :arg_specs arg_specs
                     :kwarg_specs kwarg_specs
                     :flag_specs flag_specs
                     :steps steps
                     :body rest}

    let parsed (parse_clauses clauses "" 0 [] [] [] [] [] [])
    let doc_expr (parsed :doc)
    let param_syms ((parsed :param_syms).to_list)
    let param_types ((parsed :param_types).to_list)
    let arg_specs ((parsed :arg_specs).to_list)
    let kwarg_specs ((parsed :kwarg_specs).to_list)
    let flag_specs ((parsed :flag_specs).to_list)
    let steps ((parsed :steps).to_list)
    let body (parsed :body)
    let final_body
        if (body.empty?)
            '((Ok Nil))
            body

    let val_syms (steps.map (fn [s] (s :val_sym)))
    let body_fn_sym (gensym "task_body")
    let inner_call `(~wrap_task_result (~body_fn_sym ~..val_syms))

    anno build_invoke_body [(List {:mode Keyword :val_sym Symbol :expr Expr})] Expr
    defn build_invoke_body [st]
        match st
            (list)
                inner_call
            (list s ..rest)
                let next_expr (build_invoke_body rest)
                let vsym (s :val_sym)
                let dexpr (s :expr)
                if (= (s :mode) :flag)
                    `(local [~vsym ~dexpr] ~next_expr)
                    `(~bind_decode ~dexpr (fn [~vsym] ~next_expr))

    let invoke_body (build_invoke_body steps)
    let name_str (name.name)
    let meta_sym (Symbol (concat "__task_" name_str))

    `(let ~meta_sym
        (~make_task ~name_str ~doc_expr [~..arg_specs] [~..kwarg_specs] [~..flag_specs]
            (fn [~in_sym]
                (anno ~body_fn_sym [~..param_types] ~TaskResult)
                (defn ~body_fn_sym [~..param_syms] ~..final_body)
                ~invoke_body)))

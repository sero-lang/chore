; Schema-aware CLI argv parser and typed parameter decoders for lake.

anno usage_failure [Str] TaskFailure
defn usage_failure [msg]
    TaskFailure {:kind UsageFailure :message msg}

anno starts_with_digit? [Str] Bool
defn starts_with_digit? [s]
    match (s.subs 0 1)
        None
            false
        (Some ch)
            (ch.parse_int).some?

anno find_kwarg_by_long [(Vec KwargSpec) Str] (Option KwargSpec)
defn find_kwarg_by_long [specs target]
    anno go [Int] (Option KwargSpec)
    defn go [i]
        match (specs.nth i)
            None
                None
            (Some spec)
                match (spec :long)
                    (Some l)
                        if (= l target)
                            Some spec
                            go (i.+ 1)
                    None
                        go (i.+ 1)
    go 0

anno find_kwarg_by_short [(Vec KwargSpec) Str] (Option KwargSpec)
defn find_kwarg_by_short [specs target]
    anno go [Int] (Option KwargSpec)
    defn go [i]
        match (specs.nth i)
            None
                None
            (Some spec)
                match (spec :short)
                    (Some s)
                        if (= s target)
                            Some spec
                            go (i.+ 1)
                    None
                        go (i.+ 1)
    go 0

anno find_flag_by_long [(Vec FlagSpec) Str] (Option FlagSpec)
defn find_flag_by_long [specs target]
    anno go [Int] (Option FlagSpec)
    defn go [i]
        match (specs.nth i)
            None
                None
            (Some spec)
                match (spec :long)
                    (Some l)
                        if (= l target)
                            Some spec
                            go (i.+ 1)
                    None
                        go (i.+ 1)
    go 0

anno find_flag_by_short [(Vec FlagSpec) Str] (Option FlagSpec)
defn find_flag_by_short [specs target]
    anno go [Int] (Option FlagSpec)
    defn go [i]
        match (specs.nth i)
            None
                None
            (Some spec)
                match (spec :short)
                    (Some s)
                        if (= s target)
                            Some spec
                            go (i.+ 1)
                    None
                        go (i.+ 1)
    go 0

anno has_variadic_arg? [(Vec ArgSpec)] Bool
defn has_variadic_arg? [specs]
    specs.reduce false (fn [acc spec] (or acc (spec :variadic)))

;; Parses task-specific argv tokens against task's arg, kwarg, and flag schemas.
anno parse_task_argv [Task (Vec Str)] (Result ParseOutcome TaskFailure)
defn parse_task_argv [task raw]
    let arg_specs (task :args)
    let kw_specs (task :kwargs)
    let fl_specs (task :flags)

    anno parse_cluster [Str Int (Vec Str)] (Result (Vec Str) TaskFailure)
    defn parse_cluster [s j acc]
        match (s.subs j (j.+ 1))
            None
                Ok acc
            (Some ch)
                match (find_flag_by_short fl_specs ch)
                    None
                        match (find_kwarg_by_short kw_specs ch)
                            None
                                Error (usage_failure (format "unknown option: -{}" ch))
                            (Some _)
                                Error (usage_failure (format "option -{} requires a value and cannot be clustered" ch))
                    (Some spec)
                        parse_cluster s (j.+ 1) (acc.conj (spec :name))

    anno finish [(Vec Str) (Vec [Str Str]) (Vec Str)] (Result ParseOutcome TaskFailure)
    defn finish [pos kw fl]
        if (and ((has_variadic_arg? arg_specs).not) ((pos.count).> (arg_specs.count)))
            match (pos.nth (arg_specs.count))
                None
                    Error (usage_failure "too many arguments")
                (Some extra)
                    Error (usage_failure (format "unexpected argument: {}" extra))
            Ok (Parsed (ParsedInput {:args pos :kwargs kw :flags fl}))

    anno step [Int (Vec Str) (Vec [Str Str]) (Vec Str)] (Result ParseOutcome TaskFailure)
    defn step [i pos kw fl]
        match (raw.nth i)
            None
                finish pos kw fl
            (Some tok)
                cond
                    (= tok "--")
                        finish (pos.concat (raw.drop (i.+ 1))) kw fl
                    (or (= tok "--help") (= tok "-h"))
                        Ok HelpRequested
                    (tok.starts_with? "--")
                        local [long_rest (tok.trim_prefix "--")]
                            match (long_rest.split_once "=")
                                None
                                    match (find_flag_by_long fl_specs long_rest)
                                        None
                                            match (find_kwarg_by_long kw_specs long_rest)
                                                None
                                                    Error (usage_failure (format "unknown option: --{}" long_rest))
                                                (Some spec)
                                                    match (raw.nth (i.+ 1))
                                                        None
                                                            Error (usage_failure (format "option --{} requires a value" long_rest))
                                                        (Some v)
                                                            step (i.+ 2) pos (kw.conj [(spec :name) v]) fl
                                        (Some spec)
                                            step (i.+ 1) pos kw (fl.conj (spec :name))
                                (Some [k v])
                                    match (find_kwarg_by_long kw_specs k)
                                        None
                                            match (find_flag_by_long fl_specs k)
                                                None
                                                    Error (usage_failure (format "unknown option: --{}" k))
                                                (Some _)
                                                    Error (usage_failure (format "flag --{} does not take a value" k))
                                        (Some spec)
                                            step (i.+ 1) pos (kw.conj [(spec :name) v]) fl
                    (and (tok.starts_with? "-") ((= tok "-").not))
                        local [short_rest (tok.trim_prefix "-")]
                            if (starts_with_digit? short_rest)
                                step (i.+ 1) (pos.conj tok) kw fl
                                match (short_rest.split_once "=")
                                    None
                                        if (= (short_rest.count) 1)
                                            match (find_flag_by_short fl_specs short_rest)
                                                None
                                                    match (find_kwarg_by_short kw_specs short_rest)
                                                        None
                                                            Error (usage_failure (format "unknown option: -{}" short_rest))
                                                        (Some spec)
                                                            match (raw.nth (i.+ 1))
                                                                None
                                                                    Error (usage_failure (format "option -{} requires a value" short_rest))
                                                                (Some v)
                                                                    step (i.+ 2) pos (kw.conj [(spec :name) v]) fl
                                                (Some spec)
                                                    step (i.+ 1) pos kw (fl.conj (spec :name))
                                            match (parse_cluster short_rest 0 fl)
                                                (Error e)
                                                    Error e
                                                (Ok new_fl)
                                                    step (i.+ 1) pos kw new_fl
                                    (Some [k v])
                                        match (find_kwarg_by_short kw_specs k)
                                            None
                                                match (find_flag_by_short fl_specs k)
                                                    None
                                                        Error (usage_failure (format "unknown option: -{}" k))
                                                    (Some _)
                                                        Error (usage_failure (format "flag -{} does not take a value" k))
                                            (Some spec)
                                                step (i.+ 1) pos (kw.conj [(spec :name) v]) fl
                    else
                        step (i.+ 1) (pos.conj tok) kw fl

    step 0 [] [] []

; --- Typed parameter decoders ---

anno lookup_kwarg_last [(Vec [Str Str]) Str] (Option Str)
defn lookup_kwarg_last [items key]
    items.reduce None
        fn [acc [k v]]
            if (= k key)
                Some v
                acc

anno lookup_kwarg_all [(Vec [Str Str]) Str] (Vec Str)
defn lookup_kwarg_all [items key]
    (items.filter (fn [[k _]] (= k key))).map (fn [[_ v]] v)

anno parse_int_vec [(Vec Str) Str] (Result (Vec Int) TaskFailure)
defn parse_int_vec [xs label]
    anno go [Int (Vec Int)] (Result (Vec Int) TaskFailure)
    defn go [i acc]
        match (xs.nth i)
            None
                Ok acc
            (Some raw)
                match (raw.parse_int)
                    None
                        Error (usage_failure (format "invalid Int for {}: \"{}\"" label raw))
                    (Some n)
                        go (i.+ 1) (acc.conj n)
    go 0 []

anno arg_str [ParsedInput Int Str] (Result Str TaskFailure)
defn arg_str [input idx name]
    match ((input :args).nth idx)
        None
            Error (usage_failure (format "missing required argument <{}>" name))
        (Some v)
            Ok v

anno arg_str_default [ParsedInput Int Str Str] (Result Str TaskFailure)
defn arg_str_default [input idx _ def_val]
    Ok (((input :args).nth idx).unwrap_or def_val)

anno arg_int [ParsedInput Int Str] (Result Int TaskFailure)
defn arg_int [input idx name]
    match ((input :args).nth idx)
        None
            Error (usage_failure (format "missing required argument <{}>" name))
        (Some raw)
            match (raw.parse_int)
                None
                    Error (usage_failure (format "invalid Int for <{}>: \"{}\"" name raw))
                (Some n)
                    Ok n

anno arg_int_default [ParsedInput Int Str Int] (Result Int TaskFailure)
defn arg_int_default [input idx name def_val]
    match ((input :args).nth idx)
        None
            Ok def_val
        (Some raw)
            match (raw.parse_int)
                None
                    Error (usage_failure (format "invalid Int for <{}>: \"{}\"" name raw))
                (Some n)
                    Ok n

anno arg_option_str [ParsedInput Int] (Result (Option Str) TaskFailure)
defn arg_option_str [input idx]
    Ok ((input :args).nth idx)

anno arg_option_int [ParsedInput Int Str] (Result (Option Int) TaskFailure)
defn arg_option_int [input idx name]
    match ((input :args).nth idx)
        None
            Ok None
        (Some raw)
            match (raw.parse_int)
                None
                    Error (usage_failure (format "invalid Int for <{}>: \"{}\"" name raw))
                (Some n)
                    Ok (Some n)

anno arg_vec_str [ParsedInput Int] (Result (Vec Str) TaskFailure)
defn arg_vec_str [input idx]
    Ok ((input :args).drop idx)

anno arg_vec_int [ParsedInput Int Str] (Result (Vec Int) TaskFailure)
defn arg_vec_int [input idx name]
    parse_int_vec ((input :args).drop idx) (format "<{}>" name)

anno kwarg_str [ParsedInput Str Str] (Result Str TaskFailure)
defn kwarg_str [input key label]
    match (lookup_kwarg_last (input :kwargs) key)
        None
            Error (usage_failure (format "missing required option {}" label))
        (Some v)
            Ok v

anno kwarg_str_default [ParsedInput Str Str] (Result Str TaskFailure)
defn kwarg_str_default [input key def_val]
    Ok ((lookup_kwarg_last (input :kwargs) key).unwrap_or def_val)

anno kwarg_int [ParsedInput Str Str] (Result Int TaskFailure)
defn kwarg_int [input key label]
    match (lookup_kwarg_last (input :kwargs) key)
        None
            Error (usage_failure (format "missing required option {}" label))
        (Some raw)
            match (raw.parse_int)
                None
                    Error (usage_failure (format "invalid Int for {}: \"{}\"" label raw))
                (Some n)
                    Ok n

anno kwarg_int_default [ParsedInput Str Str Int] (Result Int TaskFailure)
defn kwarg_int_default [input key label def_val]
    match (lookup_kwarg_last (input :kwargs) key)
        None
            Ok def_val
        (Some raw)
            match (raw.parse_int)
                None
                    Error (usage_failure (format "invalid Int for {}: \"{}\"" label raw))
                (Some n)
                    Ok n

anno kwarg_option_str [ParsedInput Str] (Result (Option Str) TaskFailure)
defn kwarg_option_str [input key]
    Ok (lookup_kwarg_last (input :kwargs) key)

anno kwarg_option_int [ParsedInput Str Str] (Result (Option Int) TaskFailure)
defn kwarg_option_int [input key label]
    match (lookup_kwarg_last (input :kwargs) key)
        None
            Ok None
        (Some raw)
            match (raw.parse_int)
                None
                    Error (usage_failure (format "invalid Int for {}: \"{}\"" label raw))
                (Some n)
                    Ok (Some n)

anno kwarg_vec_str [ParsedInput Str] (Result (Vec Str) TaskFailure)
defn kwarg_vec_str [input key]
    Ok (lookup_kwarg_all (input :kwargs) key)

anno kwarg_vec_int [ParsedInput Str Str] (Result (Vec Int) TaskFailure)
defn kwarg_vec_int [input key label]
    parse_int_vec (lookup_kwarg_all (input :kwargs) key) label

anno flag_bool [ParsedInput Str] Bool
defn flag_bool [input key]
    (input :flags).reduce false (fn [acc item] (or acc (= item key)))

anno bind_decode [(Result a TaskFailure) (Fn [a] (Result Nil TaskFailure))] (Result Nil TaskFailure)
defn bind_decode [res cont]
    match res
        (Error e)
            Error e
        (Ok val)
            cont val

anno wrap_task_result [TaskResult] (Result Nil TaskFailure)
defn wrap_task_result [res]
    match res
        (Error msg)
            Error (TaskFailure {:kind RuntimeFailure :message msg})
        (Ok _)
            Ok Nil

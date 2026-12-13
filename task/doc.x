; Automatic documentation formatters for lake (--help, --list, help <task>).

anno repeat_spaces [Int] Str
defn repeat_spaces [n]
    anno go [Int Str] Str
    defn go [rem acc]
        if (rem.<= 0)
            acc
            go (rem.- 1) (acc.concat " ")
    go n ""

anno pad_right [Str Int] Str
defn pad_right [s width]
    local [diff (width.- (s.count))]
        if (diff.<= 0)
            s
            s.concat (repeat_spaces diff)

anno app_display_name [App] Str
defn app_display_name [app]
    local [name (app :name)]
        if (name.empty?)
            "lake"
            name

anno format_flag_names [(Option Str) (Option Str)] Str
defn format_flag_names [short_name long_name]
    match [short_name long_name]
        [None None]
            ""
        [None (Some l)]
            format "--{}" l
        [(Some s) None]
            format "-{}" s
        [(Some s) (Some l)]
            format "-{}, --{}" s l

anno max_task_name_width [(Vec Task)] Int
defn max_task_name_width [ts]
    ts.reduce 0
        fn [best t]
            local [w ((t :name).count)]
                if (w.> best) w best

;; Formats an aligned list of all tasks in app, annotating the :default task.
anno format_list [App] Str
defn format_list [app]
    let ts (app :tasks)
    let def_name (app :default)
    let width ((max_task_name_width ts).+ 4)
    ts.reduce ""
        fn [acc t]
            let is_def
                match def_name
                    None
                        false
                    (Some d)
                        = d (t :name)
            let doc_str (t :doc)
            let suffix
                if is_def
                    if (doc_str.empty?)
                        "(default)"
                        format "{} (default)" doc_str
                    doc_str
            let line
                if (suffix.empty?)
                    format "  {}\n" (t :name)
                    format "  {}{}\n" (pad_right (t :name) width) suffix
            acc.concat line

;; Formats the top-level application help text (--help / -h).
anno format_help [App] Str
defn format_help [app]
    let desc (app :desc)
    let header (if (desc.empty?) "" (format "{}\n\n" desc))
    let usage (format "Usage:\n  {} <task> [args...] [options...]\n\n" (app_display_name app))
    let tasks_body (format_list app)
    let tasks_sec (if (tasks_body.empty?) "Tasks:\n  (none)\n\n" (format "Tasks:\n{}\n" tasks_body))
    let globals "Global options:\n  -h, --help    Show help\n  -l, --list    List available tasks\n"
    "".join [header usage tasks_sec globals]

anno format_arg_usage [(Vec ArgSpec)] Str
defn format_arg_usage [arg_specs]
    arg_specs.reduce ""
        fn [acc a]
            let piece
                cond
                    (a :variadic)
                        format " [{}...: {}]" (a :name) (a :type_name)
                    (a :required)
                        format " <{}: {}>" (a :name) (a :type_name)
                    else
                        format " [{}: {}]" (a :name) (a :type_name)
            acc.concat piece

anno format_desc_suffix [Str Bool (Option Str)] Str
defn format_desc_suffix [desc required default_doc]
    let tag
        match default_doc
            None
                if required "(required)" ""
            (Some d)
                format "(default: {})" d
    cond
        (desc.empty?)
            tag
        (tag.empty?)
            desc
        else
            format "{} {}" desc tag

anno max_row_widths [(Vec [Str Str Str])] [Int Int]
defn max_row_widths [rows]
    rows.reduce [0 0]
        fn [[w1 w2] [c1 c2 _]]
            let n1 (if ((c1.count).> w1) (c1.count) w1)
            let n2 (if ((c2.count).> w2) (c2.count) w2)
            [n1 n2]

anno render_rows [(Vec [Str Str Str])] Str
defn render_rows [rows]
    let [w1 w2] (max_row_widths rows)
    let col1 (w1.+ 3)
    let col2 (w2.+ 3)
    rows.reduce ""
        fn [acc [c1 c2 c3]]
            let line
                if (c3.empty?)
                    format "  {}{}\n" (pad_right c1 col1) c2
                    format "  {}{}{}\n" (pad_right c1 col1) (pad_right c2 col2) c3
            acc.concat line

anno collect_arg_rows [(Vec ArgSpec)] (Vec [Str Str Str])
defn collect_arg_rows [arg_specs]
    arg_specs.map
        fn [a]
            let info (format_desc_suffix (a :desc) (a :required) (a :default_doc))
            [(a :name) (a :type_name) info]

anno collect_option_rows [(Vec KwargSpec) (Vec FlagSpec)] (Vec [Str Str Str])
defn collect_option_rows [kw_specs fl_specs]
    let kw_rows
        kw_specs.map
            fn [k]
                let label (format_flag_names (k :short) (k :long))
                let info (format_desc_suffix (k :desc) (k :required) (k :default_doc))
                [label (k :type_name) info]
    let fl_rows
        fl_specs.map
            fn [f]
                let label (format_flag_names (f :short) (f :long))
                let info (format_desc_suffix (f :desc) false (Some "false"))
                [label "Bool" info]
    kw_rows.concat fl_rows

;; Formats detailed help text for a single task (help <task> / <task> --help).
anno format_task_help [App Task] Str
defn format_task_help [app task]
    let doc_str (task :doc)
    let title (if (doc_str.empty?) (format "{}\n\n" (task :name)) (format "{} — {}\n\n" (task :name) doc_str))
    let has_opts (or (((task :kwargs).count).> 0) (((task :flags).count).> 0))
    let opt_suffix (if has_opts " [options...]" "")
    let usage (format "Usage:\n  {} {}{}{}\n" (app_display_name app) (task :name) (format_arg_usage (task :args)) opt_suffix)
    let arg_rows (collect_arg_rows (task :args))
    let args_sec (if ((arg_rows.count).> 0) (format "\nArgs:\n{}" (render_rows arg_rows)) "")
    let opt_rows (collect_option_rows (task :kwargs) (task :flags))
    let opts_sec (if ((opt_rows.count).> 0) (format "\nOptions:\n{}" (render_rows opt_rows)) "")
    "".join [title usage args_sec opts_sec]

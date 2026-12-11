; Pure CLI dispatch and process runner for lake.

import core/io [print eprint]
import core/os os

;; Looks up a task by name in ts, returning `Some task` or `None`.
anno find_task [(Vec Task) Str] (Option Task)
defn find_task [ts name]
    anno go [Int] (Option Task)
    defn go [i]
        match (ts.nth i)
            None
                None
            (Some t)
                if (= (t :name) name)
                    Some t
                    go (i.+ 1)
    go 0

;; Parses task_argv and invokes task, mapping usage and runtime failures into a DispatchResult.
anno dispatch_task [App Task (Vec Str)] DispatchResult
defn dispatch_task [app task task_argv]
    match (parse_task_argv task task_argv)
        (Error f)
            DispatchResult {
                :code 2
                :stdout ""
                :stderr (format "error: {}\n\n{}" (f :message) (format_task_help app task))
            }
        (Ok HelpRequested)
            DispatchResult {
                :code 0
                :stdout (format_task_help app task)
                :stderr ""
            }
        (Ok (Parsed parsed))
            match ((task :invoke) parsed)
                (Error f)
                    match (f :kind)
                        UsageFailure
                            DispatchResult {
                                :code 2
                                :stdout ""
                                :stderr (format "error: {}\n\n{}" (f :message) (format_task_help app task))
                            }
                        RuntimeFailure
                            DispatchResult {
                                :code 1
                                :stdout ""
                                :stderr (format "error: {}\n" (f :message))
                            }
                (Ok _)
                    DispatchResult {:code 0 :stdout "" :stderr ""}

;; Purely dispatches raw CLI argv against app (--help, --list, help <task>, default task, or <task>).
anno dispatch [App (Vec Str)] DispatchResult
defn dispatch [app raw]
    match (raw.nth 0)
        None
            match (app :default)
                None
                    DispatchResult {:code 0 :stdout (format_help app) :stderr ""}
                (Some def_name)
                    match (find_task (app :tasks) def_name)
                        None
                            DispatchResult {
                                :code 2
                                :stdout ""
                                :stderr (format "unknown default task: {}\nRun with --list to see available tasks.\n" def_name)
                            }
                        (Some t)
                            dispatch_task app t []
        (Some first)
            cond
                (or (= first "-h") (= first "--help"))
                    DispatchResult {:code 0 :stdout (format_help app) :stderr ""}
                (or (= first "-l") (= first "--list"))
                    DispatchResult {:code 0 :stdout (format_list app) :stderr ""}
                (= first "help")
                    match (raw.nth 1)
                        None
                            DispatchResult {:code 0 :stdout (format_help app) :stderr ""}
                        (Some target)
                            match (find_task (app :tasks) target)
                                None
                                    DispatchResult {
                                        :code 2
                                        :stdout ""
                                        :stderr (format "unknown task: {}\nRun with --list to see available tasks.\n" target)
                                    }
                                (Some t)
                                    DispatchResult {:code 0 :stdout (format_task_help app t) :stderr ""}
                else
                    match (find_task (app :tasks) first)
                        None
                            if (first.starts_with? "-")
                                DispatchResult {
                                    :code 2
                                    :stdout ""
                                    :stderr (format "unknown global option: {}\n\n{}" first (format_help app))
                                }
                                DispatchResult {
                                    :code 2
                                    :stdout ""
                                    :stderr (format "unknown task: {}\nRun with --list to see available tasks.\n" first)
                                }
                        (Some t)
                            dispatch_task app t (raw.drop 1)

;; Dispatches process argv (`core/os/args`) against app, prints output, and exits on non-zero status.
anno run_app [App] Nil
defn run_app [app]
    local [res (dispatch app (os/args))]
        if (((res :stdout).empty?).not)
            print (res :stdout)
            Nil
        if (((res :stderr).empty?).not)
            eprint (res :stderr)
            Nil
        if ((= (res :code) 0).not)
            os/exit (res :code)
            Nil

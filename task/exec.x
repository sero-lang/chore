; Echoed, streaming command execution (`$`) for lake tasks.
; Wraps core/cmd's streaming `.exec` to print `+ <cmd...>` to stderr and return `(Result Nil Str)`.

import core/cmd [Command FromPipe ExecError build_cmd_ast]
import core/io [eprintln]

anno format_cmd_token [Str] Str
defn format_cmd_token [s]
    if (or (s.empty?) (or (s.includes? " ") (or (s.includes? "\t") (s.includes? "\n"))))
        local [esc (((s.replace "\"" "\\\"").replace "\n" "\\n").replace "\t" "\\t")]
            format "\"{}\"" esc
        s

anno format_cmd_stage [Command] Str
defn format_cmd_stage [c]
    (c :args).reduce (format_cmd_token (c :program))
        fn [acc a]
            format "{} {}" acc (format_cmd_token a)

anno format_cmd_chain [Command] Str
defn format_cmd_chain [c]
    let stage (format_cmd_stage c)
    match (c :stdin)
        (FromPipe up)
            format "{} | {}" (format_cmd_chain up) stage
        _
            stage

;; Formats a Command (or OS pipeline) as a shell-style `+ <program> <args...>` trace line.
anno format_cmd [Command] Str
defn format_cmd [c]
    format "+ {}" (format_cmd_chain c)

;; Echoes c to stderr, executes it with live streaming output, and returns `Ok Nil`
;; on exit 0 or `Error msg` on spawn failure or non-zero exit status.
anno run_echoed [Command] (Result Nil Str)
defn run_echoed [c]
    eprintln (format_cmd c)
    (c.exec).map_err ExecError.message

;; Executes an external command or bare `|` OS pipeline with live streaming output and stderr echoing (`+ ...`).
;; Bare words become literal argv tokens; `~expr` interpolates via ToStr; `~..expr` splices a `(Vec Str)`.
;; Returns `(Result Nil Str)` (`Ok Nil` on exit 0, `Error msg` on failure).
defmacro $ [..tokens]
    local [cmd_ast (build_cmd_ast tokens)]
        `(~run_echoed ~cmd_ast)

#' Run an app file with hot reload
#'
#' Like [run()], but re-evaluates `path` whenever its file modification time
#' changes. Use this for the dev inner loop: edit your `app.R`, save, and
#' the running window picks up the new code on the next tick.
#'
#' `path` is sourced into the global environment, so any top-level
#' [state()] cells, helper functions, and the [app()] call live there. State
#' is **not** preserved across reloads — `counter <- state(0)` runs again
#' and resets to `0`. That's surprising in some scenarios but explicit and
#' easy to reason about; persistent state across reloads can come later.
#'
#' @param path path to an R file that calls [app()]
#' @param timeout_s socket-poll tick length, same as [run()]
#'
#' @return Invisibly: `NULL`.
#' @export
live_run <- function(path, timeout_s = 0.05) {
    if (!file.exists(path)) {
        stop("file not found: ", path, call. = FALSE)
    }

    load_file <- function() {
        tryCatch({
            sys.source(path, envir = globalenv())
            TRUE
        }, error = function(e) {
            message("flitR live_run: ", conditionMessage(e))
            FALSE
        })
    }

    load_file()
    if (is.null(.flitR_env$app_builder)) {
        stop("after sourcing ", path, ", no app() was registered. ",
             "Make sure the file calls app(function() scene(...)).",
             call. = FALSE)
    }

    conn <- ensure_window()
    on.exit(message("flitR live_run() exited"), add = TRUE)

    last_mtime <- file.info(path)$mtime

    repeat {
        # Check for file change.
        info <- file.info(path)
        if (!is.na(info$mtime) && !identical(info$mtime, last_mtime)) {
            message("flitR: reloading ", path)
            if (load_file()) {
                .flitR_env$dirty <- TRUE
            }
            last_mtime <- info$mtime
        }

        .run_tick_hooks()
        if (isTRUE(.flitR_env$dirty)) {
            .flitR_env$dirty <- FALSE
            .flitR_env$widgets      <- list()
            .flitR_env$scroll_zones <- list()
            sc <- tryCatch(.flitR_env$app_builder(),
                           error = function(e) {
                message("flitR app builder error: ", conditionMessage(e))
                NULL
            })
            if (inherits(sc, "flitR_scene")) {
                send_scene_to_conn(conn, sc)
            }
        }

        ready <- tryCatch(
                          socketSelect(list(conn), timeout = timeout_s),
                          error = function(e) NULL
        )
        if (is.null(ready)) {
            break
        }
        if (!ready[[1L]]) {
            next
        }

        msg <- tryCatch(read_framed_message(conn), error = function(e) NULL)
        if (is.null(msg)) {
            break
        }
        handle_event_json(msg)
    }
    invisible(NULL)
}


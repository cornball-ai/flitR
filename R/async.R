# Per-tick hooks for polling background work (e.g. parallel::mcparallel jobs).
# Hooks are stored in .flitR_env$tick_hooks, keyed by id. run() and live_run()
# call .run_tick_hooks() at the top of every loop iteration so hooks fire even
# when no UI events are pending.

#' Register a per-tick callback
#'
#' The function is called on every iteration of [run()] and [live_run()].
#' Use it to poll a background job (e.g. `parallel::mccollect(job, wait=FALSE)`)
#' and write results back to [state()] cells when the job finishes.
#'
#' @param id stable string key; registering the same id again replaces the hook.
#' @param fn zero-arg function to call each tick, or `NULL` to remove the hook.
#' @return NULL, invisibly.
#' @export
register_tick_hook <- function(id, fn) {
    if (is.null(.flitR_env$tick_hooks)) .flitR_env$tick_hooks <- list()
    .flitR_env$tick_hooks[[as.character(id)]] <- fn
    invisible(NULL)
}

# Internal: called once per loop iteration by run() and live_run().
# Errors in individual hooks are caught and printed so one bad hook
# cannot kill the event loop.
.run_tick_hooks <- function() {
    hooks <- .flitR_env$tick_hooks
    if (length(hooks) == 0L) return(invisible(NULL))
    for (id in names(hooks)) {
        fn <- hooks[[id]]
        if (is.function(fn)) {
            tryCatch(fn(),
                     error = function(e) message("flitR tick hook '", id,
                                                  "': ", conditionMessage(e)))
        }
    }
    invisible(NULL)
}

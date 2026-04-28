# Reactive state: any state(...) mutation flips the package-env dirty flag,
# and the run() loop rebuilds + re-pushes the scene on the next tick. No
# dependency tracking; every state change does a full rebuild. Cheap enough
# for now because rebuild is a few list calls + a JSON encode + a TCP write.

#' Reactive state cell
#'
#' Returns a closure that reads the current value when called with no
#' arguments and writes a new one when called with one argument. Writes
#' mark the active flitR app dirty so [run()] re-renders on the next tick.
#'
#' @param initial initial value
#' @return A function: `s()` reads, `s(new_value)` writes.
#' @examples
#' \dontrun{
#' counter <- state(0)
#' counter()             # reads -> 0
#' counter(counter() + 1)# writes -> 1, marks app dirty
#' }
#' @export
state <- function(initial) {
    v <- initial
    function(new_value) {
        if (missing(new_value)) {
            v
        } else {
            v <<- new_value
            .flitR_env$dirty <- TRUE
            invisible(new_value)
        }
    }
}

#' Register a scene-builder for the active app
#'
#' `builder` is a zero-arg function that returns a [scene()]. It will be
#' re-evaluated by [run()] whenever any [state()] cell mutates.
#'
#' @param builder zero-arg function returning a `flitR_scene`
#' @return `NULL`, invisibly.
#' @export
app <- function(builder) {
    if (!is.function(builder)) {
        stop("app() expects a zero-arg function returning a scene",
             call. = FALSE)
    }
    .flitR_env$app_builder <- builder
    .flitR_env$dirty <- TRUE # force the initial render
    invisible(NULL)
}


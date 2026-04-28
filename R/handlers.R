# Global event handlers. Keyed by event kind; one handler per kind. Set to
# NULL to clear. Stored in .flitR_env$handlers.

#' Register a keyboard handler
#'
#' `handler(key, scancode, action, mods)` is called for each keyboard event
#' the daemon receives.
#'
#' - `key` is a GLFW key code (e.g. 65 = `A`, 257 = `Enter`, 256 = `Esc`).
#' - `action` is `0` for release, `1` for press, `2` for autorepeat.
#' - `mods` is a bitmask: 1=Shift, 2=Ctrl, 4=Alt, 8=Super.
#'
#' For text input, prefer [on_char()], which delivers Unicode codepoints.
#'
#' @param handler function `(key, scancode, action, mods) -> any`, or `NULL`
#'   to clear.
#' @return `NULL`, invisibly.
#' @export
on_key <- function(handler) {
    set_handler("key", handler)
}

#' Register a text-input handler
#'
#' `handler(codepoint)` is called once per character of text input. Use
#' `intToUtf8(codepoint)` to convert to a string.
#'
#' @param handler function `(codepoint) -> any`, or `NULL` to clear.
#' @return `NULL`, invisibly.
#' @export
on_char <- function(handler) {
    set_handler("char", handler)
}

#' Register a scroll handler
#'
#' `handler(x, y, dx, dy)` fires for each scroll wheel or touchpad scroll
#' event. `(x, y)` is the cursor position; `(dx, dy)` is the scroll delta
#' in lines (vertical wheel ticks are usually +/-1).
#'
#' @param handler function `(x, y, dx, dy) -> any`, or `NULL` to clear.
#' @return `NULL`, invisibly.
#' @export
on_scroll <- function(handler) {
    set_handler("scroll", handler)
}

#' Register a mouse-press handler
#'
#' Fires on every mouse-button press (including the left button, which
#' also fires `click` for [button()] hit-testing). Use for drags,
#' chords, or right-click menus.
#'
#' @param handler function `(button, x, y, mods) -> any`, or `NULL` to
#'   clear. `button` is 0=left, 1=right, 2=middle.
#' @return `NULL`, invisibly.
#' @export
on_mouse_down <- function(handler) {
    set_handler("mouse_down", handler)
}

#' Register a mouse-release handler
#'
#' Fires on every mouse-button release. Pair with [on_mouse_down()] for
#' drags or chords.
#'
#' @inheritParams on_mouse_down
#' @return `NULL`, invisibly.
#' @export
on_mouse_up <- function(handler) {
    set_handler("mouse_up", handler)
}

#' Register a mouse-move handler
#'
#' `handler(x, y)` fires for cursor motion events. The daemon throttles
#' sub-pixel motion, so events come at most once per pixel of travel.
#' During a drag (after [slider()]'s `mouse_down` started one),
#' `mouse_move` is consumed by the drag and this handler does not fire.
#'
#' @param handler function `(x, y) -> any`, or `NULL` to clear.
#' @return `NULL`, invisibly.
#' @export
on_mouse_move <- function(handler) {
    set_handler("mouse_move", handler)
}

#' Register a window-close handler
#'
#' Fires when the user closes the flitR window. The daemon will exit
#' immediately afterwards.
#'
#' @param handler zero-arg function, or `NULL` to clear.
#' @return `NULL`, invisibly.
#' @export
on_close <- function(handler) {
    set_handler("close", handler)
}

set_handler <- function(kind, handler) {
    if (is.null(.flitR_env$handlers)) {
        .flitR_env$handlers <- list()
    }
    if (is.null(handler)) {
        .flitR_env$handlers[[kind]] <- NULL
    } else if (is.function(handler)) {
        .flitR_env$handlers[[kind]] <- handler
    } else {
        stop("handler must be a function or NULL", call. = FALSE)
    }
    invisible(NULL)
}


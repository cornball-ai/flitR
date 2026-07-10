# Events: clicks come from the daemon over the same TCP connection. R does
# its own hit testing in run() because the geometry already lives in R.

#' Run the flitR event loop
#'
#' Blocks the R prompt and dispatches events for the currently registered
#' [app()]. Each tick: if any [state()] cell mutated since the last
#' render, the app builder is re-evaluated and the new scene is pushed
#' to the daemon; then we block briefly on `socketSelect()` for the next
#' event. Returns when the window closes (daemon disconnects) or you
#' interrupt with Ctrl-C.
#'
#' For a static one-shot scene, use [show()] and skip `run()`.
#'
#' @param timeout_s how long to block on each socket-select tick. Lower
#'   values make Ctrl-C feel more responsive at the cost of CPU.
#'
#' @return Invisibly: `NULL`.
#' @export
run <- function(timeout_s = 0.05) {
    if (is.null(.flitR_env$app_builder)) {
        stop("no app registered; call app(function() scene(...)) first",
             call. = FALSE)
    }
    conn <- ensure_window()
    on.exit(message("flitR run() exited"), add = TRUE)

    repeat {
        .run_tick_hooks()
        if (isTRUE(.flitR_env$dirty)) {
            .flitR_env$dirty <- FALSE
            # Wipe widget hit zones; the builder re-registers them as it runs.
            .flitR_env$widgets <- list()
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
            break # daemon closed
        }

        handle_event_json(msg)
    }
    invisible(NULL)
}

#' Push a scene to the daemon
#'
#' Length-prefixed JSON over the daemon socket. Exported for external
#' drivers (e.g. glinty's native backend) that own the event loop.
#'
#' @param conn the daemon socket connection (see [ensure_window()])
#' @param scene a flitR_scene from [scene()]
#' @return invisible(NULL)
#' @export
send_scene_to_conn <- function(conn, scene) {
    payload <- charToRaw(jsonlite::toJSON(unclass(scene), auto_unbox = TRUE))
    writeBin(as.integer(length(payload)), conn, size = 4L, endian = "big")
    writeBin(payload, conn)
    flush(conn)
    invisible(NULL)
}

#' Read one framed message from the daemon
#'
#' Blocking read of a length-prefixed JSON message; gate calls with
#' socketSelect(). Returns NULL when the daemon has gone away.
#'
#' @param conn the daemon socket connection
#' @return character JSON, or NULL on EOF
#' @export
read_framed_message <- function(conn) {
    bytes <- readBin(conn, raw(), n = 4L)
    if (length(bytes) != 4L) {
        return(NULL)
    }
    # 4-byte big-endian length
    len <- as.integer(bytes[1L]) * 16777216L +
    as.integer(bytes[2L]) * 65536L +
    as.integer(bytes[3L]) * 256L +
    as.integer(bytes[4L])
    if (len <= 0L || len > 16L * 1024L * 1024L) {
        return(NULL)
    }
    payload <- readBin(conn, raw(), n = len)
    if (length(payload) != len) {
        return(NULL)
    }
    rawToChar(payload)
}

# Parses one event JSON message and dispatches it. Clicks go to widget
# hit zones (button / input / checkbox / slider); char and key events on
# a focused input get routed to that input first; everything else fans
# out to globally-registered handlers via on_key() / on_scroll() / etc.

#' Dispatch one daemon event
#'
#' Parses an event message (from [read_framed_message()]) and routes
#' it through flitR's widget dispatch: click hit-testing, input focus
#' and typing, slider drags, measurement caching, and the global
#' on_*() handlers. Exported for external drivers.
#'
#' @param json character event JSON from the daemon
#' @return invisible(NULL)
#' @export
handle_event_json <- function(json) {
    evt <- tryCatch(jsonlite::fromJSON(json, simplifyVector = TRUE),
                    error = function(e) NULL)
    if (is.null(evt) || is.null(evt$kind)) {
        return(invisible(NULL))
    }

    if (!is.null(.flitR_env$focused_input)) {
        if (evt$kind == "char") {
            handle_input_char(evt$codepoint)
            return(invisible(NULL))
        }
        if (evt$kind == "key" && (evt$action == 1L || evt$action == 2L)) {
            if (handle_input_key(evt$key)) {
                return(invisible(NULL))
            }
        }
    }

    switch(evt$kind,
           click = dispatch_click(evt$x, evt$y),
           key = call_handler("key", evt$key, evt$scancode, evt$action, evt$mods),
           char = call_handler("char", evt$codepoint),
           scroll = {
               # scroll zones consume events inside their bounds; the
               # global handler only fires if none did.
               if (!dispatch_scroll(evt$x, evt$y, evt$dx, evt$dy)) {
                   call_handler("scroll", evt$x, evt$y, evt$dx, evt$dy)
               }
           },
           mouse_down = handle_mouse_down(evt$button, evt$x, evt$y, evt$mods),
           mouse_up = handle_mouse_up(evt$button, evt$x, evt$y, evt$mods),
           mouse_move = handle_mouse_move(evt$x, evt$y),
           close = call_handler("close"),
           measurement = cache_measurement(evt$text, evt$size, evt$width,
            evt$height),
           NULL
    )
    invisible(NULL)
}

call_handler <- function(kind, ...) {
    h <- .flitR_env$handlers[[kind]]
    if (is.null(h)) {
        return(invisible(NULL))
    }
    tryCatch(h(...),
             error = function(e) message("flitR ", kind,
            " handler error: ",
            conditionMessage(e)))
    invisible(NULL)
}

dispatch_click <- function(x, y) {
    widgets <- .flitR_env$widgets
    # Higher z scans first (popups over base widgets); stable within a
    # z level, so registration order still decides between plain widgets.
    if (length(widgets) > 1L) {
        zs <- vapply(widgets, function(w) {
            if (is.null(w$z)) 0 else as.numeric(w$z)
        }, numeric(1L))
        widgets <- widgets[order(-zs)]
    }
    for (w in widgets) {
        if (x >= w$x && x < w$x + w$w && y >= w$y && y < w$y + w$h) {
            if (!is.null(w$slider)) {
                s <- w$slider
                rel <- (x - s$track_x) / max(1, s$track_w - s$knob_w)
                rel <- max(0, min(1, rel))
                new_val <- s$min + rel * (s$max - s$min)
                tryCatch(s$on_change(new_val),
                         error = function(e) message("flitR slider error: ",
                        conditionMessage(e)))
            } else if (is.function(w$on_click)) {
                tryCatch(w$on_click(),
                         error = function(e) message("flitR click error: ",
                        conditionMessage(e)))
            }
            return(invisible(NULL))
        }
    }
    # Click landed outside any widget. Blur the focused input so the next
    # keystroke doesn't keep going into it, and close any open select.
    if (!is.null(.flitR_env$focused_input)) {
        .flitR_env$focused_input <- NULL
        .flitR_env$dirty <- TRUE
    }
    if (!is.null(.flitR_env$open_select)) {
        .flitR_env$open_select <- NULL
        .flitR_env$dirty <- TRUE
    }
    invisible(NULL)
}

# GLFW key codes used by the input widget.
.GLFW_KEY_ESCAPE <- 256L
.GLFW_KEY_ENTER <- 257L
.GLFW_KEY_BACKSPACE <- 259L

handle_input_char <- function(cp) {
    fid <- .flitR_env$focused_input
    w <- .flitR_env$widgets[[fid]]
    if (is.null(w) || is.null(w$input)) {
        return(invisible(NULL))
    }
    ch <- intToUtf8(cp)
    new_val <- paste0(w$input$value, ch)
    # Per-widget character filters (number widget): reject chars that
    # would make the value invalid, before they ever reach on_change.
    if (identical(w$input$filter, "numeric") &&
        !grepl("^-?[0-9]*\\.?[0-9]*$", new_val)) {
        return(invisible(NULL))
    }
    # Cache so successive chars in the same tick compose, before the next
    # rebuild reads back from the user's state cell.
    .flitR_env$widgets[[fid]]$input$value <- new_val
    tryCatch(w$input$on_change(new_val),
             error = function(e) message("flitR input error: ", conditionMessage(e)))
    invisible(NULL)
}

# Mouse press: if it lands on a draggable widget (slider), latch the
# id into .flitR_env$drag_target so subsequent mouse_move events route
# to it. Always also fire the global on_mouse_down handler so user
# code sees press events too.
handle_mouse_down <- function(button, x, y, mods) {
    if (isTRUE(button == 0L)) {
        for (w in .flitR_env$widgets) {
            if (x >= w$x && x < w$x + w$w && y >= w$y && y < w$y + w$h) {
                if (!is.null(w$slider)) {
                    .flitR_env$drag_target <- w$id
                    slider_set_from_x(w, x)
                }
                break
            }
        }
    }
    call_handler("mouse_down", button, x, y, mods)
}

handle_mouse_up <- function(button, x, y, mods) {
    if (isTRUE(button == 0L)) {
        .flitR_env$drag_target <- NULL
    }
    call_handler("mouse_up", button, x, y, mods)
}

handle_mouse_move <- function(x, y) {
    tgt <- .flitR_env$drag_target
    if (!is.null(tgt)) {
        w <- .flitR_env$widgets[[tgt]]
        if (!is.null(w) && !is.null(w$slider)) {
            slider_set_from_x(w, x)
            return(invisible(NULL))
        }
    }
    call_handler("mouse_move", x, y)
}

slider_set_from_x <- function(w, click_x) {
    s <- w$slider
    rel <- (click_x - s$track_x) / max(1, s$track_w - s$knob_w)
    rel <- max(0, min(1, rel))
    new_val <- s$min + rel * (s$max - s$min)
    tryCatch(s$on_change(new_val),
             error = function(e) message("flitR slider error: ",
            conditionMessage(e)))
    invisible(NULL)
}

# Returns TRUE if the key was consumed by the focused input.
handle_input_key <- function(key) {
    fid <- .flitR_env$focused_input
    w <- .flitR_env$widgets[[fid]]
    if (is.null(w) || is.null(w$input)) {
        return(FALSE)
    }
    if (key == .GLFW_KEY_BACKSPACE) {
        val <- w$input$value
        if (nchar(val) > 0L) {
            new_val <- substr(val, 1L, nchar(val) - 1L)
            .flitR_env$widgets[[fid]]$input$value <- new_val
            tryCatch(w$input$on_change(new_val),
                     error = function(e) message("flitR input error: ",
                    conditionMessage(e)))
        }
        return(TRUE)
    }
    if (key == .GLFW_KEY_ENTER && isTRUE(w$input$multiline)) {
        # Multiline inputs (textarea): Enter inserts a newline instead
        # of blurring. Esc still blurs.
        new_val <- paste0(w$input$value, "\n")
        .flitR_env$widgets[[fid]]$input$value <- new_val
        tryCatch(w$input$on_change(new_val),
                 error = function(e) message("flitR input error: ",
                conditionMessage(e)))
        return(TRUE)
    }
    if (key == .GLFW_KEY_ENTER || key == .GLFW_KEY_ESCAPE) {
        .flitR_env$focused_input <- NULL
        .flitR_env$dirty <- TRUE
        return(TRUE)
    }
    FALSE
}


#' Has the render state been dirtied?
#'
#' External drivers (e.g. glinty's native backend) poll this to know
#' when flitR-internal state changes (focus, blur, text measurement
#' corrections) require a scene rebuild.
#'
#' @return logical
#' @export
render_dirty <- function() {
    isTRUE(.flitR_env$dirty)
}

#' Mark the render state clean
#'
#' @return invisible(NULL)
#' @export
render_clean <- function() {
    .flitR_env$dirty <- FALSE
    invisible(NULL)
}

#' Clear registered widget hit zones
#'
#' External drivers must call this before rebuilding a scene, or
#' stale hit zones from the previous frame linger.
#'
#' @return invisible(NULL)
#' @export
reset_widgets <- function() {
    .flitR_env$widgets <- list()
    invisible(NULL)
}

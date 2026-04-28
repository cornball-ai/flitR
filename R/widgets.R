# Widgets: button, input, checkbox, slider.
#
# Each widget returns a list of draw ops plus a "hit" op that carries
# interaction closures. scene() strips hit ops at the end and registers
# them in .flitR_env$widgets. Layout primitives translate hit ops along
# with rect/text, so widgets nest cleanly in column()/row()/padding().

#' Interactive button widget
#'
#' @param id stable string identifying this button
#' @param x,y top-left corner of the button rect
#' @param w,h width and height of the button rect
#' @param label text shown inside the button
#' @param on_click function called with no arguments on each click
#' @param bg,color rect color and label color
#'
#' @return A list of draw ops including a hit record.
#' @export
button <- function(id, x, y, w, h, label, on_click = NULL, bg = "#dddddd",
                   color = "#000000") {
    out <- list(
                rect(x, y, w, h, bg),
                text(x + 12, y + 10, label, color = color)
    )
    if (!is.null(on_click)) {
        out[[length(out) + 1L]] <- list(
                                        op = "hit", id = as.character(id)[1L],
                                        x = as.numeric(x), y = as.numeric(y),
                                        w = as.numeric(w), h = as.numeric(h),
                                        on_click = on_click
        )
    }
    out
}

#' Single-line text input
#'
#' Click to focus. Typing appends to `value`; Backspace deletes one char;
#' Enter and Escape blur. The input is purely visual; the host code is
#' responsible for storing the value (typically in a [state()] cell that
#' the rebuilder reads back into the next frame).
#'
#' @param id stable string identifying this input
#' @param x,y top-left
#' @param w,h size
#' @param value current text to display
#' @param on_change called with the new string after each edit (typing,
#'   delete, etc.)
#' @param placeholder text shown when `value == ""`
#' @param bg,color,border colors
#'
#' @return A list of draw ops including a hit record.
#' @export
input <- function(id, x, y, w, h, value = "", on_change = NULL,
                  placeholder = "", bg = "#ffffff", color = "#222222",
                  border = "#bbbbbb") {
    id <- as.character(id)[1L]
    is_focused <- identical(.flitR_env$focused_input, id)
    if (nchar(value) > 0) {
        shown <- value
    } else {
        shown <- placeholder
    }
    if (nchar(value) > 0) {
        shown_color <- color
    } else {
        shown_color <- "#999999"
    }

    out <- list(
                rect(x, y, w, h, border), # outer border
                rect(x + 1, y + 1, w - 2, h - 2, bg), # inner background
                text(x + 8, y + (h - 14) / 2, shown, size = 14, color = shown_color)
    )
    if (is_focused) {
        m <- text_measurement(list(text = value, size = 14))
        if (!is.null(m)) {
            cursor_dx <- m$width
        } else {
            cursor_dx <- nchar(value) * 14 * 0.55
        }
        out[[length(out) + 1L]] <- rect(x + 8 + cursor_dx, y + 6, 1.5,
                                        h - 12, color)
    }
    if (!is.null(on_change)) {
        out[[length(out) + 1L]] <- list(
                                        op = "hit", id = id,
                                        x = as.numeric(x), y = as.numeric(y),
                                        w = as.numeric(w), h = as.numeric(h),
                                        on_click = function() {
            .flitR_env$focused_input <- id
            .flitR_env$dirty <- TRUE # repaint to show the cursor
        },
                                        input = list(value = value, on_change = on_change)
        )
    }
    out
}

#' Boolean checkbox
#'
#' Click to toggle. Calls `on_change(new_value)` with the new boolean.
#'
#' @param id stable string identifying this checkbox
#' @param x,y top-left
#' @param size square edge length
#' @param value current boolean state
#' @param on_change called with the toggled value
#' @param bg_off,bg_on,border colors for the unchecked / checked / border
#' @param mark color of the inset square shown when checked
#'
#' @return A list of draw ops including a hit record.
#' @export
checkbox <- function(id, x, y, size = 22, value = FALSE, on_change = NULL,
                     bg_off = "#ffffff", bg_on = "#3366cc",
                     border = "#bbbbbb", mark = "#ffffff") {
    id <- as.character(id)[1L]
    v <- isTRUE(value)
    out <- list(
                rect(x, y, size, size, border),
                rect(x + 1, y + 1, size - 2, size - 2, if (v) bg_on else bg_off)
    )
    if (v) {
        inset <- size * 0.35
        out[[length(out) + 1L]] <- rect(
                                        x + (size - inset) / 2, y + (size - inset) / 2,
                                        inset, inset, mark
        )
    }
    if (!is.null(on_change)) {
        out[[length(out) + 1L]] <- list(
                                        op = "hit", id = id,
                                        x = as.numeric(x), y = as.numeric(y),
                                        w = as.numeric(size), h = as.numeric(size),
                                        on_click = function() on_change(!v)
        )
    }
    out
}

#' Click-to-set slider over a numeric range
#'
#' Phase-1 spike: click anywhere on the track and the value snaps to that
#' position; no drag (would require mouse-move events). Subsequent clicks
#' adjust again. Calls `on_change(new_value)` with the new number.
#'
#' @param id stable string identifying this slider
#' @param x,y top-left of the track
#' @param w,h track width and height
#' @param value current value (clamped to `[min, max]`)
#' @param min,max numeric range
#' @param on_change called with the new value
#' @param track,knob colors
#'
#' @return A list of draw ops including a hit record.
#' @export
slider <- function(id, x, y, w, h, value = 0, min = 0, max = 1,
                   on_change = NULL, track = "#dddddd", knob = "#3366cc") {
    id <- as.character(id)[1L]
    span <- max - min
    if (span <= 0) {
        span <- 1
    }
    v <- pmax(min, pmin(max, as.numeric(value)))
    knob_w <- max(8, h)
    knob_x <- x + (v - min) / span * (w - knob_w)
    out <- list(
                rect(x, y + h / 2 - 2, w, 4, track),
                rect(knob_x, y, knob_w, h, knob)
    )
    if (!is.null(on_change)) {
        out[[length(out) + 1L]] <- list(
                                        op = "hit", id = id,
                                        x = as.numeric(x), y = as.numeric(y),
                                        w = as.numeric(w), h = as.numeric(h),
                                        on_click = function() { }, # filled in by dispatcher (sees click x)
                                        slider = list(min = min, max = max, on_change = on_change,
                track_x = as.numeric(x),
                track_w = as.numeric(w),
                knob_w = as.numeric(knob_w))
        )
    }
    out
}


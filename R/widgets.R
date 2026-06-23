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
#' @param size font size of the label in logical pixels
#'
#' @return A list of draw ops including a hit record.
#' @export
button <- function(id, x, y, w, h, label, on_click = NULL, bg = "#dddddd",
                   color = "#000000", size = 14) {
    out <- list(
                rect(x, y, w, h, bg),
                text(x + 12, y + 10, label, size = size, color = color)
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
#' @param size font size in logical pixels
#'
#' @return A list of draw ops including a hit record.
#' @export
input <- function(id, x, y, w, h, value = "", on_change = NULL,
                  placeholder = "", bg = "#ffffff", color = "#222222",
                  border = "#bbbbbb", size = 14) {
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
                text(x + 8, y + (h - size) / 2, shown, size = size, color = shown_color)
    )
    if (is_focused) {
        m <- text_measurement(list(text = value, size = size))
        if (!is.null(m)) {
            cursor_dx <- m$width
        } else {
            cursor_dx <- nchar(value) * size * 0.55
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

#' Multi-line text area
#'
#' Like [input()] but accepts newlines. Enter appends a newline; Escape blurs.
#' Text is word-wrapped to fit within `w`. The cursor is shown at the end of
#' the last line when focused.
#'
#' @param id stable string identifying this widget
#' @param x,y top-left
#' @param w,h size
#' @param value current text (may contain `\n`)
#' @param on_change called with the new string after each edit
#' @param placeholder text shown when `value == ""`
#' @param size font size in logical pixels
#' @param line_height line height multiplier applied to `size`
#' @param bg,color,border colors
#'
#' @return A list of draw ops including a hit record.
#' @export
textarea <- function(id, x, y, w, h, value = "", on_change = NULL,
                     placeholder = "", size = 14, line_height = 1.6,
                     bg = "#ffffff", color = "#222222", border = "#bbbbbb") {
    id <- as.character(id)[1L]
    is_focused <- identical(.flitR_env$focused_input, id)
    px <- 8L
    py <- 6L
    lh <- size * line_height

    wrapped <- .wrap_text(value, w - px * 2L, size)

    out <- list(
        rect(x, y, w, h, border),
        rect(x + 1, y + 1, w - 2, h - 2, bg)
    )

    if (!nzchar(value) && nzchar(placeholder)) {
        out[[length(out) + 1L]] <- text(x + px, y + py, placeholder,
                                         size = size, color = "#999999")
    } else {
        for (i in seq_along(wrapped)) {
            ly <- y + py + (i - 1L) * lh
            if (ly >= y + h) break
            out[[length(out) + 1L]] <- text(x + px, ly, wrapped[[i]],
                                             size = size, color = color)
        }
    }

    if (is_focused) {
        last   <- if (length(wrapped) > 0L) wrapped[[length(wrapped)]] else ""
        last_i <- max(1L, length(wrapped))
        cy     <- y + py + (last_i - 1L) * lh
        m      <- text_measurement(list(text = last, size = size))
        cdx    <- if (!is.null(m)) m$width else nchar(last) * size * 0.55
        out[[length(out) + 1L]] <- rect(x + px + cdx, cy + 2L, 1.5, size, color)
    }

    if (!is.null(on_change)) {
        out[[length(out) + 1L]] <- list(
            op = "hit", id = id,
            x = as.numeric(x), y = as.numeric(y),
            w = as.numeric(w), h = as.numeric(h),
            on_click = function() {
                .flitR_env$focused_input <- id
                .flitR_env$dirty <- TRUE
            },
            input = list(value = value, on_change = on_change, multiline = TRUE)
        )
    }
    out
}

# Wrap a string into lines fitting max_px wide at size.
# Uses a character-width heuristic; real measurements arrive on subsequent frames.
.wrap_text <- function(value, max_px, size) {
    if (!nzchar(value)) return(list(""))
    max_chars <- max(1L, floor(max_px / (size * 0.55)))
    raw_lines <- strsplit(value, "\n", fixed = TRUE)[[1L]]
    out <- character(0)
    for (line in raw_lines) {
        if (!nzchar(line)) { out <- c(out, ""); next }
        while (nchar(line) > max_chars) {
            sub <- substr(line, 1L, max_chars)
            sp  <- max(gregexpr(" ", sub, fixed = TRUE)[[1L]])
            brk <- if (sp > 0L) sp else max_chars
            out  <- c(out, substr(line, 1L, brk))
            line <- substr(line, brk + 1L, nchar(line))
        }
        out <- c(out, line)
    }
    as.list(out)
}

#' Dropdown select input
#'
#' Shows the current value in a box. Clicking opens a list of options below;
#' clicking an option selects it and closes the list.
#'
#' Open/closed state is stored in `.flitR_env$dropdowns[[id]]` so it persists
#' across redraws within a tick.
#'
#' **Z-order note:** emit `select()` after other widgets in your layout if its
#' open dropdown must render on top of them.
#'
#' @param id stable string identifying this widget
#' @param x,y top-left of the closed box
#' @param w,h size of the closed box
#' @param choices named character vector (names shown, values passed to on_change)
#' @param value currently selected value
#' @param on_change called with the new value string on selection
#' @param option_h height of each option row in pixels
#' @param bg,color,border colors
#' @param size font size of the label and options in logical pixels
#'
#' @return A list of draw ops including hit records.
#' @export
select <- function(id, x, y, w, h, choices = character(0), value = NULL,
                   on_change = NULL, option_h = 28L,
                   bg = "#ffffff", color = "#222222", border = "#bbbbbb",
                   size = 14) {
    id      <- as.character(id)[1L]
    is_open <- isTRUE(.flitR_env$dropdowns[[id]]$open)

    if (is.null(value) && length(choices) > 0L) value <- unname(choices[1L])
    idx   <- match(value, unname(choices))
    label <- if (!is.na(idx) && !is.null(names(choices))) names(choices)[idx]
             else as.character(value %||% "")

    out <- list(
        rect(x, y, w, h, border),
        rect(x + 1, y + 1, w - 2, h - 2, bg),
        text(x + 8, y + (h - size) / 2, label, size = size, color = color),
        text(x + w - 18, y + (h - 14) / 2, if (is_open) "^" else "v",
             size = 10, color = "#888888"),
        list(op = "hit", id = id,
             x = as.numeric(x), y = as.numeric(y),
             w = as.numeric(w), h = as.numeric(h),
             on_click = function() {
                 if (is.null(.flitR_env$dropdowns)) .flitR_env$dropdowns <- list()
                 .flitR_env$dropdowns[[id]] <- list(open = !is_open)
                 .flitR_env$dirty <- TRUE
             })
    )

    if (is_open && length(choices) > 0L) {
        n <- length(choices)
        out <- c(out, list(
            rect(x, y + h, w, n * option_h, border),
            rect(x + 1, y + h + 1, w - 2, n * option_h - 2, bg)
        ))
        for (i in seq_along(choices)) {
            opt_val   <- unname(choices[i])
            opt_label <- if (!is.null(names(choices))) names(choices)[i] else opt_val
            opt_y     <- y + h + (i - 1L) * option_h
            if (identical(opt_val, value)) {
                out <- c(out, list(rect(x + 1, opt_y, w - 2, option_h, "#e8f0fe")))
            }
            out <- c(out, list(
                text(x + 8, opt_y + (option_h - size) / 2, opt_label, size = size, color = color)
            ))
            click_fn <- local({
                v <- opt_val
                function() {
                    .flitR_env$dropdowns[[id]] <- list(open = FALSE)
                    if (!is.null(on_change)) on_change(v)
                    .flitR_env$dirty <- TRUE
                }
            })
            out <- c(out, list(list(
                op = "hit", id = paste0(id, "_opt_", i),
                x = as.numeric(x + 1), y = as.numeric(opt_y),
                w = as.numeric(w - 2),  h = as.numeric(option_h),
                on_click = click_fn
            )))
        }
    }
    out
}

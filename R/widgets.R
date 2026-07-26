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
#' @param mask logical; draw the value as bullets instead of
#'   characters, for secrets. Display only: `value` and `on_change`
#'   still carry the real string and editing behaves normally. Only
#'   the masked text reaches the renderer, so the secret never leaves
#'   R.
#'
#' @return A list of draw ops including a hit record.
#' @export
input <- function(id, x, y, w, h, value = "", on_change = NULL,
                  placeholder = "", bg = "#ffffff", color = "#222222",
                  border = "#bbbbbb", size = 14, mask = FALSE) {
    id <- as.character(id)[1L]
    is_focused <- identical(.flitR_env$focused_input, id)
    display <- mask_text(value, mask)
    if (nchar(value) > 0) {
        shown <- display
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
        # Measure what is drawn, not what is held. A bullet is a
        # different width from the character it hides, so measuring
        # the real value would park the caret in the wrong place.
        m <- text_measurement(list(text = display, size = size))
        if (!is.null(m)) {
            cursor_dx <- m$width
        } else {
            cursor_dx <- nchar(display) * size * 0.55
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


#' Select dropdown
#'
#' Closed: a bordered box showing the current choice and a chevron.
#' Clicking opens a popup of choices drawn as an overlay on top of
#' surrounding content (no layout reflow); clicking a choice calls
#' on_change(value) and closes. Clicking anywhere else closes. The
#' popup opens downward and does not avoid the window edge.
#'
#' @param id widget id
#' @param x,y top-left corner in logical pixels
#' @param w,h box size in logical pixels
#' @param value current value (defaults to the first choice)
#' @param choices character vector of values; names are display labels
#' @param on_change function(value) called when a choice is picked
#' @param bg background color
#' @param color text color
#' @param border border color
#' @param size font size of the label and options in logical pixels
#' @return A list of draw ops (with overlay popup ops while open)
#' @export
select <- function(id, x, y, w, h = 32, value = NULL,
                   choices = character(0), on_change = NULL,
                   bg = "#FFFFFF", color = "#222222",
                   border = "#888888", size = 14) {
    if (is.null(names(choices))) {
        names(choices) <- choices
    }
    if (is.null(value) && length(choices) > 0L) {
        value <- choices[[1L]]
    }
    label <- ""
    if (length(choices) > 0L) {
        idx <- match(value, choices)
        label <- if (is.na(idx)) as.character(value) else names(choices)[[idx]]
    }

    open <- identical(.flitR_env$open_select, id)

    out <- list(
        rect(x, y, w, h, border),
        rect(x + 1, y + 1, w - 2, h - 2, bg),
        text(x + 8, y + (h - size) / 2, label, size = size, color = color),
        text(x + w - 18, y + (h - size) / 2, if (open) "^" else "v",
             size = size, color = border),
        list(op = "hit", id = id,
             x = as.numeric(x), y = as.numeric(y),
             w = as.numeric(w), h = as.numeric(h),
             on_click = function() {
                 .flitR_env$open_select <- if (open) NULL else id
                 .flitR_env$dirty <- TRUE
             })
    )

    if (open && length(choices) > 0L) {
        row_h <- max(26, size + 12)
        py <- y + h + 2
        ph <- row_h * length(choices)
        frame <- rect(x, py, w, ph + 2, border)
        frame$overlay <- TRUE
        inner <- rect(x + 1, py + 1, w - 2, ph, bg)
        inner$overlay <- TRUE
        out <- c(out, list(frame, inner))
        for (i in seq_along(choices)) {
            ry <- py + 1 + (i - 1) * row_h
            row_text <- text(x + 8, ry + (row_h - size) / 2,
                             names(choices)[[i]], size = size, color = color)
            row_text$overlay <- TRUE
            row_hit <- list(
                op = "hit", id = paste0(id, "_opt", i),
                x = as.numeric(x), y = as.numeric(ry),
                w = as.numeric(w), h = as.numeric(row_h),
                z = 1, overlay = TRUE,
                on_click = local({
                    v <- choices[[i]]
                    function() {
                        .flitR_env$open_select <- NULL
                        .flitR_env$dirty <- TRUE
                        if (is.function(on_change)) {
                            on_change(v)
                        }
                    }
                })
            )
            out <- c(out, list(row_text, row_hit))
        }
    }
    out
}

#' Multi-line text input
#'
#' Like [input()], but Enter inserts a newline instead of blurring
#' (Escape still blurs). The value renders across `rows` visible lines;
#' the caret sits at the end of the last display line. Same append/
#' backspace editing model as input(): no cursor movement.
#'
#' With `wrap = TRUE` (the default) long lines soft-wrap at word
#' boundaries to fit the width, in addition to hard `\\n` breaks; with
#' `wrap = FALSE` only hard newlines break lines and long lines run
#' past the right edge.
#'
#' @param id stable string identifying this input
#' @param x,y top-left
#' @param w width in logical pixels
#' @param rows visible line count (sets the height)
#' @param value current text to display (may contain newlines)
#' @param on_change called with the new string after each edit
#' @param placeholder text shown when `value == ""`
#' @param bg,color,border colors
#' @param size font size in logical pixels
#' @param line_height line spacing as a multiple of `size`
#' @param wrap soft-wrap long lines at word boundaries (default TRUE)
#'
#' @return A list of draw ops including a hit record.
#' @export
textarea <- function(id, x, y, w, rows = 4, value = "", on_change = NULL,
                     placeholder = "", bg = "#ffffff", color = "#222222",
                     border = "#bbbbbb", size = 14, line_height = 1.6,
                     wrap = TRUE) {
    id <- as.character(id)[1L]
    px <- 8
    py <- 6
    line_h <- size * line_height
    h <- rows * line_h + 12
    is_focused <- identical(.flitR_env$focused_input, id)

    # Display lines: soft-wrap within the width, or split on hard
    # newlines only. .wrap_text always returns at least one line.
    lines <- if (isTRUE(wrap)) {
        .wrap_text(value, w - px * 2, size)
    } else if (nzchar(value)) {
        as.list(strsplit(value, "\n", fixed = TRUE)[[1L]])
    } else {
        list("")
    }

    out <- list(
        rect(x, y, w, h, border),
        rect(x + 1, y + 1, w - 2, h - 2, bg)
    )
    if (!nzchar(value) && nzchar(placeholder)) {
        out[[length(out) + 1L]] <- text(x + px, y + py, placeholder,
            size = size, color = "#999999")
    } else {
        for (i in seq_along(lines)) {
            ly <- y + py + (i - 1L) * line_h
            if (ly >= y + h) break # clip to the visible box
            out[[length(out) + 1L]] <- text(x + px, ly, lines[[i]],
                size = size, color = color)
        }
    }
    if (is_focused) {
        last <- if (length(lines) > 0L) lines[[length(lines)]] else ""
        last_i <- max(1L, length(lines))
        cy <- y + py + (last_i - 1L) * line_h
        m <- text_measurement(list(text = last, size = size))
        cursor_dx <- if (!is.null(m)) m$width else nchar(last) * size * 0.55
        out[[length(out) + 1L]] <- rect(x + px + cursor_dx, cy + 2, 1.5,
            size, color)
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
            input = list(value = value, on_change = on_change,
                multiline = TRUE)
        )
    }
    out
}

# Soft-wraps `value` to lines fitting `max_px`, splitting on hard
# newlines first, then at word boundaries (falling back to a hard
# character break for words longer than the line). Width is estimated
# from the size*0.55 glyph heuristic; on the next frame the shim's
# real measurements refine layout for the caller. Always returns at
# least one line. Ported from Jorge's PR #2.
.wrap_text <- function(value, max_px, size) {
    if (!nzchar(value)) {
        return(list(""))
    }
    max_chars <- max(1L, floor(max_px / (size * 0.55)))
    raw_lines <- strsplit(value, "\n", fixed = TRUE)[[1L]]
    out <- character(0)
    for (line in raw_lines) {
        if (!nzchar(line)) {
            out <- c(out, "")
            next
        }
        while (nchar(line) > max_chars) {
            sub <- substr(line, 1L, max_chars)
            sp <- max(gregexpr(" ", sub, fixed = TRUE)[[1L]])
            brk <- if (sp > 0L) sp else max_chars
            out <- c(out, substr(line, 1L, brk))
            line <- substr(line, brk + 1L, nchar(line))
        }
        out <- c(out, line)
    }
    as.list(out)
}

#' Numeric input
#'
#' An [input()] variant that only accepts characters forming a valid
#' number (digits, one leading minus, one dot). on_change receives
#' the parsed numeric; while the text is mid-edit (e.g. "-" or "3."),
#' it receives NA and consumers should guard. min/max are accepted
#' for API symmetry but not enforced.
#'
#' @param id stable string identifying this input
#' @param x,y top-left
#' @param w,h size
#' @param value current numeric value (displayed as text)
#' @param min,max accepted but not enforced
#' @param on_change called with the parsed numeric after each edit
#' @param bg,color,border colors
#' @param size font size in logical pixels
#'
#' @return A list of draw ops including a hit record.
#' @export
number <- function(id, x, y, w, h = 32, value = NULL, min = NULL,
                   max = NULL, on_change = NULL, bg = "#ffffff",
                   color = "#222222", border = "#bbbbbb", size = 14) {
    id <- as.character(id)[1L]
    shown_value <- if (is.null(value) || is.na(value)) {
        ""
    } else {
        as.character(value)
    }
    is_focused <- identical(.flitR_env$focused_input, id)

    out <- list(
        rect(x, y, w, h, border),
        rect(x + 1, y + 1, w - 2, h - 2, bg),
        text(x + 8, y + (h - size) / 2, shown_value, size = size,
            color = color)
    )
    if (is_focused) {
        m <- text_measurement(list(text = shown_value, size = size))
        if (!is.null(m)) {
            cursor_dx <- m$width
        } else {
            cursor_dx <- nchar(shown_value) * size * 0.55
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
                .flitR_env$dirty <- TRUE
            },
            input = list(
                value = shown_value,
                on_change = function(v) {
                    on_change(suppressWarnings(as.numeric(v)))
                },
                filter = "numeric"
            )
        )
    }
    out
}

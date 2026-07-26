#' Replace text with bullets for masked display
#'
#' Character-for-character, so the caret and any width calculation
#' stay meaningful. Called by [input()] when `mask = TRUE`.
#'
#' @param value the real string
#' @param mask logical; return `value` unchanged when FALSE
#' @return the string to draw
#' @keywords internal
mask_text <- function(value, mask = FALSE) {
    if (!isTRUE(mask)) {
        return(value)
    }
    n <- nchar(value)
    if (n == 0L) {
        return("")
    }
    strrep("•", n)
}

#' Measured width of a label, with a fallback
#'
#' text_measurement() answers only once the engine has reported back,
#' so callers need a usable estimate on the first frame.
#'
#' @param label character
#' @param size font size in logical pixels
#' @return numeric width
#' @keywords internal
label_width <- function(label, size) {
    m <- text_measurement(list(text = label, size = size))
    if (!is.null(m)) {
        return(m$width)
    }
    nchar(label) * size * 0.55
}

#' A row of tabs
#'
#' Draws labels in a row with the selected one underlined, and
#' registers a hit zone per tab. Selection lives with the caller: pass
#' the current `selected` in and set it from `on_select`, then rebuild.
#'
#' Only the nav strip is drawn. The caller decides what to render
#' below it, which is what keeps the widget honest about immediate
#' mode: an unselected panel is not hidden, it is simply not emitted.
#'
#' @param id stable string identifying this tab row
#' @param x,y top-left
#' @param labels character vector of tab labels; must be unique
#' @param selected label of the open tab (defaults to the first)
#' @param on_select called with the label of a newly clicked tab. Not
#'   called for a click on the already-selected tab.
#' @param h row height
#' @param gap horizontal space between tabs
#' @param pad horizontal padding inside each tab
#' @param size font size in logical pixels
#' @param color,active_color label colors, unselected and selected
#' @param accent underline color for the selected tab
#' @param rule color of the hairline under the whole row, or NULL
#'
#' @return A list of draw ops including one hit record per tab.
#' @examples
#' tabs("results", 0, 0, c("Text", "Segments"), selected = "Text")
#' @export
tabs <- function(id, x, y, labels, selected = NULL, on_select = NULL,
                 h = 34, gap = 4, pad = 12, size = 14,
                 color = "#666666", active_color = "#111111",
                 accent = "#111111", rule = "#dddddd") {
    id <- as.character(id)[1L]
    labels <- as.character(labels)
    if (length(labels) == 0L) {
        stop("tabs() needs at least one label", call. = FALSE)
    }
    if (anyDuplicated(labels) > 0L) {
        stop("tabs() labels must be unique; duplicated: ",
             paste(unique(labels[duplicated(labels)]), collapse = ", "),
             call. = FALSE)
    }
    if (is.null(selected)) {
        selected <- labels[[1L]]
    }

    out <- list()
    cursor <- x

    for (label in labels) {
        tw <- label_width(label, size) + 2 * pad
        active <- identical(label, selected)

        out[[length(out) + 1L]] <- text(
            cursor + pad, y + (h - size) / 2 - 2, label, size = size,
            color = if (active) active_color else color
        )
        if (active) {
            out[[length(out) + 1L]] <- rect(cursor, y + h - 2, tw, 2, accent)
        }
        if (!is.null(on_select)) {
            # Force the label for this iteration: the click fires long
            # after the loop has moved on.
            local({
                this_label <- label
                out[[length(out) + 1L]] <<- list(
                    op = "hit", id = paste0(id, ":", this_label),
                    x = as.numeric(cursor), y = as.numeric(y),
                    w = as.numeric(tw), h = as.numeric(h),
                    on_click = function() {
                        if (identical(this_label, selected)) {
                            return(invisible(NULL))
                        }
                        .flitR_env$dirty <- TRUE
                        on_select(this_label)
                    }
                )
            })
        }
        cursor <- cursor + tw + gap
    }

    if (!is.null(rule)) {
        # Drawn first so the active underline sits on top of it.
        out <- c(list(rect(x, y + h - 1, cursor - x - gap, 1, rule)), out)
    }

    out
}

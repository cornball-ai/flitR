# Text measurement cache. The Dart shim ships actual paragraph dimensions
# back via the "measurement" event whenever it draws a text op. Layout
# code reads the cache; first-render layout uses a heuristic and is
# replaced once measurements arrive on subsequent frames.

.measure_key <- function(text, size) {
    paste0(round(as.numeric(size), 3), "\x01", text)
}

cache_measurement <- function(text, size, width, height) {
    if (is.null(.flitR_env$text_measures)) {
        .flitR_env$text_measures <- list()
    }
    if (is.null(text) || is.null(size) || is.null(width) || is.null(height)) {
        return(invisible(NULL))
    }
    key <- .measure_key(text, size)
    prev <- .flitR_env$text_measures[[key]]
    new <- list(width = as.numeric(width), height = as.numeric(height))
    .flitR_env$text_measures[[key]] <- new
    # Re-layout if measurement changed materially. Threshold avoids
    # cascading rebuilds for ~zero-width changes.
    if (is.null(prev) ||
        abs(prev$width - new$width) > 0.5 ||
        abs(prev$height - new$height) > 0.5) {
        .flitR_env$dirty <- TRUE
    }
    invisible(NULL)
}

# Looks up a cached measurement for a text op. Returns NULL if none.
text_measurement <- function(op) {
    if (is.null(.flitR_env$text_measures)) {
        return(NULL)
    }
    key <- .measure_key(op$text, op$size %||% 14)
    .flitR_env$text_measures[[key]]
}


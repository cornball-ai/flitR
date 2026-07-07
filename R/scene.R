#' Build a scene
#'
#' A scene is a flat list of draw operations rendered in order onto a canvas
#' of the given size. Compound widgets like [button()] and layout
#' primitives like [column()] return lists of ops rather than one op; the
#' scene flattens those out. Any "hit" ops emitted by [button()] are
#' stripped from the wire scene and used to register click hit zones in
#' the package env.
#'
#' @param ... draw operations, compound widgets, or layouts
#' @param width,height canvas size in logical pixels
#'
#' @return A `flitR_scene` object suitable for [render()] or [show()].
#' @export
scene <- function(..., width = 800, height = 600) {
    ops <- flatten_ops(list(...))

    # Pull hit ops out and register them with the click dispatcher. They
    # carry on_click closures, which can't survive JSON serialization.
    hits <- Filter(function(o) identical(o$op, "hit"), ops)
    if (length(hits) > 0L) {
        if (is.null(.flitR_env$widgets)) {
            .flitR_env$widgets <- list()
        }
        for (h in hits) {
            h$op <- NULL # the registry entry is the hit op minus the tag
            .flitR_env$widgets[[h$id]] <- h
        }
    }
    ops <- Filter(function(o) !identical(o$op, "hit"), ops)

    # Overlay ops (popups) draw last so they paint on top; draw order
    # is z-order for the shim.
    is_overlay <- vapply(ops, function(o) isTRUE(o$overlay), logical(1L))
    ops <- c(ops[!is_overlay], ops[is_overlay])

    structure(
              list(width = as.numeric(width), height = as.numeric(height), ops = ops),
              class = "flitR_scene"
    )
}

# Walks a list of mixed ops and compound widgets, returning a flat list of
# ops (each a named list with an "op" field).
flatten_ops <- function(items) {
    out <- list()
    for (item in items) {
        if (is.list(item) && !is.null(item$op)) {
            out[[length(out) + 1L]] <- item
        } else if (is.list(item)) {
            sub <- flatten_ops(item)
            out <- c(out, sub)
        }
    }
    out
}

#' Draw operations
#'
#' Each function returns a list describing one draw operation. Pass them to
#' [scene()] to compose a frame.
#'
#' @param x,y top-left corner in logical pixels
#' @param w,h width and height in logical pixels
#' @param color color string, either a hex literal `"#RRGGBB"` /
#'   `"#RRGGBBAA"` or a base R named color (`"red"`, `"steelblue"`, ...)
#' @param text string to draw
#' @param size font size in logical pixels
#'
#' @name flitR_ops
NULL

#' @rdname flitR_ops
#' @export
clear <- function(color = "#FFFFFF") {
    list(op = "clear", color = normalize_color(color))
}

#' @rdname flitR_ops
#' @export
rect <- function(x, y, w, h, color = "#000000") {
    list(op = "rect",
         x = as.numeric(x), y = as.numeric(y),
         w = as.numeric(w), h = as.numeric(h),
         color = normalize_color(color))
}

#' @rdname flitR_ops
#' @param r corner radius in logical pixels (for `rrect`)
#' @param border optional stroke color for `rrect`; `NULL` for no border
#' @param bw border (stroke) width in logical pixels
#' @export
rrect <- function(x, y, w, h, r = 6, color = "#000000", border = NULL, bw = 1) {
    op <- list(op = "rrect",
               x = as.numeric(x), y = as.numeric(y),
               w = as.numeric(w), h = as.numeric(h),
               r = as.numeric(r))
    if (!is.null(color)) {
        op$color <- normalize_color(color)
    }
    if (!is.null(border)) {
        op$border <- normalize_color(border)
        op$bw <- as.numeric(bw)
    }
    op
}

#' @rdname flitR_ops
#' @export
text <- function(x, y, text, size = 14, color = "#000000") {
    list(op = "text",
         x = as.numeric(x), y = as.numeric(y),
         text = as.character(text)[1],
         size = as.numeric(size),
         color = normalize_color(color))
}

#' @rdname flitR_ops
#' @param png a raw vector of PNG bytes, a path to a PNG file, or a
#'   base64 string of PNG bytes (passed through as-is)
#' @export
image <- function(x, y, w, h, png) {
    if (is.character(png) && length(png) == 1L && file.exists(png)) {
        png <- readBin(png, "raw", file.info(png)$size)
    }
    data <- if (is.raw(png)) {
        jsonlite::base64_enc(png)
    } else if (is.character(png) && length(png) == 1L) {
        png
    } else {
        stop("png must be raw PNG bytes, a PNG path, or a base64 string",
             call. = FALSE)
    }
    list(op = "image",
         x = as.numeric(x), y = as.numeric(y),
         w = as.numeric(w), h = as.numeric(h),
         data = gsub("[\r\n]", "", data))
}

normalize_color <- function(c) {
    if (length(c) != 1 || !is.character(c)) {
        stop("color must be a single string", call. = FALSE)
    }
    if (startsWith(c, "#")) {
        s <- substring(c, 2)
        if (nchar(s) == 6) {
            return(paste0("#", toupper(s), "FF"))
        }
        if (nchar(s) == 8) {
            return(paste0("#", toupper(s)))
        }
        stop("hex color must be #RRGGBB or #RRGGBBAA", call. = FALSE)
    }
    rgb <- grDevices::col2rgb(c, alpha = FALSE)
    sprintf("#%02X%02X%02XFF", rgb[1L, 1L], rgb[2L, 1L], rgb[3L, 1L])
}


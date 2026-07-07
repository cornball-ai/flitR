# Layout primitives. Each one returns a list of absolute-positioned draw
# ops (rect / text / hit). They work by translating the ops their children
# would produce by a running offset and concatenating them. Children can be
# leaf ops, [button()]s, or nested layouts; everything reduces to a flat
# list of ops by the time scene() sees it.
#
# Sizing: each op declares its own bounding box (rect from w/h, text from
# size and a heuristic glyph width, hit from w/h). A layout's "natural"
# size is the bounding box of its children's ops.

#' Vertical stack
#'
#' Stacks children top-to-bottom with `gap` pixels between them. The whole
#' stack starts at `(x, y)` (default `(0, 0)`).
#'
#' @param ... children: ops, [button()]s, or nested layouts
#' @param x,y top-left of the stack
#' @param gap pixels of vertical space between children
#' @export
column <- function(..., x = 0, y = 0, gap = 0) {
    children <- list(...)
    ops <- list()
    cur_dy <- 0
    for (ch in children) {
        flat <- flatten_ops(list(ch))
        if (length(flat) == 0L) {
            next
        }
        box <- bbox(flat)
        for (op in flat) {
            ops[[length(ops) + 1L]] <- translate_op(op, x - box$x_min,
                y + cur_dy - box$y_min)
        }
        cur_dy <- cur_dy + box$height + gap
    }
    ops
}

#' Horizontal stack
#'
#' Stacks children left-to-right with `gap` pixels between them. The whole
#' stack starts at `(x, y)` (default `(0, 0)`).
#'
#' @param ... children: ops, [button()]s, or nested layouts
#' @param x,y top-left of the stack
#' @param gap pixels of horizontal space between children
#' @export
row <- function(..., x = 0, y = 0, gap = 0) {
    children <- list(...)
    ops <- list()
    cur_dx <- 0
    for (ch in children) {
        flat <- flatten_ops(list(ch))
        if (length(flat) == 0L) {
            next
        }
        box <- bbox(flat)
        for (op in flat) {
            ops[[length(ops) + 1L]] <- translate_op(op, x + cur_dx - box$x_min,
                y - box$y_min)
        }
        cur_dx <- cur_dx + box$width + gap
    }
    ops
}

#' Add space around a child
#'
#' Wraps the child ops with `n` pixels of empty space on every side
#' (or use `top`/`right`/`bottom`/`left` to set sides individually).
#'
#' @param child a child element (op, button, layout)
#' @param n shorthand for equal padding on all sides
#' @param top,right,bottom,left per-side padding in pixels
#' @export
padding <- function(child, n = NULL, top = 0, right = 0, bottom = 0, left = 0) {
    if (!is.null(n)) {
        top <- right <- bottom <- left <- n
    }
    flat <- flatten_ops(list(child))
    if (length(flat) == 0L) {
        return(list())
    }
    box <- bbox(flat)
    lapply(flat, function(op) {
        translate_op(op, left - box$x_min, top - box$y_min)
    })
}

# --- internals --------------------------------------------------------------

# Translates any op that has x/y fields. Hit ops carry x/y too so they
# move with the visuals; rect and text obviously do.
translate_op <- function(op, dx, dy) {
    if (!is.null(op$x)) {
        op$x <- op$x + dx
    }
    if (!is.null(op$y)) {
        op$y <- op$y + dy
    }
    op
}

# Bounding box of a flat list of ops, in their declared coords.
# Overlay ops (popups) are excluded: they draw on top of other content
# and must not reflow the layout around them.
bbox <- function(ops) {
    ops <- Filter(function(o) !isTRUE(o$overlay), ops)
    if (length(ops) == 0L) {
        return(list(x_min = 0, y_min = 0, x_max = 0, y_max = 0,
                    width = 0, height = 0))
    }
    x1 <- vapply(ops, op_x_min, numeric(1L))
    y1 <- vapply(ops, op_y_min, numeric(1L))
    x2 <- vapply(ops, op_x_max, numeric(1L))
    y2 <- vapply(ops, op_y_max, numeric(1L))
    list(x_min = min(x1), y_min = min(y1),
         x_max = max(x2), y_max = max(y2),
         width = max(x2) - min(x1),
         height = max(y2) - min(y1))
}

op_x_min <- function(op) if (is.null(op$x)) 0 else op$x
op_y_min <- function(op) if (is.null(op$y)) 0 else op$y

op_x_max <- function(op) {
    if (op$op %in% c("rect", "hit", "image")) {
        return(op$x + op$w)
    }
    if (op$op == "text") {
        m <- text_measurement(op)
        if (!is.null(m)) {
            w <- m$width
        } else {
            w <- nchar(op$text) * op_size(op) * 0.55
        }
        return(op$x + w)
    }
    op$x %||% 0
}

op_y_max <- function(op) {
    if (op$op %in% c("rect", "hit", "image")) {
        return(op$y + op$h)
    }
    if (op$op == "text") {
        m <- text_measurement(op)
        if (!is.null(m)) {
            h <- m$height
        } else {
            h <- op_size(op) * 1.4
        }
        return(op$y + h)
    }
    op$y %||% 0
}

op_size <- function(op) if (is.null(op$size)) 14 else op$size

`%||%` <- function(a, b) if (is.null(a)) b else a


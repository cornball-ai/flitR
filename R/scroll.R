# Scrollable viewport. Content ops are translated into the viewport and
# filtered to the visible range. Scroll events within the zone bounds are
# routed to on_scroll before the global scroll handler fires.
#
# Limitation: there is no clip op in the wire protocol, so ops that partially
# overlap the top or bottom edge bleed slightly. Ops entirely outside the
# viewport are filtered out.

#' Scrollable viewport
#'
#' Renders `...` children positioned from `(0, 0)` into a clipped viewport
#' at `(x, y, w, h)`. Children that fall entirely outside the visible range
#' are omitted; those that overlap the edges are included (no sub-pixel clip).
#'
#' Scroll events that land inside the viewport are routed to `on_scroll`
#' before the global [on_scroll()] handler. Use a [state()] cell for
#' `scroll_y` and increment it inside `on_scroll`.
#'
#' @param id stable string identifying this scroll zone
#' @param x,y top-left of the viewport
#' @param w,h size of the viewport
#' @param ... child ops or layouts, positioned from `(0, 0)`
#' @param scroll_y current vertical scroll offset in pixels (non-negative);
#'   pass by name (it follows `...`)
#' @param on_scroll called as `on_scroll(dx, dy)` for scroll events in zone.
#'   Typically increments the `scroll_y` state cell and clamps to content
#'   range; pass by name (it follows `...`).
#' @param bg background color drawn before content
#'
#' @return A list of draw ops.
#' @export
scroll_view <- function(id, x, y, w, h, ..., scroll_y = 0,
                        on_scroll = NULL, bg = "#ffffff") {
    id <- as.character(id)[1L]
    sy <- max(0, as.numeric(scroll_y))

    content <- flatten_ops(list(...))

    # Content bounding box (used to register content_h for callers)
    content_h <- if (length(content) > 0L) bbox(content)$height else 0

    # Register scroll zone so dispatch_scroll() can route events here
    if (is.null(.flitR_env$scroll_zones)) .flitR_env$scroll_zones <- list()
    .flitR_env$scroll_zones[[id]] <- list(
        x = as.numeric(x), y = as.numeric(y),
        w = as.numeric(w), h = as.numeric(h),
        on_scroll  = on_scroll,
        content_h  = content_h,
        viewport_h = as.numeric(h)
    )

    # Translate content: align top-left of content bbox to (x, y - sy)
    translated <- if (length(content) > 0L) {
        box <- bbox(content)
        lapply(content, function(op) translate_op(op, x - box$x_min,
                                                   y - box$y_min - sy))
    } else {
        list()
    }

    # Filter: keep ops whose bounding box intersects [y, y+h]
    visible <- Filter(function(op) {
        op_y_max(op) > y && op_y_min(op) < y + h
    }, translated)

    c(list(rect(x, y, w, h, bg)), visible)
}

# Called by handle_event_json for scroll events. Returns TRUE if the event
# was consumed by a registered scroll zone (preventing global handler from firing).
dispatch_scroll <- function(ex, ey, dx, dy) {
    if (is.null(.flitR_env$scroll_zones)) return(FALSE)
    for (sz in .flitR_env$scroll_zones) {
        if (ex >= sz$x && ex < sz$x + sz$w &&
            ey >= sz$y && ey < sz$y + sz$h) {
            if (!is.null(sz$on_scroll)) {
                tryCatch(sz$on_scroll(dx, dy),
                         error = function(e) message("flitR scroll error: ",
                                                      conditionMessage(e)))
                return(TRUE)
            }
        }
    }
    FALSE
}

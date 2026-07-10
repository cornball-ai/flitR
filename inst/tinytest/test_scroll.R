# scroll_view: zone registration, event routing, content clipping.
# Driven through handle_event_json with synthetic scroll events.

env <- flitR:::.flitR_env
reset <- function() {
    env$widgets <- list()
    env$scroll_zones <- list()
    env$handlers <- list()
    env$dirty <- FALSE
}
scroll <- function(x, y, dx, dy) {
    flitR:::handle_event_json(sprintf(
        '{"kind":"scroll","x":%d,"y":%d,"dx":%g,"dy":%g}', x, y, dx, dy))
}

# --- scroll_view registers a zone and returns a bg rect + content ---
reset()
moved <- NULL
ops <- scroll_view("list", 10, 10, w = 200, h = 100, scroll_y = 0,
    on_scroll = function(dx, dy) moved <<- c(dx, dy),
    rect(0, 0, 180, 40, "#ff0000"),
    rect(0, 300, 180, 40, "#00ff00"))
expect_true("list" %in% names(env$scroll_zones))
zone <- env$scroll_zones[["list"]]
expect_equal(zone$x, 10)
expect_equal(zone$h, 100)
expect_true(zone$content_h >= 340) # spans both rects

# first op is the viewport background
expect_equal(ops[[1]]$op, "rect")
# the far-below rect (y=300) is filtered out at scroll_y = 0
ys <- vapply(ops[-1], function(o) o$y, numeric(1))
expect_true(all(ys < 110))

# --- scroll inside the zone routes to on_scroll and is consumed ---
reset()
env$handlers <- list(scroll = function(x, y, dx, dy) {
    stop("global scroll should not fire when a zone consumes")
})
scroll_view("z", 0, 0, w = 100, h = 100, on_scroll = function(dx, dy) NULL)
got <- NULL
env$scroll_zones[["z"]]$on_scroll <- function(dx, dy) got <<- c(dx, dy)
scroll(50, 50, 0, -3)          # inside the zone
expect_equal(got, c(0, -3))

# --- scroll outside any zone falls through to the global handler ---
reset()
fired <- NULL
flitR::on_scroll(function(x, y, dx, dy) fired <<- c(x, y, dx, dy))
scroll_view("z", 0, 0, w = 100, h = 100, on_scroll = function(dx, dy) NULL)
scroll(500, 500, 0, -3)        # outside the zone
expect_equal(fired, c(500, 500, 0, -3))

# --- content translates with scroll_y ---
# on_scroll follows ... in the signature, so content passed
# positionally always flows to ...; on_scroll is named-only.
# Tall content (h=200) stays visible at both offsets.
reset()
ops0 <- scroll_view("s", 0, 0, w = 100, h = 100, scroll_y = 0,
    on_scroll = NULL, rect(0, 0, 80, 200, "#000000"))
y0 <- ops0[[2]]$y
ops1 <- (function() {
    env$scroll_zones <- list()
    scroll_view("s", 0, 0, w = 100, h = 100, scroll_y = 30,
        on_scroll = NULL, rect(0, 0, 80, 200, "#000000"))
})()
y1 <- ops1[[2]]$y
expect_equal(y0 - y1, 30) # content shifts up by scroll_y

reset()

# --- on_scroll after ... : positional content no longer binds to it ---
reset()
# no on_scroll named; the rect is positional content, not the handler
ops <- scroll_view("p", 0, 0, w = 100, h = 100, rect(0, 0, 80, 40, "#000000"))
expect_true("p" %in% names(env$scroll_zones))
expect_equal(env$scroll_zones[["p"]]$content_h, 40) # content was seen
expect_equal(length(ops), 2L) # bg + the visible content rect
reset()

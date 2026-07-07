# select widget: overlay popup, z-priority dispatch, open/close state.
# All driven through handle_event_json with synthetic clicks -- no
# window or daemon needed since hit-testing is R-side.

env <- flitR:::.flitR_env
reset <- function() {
    env$widgets <- list()
    env$open_select <- NULL
    env$focused_input <- NULL
    env$dirty <- FALSE
}
click <- function(x, y) {
    flitR:::handle_event_json(
        sprintf('{"kind":"click","x":%d,"y":%d}', x, y)
    )
}
build <- function(...) {
    env$widgets <- list() # callers clear before rebuild; so do we
    invisible(scene(..., width = 400, height = 400))
}

picked <- NULL
sel <- function() {
    select("engine", 10, 10, w = 150, h = 32,
        value = "a", choices = c(Alpha = "a", Bravo = "b"),
        on_change = function(v) picked <<- v)
}

# --- closed: only the header hit registers; wire has no popup ---
reset()
sc <- scene(sel(), width = 400, height = 400)
expect_true("engine" %in% names(env$widgets))
expect_false(any(grepl("_opt", names(env$widgets))))
expect_false(any(vapply(sc$ops, function(o) isTRUE(o$overlay), logical(1L))))

# --- clicking the header opens ---
click(20, 20)
expect_equal(env$open_select, "engine")
expect_true(env$dirty)

# --- open: rebuild registers option hits; overlay ops drawn last ---
reset()
env$open_select <- "engine"
sc <- scene(sel(), width = 400, height = 400)
expect_true(all(c("engine_opt1", "engine_opt2") %in% names(env$widgets)))
overlay_flags <- vapply(sc$ops, function(o) isTRUE(o$overlay), logical(1L))
expect_true(any(overlay_flags))
# all overlay ops come after all base ops
expect_true(min(which(overlay_flags)) > max(which(!overlay_flags)))
# no hit ops on the wire
expect_false(any(vapply(sc$ops, function(o) identical(o$op, "hit"),
    logical(1L))))

# --- clicking option 2 fires on_change and closes ---
# popup starts at y = 10 + 32 + 2 = 44; row 2 spans y 71..97
click(20, 80)
expect_equal(picked, "b")
expect_null(env$open_select)

# --- z-priority: popup row beats an overlapping z-0 widget ---
reset()
env$open_select <- "engine"
other_clicked <- FALSE
build(
    sel(),
    button("under", 10, 60, w = 150, h = 40, label = "Under",
        on_click = function() other_clicked <<- TRUE)
)
# (20, 80) is inside BOTH the popup's second row and the button
picked <- NULL
click(20, 80)
expect_equal(picked, "b")
expect_false(other_clicked)

# closed select: same click now reaches the button
build(
    sel(),
    button("under", 10, 60, w = 150, h = 40, label = "Under",
        on_click = function() other_clicked <<- TRUE)
)
click(20, 80)
expect_true(other_clicked)

# --- click outside closes the popup ---
reset()
env$open_select <- "engine"
build(sel())
click(390, 390)
expect_null(env$open_select)
expect_true(env$dirty)

# --- overlay ops are excluded from layout bbox ---
reset()
closed_box <- flitR:::bbox(flitR:::flatten_ops(list(sel())))
env$open_select <- "engine"
open_box <- flitR:::bbox(flitR:::flatten_ops(list(sel())))
expect_equal(open_box$height, closed_box$height)
expect_equal(open_box$width, closed_box$width)

reset()

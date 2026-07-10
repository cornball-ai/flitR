# textarea (multiline Enter) and number (char filter) widgets, driven
# through the real typing pipeline with synthetic events.

env <- flitR:::.flitR_env
reset <- function() {
    env$widgets <- list()
    env$open_select <- NULL
    env$focused_input <- NULL
    env$dirty <- FALSE
}
type_char <- function(ch) {
    flitR:::handle_event_json(
        sprintf('{"kind":"char","codepoint":%d}', utf8ToInt(ch))
    )
}
press_key <- function(code) {
    flitR:::handle_event_json(
        sprintf('{"kind":"key","key":%d,"scancode":0,"action":1,"mods":0}',
            code)
    )
}
ENTER <- 257L
ESC <- 256L

# --- textarea: Enter inserts newline, stays focused; Esc blurs ---
reset()
val <- ""
scene(textarea("notes", 10, 10, w = 200, rows = 3, value = val,
    on_change = function(v) val <<- v), width = 400, height = 400)
env$focused_input <- "notes"

type_char("h")
type_char("i")
expect_equal(val, "hi")
press_key(ENTER)
expect_equal(val, "hi\n")
expect_equal(env$focused_input, "notes")
type_char("y")
expect_equal(val, "hi\ny")
press_key(ESC)
expect_null(env$focused_input)

# textarea height follows rows; hit record carries multiline
reset()
ops <- flitR:::flatten_ops(list(textarea("t", 0, 0, w = 100, rows = 5,
    value = "", on_change = function(v) NULL)))
hit <- Filter(function(o) identical(o$op, "hit"), ops)[[1L]]
expect_true(isTRUE(hit$input$multiline))
expect_equal(hit$h, 5 * (14 * 1.6) + 12) # rows * (size * line_height) + pad

# caret sits on the last line when focused
reset()
env$focused_input <- "t2"
ops <- flitR:::flatten_ops(list(textarea("t2", 0, 0, w = 100, rows = 3,
    value = "ab\ncd", on_change = function(v) NULL)))
rects <- Filter(function(o) identical(o$op, "rect"), ops)
caret <- rects[[length(rects)]]
# one newline -> second display line; caret y = py + line_h + 2,
# line_h = size(14) * line_height(1.6)
expect_equal(caret$y, 6 + 1 * (14 * 1.6) + 2)
expect_equal(caret$h, 14) # caret height tracks the font size

# --- single-line input: Enter still blurs (regression) ---
reset()
val1 <- ""
scene(input("one", 10, 10, w = 100, h = 32, value = "",
    on_change = function(v) val1 <<- v), width = 400, height = 400)
env$focused_input <- "one"
type_char("x")
press_key(ENTER)
expect_null(env$focused_input)
expect_equal(val1, "x")

# --- number: filter admits digits, one minus, one dot ---
reset()
num <- NULL
scene(number("n", 10, 10, w = 100, h = 32, value = NULL,
    on_change = function(v) num <<- v), width = 400, height = 400)
env$focused_input <- "n"

type_char("-")
expect_true(is.na(num)) # mid-edit "-" parses NA
type_char("a") # rejected
type_char("3")
expect_equal(num, -3)
type_char(".")
type_char("5")
expect_equal(num, -3.5)
type_char(".") # second dot rejected
expect_equal(num, -3.5)
type_char("-") # minus not at start rejected
expect_equal(num, -3.5)
# widget-side cached string only accumulated legal chars
expect_equal(env$widgets[["n"]]$input$value, "-3.5")

# backspace flows through the numeric on_change too
press_key(259L)
expect_equal(num, -3)

reset()

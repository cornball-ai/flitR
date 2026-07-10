# textarea soft word-wrap (wrap = TRUE default), ported from PR #2.

wrap_text <- flitR:::.wrap_text
text_lines <- function(ops) {
    Filter(function(o) identical(o$op, "text"),
        flitR:::flatten_ops(ops))
}

# --- .wrap_text unit behavior ---
# empty -> one empty line
expect_equal(wrap_text("", 100, 14), list(""))
# short line stays whole
expect_equal(wrap_text("hi there", 400, 14), list("hi there"))
# hard newlines split, blank lines preserved
expect_equal(wrap_text("a\n\nb", 400, 14), list("a", "", "b"))
# long line wraps at a space (max_chars = floor(max_px/(size*0.55)))
w <- wrap_text("aaaa bbbb cccc dddd", 60, 14) # max_chars = floor(60/7.7)=7
expect_true(length(w) > 1L)
# no fragment exceeds the char budget
expect_true(all(vapply(w, nchar, integer(1)) <= 7L))
# a single word longer than the budget hard-breaks rather than looping
expect_true(length(wrap_text("abcdefghijklmnop", 40, 14)) >= 2L)

# --- textarea renders one text op per wrapped line ---
env <- flitR:::.flitR_env
env$focused_input <- NULL
long <- paste(rep("word", 20), collapse = " ")
wrapped <- textarea("t", 0, 0, w = 120, rows = 6, value = long)
plain <- textarea("t", 0, 0, w = 120, rows = 6, value = long, wrap = FALSE)
expect_true(length(text_lines(list(wrapped))) >
    length(text_lines(list(plain)))) # wrapping produces more lines
expect_equal(length(text_lines(list(plain))), 1L) # no hard breaks -> 1 line

# lines are clipped to the visible box (rows caps how many render)
tall <- textarea("t", 0, 0, w = 60, rows = 2, value = long) # many wraps
n_visible <- length(text_lines(list(tall)))
expect_true(n_visible <= 3L) # ~2 rows of content fit

# --- glinty's native call shape still works (wrap defaults on) ---
ta <- textarea("notes", 0, 0, w = 300, rows = 4, value = "hello world",
    on_change = function(v) NULL)
hit <- Filter(function(o) identical(o$op, "hit"),
    flitR:::flatten_ops(list(ta)))[[1L]]
expect_true(isTRUE(hit$input$multiline))
expect_equal(hit$input$value, "hello world")

env$focused_input <- NULL

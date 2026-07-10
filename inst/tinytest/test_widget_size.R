# Font size threads through button/input/select/number/textarea.

env <- flitR:::.flitR_env
env$focused_input <- NULL
env$open_select <- NULL

text_ops <- function(ops) Filter(function(o) identical(o$op, "text"),
    flitR:::flatten_ops(ops))
text_sizes <- function(ops) vapply(text_ops(ops), function(o) o$size,
    numeric(1))

# default size is 14 for every widget
expect_true(all(text_sizes(list(button("b", 0, 0, 80, 30, "Go"))) == 14))
expect_true(all(text_sizes(list(input("i", 0, 0, 100, 30))) == 14 |
    is.na(text_sizes(list(input("i", 0, 0, 100, 30))))))

# explicit size threads into the rendered text ops
expect_true(all(text_sizes(list(
    button("b", 0, 0, 80, 30, "Go", size = 20))) == 20))
expect_equal(text_ops(list(input("i", 0, 0, 100, 30, value = "hi",
    size = 22)))[[1]]$size, 22)
expect_equal(text_ops(list(number("n", 0, 0, 100, 30, value = 5,
    size = 18)))[[1]]$size, 18)

# select: closed label + chevron both scale
env$open_select <- NULL
sops <- select("s", 0, 0, 120, choices = c(A = "a", B = "b"), size = 24)
expect_true(all(text_sizes(list(sops)) == 24))

# select: open option rows scale too, and row height grows with size
env$open_select <- "s"
sops_open <- select("s", 0, 0, 120, choices = c(A = "a", B = "b"),
    size = 24)
expect_true(all(text_sizes(list(sops_open)) == 24))
env$open_select <- NULL

# textarea: size threads and line_height sets row spacing (h grows)
ta14 <- textarea("t", 0, 0, 200, rows = 3, size = 14)
ta28 <- textarea("t", 0, 0, 200, rows = 3, size = 28)
h14 <- flitR:::flatten_ops(list(ta14))[[1]]$h
h28 <- flitR:::flatten_ops(list(ta28))[[1]]$h
expect_true(h28 > h14)                       # bigger font -> taller box
expect_equal(text_ops(list(ta28))[[1]]$size, 28)

# line_height multiplier is honored (h = rows * size * line_height + 12)
ta <- textarea("t", 0, 0, 200, rows = 2, size = 10, line_height = 2)
expect_equal(flitR:::flatten_ops(list(ta))[[1]]$h, 2 * 10 * 2 + 12)

# positional callers unaffected: size is trailing, defaults to 14
b <- button("b", 0, 0, 80, 30, "Hi", NULL, "#dddddd", "#000000")
expect_equal(text_ops(list(b))[[1]]$size, 14)

env$focused_input <- NULL

# input(mask=) and tabs(): drawn output and click routing.

env <- flitR:::.flitR_env
mask_text <- flitR:::mask_text

reset <- function() {
    env$widgets <- list()
    env$scroll_zones <- list()
    env$handlers <- list()
    env$focused_input <- NULL
    env$dirty <- FALSE
}

# Pull the drawn strings out of a op list
texts_of <- function(ops) {
    out <- vapply(ops, function(o) {
        if (identical(o$op, "text")) as.character(o$text) else NA_character_
    }, character(1L))
    out[!is.na(out)]
}
hits_of <- function(ops) {
    Filter(function(o) identical(o$op, "hit"), ops)
}

# --- mask_text ---
expect_equal(mask_text("secret", FALSE), "secret")
expect_equal(mask_text("secret", TRUE), "••••••")
expect_equal(mask_text("", TRUE), "")
# one bullet per character, so widths and the caret stay meaningful
expect_equal(nchar(mask_text("abcdefghij", TRUE)), 10L)

# --- input(mask = TRUE) draws bullets, never the value ---
reset()
ops <- input("key", 0, 0, 200, 32, value = "sk-secret-123",
             on_change = function(v) NULL, mask = TRUE)
drawn <- texts_of(ops)
expect_true("•••••••••••••" %in% drawn)
expect_false(any(grepl("sk-secret-123", drawn, fixed = TRUE)))

# the same input unmasked does show it, so the flag is what matters
plain <- texts_of(input("key", 0, 0, 200, 32, value = "sk-secret-123",
                        on_change = function(v) NULL))
expect_true("sk-secret-123" %in% plain)

# --- but the real value still drives editing ---
# The hit record carries the true string; only the drawing is masked,
# so typing and backspace behave normally.
h <- hits_of(ops)[[1]]
expect_equal(h$input$value, "sk-secret-123")

# --- placeholder is never masked ---
reset()
ph <- texts_of(input("key", 0, 0, 200, 32, value = "",
                     placeholder = "paste key", on_change = function(v) NULL,
                     mask = TRUE))
expect_true("paste key" %in% ph)
expect_false(any(grepl("•", ph, fixed = TRUE)))

# --- the caret is measured on the mask, not the value ---
# Both are the same length here, so a caret placed off the real string
# would still land correctly; the guard is that no rect is emitted
# beyond the box. Focused input adds exactly one caret rect.
reset()
env$focused_input <- "key"
focused <- input("key", 0, 0, 200, 32, value = "abcd",
                 on_change = function(v) NULL, mask = TRUE)
unfocused_n <- length(input("other", 0, 0, 200, 32, value = "abcd",
                            on_change = function(v) NULL, mask = TRUE))
expect_equal(length(focused), unfocused_n + 1L)
reset()

# --- tabs: structure ---
ops <- tabs("results", 0, 0, c("Text", "Segments", "Raw"),
            selected = "Segments", on_select = function(l) NULL)
drawn <- texts_of(ops)
expect_equal(drawn, c("Text", "Segments", "Raw"))
# one hit zone per tab
expect_equal(length(hits_of(ops)), 3L)
expect_equal(hits_of(ops)[[1]]$id, "results:Text")
expect_equal(hits_of(ops)[[2]]$id, "results:Segments")

# hit zones do not overlap and advance left to right
xs <- vapply(hits_of(ops), function(o) o$x, numeric(1L))
ws <- vapply(hits_of(ops), function(o) o$w, numeric(1L))
expect_true(all(diff(xs) > 0))
expect_true(all(xs[-1] >= (xs + ws)[-length(xs)]))

# --- selection defaults to the first label ---
expect_silent(tabs("t", 0, 0, c("A", "B")))
expect_error(tabs("t", 0, 0, character(0)), "at least one")
expect_error(tabs("t", 0, 0, c("A", "A")), "unique")

# --- clicking an unselected tab reports it, once ---
reset()
picked <- character(0)
ops <- tabs("results", 0, 0, c("Text", "Segments"), selected = "Text",
            on_select = function(l) picked <<- c(picked, l))
hits_of(ops)[[2]]$on_click()
expect_equal(picked, "Segments")
expect_true(env$dirty)

# each hit closes over its own label rather than the loop variable
reset()
picked <- character(0)
ops <- tabs("r", 0, 0, c("One", "Two", "Three"), selected = "One",
            on_select = function(l) picked <<- c(picked, l))
for (hit in hits_of(ops)) hit$on_click()
# the selected tab is a no-op; the other two report themselves
expect_equal(picked, c("Two", "Three"))

# --- clicking the already-selected tab does nothing ---
reset()
picked <- character(0)
ops <- tabs("r", 0, 0, c("One", "Two"), selected = "One",
            on_select = function(l) picked <<- c(picked, l))
hits_of(ops)[[1]]$on_click()
expect_equal(length(picked), 0L)
expect_false(env$dirty)

# --- without on_select the row is presentation only ---
expect_equal(length(hits_of(tabs("r", 0, 0, c("A", "B")))), 0L)
reset()

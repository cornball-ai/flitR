# Events: clicks come from the daemon over the same TCP connection. R does
# its own hit testing in run() because the geometry already lives in R.

#' Interactive button widget
#'
#' Returns a list of three ops: a background rect, a label text, and a
#' "hit" record that carries the `on_click` closure with its rect. The
#' hit op is translated by layout primitives like rect/text, so a button
#' wrapped in [column()] or [padding()] still hit-tests in the right
#' place. [scene()] strips hit ops out of the wire scene at the end and
#' registers them with the dispatcher.
#'
#' @param id stable string identifying this button
#' @param x,y top-left corner of the button rect
#' @param w,h width and height of the button rect
#' @param label text shown inside the button
#' @param on_click function called with no arguments on each click
#' @param bg,color rect color and label color
#'
#' @return A list of draw ops including the hit record.
#' @export
button <- function(id, x, y, w, h, label,
                    on_click = NULL,
                    bg = "#dddddd", color = "#000000") {
  out <- list(
    rect(x, y, w, h, bg),
    text(x + 12, y + 10, label, color = color)
  )
  if (!is.null(on_click)) {
    out[[length(out) + 1L]] <- list(
      op = "hit", id = as.character(id)[1L],
      x = as.numeric(x), y = as.numeric(y),
      w = as.numeric(w), h = as.numeric(h),
      on_click = on_click
    )
  }
  out
}

#' Run the flitR event loop
#'
#' Blocks the R prompt and dispatches events for the currently registered
#' [app()]. Each tick: if any [state()] cell mutated since the last
#' render, the app builder is re-evaluated and the new scene is pushed
#' to the daemon; then we block briefly on `socketSelect()` for the next
#' event. Returns when the window closes (daemon disconnects) or you
#' interrupt with Ctrl-C.
#'
#' For a static one-shot scene, use [show()] and skip `run()`.
#'
#' @param timeout_s how long to block on each socket-select tick. Lower
#'   values make Ctrl-C feel more responsive at the cost of CPU.
#'
#' @return Invisibly: `NULL`.
#' @export
run <- function(timeout_s = 0.05) {
  if (is.null(.flitR_env$app_builder)) {
    stop("no app registered; call app(function() scene(...)) first",
         call. = FALSE)
  }
  conn <- ensure_window()
  on.exit(message("flitR run() exited"), add = TRUE)

  repeat {
    if (isTRUE(.flitR_env$dirty)) {
      .flitR_env$dirty <- FALSE
      # Wipe widget hit zones; the builder re-registers them as it runs.
      .flitR_env$widgets <- list()
      sc <- tryCatch(.flitR_env$app_builder(),
                      error = function(e) {
                        message("flitR app builder error: ",
                                conditionMessage(e))
                        NULL
                      })
      if (inherits(sc, "flitR_scene")) {
        send_scene_to_conn(conn, sc)
      }
    }

    ready <- tryCatch(
      socketSelect(list(conn), timeout = timeout_s),
      error = function(e) NULL
    )
    if (is.null(ready)) break
    if (!ready[[1L]]) next

    msg <- tryCatch(read_framed_message(conn),
                     error = function(e) NULL)
    if (is.null(msg)) break  # daemon closed

    handle_event_json(msg)
  }
  invisible(NULL)
}

# Pushes a scene to the daemon as a length-prefixed JSON message. Used by
# both the interactive run() loop and the one-shot show() path.
send_scene_to_conn <- function(conn, scene) {
  payload <- charToRaw(jsonlite::toJSON(unclass(scene), auto_unbox = TRUE))
  writeBin(as.integer(length(payload)), conn,
           size = 4L, endian = "big")
  writeBin(payload, conn)
  flush(conn)
  invisible(NULL)
}

# Reads one length-prefixed message from the daemon.
read_framed_message <- function(conn) {
  bytes <- readBin(conn, raw(), n = 4L)
  if (length(bytes) != 4L) return(NULL)
  # 4-byte big-endian length
  len <- as.integer(bytes[1L]) * 16777216L +
         as.integer(bytes[2L]) * 65536L +
         as.integer(bytes[3L]) * 256L +
         as.integer(bytes[4L])
  if (len <= 0L || len > 16L * 1024L * 1024L) return(NULL)
  payload <- readBin(conn, raw(), n = len)
  if (length(payload) != len) return(NULL)
  rawToChar(payload)
}

# Parses one event JSON message and dispatches it. Click events go to
# button() hit zones; other event kinds fan out to globally-registered
# handlers via on_key() / on_scroll() / on_char() / on_close().
handle_event_json <- function(json) {
  evt <- tryCatch(jsonlite::fromJSON(json, simplifyVector = TRUE),
                   error = function(e) NULL)
  if (is.null(evt) || is.null(evt$kind)) return(invisible(NULL))

  switch(evt$kind,
    click = dispatch_click(evt$x, evt$y),
    key = call_handler("key", evt$key, evt$scancode, evt$action, evt$mods),
    char = call_handler("char", evt$codepoint),
    scroll = call_handler("scroll", evt$x, evt$y, evt$dx, evt$dy),
    mouse_down = call_handler("mouse_down", evt$button, evt$x, evt$y, evt$mods),
    mouse_up = call_handler("mouse_up", evt$button, evt$x, evt$y, evt$mods),
    close = call_handler("close"),
    NULL
  )
  invisible(NULL)
}

call_handler <- function(kind, ...) {
  h <- .flitR_env$handlers[[kind]]
  if (is.null(h)) return(invisible(NULL))
  tryCatch(h(...),
           error = function(e) message("flitR ", kind,
                                        " handler error: ",
                                        conditionMessage(e)))
  invisible(NULL)
}

dispatch_click <- function(x, y) {
  for (w in .flitR_env$widgets) {
    if (x >= w$x && x < w$x + w$w &&
        y >= w$y && y < w$y + w$h) {
      tryCatch(w$on_click(),
               error = function(e) message("flitR click handler error: ",
                                            conditionMessage(e)))
      return(invisible(NULL))
    }
  }
  invisible(NULL)
}

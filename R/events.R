# Events: clicks come from the daemon over the same TCP connection. R does
# its own hit testing in run() because the geometry already lives in R.

#' Interactive button widget
#'
#' Returns a list of draw ops describing a labeled rectangle, and registers
#' an `on_click` callback keyed by `id`. When [run()] dispatches a click
#' inside the button's rect it calls the registered handler.
#'
#' @param id stable string identifying this button
#' @param x,y top-left corner of the button rect
#' @param w,h width and height of the button rect
#' @param label text shown inside the button
#' @param on_click function called with no arguments on each click
#' @param bg,color rect color and label color
#'
#' @return A list of draw ops.
#' @export
button <- function(id, x, y, w, h, label,
                    on_click = NULL,
                    bg = "#dddddd", color = "#000000") {
  if (!is.null(on_click)) {
    .flitR_env$widgets[[id]] <- list(
      id = id,
      x = as.numeric(x), y = as.numeric(y),
      w = as.numeric(w), h = as.numeric(h),
      on_click = on_click
    )
  }
  list(
    rect(x, y, w, h, bg),
    text(x + 12, y + 10, label, color = color)
  )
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
  payload <- charToRaw(to_json(unclass(scene)))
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

# Tiny ad-hoc parser for the events the daemon emits. Good enough for
# {"kind":"click","x":N,"y":M}; a real JSON parser arrives when we ship
# more event types.
parse_event_json <- function(s) {
  kind <- regmatches(s, regexpr('"kind"\\s*:\\s*"[^"]+"', s))
  kind <- if (length(kind)) sub('.*"kind"\\s*:\\s*"([^"]+)".*', "\\1", kind) else NA_character_
  num <- function(field) {
    m <- regmatches(s, regexpr(paste0('"', field, '"\\s*:\\s*-?[0-9]+(\\.[0-9]+)?'), s))
    if (!length(m)) return(NA_real_)
    as.numeric(sub('.*:\\s*', "", m))
  }
  list(kind = kind, x = num("x"), y = num("y"))
}

handle_event_json <- function(json) {
  evt <- parse_event_json(json)
  if (is.na(evt$kind)) return(invisible(NULL))
  if (evt$kind == "click") dispatch_click(evt$x, evt$y)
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

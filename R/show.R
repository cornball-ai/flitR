# Persistent flitR window: one daemon per R session, scenes pushed over TCP.
#
# Lifecycle:
# - First show() spawns flitR_window, waits for it to write its bound port,
#   opens a localhost TCP connection, and caches it in .flitR_env.
# - Subsequent show() reuses the cached connection.
# - close_window() (also .onUnload) closes the connection; the daemon
#   detects EOF on its only client and exits, so we don't need to track
#   the child PID.

.flitR_env <- new.env(parent = emptyenv())
.flitR_env$widgets <- list()
.flitR_env$tick_hooks <- list()
.flitR_env$scroll_zones <- list()

#' Show a scene in the persistent flitR window
#'
#' Spawns a windowed flitR daemon on first call (or after the user closes
#' the window) and reuses it for the rest of the R session. Each call ships
#' the scene to the daemon over a localhost TCP connection.
#'
#' @param scene a `flitR_scene` from [scene()]
#'
#' @return The scene, invisibly.
#' @export
show <- function(scene) {
    if (!inherits(scene, "flitR_scene")) {
        stop("scene must be a flitR_scene from scene()", call. = FALSE)
    }
    payload <- charToRaw(jsonlite::toJSON(unclass(scene), auto_unbox = TRUE))

    send <- function(conn) {
        writeBin(as.integer(length(payload)), conn, size = 4L, endian = "big")
        writeBin(payload, conn)
        flush(conn)
    }

    conn <- ensure_window()
    ok <- tryCatch({ send(conn) ; TRUE },
                   error = function(e) FALSE,
                   warning = function(w) FALSE)
    if (!ok) {
        # Daemon probably exited (window closed). Spawn a fresh one and retry
        # exactly once.
        close_window()
        conn <- ensure_window()
        send(conn)
    }
    invisible(scene)
}

#' Close the flitR window
#'
#' Closes the cached TCP connection. The daemon sees EOF and exits on its
#' own. Called automatically on package unload.
#' @export
close_window <- function() {
    conn <- .flitR_env$conn
    if (!is.null(conn)) {
        try(close(conn), silent = TRUE)
        .flitR_env$conn <- NULL
    }
    invisible(NULL)
}


#' Ensure the daemon window is running
#'
#' Spawns the flitR_window daemon if needed and returns the cached
#' socket connection. Exported for external drivers that run their
#' own event loop instead of [run()].
#'
#' @return a socket connection to the daemon
#' @export
ensure_window <- function() {
    conn <- .flitR_env$conn
    if (!is.null(conn) && tryCatch(isOpen(conn), error = function(e) FALSE)) {
        return(conn)
    }
    spawn_window()
}

spawn_window <- function() {
    paths <- engine_paths()
    port_file <- tempfile(pattern = "flitR-", fileext = ".port")
    daemon_log <- Sys.getenv("FLITR_DAEMON_LOG", "")
    system2(paths$binary,
            args = c(shQuote(paths$engine_lib),
                      shQuote(paths$assets),
                      shQuote(paths$icu),
                      shQuote(port_file)),
            wait = FALSE,
            stdout = if (nzchar(daemon_log)) daemon_log else NULL,
            stderr = if (nzchar(daemon_log)) daemon_log else NULL)

    port <- wait_for_port(port_file, timeout_s = 5)
    if (is.null(port)) {
        stop("flitR_window did not write port file in time", call. = FALSE)
    }

    # "a+b" = append + read + binary, i.e. bidirectional. Outbound carries
    # scenes from R; inbound carries events from the daemon.
    conn <- socketConnection(host = "127.0.0.1", port = port,
                             open = "a+b", blocking = TRUE,
                             server = FALSE, timeout = 30)
    .flitR_env$conn <- conn
    conn
}

wait_for_port <- function(path, timeout_s) {
    deadline <- Sys.time() + timeout_s
    while (Sys.time() < deadline) {
        if (file.exists(path)) {
            txt <- tryCatch(readLines(path, n = 1, warn = FALSE),
                            error = function(e) character())
            if (length(txt) >= 1L) {
                port <- suppressWarnings(as.integer(txt[1L]))
                if (!is.na(port) && port > 0L) {
                    return(port)
                }
            }
        }
        Sys.sleep(0.02)
    }
    NULL
}

.onUnload <- function(libpath) {
    try(close_window(), silent = TRUE)
}


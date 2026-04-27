#' Show a scene in a native window
#'
#' Spawns the bundled windowed embedder in the background and returns
#' immediately, leaving the R prompt free. Close the window to terminate
#' the renderer. The window connects to the X server in `DISPLAY` (or
#' Wayland via Xwayland); on a headless host you'll need to forward a
#' display.
#'
#' @param scene a `flitR_scene` from [scene()]
#' @param wait if `TRUE`, block until the window closes
#'
#' @return The scene, invisibly.
#' @export
show <- function(scene, wait = FALSE) {
  if (!inherits(scene, "flitR_scene")) {
    stop("scene must be a flitR_scene from scene()", call. = FALSE)
  }

  json <- to_json(unclass(scene))
  json_path <- tempfile(fileext = ".json")
  writeLines(json, json_path)

  paths <- engine_paths()
  bin <- file.path(dirname(paths$binary), "flitR_window")
  if (!file.exists(bin)) {
    stop("flitR_window binary not found at ", bin,
         ". Build it with cmake first.", call. = FALSE)
  }

  args <- c(shQuote(json_path),
            shQuote(paths$assets),
            shQuote(paths$icu))

  if (wait) {
    on.exit(unlink(json_path), add = TRUE)
    system2(bin, args = args)
  } else {
    # Detached so closing R doesn't kill the window. The JSON file lives
    # until the OS cleans tmp; cleaner cleanup needs a wrapper script.
    system2(bin, args = args, wait = FALSE,
            stdout = NULL, stderr = NULL)
  }
  invisible(scene)
}

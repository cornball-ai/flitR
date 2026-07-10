# Engine binary management. The C++ embedder is compiled by R CMD INSTALL
# from src/, but libflutter_engine.{so,dylib,dll} + the Dart kernel + the
# ICU data are too big and too platform-specific to ship in the source
# tarball. install_engine() pulls them down to the user's R_user_dir
# cache; engine_paths() (in render.R) checks that cache before anything
# else.

# Pinned engine commit. Must match the kernel_blob.bin we publish to
# GitHub Releases (rebuilt against the same commit). Bumping the engine
# version means rebuilding the kernel.
.engine_commit <- "59aa584fdf100e6c78c785d8a5b565d1de4b48ab"

# Where install_engine() drops binaries. R_user_dir is the canonical
# CRAN-friendly location -- per-user, persistent across R updates,
# never written to during R CMD INSTALL.
engine_install_dir <- function() {
  tools::R_user_dir("flitR", which = "data")
}

#' Detect the current platform tag
#'
#' Returns one of `"linux-x64"`, `"darwin-arm64"`, `"darwin-x64"`,
#' `"windows-x64"`, or `NA_character_` if unsupported.
#' @export
flitR_platform <- function() {
  sys <- tolower(Sys.info()[["sysname"]])
  arch <- tolower(Sys.info()[["machine"]])
  os <- switch(sys, linux = "linux", darwin = "darwin", windows = "windows",
                NA_character_)
  cpu <- if (arch %in% c("x86_64", "amd64")) "x64"
         else if (arch %in% c("arm64", "aarch64")) "arm64"
         else NA_character_
  if (is.na(os) || is.na(cpu)) return(NA_character_)
  paste(os, cpu, sep = "-")
}

# Filename of the engine shared library on each platform. The dlopen'd
# name matters because that's what the embedder takes as argv[1].
engine_lib_name <- function(platform = flitR_platform()) {
  switch(platform,
    `linux-x64`     = "libflutter_engine.so",
    `darwin-arm64`  = "FlutterEmbedder.framework/Versions/A/FlutterEmbedder",
    `darwin-x64`    = "FlutterEmbedder.framework/Versions/A/FlutterEmbedder",
    `windows-x64`   = "flutter_engine.dll",
    stop("flitR: unsupported platform '", platform, "'", call. = FALSE)
  )
}

# Source URLs for the engine archive. Google publishes prebuilt embedder
# zips for every supported desktop platform under flutter_infra_release.
engine_url <- function(platform = flitR_platform(),
                        commit = .engine_commit) {
  archive <- switch(platform,
    `linux-x64`    = "linux-x64/linux-x64-embedder.zip",
    `darwin-arm64` = "darwin-arm64-release/FlutterEmbedder.framework.zip",
    `darwin-x64`   = "darwin-x64-release/FlutterEmbedder.framework.zip",
    `windows-x64`  = "windows-x64/windows-x64-embedder.zip",
    stop("flitR: unsupported platform '", platform, "'", call. = FALSE)
  )
  paste("https://storage.googleapis.com/flutter_infra_release/flutter",
        commit, archive, sep = "/")
}

# URL for the precompiled Dart kernel + icudtl.dat bundle, hosted on
# our own GitHub release alongside per-platform engine archives. The
# kernel must match the engine commit; both move together.
flitR_assets_url <- function() {
  paste0("https://github.com/cornball-ai/flitR/releases/download/",
         "engine-", substr(.engine_commit, 1L, 10L),
         "/flitR-assets.tar.gz")
}

#' Download the Flutter Engine binary and Dart shim assets
#'
#' Fetches the platform-specific engine library and a small assets bundle
#' (the Dart kernel and ICU data) into [tools::R_user_dir()] so the
#' bundled C++ embedder can find them at runtime.
#'
#' Run this once per R user; subsequent flitR calls reuse the cache.
#' Re-run with `force = TRUE` after a flitR upgrade if the engine commit
#' has bumped.
#'
#' @param force overwrite existing cached files
#' @param quiet suppress download progress output
#' @return Path to the install directory, invisibly.
#' @export
install_engine <- function(force = FALSE, quiet = FALSE) {
  platform <- flitR_platform()
  if (is.na(platform)) {
    stop("flitR: unsupported platform; install_engine() supports ",
         "linux-x64, darwin-arm64, darwin-x64, windows-x64.",
         call. = FALSE)
  }
  dest <- engine_install_dir()
  dir.create(dest, recursive = TRUE, showWarnings = FALSE)

  engine_dest <- file.path(dest, engine_lib_name(platform))
  assets_marker <- file.path(dest, "kernel_blob.bin")

  if (!force && file.exists(engine_dest) && file.exists(assets_marker)) {
    if (!quiet) message("flitR engine already present at ", dest)
    return(invisible(dest))
  }

  if (!quiet) message("Downloading Flutter Engine for ", platform, "...")
  fetch_engine_archive(platform, dest, quiet = quiet)

  if (!quiet) message("Downloading flitR assets bundle...")
  fetch_assets_archive(dest, quiet = quiet)

  if (!file.exists(engine_dest)) {
    stop("flitR: engine library missing after download: ", engine_dest,
         call. = FALSE)
  }
  if (!file.exists(assets_marker)) {
    stop("flitR: assets bundle missing kernel_blob.bin after download",
         call. = FALSE)
  }
  if (!quiet) message("flitR engine installed at ", dest)
  invisible(dest)
}

# Pulls the Google embedder zip and unpacks the engine binary. Each
# platform's archive layout is slightly different; the post-extract
# normalization below puts files where engine_paths() expects them.
fetch_engine_archive <- function(platform, dest, quiet = FALSE) {
  url <- engine_url(platform)
  tmp <- tempfile(fileext = ".zip")
  on.exit(unlink(tmp), add = TRUE)
  utils::download.file(url, tmp, mode = "wb",
                        quiet = quiet)
  extract <- tempfile()
  dir.create(extract)
  on.exit(unlink(extract, recursive = TRUE), add = TRUE)
  utils::unzip(tmp, exdir = extract)

  if (platform %in% c("darwin-arm64", "darwin-x64")) {
    # The macOS archive contains FlutterEmbedder.framework/. Move it
    # whole into dest so engine_lib_name() resolves a path inside it.
    fw <- file.path(extract, "FlutterEmbedder.framework")
    if (!dir.exists(fw)) {
      stop("flitR: FlutterEmbedder.framework not found in archive",
           call. = FALSE)
    }
    target <- file.path(dest, "FlutterEmbedder.framework")
    unlink(target, recursive = TRUE)
    file.rename(fw, target)
  } else {
    # Linux/Windows archives contain a flat layout: the engine library
    # plus flutter_embedder.h. Just move the library file.
    lib_basename <- basename(engine_lib_name(platform))
    src <- file.path(extract, lib_basename)
    if (!file.exists(src)) {
      stop("flitR: ", lib_basename, " not found in archive", call. = FALSE)
    }
    file.rename(src, file.path(dest, lib_basename))
  }
}

# Pulls the kernel + ICU bundle from our GitHub release.
fetch_assets_archive <- function(dest, quiet = FALSE) {
  url <- flitR_assets_url()
  tmp <- tempfile(fileext = ".tar.gz")
  on.exit(unlink(tmp), add = TRUE)
  ok <- tryCatch({
    utils::download.file(url, tmp, mode = "wb", quiet = quiet)
    TRUE
  }, error = function(e) FALSE, warning = function(w) FALSE)
  if (!ok || !file.exists(tmp) || file.size(tmp) == 0) {
    # Private repo: anonymous release downloads 404. Fall back to the
    # gh CLI, which carries the user's GitHub auth.
    gh <- Sys.which("gh")
    if (!nzchar(gh)) {
      stop("flitR: could not download the assets bundle from ", url,
           "\n  If the flitR repo is private, install the gh CLI and",
           " authenticate (gh auth login), then retry.", call. = FALSE)
    }
    if (!quiet) message("Anonymous download failed; retrying via gh CLI...")
    tag <- paste0("engine-", substr(.engine_commit, 1L, 10L))
    dl_dir <- tempfile("flitR-assets-")
    dir.create(dl_dir)
    status <- system2(gh, c("release", "download", tag,
                            "-R", "cornball-ai/flitR",
                            "-D", shQuote(dl_dir), "--clobber"))
    got <- file.path(dl_dir, "flitR-assets.tar.gz")
    if (!identical(status, 0L) || !file.exists(got)) {
      stop("flitR: gh CLI download failed for release ", tag, call. = FALSE)
    }
    file.copy(got, tmp, overwrite = TRUE)
  }
  utils::untar(tmp, exdir = dest)
}

#' Path to the cached engine install directory, or `NULL` if absent
#' @export
engine_dir <- function() {
  dir <- engine_install_dir()
  if (dir.exists(dir)) dir else NULL
}

#' Render a scene to a PNG file
#'
#' Serializes the scene and hands it to the offline render-to-PNG embedder
#' (`flitR_spike`), returning the path to the resulting PNG. This is an
#' offline, windowless path -- handy for tests and snapshots; for live UI
#' use [show()] / [run()].
#'
#' `flitR_spike` is a **dev-only** binary: it links `libflutter_engine.so`
#' directly rather than `dlopen`-ing it, so it is not part of the shipped
#' package. Build it once by configuring the embedder with
#' `-DFLITR_BUILD_SPIKE=ON` (see `tools/run_spike.sh`); `render()` then
#' picks it up from `embedder/build/` (or `FLITR_SPIKE_BINARY`).
#'
#' @param scene a `flitR_scene` from [scene()]
#' @param output PNG path (defaults to a tempfile)
#'
#' @return The path to the rendered PNG, invisibly.
#' @export
render <- function(scene, output = tempfile(fileext = ".png")) {
    if (!inherits(scene, "flitR_scene")) {
        stop("scene must be a flitR_scene from scene()", call. = FALSE)
    }
    json <- jsonlite::toJSON(unclass(scene), auto_unbox = TRUE)
    json_path <- tempfile(fileext = ".json")
    on.exit(unlink(json_path), add = TRUE)
    writeLines(json, json_path)

    paths <- engine_paths(offline = TRUE)
    status <- system2(paths$binary,
                      args = c(shQuote(json_path),
                               shQuote(paths$assets),
                               shQuote(paths$icu),
                               shQuote(output)),
                      stdout = TRUE, stderr = TRUE)
    if (!file.exists(output)) {
        stop("flitR render failed:\n", paste(status, collapse = "\n"),
             call. = FALSE)
    }
    invisible(output)
}

# Resolves the four on-disk artifacts the embedder needs:
#   - the C++ embedder executable (compiled by R CMD INSTALL from src/)
#   - the engine shared library (downloaded by install_engine())
#   - the assets dir (kernel_blob.bin + icudtl.dat, downloaded too)
#   - icudtl.dat path, used directly by the engine
# Lookup order: env-var override -> installed package -> R_user_dir
# (where install_engine() drops things) -> dev-tree fallback.
#
# `offline = TRUE` resolves the windowless render-to-PNG binary
# (flitR_spike) instead of the windowed daemon (flitR_window). The spike
# is dev-only and lives only in the build tree, never inst/bin.
engine_paths <- function(offline = FALSE) {
    bin_env <- if (offline) "FLITR_SPIKE_BINARY" else "FLITR_BINARY"
    bin <- Sys.getenv(bin_env, "")
    engine_lib <- Sys.getenv("FLITR_ENGINE_LIB", "")
    assets <- Sys.getenv("FLITR_ASSETS", "")
    icu <- Sys.getenv("FLITR_ICU", "")

    # Embedder binary lives in inst/bin (compiled at install time). Only
    # the windowed daemon is shipped there; the offline spike never is.
    if (!nzchar(bin) && !offline) {
        p <- system.file("bin", binary_basename(offline), package = "flitR")
        if (nzchar(p)) bin <- p
    }
    if (!nzchar(bin)) {
        bin <- find_first(c(
            file.path(getwd(), "embedder", "build", binary_basename(offline)),
            path.expand(file.path("~/flitR/embedder/build",
                                  binary_basename(offline)))
        ))
    }

    # Engine .so / kernel / ICU live in R_user_dir after install_engine().
    user_dir <- engine_install_dir()
    if (!nzchar(engine_lib)) {
        p <- file.path(user_dir, engine_lib_name())
        if (file.exists(p)) engine_lib <- p
    }
    if (!nzchar(assets)) {
        if (file.exists(file.path(user_dir, "kernel_blob.bin"))) {
            assets <- user_dir
        }
    }
    if (!nzchar(icu)) {
        p <- file.path(user_dir, "icudtl.dat")
        if (file.exists(p)) icu <- p
    }

    # Dev-tree fallbacks for the engine + kernel: the local third_party/
    # extract from tools/fetch_engine.sh, plus the freshly compiled kernel.
    if (!nzchar(engine_lib)) {
        engine_lib <- find_first(c(
            file.path(getwd(), "third_party", "flutter_engine",
                       "libflutter_engine.so"),
            path.expand("~/flitR/third_party/flutter_engine/libflutter_engine.so")
        ))
    }
    if (!nzchar(assets)) {
        assets <- find_first(c(
            file.path(getwd(), "shim", "build"),
            path.expand("~/flitR/shim/build")
        ), kind = "dir")
    }
    if (!nzchar(icu)) {
        flutter <- Sys.getenv("FLITR_FLUTTER_SDK",
                              "~/.local/share/flitR-tools/flutter")
        flutter <- path.expand(flutter)
        icu <- file.path(flutter, "bin", "cache", "artifacts", "engine",
                          "linux-x64", "icudtl.dat")
    }

    missing_engine <- !nzchar(engine_lib) || !file.exists(engine_lib)
    missing_assets <- !nzchar(assets) || !dir.exists(assets) ||
        !file.exists(file.path(assets, "kernel_blob.bin"))
    missing_icu <- !nzchar(icu) || !file.exists(icu)
    if (missing_engine || missing_assets || missing_icu) {
        stop("flitR engine binaries not found. Run ",
             "`flitR::install_engine()` once to download them.",
             call. = FALSE)
    }
    if (!nzchar(bin) || !file.exists(bin)) {
        if (offline) {
            stop("flitR offline renderer (", binary_basename(TRUE),
                 ") not found. It is a dev-only binary; build the embedder ",
                 "with -DFLITR_BUILD_SPIKE=ON (see tools/run_spike.sh), or ",
                 "use show()/run() for a live window instead.", call. = FALSE)
        }
        stop("flitR embedder binary not found at ", bin, ". ",
             "Reinstall flitR with R CMD INSTALL.", call. = FALSE)
    }

    list(binary = bin, engine_lib = engine_lib,
         assets = assets, icu = icu)
}

binary_basename <- function(offline = FALSE) {
    base <- if (offline) "flitR_spike" else "flitR_window"
    if (.Platform$OS.type == "windows") paste0(base, ".exe") else base
}

find_first <- function(paths, kind = "file") {
    for (p in paths) {
        if (kind == "dir") {
            ok <- dir.exists(p)
        } else {
            ok <- file.exists(p)
        }
        if (ok) {
            return(p)
        }
    }
    ""
}


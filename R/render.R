#' Render a scene to a PNG file
#'
#' Serializes the scene, hands it to the bundled C++ embedder, and returns
#' the path to the resulting PNG. Phase 0 of flitR ships only this offline
#' renderer; live windows arrive once the engine threading model lands.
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

    paths <- engine_paths()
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

# Resolves the three on-disk artifacts the embedder needs.
# Lookup order: env-var override -> installed package (inst/bin, inst/assets)
# -> dev-tree fallback (./embedder/build, ./shim/build, ~/flitR/...).
engine_paths <- function() {
    bin <- Sys.getenv("FLITR_BINARY", "")
    assets <- Sys.getenv("FLITR_ASSETS", "")
    icu <- Sys.getenv("FLITR_ICU", "")

    # Installed package (system.file returns "" when not loadable).
    if (!nzchar(bin)) {
        p <- system.file("bin", "flitR_spike", package = "flitR")
        if (nzchar(p)) {
            bin <- p
        }
    }
    if (!nzchar(assets)) {
        p <- system.file("assets", package = "flitR")
        if (nzchar(p)) {
            assets <- p
        }
    }
    if (!nzchar(icu)) {
        p <- system.file("assets", "icudtl.dat", package = "flitR")
        if (nzchar(p)) {
            icu <- p
        }
    }

    # Dev tree fallbacks.
    if (!nzchar(bin)) {
        bin <- find_first(c(
                            file.path(getwd(), "embedder", "build", "flitR_spike"),
                            path.expand("~/flitR/embedder/build/flitR_spike")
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

    for (nm in c("binary", "assets", "icu")) {
        p <- get(if (nm == "binary") "bin" else nm)
        if (!nzchar(p) || !file.exists(p)) {
            stop(sprintf(
                         "flitR %s not found at %s. Run ./configure or set FLITR_%s.",
                         nm, p, toupper(nm)), call. = FALSE)
        }
    }

    list(binary = bin, assets = assets, icu = icu)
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


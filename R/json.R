# Minimal JSON serializer for the scene wire protocol. Base R only, no
# jsonlite dependency. Handles only what scenes contain: NULL, numeric and
# logical scalars, character scalars, named lists (objects), and unnamed
# lists (arrays). Anything else is an error.

to_json <- function(x) {
  if (is.null(x)) return("null")
  if (is.logical(x) && length(x) == 1L) return(if (x) "true" else "false")
  if (is.numeric(x) && length(x) == 1L) {
    return(format(x, scientific = FALSE, trim = TRUE))
  }
  if (is.character(x) && length(x) == 1L) {
    return(paste0("\"", json_escape(x), "\""))
  }
  if (is.list(x)) {
    if (!is.null(names(x))) {
      pairs <- vapply(seq_along(x), function(i) {
        paste0("\"", json_escape(names(x)[i]), "\":", to_json(x[[i]]))
      }, character(1L))
      return(paste0("{", paste(pairs, collapse = ","), "}"))
    }
    items <- vapply(x, to_json, character(1L))
    return(paste0("[", paste(items, collapse = ","), "]"))
  }
  stop("cannot encode object of class ", class(x)[1L], " to JSON",
       call. = FALSE)
}

json_escape <- function(s) {
  s <- gsub("\\\\", "\\\\\\\\", s, perl = TRUE)
  s <- gsub("\"", "\\\\\"", s, perl = TRUE)
  s <- gsub("\n", "\\\\n", s, perl = TRUE)
  s <- gsub("\r", "\\\\r", s, perl = TRUE)
  s <- gsub("\t", "\\\\t", s, perl = TRUE)
  s
}

% tinyrox says don't edit this manually, but it can't stop you!
\name{install_engine}
\alias{install_engine}
\title{Download the Flutter Engine binary and Dart shim assets}
\usage{
install_engine(force = FALSE, quiet = FALSE)
}
\arguments{
\item{force}{overwrite existing cached files}

\item{quiet}{suppress download progress output}
}
\value{
Path to the install directory, invisibly.
}
\description{
Fetches the platform-specific engine library and a small assets bundle
(the Dart kernel and ICU data) into [tools::R_user_dir()] so the
bundled C++ embedder can find them at runtime.
}
\details{
Run this once per R user; subsequent flitR calls reuse the cache.
Re-run with `force = TRUE` after a flitR upgrade if the engine commit
has bumped.

}

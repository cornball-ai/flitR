% tinyrox says don't edit this manually, but it can't stop you!
\name{ensure_window}
\alias{ensure_window}
\title{Ensure the daemon window is running}
\usage{
ensure_window()
}
\value{
a socket connection to the daemon
}
\description{
Spawns the flitR_window daemon if needed and returns the cached
socket connection. Exported for external drivers that run their
own event loop instead of [run()].
}

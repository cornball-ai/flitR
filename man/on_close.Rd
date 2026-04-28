% tinyrox says don't edit this manually, but it can't stop you!
\name{on_close}
\alias{on_close}
\title{Register a window-close handler}
\usage{
on_close(handler)
}
\arguments{
\item{handler}{zero-arg function, or `NULL` to clear.}
}
\value{
`NULL`, invisibly.
}
\description{
Fires when the user closes the flitR window. The daemon will exit
immediately afterwards.
}

% tinyrox says don't edit this manually, but it can't stop you!
\name{state}
\alias{state}
\title{Reactive state cell}
\usage{
state(initial)
}
\arguments{
\item{initial}{initial value}
}
\value{
A function: `s()` reads, `s(new_value)` writes.
}
\description{
Returns a closure that reads the current value when called with no
arguments and writes a new one when called with one argument. Writes
mark the active flitR app dirty so [run()] re-renders on the next tick.
}
\examples{
\dontrun{
counter <- state(0)
counter()             # reads -> 0
counter(counter() + 1)# writes -> 1, marks app dirty
}
}

% tinyrox says don't edit this manually, but it can't stop you!
\name{live_run}
\alias{live_run}
\title{Run an app file with hot reload}
\usage{
live_run(path, timeout_s = 0.05)
}
\arguments{
\item{path}{path to an R file that calls [app()]}

\item{timeout_s}{socket-poll tick length, same as [run()]}
}
\value{
Invisibly: `NULL`.
}
\description{
Like [run()], but re-evaluates `path` whenever its file modification time
changes. Use this for the dev inner loop: edit your `app.R`, save, and
the running window picks up the new code on the next tick.
}
\details{
`path` is sourced into the global environment, so any top-level
[state()] cells, helper functions, and the [app()] call live there. State
is **not** preserved across reloads — `counter <- state(0)` runs again
and resets to `0`. That's surprising in some scenarios but explicit and
easy to reason about; persistent state across reloads can come later.

}

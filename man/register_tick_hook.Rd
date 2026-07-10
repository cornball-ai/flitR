% tinyrox says don't edit this manually, but it can't stop you!
\name{register_tick_hook}
\alias{register_tick_hook}
\title{Register a per-tick callback}
\usage{
register_tick_hook(id, fn)
}
\arguments{
\item{id}{stable string key; registering the same id again replaces the hook.}

\item{fn}{zero-arg function to call each tick, or `NULL` to remove the hook.}
}
\value{
NULL, invisibly.
}
\description{
The function is called on every iteration of [run()] and [live_run()].
Use it to poll a background job (e.g. `parallel::mccollect(job, wait=FALSE)`)
and write results back to [state()] cells when the job finishes.
}

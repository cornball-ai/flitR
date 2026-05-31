% tinyrox says don't edit this manually, but it can't stop you!
\name{run}
\alias{run}
\title{Run the flitR event loop}
\usage{
run(timeout_s = 0.05)
}
\arguments{
\item{timeout_s}{how long to block on each socket-select tick. Lower
values make Ctrl-C feel more responsive at the cost of CPU.}
}
\value{
Invisibly: `NULL`.
}
\description{
Blocks the R prompt and dispatches events for the currently registered
[app()]. Each tick: if any [state()] cell mutated since the last
render, the app builder is re-evaluated and the new scene is pushed
to the daemon; then we block briefly on `socketSelect()` for the next
event. Returns when the window closes (daemon disconnects) or you
interrupt with Ctrl-C.
}
\details{
For a static one-shot scene, use [show()] and skip `run()`.

}

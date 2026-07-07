% tinyrox says don't edit this manually, but it can't stop you!
\name{handle_event_json}
\alias{handle_event_json}
\title{Dispatch one daemon event}
\usage{
handle_event_json(json)
}
\arguments{
\item{json}{character event JSON from the daemon}
}
\value{
invisible(NULL)
}
\description{
Parses an event message (from [read_framed_message()]) and routes
it through flitR's widget dispatch: click hit-testing, input focus
and typing, slider drags, measurement caching, and the global
on_*() handlers. Exported for external drivers.
}

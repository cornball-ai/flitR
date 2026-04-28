% tinyrox says don't edit this manually, but it can't stop you!
\name{on_scroll}
\alias{on_scroll}
\title{Register a scroll handler}
\usage{
on_scroll(handler)
}
\arguments{
\item{handler}{function `(x, y, dx, dy) -> any`, or `NULL` to clear.}
}
\value{
`NULL`, invisibly.
}
\description{
`handler(x, y, dx, dy)` fires for each scroll wheel or touchpad scroll
event. `(x, y)` is the cursor position; `(dx, dy)` is the scroll delta
in lines (vertical wheel ticks are usually +/-1).
}

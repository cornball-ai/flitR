% tinyrox says don't edit this manually, but it can't stop you!
\name{on_mouse_move}
\alias{on_mouse_move}
\title{Register a mouse-move handler}
\usage{
on_mouse_move(handler)
}
\arguments{
\item{handler}{function `(x, y) -> any`, or `NULL` to clear.}
}
\value{
`NULL`, invisibly.
}
\description{
`handler(x, y)` fires for cursor motion events. The daemon throttles
sub-pixel motion, so events come at most once per pixel of travel.
During a drag (after [slider()]'s `mouse_down` started one),
`mouse_move` is consumed by the drag and this handler does not fire.
}

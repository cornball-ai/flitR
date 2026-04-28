% tinyrox says don't edit this manually, but it can't stop you!
\name{on_mouse_up}
\alias{on_mouse_up}
\title{Register a mouse-release handler}
\usage{
on_mouse_up(handler)
}
\arguments{
\item{handler}{function `(button, x, y, mods) -> any`, or `NULL` to
clear. `button` is 0=left, 1=right, 2=middle.}
}
\value{
`NULL`, invisibly.
}
\description{
Fires on every mouse-button release. Pair with [on_mouse_down()] for
drags or chords.
}

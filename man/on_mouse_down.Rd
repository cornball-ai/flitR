% tinyrox says don't edit this manually, but it can't stop you!
\name{on_mouse_down}
\alias{on_mouse_down}
\title{Register a mouse-press handler}
\usage{
on_mouse_down(handler)
}
\arguments{
\item{handler}{function `(button, x, y, mods) -> any`, or `NULL` to
clear. `button` is 0=left, 1=right, 2=middle.}
}
\value{
`NULL`, invisibly.
}
\description{
Fires on every mouse-button press (including the left button, which
also fires `click` for [button()] hit-testing). Use for drags,
chords, or right-click menus.
}

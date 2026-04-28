% tinyrox says don't edit this manually, but it can't stop you!
\name{scene}
\alias{scene}
\title{Build a scene}
\usage{
scene(..., width = 800, height = 600)
}
\arguments{
\item{...}{draw operations, compound widgets, or layouts}

\item{width,height}{canvas size in logical pixels}
}
\value{
A `flitR_scene` object suitable for [render()] or [show()].
}
\description{
A scene is a flat list of draw operations rendered in order onto a canvas
of the given size. Compound widgets like [button()] and layout
primitives like [column()] return lists of ops rather than one op; the
scene flattens those out. Any "hit" ops emitted by [button()] are
stripped from the wire scene and used to register click hit zones in
the package env.
}

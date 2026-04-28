% tinyrox says don't edit this manually, but it can't stop you!
\name{app}
\alias{app}
\title{Register a scene-builder for the active app}
\usage{
app(builder)
}
\arguments{
\item{builder}{zero-arg function returning a `flitR_scene`}
}
\value{
`NULL`, invisibly.
}
\description{
`builder` is a zero-arg function that returns a [scene()]. It will be
re-evaluated by [run()] whenever any [state()] cell mutates.
}

% tinyrox says don't edit this manually, but it can't stop you!
\name{render_dirty}
\alias{render_dirty}
\title{Has the render state been dirtied?}
\usage{
render_dirty()
}
\value{
logical
}
\description{
External drivers (e.g. glinty's native backend) poll this to know
when flitR-internal state changes (focus, blur, text measurement
corrections) require a scene rebuild.
}

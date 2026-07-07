% tinyrox says don't edit this manually, but it can't stop you!
\name{reset_widgets}
\alias{reset_widgets}
\title{Clear registered widget hit zones}
\usage{
reset_widgets()
}
\value{
invisible(NULL)
}
\description{
External drivers must call this before rebuilding a scene, or
stale hit zones from the previous frame linger.
}

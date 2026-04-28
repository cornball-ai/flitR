% tinyrox says don't edit this manually, but it can't stop you!
\name{show}
\alias{show}
\title{Show a scene in the persistent flitR window}
\usage{
show(scene)
}
\arguments{
\item{scene}{a `flitR_scene` from [scene()]}
}
\value{
The scene, invisibly.
}
\description{
Spawns a windowed flitR daemon on first call (or after the user closes
the window) and reuses it for the rest of the R session. Each call ships
the scene to the daemon over a localhost TCP connection.
}

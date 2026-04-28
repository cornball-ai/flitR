% tinyrox says don't edit this manually, but it can't stop you!
\name{render}
\alias{render}
\title{Render a scene to a PNG file}
\usage{
render(scene, output = tempfile(fileext = ".png"))
}
\arguments{
\item{scene}{a `flitR_scene` from [scene()]}

\item{output}{PNG path (defaults to a tempfile)}
}
\value{
The path to the rendered PNG, invisibly.
}
\description{
Serializes the scene, hands it to the bundled C++ embedder, and returns
the path to the resulting PNG. Phase 0 of flitR ships only this offline
renderer; live windows arrive once the engine threading model lands.
}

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
Serializes the scene and hands it to the offline render-to-PNG embedder
(`flitR_spike`), returning the path to the resulting PNG. This is an
offline, windowless path -- handy for tests and snapshots; for live UI
use [show()] / [run()].
}
\details{
`flitR_spike` is a **dev-only** binary: it links `libflutter_engine.so`
directly rather than `dlopen`-ing it, so it is not part of the shipped
package. Build it once by configuring the embedder with
`-DFLITR_BUILD_SPIKE=ON` (see `tools/run_spike.sh`); `render()` then
picks it up from `embedder/build/` (or `FLITR_SPIKE_BINARY`).

}

% tinyrox says don't edit this manually, but it can't stop you!
\name{send_scene_to_conn}
\alias{send_scene_to_conn}
\title{Push a scene to the daemon}
\usage{
send_scene_to_conn(conn, scene)
}
\arguments{
\item{conn}{the daemon socket connection (see [ensure_window()])}

\item{scene}{a flitR_scene from [scene()]}
}
\value{
invisible(NULL)
}
\description{
Length-prefixed JSON over the daemon socket. Exported for external
drivers (e.g. glinty's native backend) that own the event loop.
}

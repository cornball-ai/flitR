% tinyrox says don't edit this manually, but it can't stop you!
\name{read_framed_message}
\alias{read_framed_message}
\title{Read one framed message from the daemon}
\usage{
read_framed_message(conn)
}
\arguments{
\item{conn}{the daemon socket connection}
}
\value{
character JSON, or NULL on EOF
}
\description{
Blocking read of a length-prefixed JSON message; gate calls with
socketSelect(). Returns NULL when the daemon has gone away.
}

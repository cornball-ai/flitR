% tinyrox says don't edit this manually, but it can't stop you!
\name{mask_text}
\alias{mask_text}
\title{Replace text with bullets for masked display}
\usage{
mask_text(value, mask = FALSE)
}
\arguments{
\item{value}{the real string}

\item{mask}{logical; return `value` unchanged when FALSE}
}
\value{
the string to draw
}
\description{
Character-for-character, so the caret and any width calculation
stay meaningful. Called by [input()] when `mask = TRUE`.
}
\keyword{internal}

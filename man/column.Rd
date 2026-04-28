% tinyrox says don't edit this manually, but it can't stop you!
\name{column}
\alias{column}
\title{Vertical stack}
\usage{
column(..., x = 0, y = 0, gap = 0)
}
\arguments{
\item{...}{children: ops, [button()]s, or nested layouts}

\item{gap}{pixels of vertical space between children}

\item{x,y}{top-left of the stack}
}
\description{
Stacks children top-to-bottom with `gap` pixels between them. The whole
stack starts at `(x, y)` (default `(0, 0)`).
}

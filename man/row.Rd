% tinyrox says don't edit this manually, but it can't stop you!
\name{row}
\alias{row}
\title{Horizontal stack}
\usage{
row(..., x = 0, y = 0, gap = 0)
}
\arguments{
\item{...}{children: ops, [button()]s, or nested layouts}

\item{gap}{pixels of horizontal space between children}

\item{x,y}{top-left of the stack}
}
\description{
Stacks children left-to-right with `gap` pixels between them. The whole
stack starts at `(x, y)` (default `(0, 0)`).
}

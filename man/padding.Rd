% tinyrox says don't edit this manually, but it can't stop you!
\name{padding}
\alias{padding}
\title{Add space around a child}
\usage{
padding(child, n = NULL, top = 0, right = 0, bottom = 0, left = 0)
}
\arguments{
\item{child}{a child element (op, button, layout)}

\item{n}{shorthand for equal padding on all sides}

\item{top,right,bottom,left}{per-side padding in pixels}
}
\description{
Wraps the child ops with `n` pixels of empty space on every side
(or use `top`/`right`/`bottom`/`left` to set sides individually).
}

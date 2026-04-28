% tinyrox says don't edit this manually, but it can't stop you!
\name{flitR_ops}
\alias{flitR_ops}
\alias{clear}
\alias{rect}
\alias{text}
\title{Draw operations}
\usage{
clear(color = "#FFFFFF")

rect(x, y, w, h, color = "#000000")

text(x, y, text, size = 14, color = "#000000")
}
\arguments{
\item{color}{color string, either a hex literal `"#RRGGBB"` /
`"#RRGGBBAA"` or a base R named color (`"red"`, `"steelblue"`, ...)}

\item{text}{string to draw}

\item{size}{font size in logical pixels}

\item{x,y}{top-left corner in logical pixels}

\item{w,h}{width and height in logical pixels}
}
\description{
Each function returns a list describing one draw operation. Pass them to
[scene()] to compose a frame.
}

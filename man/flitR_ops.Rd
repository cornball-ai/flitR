% tinyrox says don't edit this manually, but it can't stop you!
\name{flitR_ops}
\alias{flitR_ops}
\alias{clear}
\alias{rect}
\alias{rrect}
\alias{text}
\alias{image}
\title{Draw operations}
\usage{
clear(color = "#FFFFFF")

rect(x, y, w, h, color = "#000000")

rrect(x, y, w, h, r = 6, color = "#000000", border = NULL, bw = 1)

text(x, y, text, size = 14, color = "#000000")

image(x, y, w, h, png)
}
\arguments{
\item{color}{color string, either a hex literal `"#RRGGBB"` /
`"#RRGGBBAA"` or a base R named color (`"red"`, `"steelblue"`, ...)}

\item{r}{corner radius in logical pixels (for `rrect`)}

\item{border}{optional stroke color for `rrect`; `NULL` for no border}

\item{bw}{border (stroke) width in logical pixels}

\item{text}{string to draw}

\item{size}{font size in logical pixels}

\item{png}{a raw vector of PNG bytes, a path to a PNG file, or a
base64 string of PNG bytes (passed through as-is)}

\item{x,y}{top-left corner in logical pixels}

\item{w,h}{width and height in logical pixels}
}
\description{
Each function returns a list describing one draw operation. Pass them to
[scene()] to compose a frame.
}

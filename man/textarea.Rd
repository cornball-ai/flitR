% tinyrox says don't edit this manually, but it can't stop you!
\name{textarea}
\alias{textarea}
\title{Multi-line text area}
\usage{
textarea(
  id,
  x,
  y,
  w,
  h,
  value = "",
  on_change = NULL,
  placeholder = "",
  size = 14,
  line_height = 1.6,
  bg = "#ffffff",
  color = "#222222",
  border = "#bbbbbb"
)
}
\arguments{
\item{id}{stable string identifying this widget}

\item{value}{current text (may contain `\n`)}

\item{on_change}{called with the new string after each edit}

\item{placeholder}{text shown when `value == ""`}

\item{size}{font size in logical pixels}

\item{line_height}{line height multiplier applied to `size`}

\item{x,y}{top-left}

\item{w,h}{size}

\item{bg,color,border}{colors}
}
\value{
A list of draw ops including a hit record.
}
\description{
Like [input()] but accepts newlines. Enter appends a newline; Escape blurs.
Text is word-wrapped to fit within `w`. The cursor is shown at the end of
the last line when focused.
}

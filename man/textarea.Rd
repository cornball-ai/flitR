% tinyrox says don't edit this manually, but it can't stop you!
\name{textarea}
\alias{textarea}
\title{Multi-line text input}
\usage{
textarea(id, x, y, w, rows = 4, value = "", on_change = NULL, placeholder = "",
         bg = "#ffffff", color = "#222222", border = "#bbbbbb", size = 14,
         line_height = 1.6)
}
\arguments{
\item{id}{stable string identifying this input}

\item{w}{width in logical pixels}

\item{rows}{visible line count (sets the height)}

\item{value}{current text to display (may contain newlines)}

\item{on_change}{called with the new string after each edit}

\item{placeholder}{text shown when `value == ""`}

\item{size}{font size in logical pixels}

\item{line_height}{line spacing as a multiple of `size`}

\item{x,y}{top-left}

\item{bg,color,border}{colors}
}
\value{
A list of draw ops including a hit record.
}
\description{
Like [input()], but Enter inserts a newline instead of blurring
(Escape still blurs). The value renders with hard line breaks; the
caret sits at the end of the last line. Same append/backspace
editing model as input(): no cursor movement.
}

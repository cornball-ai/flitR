% tinyrox says don't edit this manually, but it can't stop you!
\name{input}
\alias{input}
\title{Single-line text input}
\usage{
input(id, x, y, w, h, value = "", on_change = NULL, placeholder = "",
      bg = "#ffffff", color = "#222222", border = "#bbbbbb", size = 14,
      mask = FALSE)
}
\arguments{
\item{id}{stable string identifying this input}

\item{value}{current text to display}

\item{on_change}{called with the new string after each edit (typing,
delete, etc.)}

\item{placeholder}{text shown when `value == ""`}

\item{size}{font size in logical pixels}

\item{mask}{logical; draw the value as bullets instead of
characters, for secrets. Display only: `value` and `on_change`
still carry the real string and editing behaves normally. Only
the masked text reaches the renderer, so the secret never leaves
R.}

\item{x,y}{top-left}

\item{w,h}{size}

\item{bg,color,border}{colors}
}
\value{
A list of draw ops including a hit record.
}
\description{
Click to focus. Typing appends to `value`; Backspace deletes one char;
Enter and Escape blur. The input is purely visual; the host code is
responsible for storing the value (typically in a [state()] cell that
the rebuilder reads back into the next frame).
}

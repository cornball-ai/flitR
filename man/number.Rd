% tinyrox says don't edit this manually, but it can't stop you!
\name{number}
\alias{number}
\title{Numeric input}
\usage{
number(id, x, y, w, h = 32, value = NULL, min = NULL, max = NULL,
       on_change = NULL, bg = "#ffffff", color = "#222222", border = "#bbbbbb",
       size = 14)
}
\arguments{
\item{id}{stable string identifying this input}

\item{value}{current numeric value (displayed as text)}

\item{on_change}{called with the parsed numeric after each edit}

\item{size}{font size in logical pixels}

\item{x,y}{top-left}

\item{w,h}{size}

\item{min,max}{accepted but not enforced}

\item{bg,color,border}{colors}
}
\value{
A list of draw ops including a hit record.
}
\description{
An [input()] variant that only accepts characters forming a valid
number (digits, one leading minus, one dot). on_change receives
the parsed numeric; while the text is mid-edit (e.g. "-" or "3."),
it receives NA and consumers should guard. min/max are accepted
for API symmetry but not enforced.
}

% tinyrox says don't edit this manually, but it can't stop you!
\name{button}
\alias{button}
\title{Interactive button widget}
\usage{
button(
  id,
  x,
  y,
  w,
  h,
  label,
  on_click = NULL,
  bg = "#dddddd",
  color = "#000000",
  size = 14
)
}
\arguments{
\item{id}{stable string identifying this button}

\item{label}{text shown inside the button}

\item{on_click}{function called with no arguments on each click}

\item{size}{font size of the label in logical pixels}

\item{x,y}{top-left corner of the button rect}

\item{w,h}{width and height of the button rect}

\item{bg,color}{rect color and label color}
}
\value{
A list of draw ops including a hit record.
}
\description{
Interactive button widget
}

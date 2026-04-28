% tinyrox says don't edit this manually, but it can't stop you!
\name{checkbox}
\alias{checkbox}
\title{Boolean checkbox}
\usage{
checkbox(id, x, y, size = 22, value = FALSE, on_change = NULL,
         bg_off = "#ffffff", bg_on = "#3366cc", border = "#bbbbbb",
         mark = "#ffffff")
}
\arguments{
\item{id}{stable string identifying this checkbox}

\item{size}{square edge length}

\item{value}{current boolean state}

\item{on_change}{called with the toggled value}

\item{mark}{color of the inset square shown when checked}

\item{x,y}{top-left}

\item{bg_off,bg_on,border}{colors for the unchecked / checked / border}
}
\value{
A list of draw ops including a hit record.
}
\description{
Click to toggle. Calls `on_change(new_value)` with the new boolean.
}

% tinyrox says don't edit this manually, but it can't stop you!
\name{select}
\alias{select}
\title{Select dropdown}
\usage{
select(id, x, y, w, h = 32, value = NULL, choices = character(0),
       on_change = NULL, bg = "#FFFFFF", color = "#222222", border = "#888888",
       size = 14)
}
\arguments{
\item{id}{widget id}

\item{value}{current value (defaults to the first choice)}

\item{choices}{character vector of values; names are display labels}

\item{on_change}{function(value) called when a choice is picked}

\item{bg}{background color}

\item{color}{text color}

\item{border}{border color}

\item{size}{font size of the label and options in logical pixels}

\item{x,y}{top-left corner in logical pixels}

\item{w,h}{box size in logical pixels}
}
\value{
A list of draw ops (with overlay popup ops while open)
}
\description{
Closed: a bordered box showing the current choice and a chevron.
Clicking opens a popup of choices drawn as an overlay on top of
surrounding content (no layout reflow); clicking a choice calls
on_change(value) and closes. Clicking anywhere else closes. The
popup opens downward and does not avoid the window edge.
}

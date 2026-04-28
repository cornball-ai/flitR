% tinyrox says don't edit this manually, but it can't stop you!
\name{slider}
\alias{slider}
\title{Click-to-set slider over a numeric range}
\usage{
slider(id, x, y, w, h, value = 0, min = 0, max = 1, on_change = NULL,
       track = "#dddddd", knob = "#3366cc")
}
\arguments{
\item{id}{stable string identifying this slider}

\item{value}{current value (clamped to `[min, max]`)}

\item{on_change}{called with the new value}

\item{x,y}{top-left of the track}

\item{w,h}{track width and height}

\item{min,max}{numeric range}

\item{track,knob}{colors}
}
\value{
A list of draw ops including a hit record.
}
\description{
Phase-1 spike: click anywhere on the track and the value snaps to that
position; no drag (would require mouse-move events). Subsequent clicks
adjust again. Calls `on_change(new_value)` with the new number.
}

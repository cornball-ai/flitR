% tinyrox says don't edit this manually, but it can't stop you!
\name{tabs}
\alias{tabs}
\title{A row of tabs}
\usage{
tabs(id, x, y, labels, selected = NULL, on_select = NULL, h = 34, gap = 4,
     pad = 12, size = 14, color = "#666666", active_color = "#111111",
     accent = "#111111", rule = "#dddddd")
}
\arguments{
\item{id}{stable string identifying this tab row}

\item{labels}{character vector of tab labels; must be unique}

\item{selected}{label of the open tab (defaults to the first)}

\item{on_select}{called with the label of a newly clicked tab. Not
called for a click on the already-selected tab.}

\item{h}{row height}

\item{gap}{horizontal space between tabs}

\item{pad}{horizontal padding inside each tab}

\item{size}{font size in logical pixels}

\item{accent}{underline color for the selected tab}

\item{rule}{color of the hairline under the whole row, or NULL}

\item{x,y}{top-left}

\item{color,active_color}{label colors, unselected and selected}
}
\value{
A list of draw ops including one hit record per tab.
}
\description{
Draws labels in a row with the selected one underlined, and
registers a hit zone per tab. Selection lives with the caller: pass
the current `selected` in and set it from `on_select`, then rebuild.
}
\details{
Only the nav strip is drawn. The caller decides what to render
below it, which is what keeps the widget honest about immediate
mode: an unselected panel is not hidden, it is simply not emitted.

}
\examples{
tabs("results", 0, 0, c("Text", "Segments"), selected = "Text")
}

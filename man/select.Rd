% tinyrox says don't edit this manually, but it can't stop you!
\name{select}
\alias{select}
\title{Dropdown select input}
\usage{
select(
  id,
  x,
  y,
  w,
  h,
  choices = character(0),
  value = NULL,
  on_change = NULL,
  option_h = 28L,
  bg = "#ffffff",
  color = "#222222",
  border = "#bbbbbb",
  size = 14
)
}
\arguments{
\item{id}{stable string identifying this widget}

\item{choices}{named character vector (names shown, values passed to on_change)}

\item{value}{currently selected value}

\item{on_change}{called with the new value string on selection}

\item{option_h}{height of each option row in pixels}

\item{size}{font size of the label and options in logical pixels}

\item{x,y}{top-left of the closed box}

\item{w,h}{size of the closed box}

\item{bg,color,border}{colors}
}
\value{
A list of draw ops including hit records.
}
\description{
Shows the current value in a box. Clicking opens a list of options below;
clicking an option selects it and closes the list.
Open/closed state is stored in `.flitR_env$dropdowns[[id]]` so it persists
across redraws within a tick.
**Z-order note:** emit `select()` after other widgets in your layout if its
open dropdown must render on top of them.
}

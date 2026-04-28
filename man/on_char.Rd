% tinyrox says don't edit this manually, but it can't stop you!
\name{on_char}
\alias{on_char}
\title{Register a text-input handler}
\usage{
on_char(handler)
}
\arguments{
\item{handler}{function `(codepoint) -> any`, or `NULL` to clear.}
}
\value{
`NULL`, invisibly.
}
\description{
`handler(codepoint)` is called once per character of text input. Use
`intToUtf8(codepoint)` to convert to a string.
}

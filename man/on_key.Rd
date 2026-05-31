% tinyrox says don't edit this manually, but it can't stop you!
\name{on_key}
\alias{on_key}
\title{Register a keyboard handler}
\usage{
on_key(handler)
}
\arguments{
\item{handler}{function `(key, scancode, action, mods) -> any`, or `NULL`
to clear.}
}
\value{
`NULL`, invisibly.
}
\description{
`handler(key, scancode, action, mods)` is called for each keyboard event
the daemon receives.
}
\details{
- `key` is a GLFW key code (e.g. 65 = `A`, 257 = `Enter`, 256 = `Esc`).
- `action` is `0` for release, `1` for press, `2` for autorepeat.
- `mods` is a bitmask: 1=Shift, 2=Ctrl, 4=Alt, 8=Super.

For text input, prefer [on_char()], which delivers Unicode codepoints.

}

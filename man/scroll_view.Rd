% tinyrox says don't edit this manually, but it can't stop you!
\name{scroll_view}
\alias{scroll_view}
\title{Scrollable viewport}
\usage{
scroll_view(id, x, y, w, h, ..., scroll_y = 0, on_scroll = NULL, bg = "#ffffff")
}
\arguments{
\item{id}{stable string identifying this scroll zone}

\item{...}{child ops or layouts, positioned from `(0, 0)`}

\item{scroll_y}{current vertical scroll offset in pixels (non-negative);
pass by name (it follows `...`)}

\item{on_scroll}{called as `on_scroll(dx, dy)` for scroll events in zone.
Typically increments the `scroll_y` state cell and clamps to content
range; pass by name (it follows `...`).}

\item{bg}{background color drawn before content}

\item{x,y}{top-left of the viewport}

\item{w,h}{size of the viewport}
}
\value{
A list of draw ops.
}
\description{
Renders `...` children positioned from `(0, 0)` into a clipped viewport
at `(x, y, w, h)`. Children that fall entirely outside the visible range
are omitted; those that overlap the edges are included (no sub-pixel clip).
}
\details{
Scroll events that land inside the viewport are routed to `on_scroll`
before the global [on_scroll()] handler. Use a [state()] cell for
`scroll_y` and increment it inside `on_scroll`.

}

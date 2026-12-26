# The lantern art

`lantern.html` renders the glass lantern: a small path tracer in WebGL, no
libraries. Every picture in the asset catalog and the app icon came from it.

Open it with query parameters, wait for the title to say `ok`, and save the
canvas. `dark` 0 or 1, `e` brightness, `k` flame height, `sx` flame lean,
`z` zoom, `y` vertical shift, `s` samples.

| Picture | Parameters |
|---|---|
| Unlit | `w=1400&h=1400&dark=1&e=0&s=22` |
| Resting | `w=1400&h=1400&dark=1&e=1&s=22` |
| Bright | `w=1400&h=1400&dark=1&e=1.5&k=1.35&sx=.04&s=22` |
| App icon | `w=1024&h=1024&dark=1&e=1.15&k=1.05&s=40&z=1.62&y=-.02` |

The light set uses `dark=0`, with `e=1.35` for Bright. The dark pictures are
then faded to pure black at their edges, so they sit on the ground colour with
no seam; the light ones already end on `#F5F5F5`. The Mac icon is made from the
iPhone one by `scripts/make-mac-icon.swift`.

# Wallpaper weather decoration
The live wallpaper palette has Off, Rain, Snow and Auto. These choices do not
install or switch a wallpaper. Manual effects are decorations, not forecasts.
Auto uses only the precipitation type and local expiry timestamp derived from
the already selected city's existing weather response. It neither searches for
a location nor refreshes that response itself. Unknown codes, failed requests,
city changes and unavailable or expired data yield no decoration. The wallpaper
itself rejects invalid or stale expiry, including when the panel is no longer
running, and it stops animating when hidden, paused or disabled. The lock-screen
face never receives this effect. No API token, city name or coordinates are
passed to the wallpaper. Existing wallpaper restoration is unchanged.

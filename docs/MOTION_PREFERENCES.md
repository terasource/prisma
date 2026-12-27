# Motion preferences

Appearance → Motion offers Custom (the existing theme or manual pace), Slow
(75%), Normal (100%) and Fast (150%). Choosing a preset never modifies the
custom slider value, which becomes editable again on returning to Custom.
Timing is computed centrally in Look.time; presets do not change geometry,
hover/leave delays, focus timers or media playback speed. The local choice is
not a theme-pack field, so imported packs cannot replace it.

Motion reduction always takes precedence over the chosen speed: Reduce motion,
light appearance/safe mode, Game Mode, or a supported native Qt accessibility
motion preference turn transition durations off. Qt versions/platforms not
exposing the native accessibility preference fall back to Prizma's explicit
switch. The native preference requires Qt 6.12+ and platform support; this is
not a promise that every older desktop exposes its own animation setting.
The new speed choices add no continuously running animations or polling.

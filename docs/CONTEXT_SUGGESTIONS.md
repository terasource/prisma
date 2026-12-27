# Context suggestions

Settings → Context rules offers four independent, off-by-default suggestions. The small indicator on Appearance and its Context rules shortcut lead to a compact review/dismiss card. One pending recommendation appears at a time, without a popup or desktop notification.

| Priority | Condition | Review destination |
|---|---|---|
| 1 | Known discharging battery ≤20%, rearm after a known non-discharging state, recovery beyond 25%, or explicit opt-out | Battery |
| 2 | Existing automatic known-game detector active (not manual), game light appearance and global lightweight effects both disabled | Appearance |
| 3 | Existing focus countdown or stopwatch running, quiet focus disabled | Focus |
| 4 | Local wall clock 22:00–06:00 (06:00 exclusive), current theme light | Appearance |

No process-title guessing, additional polling, location access, or new external source is used. The existing Linux system-reader now explicitly reports battery state from the battery status strings it already reads; an unknown/missing or ambiguous state never triggers low-battery advice. Windows/macOS use their existing battery-state adapter. Missing game detector is displayed as unavailable, not a game inferred from fullscreen.

The primary panel alone owns the suggestion episode. Existing settings synchronize opt-ins across rails. A 1.2-second one-shot debounce settles condition transitions, priority selects at most one; a superseded, reviewed, dismissed or privacy-interrupted offer is suppressed for that settled episode. Unknown readings do not rearm a previously offered condition. A confirmed false or opt-out permits a later new episode. A dismissed offer does not immediately cascade through the remaining options; a later settled context change can reveal a newly eligible recommendation. Safe mode, presentation mode, private clipboard mode, and mirrored panels immediately suppress display. Only generic rule identifiers are retained in session memory; no game title, project, application, window, or content fields are stored. The opt-in flags are regular preferences; no episode history is persisted.

The review button opens the fixed existing page only after checking the current rule/condition and privacy. It does not set a power profile, change a theme, change focus notification policy, launch an app, move or restore windows, or apply a layout. The existing independent monitor suggestions and explicitly opted-in monitor adaptation behavior remain unchanged.

Verified in a temporary fixture: pure JS rules tests validate priorities, hysteresis, unknown data, privacy suppression, dedupe and allowlisted review destinations; the system-readings fixture checks synthetic battery status aggregation; offscreen Main tests exercise debounce, conflict, review, recovery, privacy, presentation and safe mode, plus prior monitor rules. No real OS settings or desktop windows were changed; actual hardware event latency and native platform UI remain untested.

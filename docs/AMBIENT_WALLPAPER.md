# Optional local-time tint for Prizma live wallpapers

Wallpapers → Live → **Subtle tint by local time** is off by default. It is a
preference for Prizma's existing synthetic scenes and silent video wallpaper,
not a theme engine or automatic wallpaper selection. Four coarse wall-clock
phases add a subtle single-color overlay:

| Local clock | Phase | Opacity |
| --- | --- | ---: |
| 05:00–07:59 | Dawn, soft amber | 10% |
| 08:00–16:59 | Day, pale cool light | 3.5% |
| 17:00–19:59 | Dusk, warm copper | 13% |
| 20:00–04:59 | Night, deep blue | 20% |

These are fixed local hours, not actual astronomical sunrise/sunset or observed
weather. There is no network, geolocation, weather query, additional shader,
animated transition, or rain/snow effect. A one-shot timer refreshes at the
next phase boundary, no sooner than one minute, with at most an hourly clock
recheck. Disabled, hidden and existing playback-pause states stop this timer;
resume/show samples the current local clock rather than advancing a stale
timeline. The already-rendered tint stays static when playback is paused.
When the optional Prizma lock face is enabled, the overlay sits beneath the
existing clock/track text, preserving its legibility.

Changing the preference alone never installs/activates a different wallpaper.
It updates only existing Prizma desktop wallpaper config and, if already
selected, the Prizma lock-face tint key. The previous desktop wallpaper and
existing removal/restoration behavior are retained. A preference can be
selected before choosing a Prizma scene, persists on restart, and does not
affect an ordinary static wallpaper. Safe mode continues to omit the live
wallpaper API.

Verification in an isolated checkout:
- `node --test --test-concurrency=1 tests/wallpaper_ambient.test.js`: four
  tests, including fixed local phases, bounded timing, inactive states, and
  simulated Plasma configuration/restoration (no actual Plasma call).
- `QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software python3 tests/wallpaper_ambient_qml.py`:
  actual standalone QML overlay with an injected clock, opt-in, pause/resume,
  hide/show and disable, no window or wallpaper render.
- Existing C++ live-sources install/script assertions and the offscreen gallery
  preference test were extended but not compiled/run in this slice to avoid CPU
  contention. The actual Plasma plugin was not installed or launched, and
  physical KDE wallpaper/lock-screen appearance still needs host verification.

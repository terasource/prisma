# KDE desktop layer experiment (P2-18 / P2-21)

This is a test-only technical spike, **not a new persistent desktop setting,
not shipped, and not a completed native desktop widget feature**. Normal
Prizma board behavior is unchanged. The standalone target is excluded from
the default build and installation; it makes no live desktop/service calls.
It refuses direct launches before constructing Qt and requires the test
wrapper's temporary private HOME, XDG directories and exact private virtual
Wayland socket. The guard is a fixture safety boundary, not a sandbox against
a hostile operator.

## Reproduce

From an existing KDE Prizma source checkout, build just the experiment:

```sh
cmake -S . -B build -G Ninja -DBUILD_TESTING=ON
cmake --build build --target desktop-layer-probe --parallel 1
python3 -B tests/kwin_desktop_layer_smoke.py build/desktop-layer-probe
```

The wrapper creates an isolated D-Bus session and a private, two-output
virtual KWin, loads the **existing** `NativeTry.qml` QML-only sample fixture
(with root window hidden), and maps its actual `DesktopOrganizerBoard`
with three fixture groups and Today rail. No real directory, files,
wallpaper, app shortcuts, accounts, preferences or profile are read or
changed. The Python wrapper uses KWin script observation and, if necessary,
moves **only its own exact ordinary synthetic window** to the same virtual
output to establish stacking. Finally it removes the target virtual
output and cleans up its processes. A separate test-only executable means
no new option exists in the normal Prizma binary.

## Confirmed on KWin 6.8.4 / LayerShellQt 6.8.4 / Qt 6.12.1

- Real Wayland layer-shell Bottom layer, distinct scope
  `prizma-board-layer-fixture` (does not impersonate Plasma Desktop or Dock),
  exact `Virtual-1`, anchor top+right, 20 px margins.
- Actual KWin frame `[1300, 20, 880, 600]` on `Virtual-1`
  `[1100, 0, 1100, 750]`; real buffer attaches. Private work areas on
  both outputs stay unchanged. No positive exclusive zone or keyboard
  interactivity in the fixture; no focus stealing on map.
- Existing sample Board opens with three test groups; synthetic Today
  control's callback moves its rail from right to left in memory.
- A real maximized ordinary synthetic window occupies the same output
  `[1100, 0, 1100, 750]`, remains active, and is above the layer surface
  in KWin's actual stacking order. The board is not classified as a system
  desktop or dock.
- Removing the exact target virtual output closes the board/process.
  No layer remap or migration to the remaining display; its previous
  KWin window identity is gone.

## Remaining product gate

The shell-less private compositor did not latch the Show Desktop request;
there is no real Plasma shell/wallpaper/desktop window in the fixture.
**Actual Show Desktop, competing Plasma Desktop surface stacking/input,
accessibility/focus (keyboard interactivity deliberately none), full
user opt-in lifecycle, fullscreen/lock/session transition behavior, and
hardware/DPI remain unverified.** A successful Bottom layer mapping is not
proof the board is useful on an actual Plasma desktop. Keep the ordinary
board fallback unchanged until those are independently validated with an
explicitly selected disposable desktop session. No native Windows or
macOS layer claim is made. If later choosing on-demand focus or a different
layer, test those as separate decisions rather than silently altering the
user's window manager.

# Dock appearance by output

Settings → Dock → Per-output appearance lets the user explicitly choose one
currently connected output and set its visual scale (60–130%), icon spacing
(0–16 px), horizontal alignment (left/centre/right), dock edge (top/bottom),
hide-only visibility, and independent four-group order (apps/readings/tray/clock). Each value independently inherits
the global dock setting until explicitly overridden. The small undo button
restores inheritance for that value; Reset clears only the output overrides.
Alignment and edge overrides apply only to the selected connector's dock
window; global alignment in Measurements and the global top-edge switch remain
the defaults. Changing an effective edge closes only that dock's old popup
windows so the next opening is anchored correctly. Existing fullscreen rules,
global pins, window management and OS work areas are not modified.

The visibility override suppresses only an existing Prizma dock; it is never
used to create a dock on an output that the global policy does not select.
It applies only while **Separate dock on every display** is enabled and at
least one other uniquely identified connector has a visible-by-default dock.
Attempting to hide the last eligible dock is rejected; if that other output
is unplugged, identifiers become ambiguous, global single-dock mode is
selected, or an all-hidden store is loaded, the relevant hide preferences
are suspended, not erased. This does not override the separate temporary
fullscreen policy. The visible notch/settings stay available; choose the
hidden connector and use **Return to global default** to restore it without
altering its other preferences. Safe mode ignores local hides, and private
or presentation mode rejects hide/reset edits. Neither the OS taskbar nor
any window or monitor configuration is changed.

The resize grip acts on an output's local scale only if that scale was
explicitly overridden; otherwise it keeps the existing global behavior. A
double-click on a local scale restores global inheritance, while the existing
global grip still resets to 80%.

An output slot is identified by a unique exact QScreen name corroborated by
the host's active-output list, plus its non-serial manufacturer/model when
provided. Unnamed, missing, duplicate or changed-descriptor outputs fall back
to global values. This is a **connector slot**, not a serial-number identity:
when manufacturer/model are unknown or an identical model replaces a monitor
on the same named connector, it cannot be distinguished without collecting
additional identifying data. The UI describes that limitation rather than
guessing which physical monitor is connected.

At most 16 versioned records are stored in the machine-local
`runtime/dockAppearance` Qt settings category, outside Prizma backup and
theme/profile exports. No serial number is queried or stored. Existing version-1 size/gap records remain valid without rewriting; the new
optional groupOrder field accepts only a complete four-group permutation, and
the optional alignment field accepts only left, centre or right, and the
optional edge field only top or bottom, and visibility only the literal hide
value (no local force-show policy). Resetting one field preserves every
other override and resumes the current global setting. Alignment, edge and
visibility changes and full local reset are blocked in private and
presentation modes as well as safe mode. An older application binary may not
understand the optional fields. Malformed data
fails closed to global defaults and is not silently rewritten; the explicit
Reset action can clear the local records. Safe mode ignores local overrides.

The focused UI fixture uses two synthetic QScreen outputs of different heights
and vertical offsets in Qt's offscreen platform, not physical monitors. Run it independently:

```sh
PRIZMA_REQUIRE_NAMED_SCREENS=1 QT_QPA_PLATFORM=offscreen:configfile="$PWD/tests/fixtures/dock-output-screens.json" \
  dbus-run-session -- python3 tests/panel_ui.py \
  PanelTest.test_dock_output_appearance_isolated_named_screens
```

The test changes the two real offscreen dock windows independently, verifies
global inheritance, separate local group positions and actual per-screen
horizontal dock x and vertical y positions, top/bottom coverage and hover
reveal, correct popup anchor coordinates, narrow fit fallback,
ambiguity/disconnection, private and safe-mode rejection, and independent field
reset. The fixture also maps/unmaps the two actual Qt windows via their
outputHidden/fullscreenHidden change notifications, using a small offscreen
host in place of the native DockManager, and checks last-dock protection and
independent hide/restore. It drives the actual settings/keyboard and resize grip. The existing
LayerShellQt manager updates the edge anchor on a per-dock atTopChanged signal.
Qt's virtual-desktop height hint is bounded by the dock screen's own height to
avoid placing a shorter screen's dock below that screen. Physical monitor/layer-shell behavior is not
claimed from this synthetic fixture.

The separate opt-in private KWin smoke exercises the actual layer-shell
backend on two virtual outputs with a top-left and a bottom-right dock.
It checks compositor-reported frame bounds, the protocol's anchor and input
mask, zero exclusive zone and keyboard interactivity, then independently
starts and closes a synthetic fullscreen window on each output. The unrelated
dock must retain its layer surface generation and frame identity, and the
hidden dock must remap at its original edge. It uses only a fresh temporary
profile and private DBus/Wayland sessions (no live desktop configuration):

```sh
PRIZMA_SMOKE_REQUIRE_DEPS=1 python3 tests/kwin_dock_output_profile_smoke.py /path/to/prizma-preview
```

This also runs with `PRIZMA_VERIFY_KWIN=1 scripts/verify-local.sh`. Physical
monitor/hotplug acceptance is separate. The native layer-shell hide-only phase
also seeds the actual persisted local preference on each virtual output in
turn. It disables/re-enables only the other virtual output to exercise the
live visibility notification: the sole remaining dock must remap, and must
hide again on reconnect. It checks all-hidden records and global single-dock
mode. It counts configured layer generations rather than unconfigured
transient allocations during hotplug, and checks the settled primary dock
against the rail output. Every observed dock generation must avoid reserving
workspace or requesting keyboard interactivity. This phase passed twice
against the rebuilt Linux binary at `967e7b3`; the offscreen fixture
separately validates explicit edit rejection and reset.

The normal Linux verification also runs this targeted fixture in a separate isolated offscreen process. Requiring the named screens prevents a false green from an unsupported or misconfigured Qt offscreen backend.

The shared compact group editor is also used for the global dock order. A local
override is created only by moving a group in an explicitly selected output's
editor. Its status is shown as local versus inherited. The existing global
whole-side reading-order menu command is hidden on a locally overridden dock so it cannot
misleadingly appear to change that dock's local ordering. On narrow outputs,
the existing adaptive layout guard uses the safe legacy arrangement or hides
readings if necessary, without changing either preference. No application-window geometry, monitor configuration or OS work
area is changed.


### Synthetic visual example

![Per-output appearance editor for synthetic connector DP-1](media/dock-output-layout.png)

Actual offscreen Qt settings view, cropped to the editor. DP-1 and the 81% scale, 3 px gap, left alignment, top edge and group order are fixture values, not a physical monitor or real native dock validation. [Reproduction and provenance](VISUAL_GALLERY.md).

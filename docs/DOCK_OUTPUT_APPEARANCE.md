# Dock appearance by output

Settings → Dock → Per-output appearance lets the user explicitly choose one
currently connected output and set its visual scale (60–130%) and icon spacing
(0–16 px). Each value independently inherits the global dock setting until
overridden. The small undo button restores inheritance for that value; Reset
clears only the output overrides. Existing alignment, top/bottom edge,
fullscreen rules, global pins, window management and OS work areas are not
modified.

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
theme/profile exports. No serial number is queried or stored. Malformed data
fails closed to global defaults and is not silently rewritten; the explicit
Reset action can clear the local records. Safe mode ignores local overrides.

The focused UI fixture uses two synthetic QScreen outputs in Qt's offscreen
platform, not physical monitors. Run it independently:

```sh
PRIZMA_REQUIRE_NAMED_SCREENS=1 QT_QPA_PLATFORM=offscreen:configfile="$PWD/tests/fixtures/dock-output-screens.json" \
  dbus-run-session -- python3 tests/panel_ui.py \
  PanelTest.test_dock_output_appearance_isolated_named_screens
```

The test changes the two real offscreen dock windows independently, verifies
global inheritance and ambiguity/disconnection fallbacks, and drives the
actual settings and resize grip. Physical monitor/layer-shell behavior is not
claimed from this synthetic fixture.

The normal Linux verification also runs this targeted fixture in a separate isolated offscreen process. Requiring the named screens prevents a false green from an unsupported or misconfigured Qt offscreen backend.

# Visual gallery: synthetic UI fixtures

These captures show actual Qt Quick components rendered by the repository's
existing isolated UI tests, not a design mockup or the user's desktop.
They are **fictional examples**: no account data, real file content, wallpaper,
external artwork, physical monitor capture, or live network consumption.
They do not establish native Windows/macOS or physical KDE integration.
The fixture app icon is a generic initial; the monitor connector names are
synthetic Qt screen names.

Capture baseline: source commit `43ac56e`, 27 December 2026;
CachyOS Linux (kernel 7.4.0-4-cachyos), PySide6/Qt 6.12.1,
`QT_QUICK_BACKEND=software`, Qt's offscreen platform and isolated
configuration/data/cache directories. The source UI was not changed for the
screenshots. Cropping removes unused canvas/irrelevant UI; PNG encoding is
lossless (no content replacement, resampling or compositing). All four
cropped images were visually inspected.

| Documentation image | Source capture | Scope |
| --- | --- | --- |
| [Seven-day agenda](media/today-seven-day-agenda.png) | `desktop-today-week.png` | Today clock and explicit Week view, fictional events and empty days |
| [Compact network](media/today-compact-network.png) | `desktop-today-network.png` | Compact Today cards with an opted-in, fresh synthetic rate (512 bytes/s down, 2 KiB/s up), cached weather, agenda, tasks and focus |
| [Reference grid](media/board-reference-grid.png) | `desktop-board-icon-grid.png` | Upper region of ordinary board window: one icon grid and one list card; file references are fictitious |
| [Per-output layout](media/dock-output-layout.png) | `dock-output-settings.png` | Editor of fixture DP-1: size, gap, alignment, edge and group order; not physical hardware |

## Reproduce

From the repository root on a Linux system with the test Python/PySide6
dependencies and `dbus-run-session`, use scratch directories and the existing
tests. No build, real desktop screenshot, native integration or network request
is needed. The named-output fixture must pass with both synthetic screens; a
skip is not a verification result.

```sh
scratch="$(mktemp -d)"
mkdir -p "$scratch/config" "$scratch/data" "$scratch/cache" "$scratch/captures"
export XDG_CONFIG_HOME="$scratch/config" XDG_DATA_HOME="$scratch/data"
export XDG_CACHE_HOME="$scratch/cache" PRIZMA_UI_CAPTURES="$scratch/captures"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software PYTHONDONTWRITEBYTECODE=1

dbus-run-session -- python3 tests/desktop_today_pane_test.py \
  TodayPaneTest.test_week_agenda_is_bounded_explicit_reactive_and_private \
  TodayPaneTest.test_network_sample_is_fresh_only_with_explicit_dock_opt_in

dbus-run-session -- python3 tests/panel_ui.py \
  PanelTest.test_desktop_board_icon_grid_is_per_group_and_routes_exact_references

PRIZMA_REQUIRE_NAMED_SCREENS=1 \
QT_QPA_PLATFORM="offscreen:configfile=$PWD/tests/fixtures/dock-output-screens.json" \
  dbus-run-session -- python3 tests/panel_ui.py \
    PanelTest.test_dock_output_appearance_isolated_named_screens
```

The exact crop rectangles below use the original capture's pixel coordinates
(left, top, right, bottom), as in Pillow. Write the derived files to scratch
first and inspect them; update tracked media intentionally only after reviewing
for privacy, legibility, theme consistency and provenance.

```python
from pathlib import Path
import os
from PIL import Image

capture = Path(os.environ["PRIZMA_UI_CAPTURES"])
derived = capture.parent / "docs-preview"
derived.mkdir(exist_ok=True)
for original, name, box in [
    ("desktop-today-week.png", "today-seven-day-agenda.png", (0, 0, 284, 406)),
    ("desktop-today-network.png", "today-compact-network.png", (0, 0, 284, 710)),
    ("desktop-board-icon-grid.png", "board-reference-grid.png", (0, 0, 800, 275)),
    ("dock-output-settings.png", "dock-output-layout.png", (198, 53, 802, 504)),
]:
    with Image.open(capture / original) as image:
        if box[2] > image.width or box[3] > image.height:
            raise ValueError(f"Unexpected fixture dimensions: {original}")
        image.crop(box).save(derived / name, optimize=True)
```

The older README gallery images are preserved. See the
[asset provenance / release inventory](ASSET_PROVENANCE.md) for limitations
and remaining public-release review.

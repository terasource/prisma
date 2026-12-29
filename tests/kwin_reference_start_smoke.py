"""Check true native Wayland reference Start placement (all reference Start layouts, both dock edges).

Usage: python tests/kwin_reference_start_smoke.py /path/to/prizma-preview /path/to/session-route-probe
PRIZMA_REFERENCE_CAPTURE=/path/to/private-captures saves synthetic screenshots/logs.
This test uses private KWin, isolated settings and a synthetic input seat.
"""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import run_in_isolated_session, tail, terminate, virtual_kwin, wait_for
from kwin_dock_output_profile_smoke import surfaces
from kwin_panel_output_smoke import bounds
from kwin_switcher_smoke import CAPTURE

WIDTH, HEIGHT = 1100, 750
POS_RECT = re.compile(r"xdg_positioner#(\d+)\.set_anchor_rect\((-?\d+), (-?\d+), (\d+), (\d+)\)")
GET_POPUP = re.compile(r"get_popup\(new id xdg_popup#(\d+), \w+, xdg_positioner#(\d+)\)")
POPUP_FRAME = re.compile(r"xdg_popup#(\d+)\.configure\((-?\d+), (-?\d+), (\d+), (\d+)\)")


def dock_surface(log, top):
    """Find the actual mapped dock, distinct from the full-width rail."""
    for row in surfaces(log):
        if (row["output"] != "Virtual-0" or row["anchor"] != (1 if top else 2)
                or row["destroyed"] or not row["mask"] or row["zone"] != 0):
            continue
        # KWin's initial configure can precede the current buffer destination.
        sizes = re.findall(rf"zwlr_layer_surface_v1#{row['id']}\.set_size\((\d+), (\d+)\)", log)
        if not sizes:
            continue
        width, height = map(int, sizes[-1])
        if not 0 < width < WIDTH or height >= HEIGHT / 2:
            continue
        mask = bounds(row["mask"])
        if mask[2] > width or mask[3] > height:
            continue
        return dict(id=row["id"], size=(width, height), mask=mask)


def popup_frame(log, dock, profile):
    """Return the wide Start popup and its real xdg-positioner anchor."""
    rectangles, popup_anchors, frames = {}, {}, {}
    for line in log.splitlines():
        if match := POS_RECT.search(line):
            rectangles[match[1]] = tuple(map(int, match.groups()[1:]))
        elif match := GET_POPUP.search(line):
            popup_anchors[match[1]] = rectangles.get(match[2])
        elif match := POPUP_FRAME.search(line):
            frame = tuple(map(int, match.groups()[1:]))
            popup_id = match[1]
            # Refract is intentionally compact, not the tall Smooth sheet.
            min_width, min_height = (.48, .40) if profile == "refract" else (.65, .45)
            if min_width * WIDTH <= frame[2] <= WIDTH and min_height * HEIGHT <= frame[3] <= HEIGHT:
                frames[popup_id] = frame
    for popup_id, frame in reversed(list(frames.items())):
        if f"zwlr_layer_surface_v1#{dock['id']}.get_popup(xdg_popup#{popup_id})" in log:
            return popup_id, popup_anchors.get(popup_id), frame


def assert_above_or_below(dock, popup, top):
    popup_id, anchor, frame = popup
    w, h = dock["size"]
    dx, dy = (WIDTH - w) / 2, 0 if top else HEIGHT - h
    l, t, r, b = dock["mask"]
    x, y, width, height = frame
    absolute = (dx+x, dy+y, dx+x+width, dy+y+height)
    tray = (dx+l, dy+t, dx+r, dy+b)
    # The established native hook emits a 1×1 surface-local anchor. The
    # default Qt launcher-rectangle fallback is unscaled on this fixture.
    if not anchor or anchor[2:] != (1, 1):
        raise AssertionError(f"Start did not use DPI-safe surface anchor: {popup=} {tray=} {absolute=}")
    if (absolute[0] < -2 or absolute[1] < -2 or
            absolute[2] > WIDTH+2 or absolute[3] > HEIGHT+2):
        raise AssertionError(f"Start escaped its target output: {absolute=}")
    # A few physical pixels of overlap with the tray's rounded padding can
    # occur when anchoring to the button; the body must not cover the bar.
    if (top and absolute[1] < tray[3]-8) or (not top and absolute[3] > tray[1]+8):
        raise AssertionError(f"Start overlaps the dock instead of opening away: {top=} {anchor=} {absolute=} {tray=}")
    return absolute, tray


def assert_smooth_backdrop(path, absolute):
    """The synthetic blue app must not bleed through Smooth's blank shelf."""
    from PySide6.QtGui import QImage
    image = QImage(str(path))
    if image.isNull():
        raise AssertionError("native Smooth screenshot is unavailable")
    left, top, right, bottom = absolute
    # The fixture pins only three icons at the left of the first shelf.
    # Sample its empty right side, away from text, icons and rounded edges.
    x = round(left + .82 * (right - left))
    y = round(top + .25 * (bottom - top))
    inside = image.pixelColor(x, y)
    outside = image.pixelColor(10, HEIGHT // 2)
    if not (outside.blue() > 70 and outside.red() < 40 and outside.green() < 40):
        raise AssertionError(f"fixture underlying blue app is unavailable: {outside.name()}")
    if max(inside.red(), inside.green(), inside.blue()) > 35:
        raise AssertionError(f"Smooth's blank shelf shows the app through its backdrop: {inside.name()} at {x},{y}")


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    os.environ["KWIN_SCREENSHOT_NO_PERMISSION_CHECKS"] = "1"
    os.environ["QT_NO_XDG_DESKTOP_PORTAL"] = "1"
    from PySide6.QtCore import QSettings
    config = root / "config/Prizma/Prizma.conf"
    apps = root / "data/applications"
    apps.mkdir(parents=True)
    for name in "abc":
        (apps / f"pin{name}.desktop").write_text(
            f"[Desktop Entry]\nType=Application\nName=Pin {name}\nExec=true\nIcon=kate\n")
    # Keep native launch assertions on an isolated catalog, never a user's app.
    (apps / "q.desktop").write_text(
        f"[Desktop Entry]\nType=Application\nName=Q\nExec=touch {root}/launched-q\nIcon=kate\n")
    empty_data = root / "empty-data"
    empty_data.mkdir()
    children = []
    active_log = root / "panel.log"
    folder = os.environ.get("PRIZMA_REFERENCE_CAPTURE")
    target = Path(folder) if folder else None
    if target:
        target.mkdir(parents=True, exist_ok=True)

    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-reference-start-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", PRIZMA_KWIN_LAYOUT_SMOKE="private")
            def spawn(command, log, **extra):
                with log.open("wb") as out:
                    process = subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out)
                children.append(process)
                return process
            def read():
                return active_log.read_text(errors="replace")
            window = spawn([str(probe), "--window", "maximized"], root / "maximized.log")
            time.sleep(1)
            for profile in ("workspace", "smooth", "refract"):
                for top in (False, True):
                    name = f"{profile}-{'top' if top else 'bottom'}"
                    config.write_text(
                        "[panel]\noutput=Virtual-0\n"
                        "[launcher]\npinnedApps=pina.desktop, pinb.desktop, pinc.desktop\n"
                        f"[notch]\nlayoutProfile={profile}\n"
                        "notchOnAllOutputs=false\ndockOnAllOutputs=false\ndockAutoHide=false\n"
                        "dockAlwaysHide=false\ndockStatus=false\ndockSize=100\nsystemWarnings=false\nrememberTab=false\n")
                    # QSettings must escape JSON quotes itself; a raw INI
                    # inline JSON string loses its quotes when read.
                    settings = QSettings(str(config), QSettings.IniFormat)
                    settings.setValue("notch/custom", json.dumps({"dockTop": top}, separators=(",", ":")))
                    settings.sync()
                    assert settings.status() == QSettings.NoError
                    del settings
                    active_log = root / f"panel-{name}.log"
                    panel = spawn([str(binary), "--live-probe", "--normal-mode"], active_log,
                                  WAYLAND_DEBUG="client", **({"XDG_DATA_DIRS": str(empty_data)} if profile == "refract" else {}))
                    try:
                        dock = wait_for(name + ": actual dock did not map",
                                        lambda: dock_surface(read(), top), timeout=8, process=panel)
                        time.sleep(.8)
                        dock = dock_surface(read(), top)
                        if not dock:
                            raise AssertionError(name + ": dock did not settle")
                        w, h = dock["size"]
                        l, t, _, b = dock["mask"]
                        x = round((WIDTH-w)/2 + l + 38)
                        y = round((0 if top else HEIGHT-h) + (t+b)/2)
                        before = len(read())
                        moves = spawn([str(probe), "--pointer", "left", str(x), str(y),
                                       "wait", "4500", "0", "key", "1", "1", "key", "1", "0",
                                       "wait", "1200", "0"], root / "pointer.log")
                        popup = wait_for(name + ": wide native Start did not map",
                                         lambda: popup_frame(read()[before:], dock, profile), timeout=6, process=panel)
                        absolute, tray = assert_above_or_below(dock, popup, top)
                        if target or profile == "smooth":
                            picture = (target if target else root) / f"{name}.png"
                            subprocess.run([sys.executable, "-c", CAPTURE, str(picture)],
                                           env=env, timeout=10, check=True)
                            if profile == "smooth":
                                assert_smooth_backdrop(picture, absolute)
                        print(f"{name}: anchor={popup[1]} frame={absolute} tray={tray}", flush=True)
                        wait_for(name + ": Escape did not destroy Start popup",
                                 lambda: f"xdg_popup#{popup[0]}.destroy()" in read()[before:],
                                 timeout=7, process=panel)
                        if moves.wait(timeout=5):
                            raise AssertionError(name + ": pointer probe failed")
                        if profile == "refract":
                            # Reopen on the real compositor seat and type a single
                            # first character; an empty/lost query cannot launch Q.
                            trial = spawn([str(probe), "--pointer", "tap", str(x), str(y),
                                           "wait", "100", "0", "key", "16", "1", "key", "16", "0",
                                           "wait", "600", "0", "key", "28", "1", "key", "28", "0",
                                           "wait", "600", "0"], root / "typed.log")
                            wait_for(name + ": first character did not launch Q",
                                     lambda: (root / "launched-q").exists(), timeout=5, process=panel)
                            (root / "launched-q").unlink()
                            if trial.wait(timeout=5):
                                raise AssertionError(name + ": native typing probe failed")
                    finally:
                        terminate(panel)
            terminate(window)
        print("PASS: native reference Start opens away from either dock edge and stays within the output")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{tail(active_log)[-2500:]}", file=sys.stderr)
        return 1
    finally:
        for child in reversed(children):
            terminate(child)
        if target:
            for path in root.glob("panel-*.log"):
                shutil.copyfile(path, target / path.name)


def main():
    if len(sys.argv) == 5 and sys.argv[1] == "--isolated":
        return isolated_run(*map(Path, sys.argv[2:]))
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session") if not shutil.which(tool)]
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    binaries = [str(Path(path).resolve(strict=True)) for path in sys.argv[1:]]
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), *binaries])


if __name__ == "__main__":
    sys.exit(main())

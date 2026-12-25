"""The dock makes way for a maximized window and returns while a real pointer is at the lower edge.

Usage: python tests/kwin_autohide_smoke.py /path/to/prizma-preview /path/to/session-route-probe
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import named, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for


def dock_input(log):
    """Height of the dock's latest input region, in surface pixels."""
    surface, regions, height = None, {}, None
    for line in named(log).splitlines():
        if match := re.search(r'wl_surface#(\d+), wl_output#\d+, 2, "prizma-bottom-dock"', line):
            surface = match[1]
        elif match := re.search(r"create_region\(new id wl_region#(\d+)\)", line):
            regions[match[1]] = 0
        elif match := re.search(r"wl_region#(\d+)\.add\(-?\d+, -?\d+, \d+, (\d+)\)", line):
            regions[match[1]] = max(regions.get(match[1], 0), int(match[2]))
        elif (match := re.search(r"wl_surface#(\d+)\.set_input_region\(wl_region#(\d+)\)", line)) and match[1] == surface:
            height = regions.get(match[2])
    return height


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    log = root / "panel.log"
    (root / "config/Prizma/Prizma.conf").write_text("[notch]\nnotchOnAllOutputs=false\ndockAutoHide=true\ndockSize=100\n")
    children = []
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-hide-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", PRIZMA_KWIN_LAYOUT_SMOKE="private")

            def spawn(command, name, **extra):
                with (root / name).open("wb") as out:
                    children.append(subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out))
                return children[-1]
            panel = spawn([str(binary), "--live-probe", "--normal-mode"], "panel.log", WAYLAND_DEBUG="client")

            def expect(label, condition):
                try:
                    wait_for("", lambda: (found := dock_input(log.read_text(errors="replace"))) and condition(found), timeout=6, process=panel)
                    time.sleep(0.3)
                except TimeoutError:
                    pass
                found = dock_input(log.read_text(errors="replace"))
                if not found or not condition(found):
                    raise AssertionError(f"{label}: the dock takes the pointer on {found} pixels")

            def out(height):
                return height > 40

            def away(height):
                return height <= 6
            expect("the dock stands on an empty desktop", out)
            window = spawn([str(probe), "--window", "maximized"], "window.log")
            expect("a maximized window sends it away", away)
            pointer = spawn([str(probe), "--pointer", "hover", "550", "749", "hover", "550", "745", "hover", "550", "720",
                             "hover", "550", "300", "hover", "550", "300"], "pointer.log")
            expect("the lower edge brings it back", out)
            expect("leaving sends it away again", away)
            pointer.wait(timeout=20)
            terminate(window)
            expect("it returns with the desktop", out)
        print("PASS: the dock makes way for windows and returns at the edge")
        return 0
    except (AssertionError, OSError, RuntimeError, TimeoutError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{tail(log)[-800:]}", file=sys.stderr)
        return 1
    finally:
        for child in reversed(children):
            terminate(child)


def main():
    if len(sys.argv) == 5 and sys.argv[1] == "--isolated":
        return isolated_run(*map(Path, sys.argv[2:]))
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session") if shutil.which(tool) is None]
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    binaries = [str(Path(path).resolve(strict=True)) for path in sys.argv[1:]]
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()), "--isolated", str(root), *binaries])


if __name__ == "__main__":
    sys.exit(main())

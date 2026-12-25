"""Verify the rail's display, reserved space and blur alignment in private Wayland.

Usage: python tests/kwin_panel_output_smoke.py /path/to/built/prizma-preview
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import OUTPUT_NAME, named, run_in_isolated_session, terminate, virtual_kwin, wait_for

PANEL = re.compile(r'zwlr_layer_surface_v1#(\d+), wl_surface#(\d+), (wl_output#\d+), 2, "prizma-preview"\)')
ADD = re.compile(r"wl_region#(\d+)\.add\((-?\d+), (-?\d+), (\d+), (\d+)\)")
CREATE = re.compile(r"create_region\(new id wl_region#(\d+)\)")
INPUT = re.compile(r"wl_surface#(\d+)\.set_input_region\(wl_region#(\d+)\)")
BLUR = re.compile(r"(?:blur|background_effect)\w*#\d+\.set_(?:blur_)?region\(wl_region#(\d+)\)")


def placements(log):
    names = {}
    found = []
    for line in log.splitlines():
        if match := OUTPUT_NAME.search(line):
            names[match[1]] = match[2]
        if match := PANEL.search(line):
            found.append(names.get(match[3]))
    return found


def region_bounds(log):
    """Return the last non-empty input region of the rail and the last blur region."""
    regions, rail, blur, surfaces = {}, None, None, set()
    for line in log.splitlines():
        if match := PANEL.search(line):
            surfaces.add(match[2])
        elif match := CREATE.search(line):
            regions[match[1]] = []
        elif match := ADD.search(line):
            regions.setdefault(match[1], []).append(tuple(map(int, match.groups()[1:])))
        elif (match := INPUT.search(line)) and match[1] in surfaces and regions.get(match[2]):
            rail = bounds(regions[match[2]])
        elif (match := BLUR.search(line)) and regions.get(match[1]):
            blur = bounds(regions[match[1]])
    return rail, blur


def bounds(rects):
    return (min(x for x, *_ in rects), min(y for _, y, *_ in rects),
            max(x + w for x, _, w, _ in rects), max(y + h for _, y, _, h in rects))


def isolated_run(root, binary):
    config = root / "config" / "Prizma" / "Prizma.conf"
    log = root / "panel.log"

    def content():
        return named(log.read_text(errors="replace"))

    def expect(output, count, panel):
        wait_for(f"panel surface {count} did not open on {output}",
                 lambda: len(placements(content())) >= count, timeout=8, process=panel)
        if placements(content())[-1] != output:
            raise AssertionError(f"expected {output}, got {placements(content())}")

    try:
        with virtual_kwin(root, root / "kwin.log") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", WAYLAND_DEBUG="client")

            def screens(*commands):
                subprocess.run(["kscreen-doctor", *commands], env=env, check=True, capture_output=True, timeout=7)

            def start():
                with log.open("wb") as stream:
                    return subprocess.Popen([str(binary), "--live-probe", "--normal-mode"], env=env,
                                            stdout=stream, stderr=stream)

            for primary, other in (("Virtual-1", "Virtual-0"), ("Virtual-0", "Virtual-1")):
                screens(f"output.{primary}.priority.1", f"output.{other}.priority.2")
                config.write_text("[panel]\nglass\\glassTransparency=40\n[notch]\nreserveTop=true\nnotchOnAllOutputs=false\n")
                panel = start()
                try:
                    expect(primary, 1, panel)
                    if primary == "Virtual-1":
                        if ".set_exclusive_zone(60)" not in content():
                            raise AssertionError("rail did not reserve its height")
                        rail, blur = wait_for("rail blur region was not sent",
                                              lambda: (found if all(found := region_bounds(content())) else None),
                                              timeout=6, process=panel)
                        time.sleep(1)
                        rail, blur = region_bounds(content())
                        if any(abs(a - b) > 3 for a, b in zip(rail, blur)):
                            raise AssertionError(f"blur is not aligned with the rail: {rail=} {blur=}")
                        print(f"blur {blur} matches rail {rail}")
                        screens("output.Virtual-1.disable")
                        expect(other, 2, panel)
                        screens("output.Virtual-1.enable", "output.Virtual-1.priority.1")
                        expect(primary, 3, panel)
                finally:
                    terminate(panel)

            # An explicit choice wins over KDE's primary display (Virtual-0 here).
            config.write_text("[panel]\noutput=Virtual-1\n[notch]\nnotchOnAllOutputs=false\n")
            panel = start()
            try:
                expect("Virtual-1", 1, panel)
            finally:
                terminate(panel)
        print("PASS: rail follows the primary display, survives unplugging and honours a chosen display")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        if log.exists():
            lines = [line for line in content().splitlines()
                     if re.search(r"prizma-preview|blur|background_effect|output_order|exclusive_zone|closed|rror", line)]
            print("\n".join(lines[-40:]), file=sys.stderr)
        return 1


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(Path(sys.argv[2]), Path(sys.argv[3]))
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    missing = [name for name in ("kwin_wayland", "dbus-run-session", "kscreen-doctor") if not shutil.which(name)]
    if missing:
        print(f"SKIP: missing {', '.join(missing)}", file=sys.stderr)
        return 2 if os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1" else 0
    binary = Path(sys.argv[1]).resolve(strict=True)
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), str(binary)])


if __name__ == "__main__":
    sys.exit(main())

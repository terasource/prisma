"""Verify the quick-card-to-search keyboard handover in private Wayland.

Usage: python tests/kwin_start_search_smoke.py /path/to/prizma-preview /path/to/session-route-probe
"""
import os
from pathlib import Path
import subprocess
import shutil
import sys
import time

from PySide6.QtCore import QSettings

from kwin_dock_smoke import named, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for
from kwin_panel_output_smoke import region_bounds


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    applications = root / "data/applications"
    applications.mkdir(parents=True)
    # Match an exact name rather than a substring or an arbitrary first app.
    for identifier, name in (("pina", "Pin A"), ("pinb", "Pin B"), ("pinc", "Pin C"),
                             ("q", "Q"), ("qz", "Qz"), ("z", "Z")):
        (applications / f"{identifier}.desktop").write_text(
            f"[Desktop Entry]\nType=Application\nName={name}\nExec=touch {root}/launched-{identifier}\nIcon=kate\n")
    (root / "config/Prizma/Prizma.conf").write_text(
        "[launcher]\npinnedApps=pina.desktop, pinb.desktop, pinc.desktop\n"
        "[notch]\nnotchOnAllOutputs=false\ndockAutoHide=false\ndockStatus=false\ndockSize=100\nsystemWarnings=false\n")
    settings = QSettings(str(root / "config/Prizma/Prizma.conf"), QSettings.IniFormat)
    settings.setValue("notch/custom", '{"pace":25}')
    settings.sync()
    assert settings.status() == QSettings.NoError
    # Only synthetic desktop entries may be launched, even if the query is
    # lost and Return accidentally selects an unfiltered app.
    empty_data = root / "empty-data"
    empty_data.mkdir()
    log = root / "panel.log"
    children = []
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-start-search-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", PRIZMA_KWIN_LAYOUT_SMOKE="private")
            def spawn(command, path, **extra):
                with path.open("wb") as out:
                    child = subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out)
                    children.append(child)
                    return child
            panel = spawn([str(binary), "--live-probe", "--normal-mode"], log, WAYLAND_DEBUG="client", XDG_DATA_DIRS=str(empty_data))
            wait_for("dock missing", lambda: "prizma-bottom-dock" in named(log.read_text(errors="replace")), timeout=10, process=panel)
            spawn([str(probe), "--window", "maximized"], root / "maximized.log")
            wait_for("rail did not retreat", lambda: (box := region_bounds(named(log.read_text(errors="replace")))[0])
                     and box[0] > 300 and box[3] < 40, timeout=10, process=panel)
            time.sleep(1.5)
            def key(code):
                return ("key", str(code), "1", "key", str(code), "0")

            def check(label, letters, expected):
                before = log.read_text(errors="replace").count(".get_popup(")
                steps = ("tap", "369", "708", *letters,
                         "wait", "1200", "0", *key(28), "wait", "600", "0")
                moves = spawn([str(probe), "--pointer", *steps], root / "pointer.log")
                moves.wait(timeout=15)
                def launched():
                    return {path.name.removeprefix("launched-") for path in root.glob("launched-*")}
                try:
                    names = wait_for("marker application did not launch", launched, timeout=4, process=panel)
                except TimeoutError:
                    names = set()
                if log.read_text(errors="replace").count(".get_popup(") <= before:
                    raise AssertionError(f"{label}: the quick card did not open")
                if names != {expected}:
                    raise AssertionError(f"{label}: query should launch {expected}, not {names}")
                (root / f"launched-{expected}").unlink()
                # Let the prior search fade completely before the next click.
                time.sleep(1.5)

            check("single key", key(16), "q")
            check("delayed second key", (*key(16), "wait", "800", "0", *key(44)), "qz")
            check("continuous typing", (*key(16), *key(44)), "qz")
        print("PASS: first and following keys survive start-card handover")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{tail(log)}", file=sys.stderr)
        if log.exists():
            events = [line for line in log.read_text(errors="replace").splitlines() if "wl_keyboard#" in line or "set_keyboard_interactivity" in line]
            print("\n".join(events[-40:]), file=sys.stderr)
        return 1
    finally:
        for child in reversed(children):
            terminate(child)


def main():
    if len(sys.argv) == 5 and sys.argv[1] == "--isolated":
        return isolated_run(*map(Path, sys.argv[2:]))
    if len(sys.argv) != 3:
        return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session") if shutil.which(tool) is None]
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    binaries = [str(Path(path).resolve(strict=True)) for path in sys.argv[1:]]
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), *binaries])


if __name__ == "__main__":
    sys.exit(main())

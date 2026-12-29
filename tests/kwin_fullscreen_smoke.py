"""Leave and re-enter a full-screen game many times and check that the dock follows every time.

Usage: python tests/kwin_fullscreen_smoke.py /path/to/prizma-preview
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import named, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for

WINDOW = """
import sys
from PySide6.QtWidgets import QApplication, QLabel
app = QApplication([])
app.setDesktopFileName(sys.argv[1])
label = QLabel(sys.argv[1])
label.resize(400, 260)
label.showFullScreen() if sys.argv[2] == "full" else label.show()
app.exec()
"""


def isolated_run(root, binary):
    log = root / "panel.log"
    # Exercise fullscreen hide/return, not the independent first-run tour.
    (root / "config/Prizma/Prizma.conf").write_text("[notch]\nnotchOnAllOutputs=false\ntourSeen=true\n")
    children = []
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-full-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software")

            def spawn(command, name, **extra):
                with (root / name).open("wb") as out:
                    children.append(subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out))
                return children[-1]

            def bus(*args):
                return subprocess.run(["busctl", "--user", "call", "org.kde.KWin", *args], check=True, timeout=5,
                                      capture_output=True, text=True).stdout.split()

            def script(text):
                script.count += 1
                path = root / f"step{script.count}.js"
                path.write_text("const find = name => workspace.windowList().find(w => String(w.desktopFileName) === name"
                                " || String(w.resourceClass) === name);\n" + text)
                number = bus("/Scripting", "org.kde.kwin.Scripting", "loadScript", "ss", str(path), f"step{script.count}")[1]
                bus(f"/Scripting/Script{number}", "org.kde.kwin.Script", "run")
            script.count = 0

            def shown():
                """The dock's surface exists: created more often than destroyed."""
                text = named(log.read_text(errors="replace"))
                surfaces = re.findall(r'get_layer_surface\(new id zwlr_layer_surface_v1#(\d+),[^\n]*"prizma-bottom-dock"', text)
                if not surfaces:
                    return False
                start = text.rindex(f"zwlr_layer_surface_v1#{surfaces[-1]},")
                return f"zwlr_layer_surface_v1#{surfaces[-1]}.destroy()" not in text[start:]

            def expect(label, state):
                try:
                    wait_for("", lambda: shown() == state, timeout=2.5, process=panel)
                    time.sleep(0.35)
                except TimeoutError:
                    pass
                if shown() != state:
                    failures.append(f"{label}: the dock should be {'visible' if state else 'hidden'}")

            failures = []
            panel = spawn([str(binary), "--normal-mode"], "panel.log", WAYLAND_DEBUG="client")
            wait_for("the dock did not open", shown, timeout=10, process=panel)
            code = root / "window.py"
            code.write_text(WINDOW)
            spawn([sys.executable, str(code), "work", "plain"], "work.log")
            time.sleep(1.2)
            spawn([sys.executable, str(code), "game", "full"], "game.log")
            time.sleep(1.2)
            script("const g = find('game'), w = find('work'), s = workspace.screens;"
                   "workspace.sendClientToScreen(g, s[0]); workspace.sendClientToScreen(w, s[0]); workspace.activeWindow = g;")
            expect("starting a game", False)
            for turn in range(6):
                script("workspace.activeWindow = find('work');")
                expect(f"leaving the game, turn {turn}", True)
                script("workspace.activeWindow = find('game');")
                expect(f"returning to the game, turn {turn}", False)
            # KWin keeps the desktop up only while the program that asked for it is running.
            holder = spawn([sys.executable, "-c", "from PySide6.QtCore import QCoreApplication; from PySide6.QtDBus import *;"
                            "app = QCoreApplication([]); QDBusInterface('org.kde.KWin', '/KWin', 'org.kde.KWin').call('showDesktop', True);"
                            "app.exec()"], "holder.log")
            expect("showing the desktop", True)
            terminate(holder)
            script("workspace.activeWindow = find('game');")
            expect("coming back from the desktop", False)
            script("const w = find('work'); workspace.sendClientToScreen(w, workspace.screens[1]); workspace.activeWindow = w;")
            expect("working on the other display", True)
            script("workspace.activeWindow = find('game');")
            expect("returning from the other display", False)
            if failures:
                raise AssertionError("; ".join(failures))
        print("PASS: the dock hides for the game and returns every time it is left")
        return 0
    except (AssertionError, OSError, RuntimeError, TimeoutError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{tail(root / 'kwin.log')[-600:]}", file=sys.stderr)
        return 1
    finally:
        for child in reversed(children):
            terminate(child)


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(*map(Path, sys.argv[2:]))
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session", "busctl") if shutil.which(tool) is None]
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    binary = str(Path(sys.argv[1]).resolve(strict=True))
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()), "--isolated", str(root), binary])


if __name__ == "__main__":
    sys.exit(main())

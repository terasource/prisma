"""Drag a real window onto the layout boxes at the top of the screen, in private Wayland.

Usage: python tests/kwin_snap_smoke.py /path/to/prizma-preview /path/to/session-route-probe
"""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import named, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for

WINDOW = """
import sys
from PySide6.QtWidgets import QApplication, QLabel
class Label(QLabel):
    def resizeEvent(self, event):
        print(self.width(), self.height(), flush=True)
app = QApplication([])
app.setDesktopFileName("fixture")
label = Label("fixture")
label.setWindowFlag(__import__("PySide6.QtCore").QtCore.Qt.FramelessWindowHint)
label.resize(400, 260)
label.show()
app.exec()
"""
META, ESC = "125", "1"
# In the pixels of an 1100 x 750 output at the panel's 1.5 scale.
NEAR, THIRD, LEFT, OUTSIDE = ("550", "90"), ("445", "127"), ("217", "127"), ("550", "420")


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    (root / "config/Prizma/Prizma.conf").write_text("[notch]\nnotchOnAllOutputs=false\ntourSeen=true\n[panel]\nlook=2\n")
    children = []
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-snap-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software")

            def spawn(command, name, **extra):
                with (root / name).open("wb") as out:
                    children.append(subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out))
                return children[-1]
            panel = spawn([str(binary), "--normal-mode"], "panel.log", WAYLAND_DEBUG="client")
            wait_for("the dock did not open", lambda: "prizma-bottom-dock" in named((root / "panel.log").read_text(errors="replace")), timeout=10, process=panel)
            (root / "window.py").write_text(WINDOW)
            spawn([sys.executable, str(root / "window.py")], "window.log")
            time.sleep(2)

            def size():
                lines = (root / "window.log").read_text().split("\n")
                found = [line.split() for line in lines if len(line.split()) == 2 and line.replace(" ", "").isdigit()]
                return tuple(map(int, found[-1])) if found else None

            def pointer(*steps):
                subprocess.run([str(probe), "--pointer", *[value for kind, spot in steps for value in (kind, *spot)]], check=True, timeout=30,
                               env=dict(env, PRIZMA_KWIN_LAYOUT_SMOKE="private"), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                time.sleep(0.6)
                return size()

            def drag(start, *way):
                return pointer(("hover", start), ("key", (META, "1")), ("press", ("0", "0")), *way, ("release", ("0", "0")), ("key", (META, "0")))
            if size() != (400, 260):
                raise AssertionError(f"the fixture opened at {size()}")
            middle = ("550", "360")
            if drag(middle, ("glide", OUTSIDE)) != (400, 260):
                raise AssertionError("an ordinary move changed the size")
            if drag(OUTSIDE, ("glide", NEAR), ("glide", THIRD), ("key", (META, "0")), ("key", (ESC, "1")), ("key", (ESC, "0"))) != (400, 260):
                raise AssertionError(f"a cancelled move placed the window: {size()}")
            width, height = drag(OUTSIDE, ("glide", NEAR), ("glide", THIRD))
            if abs(width - 367) > 2 or height < 600:
                raise AssertionError(f"the right third is {width} x {height}")
            # It now stands on the right; from there to the left half.
            width, height = drag(("950", "420"), ("glide", NEAR), ("glide", LEFT))
            if abs(width - 550) > 2 or height < 600:
                raise AssertionError(f"the left half is {width} x {height}")
            width, height = drag(("100", "420"), ("glide", ("500", "430")))
            if abs(width - 550) > 2:
                raise AssertionError(f"moving it away gave {width} x {height}")
        print("PASS: a dragged window takes the chosen part of the screen, and only then")
        return 0
    except (AssertionError, OSError, RuntimeError, TimeoutError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{tail(root / 'kwin.log')[-600:]}", file=sys.stderr)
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
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), *binaries])


if __name__ == "__main__":
    sys.exit(main())

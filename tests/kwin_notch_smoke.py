"""Check that the rail retreats behind windows and returns as a notch, in private Wayland.

Usage: python tests/kwin_notch_smoke.py /path/to/prizma-preview /path/to/session-route-probe
"""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import named, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for
from kwin_panel_output_smoke import region_bounds


TYPIST = """
import sys
from PySide6.QtCore import Qt, QTimer
from PySide6.QtWidgets import QApplication, QWidget
class Window(QWidget):
    def keyPressEvent(self, event):
        print("escape" if event.key() == Qt.Key_Escape else event.text(), flush=True)
app = QApplication([])
window = Window()
window.showMaximized()
QTimer.singleShot(600, lambda: print("ready", flush=True))
app.exec()
"""


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    log = root / "panel.log"
    applications = root / "data/applications"
    applications.mkdir(parents=True)
    for name in "abc":  # A known number of pins fixes where the dock's search button is.
        (applications / f"pin{name}.desktop").write_text(
            f"[Desktop Entry]\nType=Application\nName=Pin {name}\nExec=true\nIcon=kate\n")
    (root / "config/Prizma/Prizma.conf").write_text("[launcher]\npinnedApps=pina.desktop, pinb.desktop, pinc.desktop\n[notch]\nnotchOnAllOutputs=false\ndockStatus=false\ndockSize=100\nsystemWarnings=false\n")
    # The private geometry fixture must not flash unrelated real-machine
    # thermal warnings while measuring the hidden indicator.
    children = []
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-notch-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", PRIZMA_KWIN_LAYOUT_SMOKE="private")

            def spawn(command, path, **extra):
                with path.open("wb") as out:
                    children.append(subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out))
                return children[-1]

            panel = spawn([str(binary), "--live-probe", "--normal-mode"], log, WAYLAND_DEBUG="client")

            def expect(label, condition):
                """The rail accepts the pointer exactly where it is visible."""
                def region():
                    return region_bounds(named(log.read_text(errors="replace")))[0]
                try:
                    wait_for("", lambda: (found := region()) and condition(*found), timeout=7, process=panel)
                    time.sleep(0.4)
                except TimeoutError:
                    raise AssertionError(f"{label}: {region()}") from None
                if not condition(*region()):
                    raise AssertionError(f"{label} did not last: {region()}")

            def pointer(*steps):
                """Move in the background: the seat loses its pointer when the probe exits."""
                return spawn([str(probe), "--pointer", *steps], root / "pointer.log")

            def rail(left, top, right, bottom):
                return left < 40 and right > 1060 and bottom < 90

            def hidden(left, top, right, bottom):
                # The private rail deliberately applies 1.5x scale (see the
                # dock click fixture): 22–26 logical px becomes ~33–38.
                return left > 300 and right < 800 and top <= 0 and 27 <= bottom <= 39

            def page(left, top, right, bottom):
                return left > 150 and right < 950 and top <= 0 and bottom > 300

            expect("the rail shows on the desktop", rail)
            spawn([str(probe), "--window", "floating"], root / "floating.log")
            time.sleep(1.5)
            expect("a window away from the edge leaves the rail alone", rail)
            window = spawn([str(probe), "--window", "maximized"], root / "maximized.log")
            expect("a maximized window hides the rail", hidden)
            away = ("hover", "550", "700")
            moves = pointer("hover", "550", "0", "hover", "550", "0", *away * 3, "hover", "150", "0", "hover", "150", "0")
            expect("resting on the edge opens the island", page)
            expect("leaving folds it away", hidden)
            moves.wait(timeout=15)
            expect("the rest of the edge belongs to the window", hidden)
            moves = pointer("hover", "550", "20", *away * 2)
            expect("the idle clock lip opens the landing page directly", page)
            expect("leaving the lip hides it again", hidden)
            moves.wait(timeout=15)
            # A real user does not wait 900 ms on the lip. Move into the
            # landing while it is still unfolding, then rest on that content.
            for dwell in ("170", "230", "320"):
                moves = pointer("flick", "550", dwell, "wait", "5000", "0", *away * 2)
                expect("fast hover into the unfolding page opens it (dwell " + dwell + " ms)", page)
                time.sleep(3)
                expect("stationary pointer inside the expanded page keeps it open", page)
                expect("leaving the fast-hover page dismisses it", hidden)
                moves.wait(timeout=18)
            # A click on the open hover page changes it into an interactive
            # page. Merely moving the mouse away must not close it then.
            moves = pointer("hover", "550", "20", "glide", "550", "150",
                            "tap", "550", "3", *away * 2, "wait", "4500", "0",
                            "tap", "120", "400", "wait", "1500", "0")
            expect("hover page opens before the click", page)
            time.sleep(4)
            # Keep the same synthetic seat alive until the deliberate outside click.
            expect("clicked hover page is pinned until focus leaves", page)
            expect("external click dismisses the pinned hover page", hidden)
            moves.wait(timeout=18)
            moves = pointer("left", "550", "0", *away * 3)
            expect("a click opens the island", page)
            moves.wait(timeout=15)
            expect("a clicked page stays open", page)
            # Keep the same fake input seat from the header into the other
            # window. Destroying it on the top edge before a new pointer is
            # created can lose the notch's leave transition.
            moves = pointer("tap", "550", "3", "wait", "4000", "0",
                            "tap", "120", "400", "wait", "1800", "0")
            time.sleep(1.2)  # Inspect after the tap, not the already-open state before it.
            expect("clicking blank header padding inside the page keeps it open", page)
            expect("a click in another window closes the page", hidden)
            moves.wait(timeout=15)
            # Whoever types keeps the keyboard when a page unfolds under the pointer, but Escape belongs to the page.
            typed = root / "typed.log"
            typist = spawn([sys.executable, "-c", TYPIST], typed)
            wait_for("the typing window did not come up", lambda: "ready" in typed.read_text(), timeout=8)
            time.sleep(1)
            esc = ("key", "1", "1", "key", "1", "0")
            letter = ("key", "30", "1", "key", "30", "0")
            moves = pointer("hover", "550", "0", "hover", "550", "0", *letter, "hover", "550", "150", *esc, *away, *esc, "wait", "300", "0")
            expect("leaning on the edge opens a page over the typing window", page)
            expect("Escape closes it", hidden)
            moves.wait(timeout=20)
            keys = [line for line in typed.read_text().split() if line != "ready"]
            if keys != ["a", "escape"]:
                raise AssertionError(f"the typing window got {keys}, expected the letter and only the second Escape")
            # Another program takes the focus while the pointer rests on a page: it closes when the pointer goes.
            moves = pointer("left", "550", "0", "hover", "550", "150", "wait", "3500", "0", *away * 3)
            expect("a clicked page is open", page)
            thief = spawn([sys.executable, "-c", TYPIST], root / "thief.log")
            wait_for("the second window did not come up", lambda: "ready" in (root / "thief.log").read_text(), timeout=8)
            expect("a page left without focus does not stay behind", hidden)
            moves.wait(timeout=20)
            terminate(thief)
            terminate(typist)  # Its icon would move the others along the dock.
            time.sleep(1)
            moves = pointer("tap", "401", "708", "glide", "401", "690", *away, "tap", "1050", "600")
            expect("the dock opens the search in the island", lambda left, top, right, bottom: 60 < left < right < 1040 and bottom > 300)
            moves.wait(timeout=15)
            expect("a click elsewhere closes a page opened from the dock", hidden)
            terminate(window)
            expect("the rail returns with the desktop", rail)
        print("PASS: the rail yields to windows and returns as a notch")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{tail(log)[-1500:]}", file=sys.stderr)
        if log.exists():
            events = [line for line in log.read_text(errors="replace").splitlines()
                      if any(mark in line for mark in ("set_keyboard_interactivity", "wl_keyboard@", "wl_keyboard#", "wl_pointer@", "wl_pointer#"))
                      and any(mark in line for mark in (".enter(", ".leave(", ".button(", "set_keyboard_interactivity"))]
            print("\n".join(events[-35:]), file=sys.stderr)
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

"""Use a real pointer on the real dock in private Wayland.

Usage: python tests/kwin_dock_click_smoke.py /path/to/prizma-preview /path/to/session-route-probe
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import named, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for

# Three pins and no windows on the 1100 x 750 output, at the panel's 1.5 scale.
# The clock is off: its width follows the font.
A, B, C = (("525", "708"), ("591", "708"), ("657", "708"))
OTHER = ("550", "400")  # Inside the fixture window.
MENU = ("600", "636")  # The first menu entry above pin A.


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    applications = root / "data/applications"
    applications.mkdir(parents=True)
    for name in "abc":
        (applications / f"pin{name}.desktop").write_text(
            f"[Desktop Entry]\nType=Application\nName=Pin {name}\nExec=touch {root}/launched-{name}\nIcon=kate\n")
    config = root / "config/Prizma/Prizma.conf"
    config.write_text("[launcher]\npinnedApps=pina.desktop, pinb.desktop, pinc.desktop\n[notch]\ndockStatus=false\ndockSize=100\n")
    # KWin can be told to swallow the right click that activates a window. A dock must not depend on that.
    (root / "config/kwinrc").write_text("[MouseBindings]\nCommandWindow3=Activate\n")
    log = root / "panel.log"

    def launched():
        names = {path.name[-1] for path in root.glob("launched-*")}
        for name in names:
            (root / f"launched-{name}").unlink()
        return names

    panel = other = None
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-click-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", WAYLAND_DEBUG="client")
            with log.open("wb") as out:
                panel = subprocess.Popen([str(binary), "--live-probe", "--normal-mode"], env=env, stdout=out, stderr=out)
            wait_for("the dock did not open", lambda: "prizma-bottom-dock" in named(log.read_text(errors="replace")),
                     timeout=10, process=panel)

            def pointer(*steps):
                """Run the steps; return how many popups opened and what was launched."""
                before = log.read_text(errors="replace").count(".get_popup(")
                arguments = [value for kind, spot in steps for value in (kind, *spot)]
                subprocess.run([str(probe), "--pointer", *arguments], check=True, timeout=20,
                               env=dict(env, PRIZMA_KWIN_LAYOUT_SMOKE="private", WAYLAND_DEBUG="0"),
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return log.read_text(errors="replace").count(".get_popup(") - before, launched()

            def expect(label, actual, wanted):
                if actual != wanted:
                    raise AssertionError(f"{label}: launched {actual}, expected {wanted}")

            wait_for("a left click never launched its pin", lambda: pointer(("left", A))[1] == {"a"}, timeout=15)
            # The thin line after the launcher sizes the dock: 21 pixels are 14 units, or 30 percent of its height.
            def dock_size():
                match = re.search(r"^dockSize=(\d+)$", config.read_text(), re.M)
                return int(match[1]) if match else -1
            for label, start, end, wanted in (("down", ("484", "708"), ("484", "729"), 70), ("back up", ("503", "718"), ("503", "697"), 100)):
                pointer(("hover", start), ("drag", end))
                try:
                    wait_for("", lambda: abs(dock_size() - wanted) <= 4, timeout=4, process=panel)
                except TimeoutError:
                    raise AssertionError(f"dragging the line {label} gave {dock_size()} percent, expected about {wanted}") from None
            launched()
            popups, started = pointer(("right", A), ("left", B))
            expect("dismissing a menu", started, set())
            if not popups:
                raise AssertionError("a right click opened no menu")
            expect("the next click", pointer(("left", B))[1], {"b"})
            popups, started = pointer(("shaky", C), ("left", C))
            expect("a drifting right click", started, set())
            if not popups:
                raise AssertionError("a drifting right click opened no menu")
            popups, started = pointer(("hover", A), ("right", A), ("left", MENU))
            expect("the menu after a tooltip", started, set())
            if popups < 2:
                raise AssertionError("no menu opened over a visible tooltip")
            wait_for("the menu entry did not unpin the application",
                     lambda: "pina.desktop" not in config.read_text(), timeout=5, process=panel)

            # With another window focused, the very first right click must leave a usable menu open.
            # It belongs to a project, and focusing the dock can change the active project.
            project = root / "work"
            (project / ".git").mkdir(parents=True)
            with (root / "other.log").open("wb") as out:
                other = subprocess.Popen([str(probe), "--window", "other"], stdout=out, stderr=out, cwd=project,
                                         env=dict(env, PRIZMA_KWIN_LAYOUT_SMOKE="private", WAYLAND_DEBUG="0"))
            time.sleep(4.5)  # The dock notices the window on its next poll and makes room for it.
            for name, spot, entry in (("b", ("517", "708"), ("590", "636")), ("c", ("550", "708"), ("617", "636"))):
                expect("focusing another window", pointer(("left", OTHER), ("right", spot), ("left", entry))[1], set())
                try:
                    wait_for("", lambda: f"pin{name}.desktop" not in config.read_text(), timeout=3, process=panel)
                except TimeoutError:
                    raise AssertionError(f"one right click on {name} left no menu while another window was focused")
        print("PASS: right clicks always open the menu, and closing it never activates another icon")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{config.read_text()}\n{tail(log)}", file=sys.stderr)
        return 1
    finally:
        for process in (panel, other):
            if process:
                terminate(process)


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

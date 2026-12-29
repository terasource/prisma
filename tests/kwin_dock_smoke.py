"""Run a two-output dock smoke in a private, virtual KWin session.

Usage: python tests/kwin_dock_smoke.py /path/to/built/prizma-preview
Set PRIZMA_SMOKE_REQUIRE_DEPS=1 to make missing test tools fail in CI.
"""

from contextlib import contextmanager
import errno
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from isolated_profile import isolated_environment as profile_environment


LAYER = re.compile(r'get_layer_surface\(new id zwlr_layer_surface_v1#(\d+), '
                   r'wl_surface#\d+, (wl_output#\d+), 2, "prizma-bottom-dock"\)')
KEYBOARD_NONE = re.compile(r'zwlr_layer_surface_v1#(\d+)\.set_keyboard_interactivity\(0\)')
ZONE_ZERO = re.compile(r'zwlr_layer_surface_v1#(\d+)\.set_exclusive_zone\(0\)')
DESTROY = re.compile(r'zwlr_layer_surface_v1#(\d+)\.destroy\(\)')
ZONE_POSITIVE = re.compile(r'zwlr_layer_surface_v1#(\d+)\.set_exclusive_zone\([1-9]\d*\)')
OUTPUT_NAME = re.compile(r'(wl_output#\d+)\.name\("(Virtual-\d+)"\)')
SOCKET = "prizma-dock-smoke"

FIXTURE = """
import sys
from PySide6.QtCore import QTimer
from PySide6.QtWidgets import QApplication, QLabel

app = QApplication([])
app.setApplicationName("Prizma isolated fullscreen fixture")
app.setDesktopFileName("prizma-fullscreen-fixture")
screens = app.screens()
assert len(screens) == 2, [screen.name() for screen in screens]
target = next(screen for screen in screens if screen.name() == "Virtual-1")
window = QLabel("Isolated fullscreen Wayland test")
window.setWindowTitle("Prizma dock test fixture")
window.setStyleSheet("background: blue; color: white")
window.createWinId()
window.windowHandle().setScreen(target)
window.setGeometry(target.geometry())
window.showFullScreen()
print("fullscreen target:", target.name(), flush=True)
if len(sys.argv) > 1:
    # The way back from a game: another program comes to the front while the game stays full screen behind it.
    import subprocess
    QTimer.singleShot(4000, lambda: subprocess.Popen([sys.executable, "-c",
        "from PySide6.QtWidgets import QApplication, QLabel; from PySide6.QtCore import QTimer; app = QApplication([]);"
        "label = QLabel('Other'); label.resize(300, 200); label.show(); QTimer.singleShot(14000, app.quit); app.exec()"]))
QTimer.singleShot(13000 if len(sys.argv) > 1 else 8000, app.quit)
sys.exit(app.exec())
"""


def named(log):
    """All panels share KWin's name for them; tell the dock from the rail by the edge it holds on to."""
    edges = {}
    lines = log.splitlines()
    for number, line in enumerate(lines):
        if match := re.search(r'zwlr_layer_surface_v1#(\d+), .*"dock"\)', line):
            edges[match[1]] = number
        elif (match := re.search(r'zwlr_layer_surface_v1#(\d+)\.set_anchor\((\d+)\)', line)) and match[1] in edges:
            place = edges.pop(match[1])
            lines[place] = lines[place].replace('"dock"', '"prizma-bottom-dock"' if match[2] == "2" else '"prizma-preview"')
    return "\n".join(lines)


def events(log):
    return [(i, *match.groups()) for i, line in enumerate(log.splitlines())
            if (match := LAYER.search(line))]


def lifecycle(log, before):
    """Identify the hidden output, and require its sole remap without reserving space."""
    initial = events(before)
    later = events(log)[len(initial):]
    if not later:
        return None
    if len(initial) != 2 or len(later) != 1:
        raise AssertionError(f"expected two initial dock surfaces and one remap, got {initial=} {later=}")
    if initial[0][2] == initial[1][2] or later[0][2] not in {entry[2] for entry in initial}:
        raise AssertionError(f"unexpected output assignment: {initial=} {later=}")
    restored_at, remapped_surface, restored_output = later[0]
    output_names = dict(OUTPUT_NAME.findall(log))
    if output_names.get(restored_output) != "Virtual-1":
        raise AssertionError(f"non-target output remapped: {restored_output=} {output_names=}")
    target = next(entry for entry in initial if entry[2] == restored_output)
    other = next(entry for entry in initial if entry[2] != restored_output)
    lines = log.splitlines()
    during = "\n".join(lines[len(before.splitlines()):restored_at])
    destroyed = DESTROY.findall(during)
    if target[1] not in destroyed:
        raise AssertionError(f"fullscreen dock did not unmap: {target=} {destroyed=}")
    if other[1] in destroyed:
        raise AssertionError(f"other dock changed during fullscreen: {other=} {destroyed=}")
    if remapped_surface not in ZONE_ZERO.findall("\n".join(lines[restored_at:])):
        return None
    if {target[1], other[1], remapped_surface}.intersection(ZONE_POSITIVE.findall(log)):
        raise AssertionError("dock reserved space on a display")
    return restored_output


def wait_for(description, predicate, timeout, process=None):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if process is not None and process.poll() is not None:
            raise RuntimeError(f"{description}: process exited with {process.returncode}")
        value = predicate()
        if value:
            return value
        time.sleep(0.08)
    raise TimeoutError(description)


def terminate(process):
    if process.poll() is not None:
        return
    process.terminate()
    try:
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait(timeout=3)


def tail(path):
    if not path.exists():
        return "(not created)"
    lines = path.read_text(errors="replace").splitlines()
    filtered = [line for line in lines if "prizma-bottom-dock" in line or "exclusive_zone" in line
                or any(text in line.lower() for text in ("error", "failed", "fail:", "warning", "fixture"))]
    return "\n".join((filtered or lines)[-30:])


@contextmanager
def virtual_kwin(root, log, socket=SOCKET):
    """Start the arbitrary two-output compositor on the caller's already private session bus."""
    if Path(os.environ.get("XDG_RUNTIME_DIR", "/")).resolve() != (root / "runtime").resolve():
        raise RuntimeError("virtual_kwin requires the private isolated_environment")
    if any(os.environ.get(key) for key in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET")):
        raise RuntimeError("virtual_kwin will not start with a live display in the environment")
    with log.open("wb") as out:
        child = subprocess.Popen(["kwin_wayland", "--virtual", "--output-count", "2", "--socket", socket,
                                  "--width", "1100", "--height", "750", "--no-lockscreen"],
                                 stdout=out, stderr=out)
    try:
        wait_for("private Wayland socket did not appear",
                 lambda: (root / "runtime" / socket).is_socket(), timeout=12, process=child)
        yield {"WAYLAND_DISPLAY": socket, "QT_QPA_PLATFORM": "wayland", "QT_QPA_PLATFORMTHEME": "generic"}
    finally:
        terminate(child)


def isolated_run(root, binary):
    def read(path):
        return named(path.read_text(errors="replace"))

    def spawn(cmd, log, extra=None):
        with log.open("wb") as out:
            child = subprocess.Popen(cmd, env=dict(os.environ, **(extra or {})), stdout=out, stderr=out)
        processes.append(child)
        return child

    kwin_log, dock_log, fixture_log = (root / name for name in ("kwin.log", "dock.log", "fixture.log"))
    fixture_script = root / "fixture.py"
    fixture_script.write_text(FIXTURE)
    processes = []
    try:
        with virtual_kwin(root, kwin_log) as client:
            dock = spawn([str(binary), "--safe-mode"], dock_log,
                         dict(client, QT_QUICK_BACKEND="software", WAYLAND_DEBUG="client"))
            baseline = wait_for("two dock surfaces did not map",
                                lambda: (log if len(events(log := read(dock_log))) >= 2 else None),
                                timeout=10, process=dock)
            if len(events(baseline)) != 2:
                raise AssertionError(f"expected exactly two dock surfaces: {events(baseline)}")
            configured = wait_for("dock surfaces did not decline keyboard focus",
                                  lambda: (log if set(KEYBOARD_NONE.findall(log := read(dock_log)))
                                           >= {surface for _, surface, _ in events(baseline)} else None),
                                  timeout=5, process=dock)
            baseline = configured
            assert set(ZONE_ZERO.findall(baseline)) >= {surface for _, surface, _ in events(baseline)}

            maximized = spawn([sys.executable, "-c", """
from PySide6.QtCore import Qt, QTimer
from PySide6.QtGui import QGuiApplication, QWindow
app = QGuiApplication([])
window = QWindow()
window.setFlags(Qt.Window | Qt.FramelessWindowHint)
window.showMaximized()
def verify():
    print("maximized", window.height(), "screen", window.screen().size().height(), flush=True)
    app.exit(0 if window.height() == window.screen().size().height() else 1)
QTimer.singleShot(900, verify)
raise SystemExit(app.exec())
"""], fixture_log, client)
            if maximized.wait(timeout=6):
                raise AssertionError("maximized application stopped above the bottom edge")
            fixture = spawn([sys.executable, str(fixture_script), "leave"], fixture_log, client)
            wait_for("fixture did not request fullscreen on Virtual-1",
                     lambda: "fullscreen target: Virtual-1" in read(fixture_log), timeout=4, process=fixture)
            initial = events(baseline)
            ids = {surface for _, surface, _ in initial}
            wait_for("neither dock unmapped during fullscreen",
                     lambda: bool(ids.intersection(DESTROY.findall(read(dock_log)[len(baseline):]))),
                     timeout=7, process=fixture)
            if events(read(dock_log)) != initial:
                raise AssertionError("a dock remapped before the fixture left fullscreen")
            wait_for("the dock did not return while the full-screen window stayed behind another one",
                     lambda: lifecycle(read(dock_log), baseline), timeout=8, process=fixture)
            if fixture.wait(timeout=15):
                raise AssertionError(f"fullscreen fixture failed: {fixture.returncode}")
            restored_output = wait_for("target dock did not remap after leaving fullscreen",
                                       lambda: lifecycle(read(dock_log), baseline), timeout=12, process=dock)
            print(f"PASS: target dock {restored_output} hid and returned; other dock stayed mapped")
            return 0
    except (AssertionError, OSError, TimeoutError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        for log in (kwin_log, dock_log, fixture_log):
            print(f"--- {log.name} ---\n{tail(log)}", file=sys.stderr)
        return 1
    finally:
        for child in reversed(processes):
            terminate(child)


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(Path(sys.argv[2]), Path(sys.argv[3]))
    if len(sys.argv) > 2:
        print(__doc__, file=sys.stderr)
        return 2
    binary = Path(sys.argv[1] if len(sys.argv) == 2 else "./build/prizma-preview").resolve()
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session") if shutil.which(tool) is None]
    if not os.access(binary, os.X_OK):
        missing.append(str(binary))
    if subprocess.run([sys.executable, "-c", "from PySide6.QtWidgets import QApplication"],
                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
        missing.append("PySide6 QtWidgets")
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), str(binary)])


@contextmanager
def isolated_environment():
    """Yield (sandbox_path, env) for use with dbus-run-session; never use a live desktop bus."""
    temporary = tempfile.TemporaryDirectory(prefix="prizma-dock-smoke-")
    root = Path(temporary.name)
    try:
        env = profile_environment(root)
        (root / "config" / "Prizma").mkdir()
        (root / "config" / "Prizma" / "Prizma.conf").write_text("[notch]\ndockOnAllOutputs=true\n")
        env["LIBGL_ALWAYS_SOFTWARE"] = "1"
        yield root, env
    finally:
        # The private Documents portal can briefly leave a disconnected FUSE
        # endpoint at bus shutdown. Retry only that exact fixture path, without
        # unmounting anything or suppressing any persistent/unexpected failure.
        for attempt in range(21):
            try:
                temporary.cleanup()
                break
            except OSError as exc:
                if (exc.errno != errno.ENOTCONN or exc.filename is None
                        or Path(exc.filename) != root / "runtime/doc" or attempt == 20):
                    raise
                if attempt == 0:
                    print("Waiting for the private document portal to finish shutting down", file=sys.stderr)
                time.sleep(0.1)


def run_in_isolated_session(command):
    with isolated_environment() as (root, env):
        return subprocess.run(["dbus-run-session", "--", *command(root)], env=env).returncode


if __name__ == "__main__":
    sys.exit(main())

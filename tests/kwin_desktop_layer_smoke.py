"""Opt-in synthetic native desktop board experiment. Never uses a live KWin instance.

Build target desktop-layer-probe explicitly, then:
  python tests/kwin_desktop_layer_smoke.py build/desktop-layer-probe
"""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import OUTPUT_NAME, run_in_isolated_session, terminate, virtual_kwin, wait_for

LAYER = re.compile(r'get_layer_surface\(new id zwlr_layer_surface_v1#(\d+), wl_surface#(\d+), (wl_output#\d+), (\d+), "prizma-board-layer-fixture"\)')
RECEIVER = """
from PySide6.QtCore import QCoreApplication, QObject, Slot, ClassInfo
from PySide6.QtDBus import QDBusConnection
app=QCoreApplication([])
@ClassInfo(**{'D-Bus Interface':'app.prizma.BoardFixture'})
class Receiver(QObject):
    @Slot(str)
    def report(self,data): print(data, flush=True)
r=Receiver(); bus=QDBusConnection.sessionBus()
assert bus.registerService('app.prizma.BoardFixture')
assert bus.registerObject('/BoardFixture',r,QDBusConnection.ExportAllSlots)
print('ready',flush=True); app.exec()
"""
NORMAL = """
from PySide6.QtWidgets import QApplication,QLabel
app=QApplication([])
app.setDesktopFileName('prizma-board-normal-fixture')
screen=next(s for s in app.screens() if s.name()=='Virtual-1')
window=QLabel('Synthetic ordinary application')
window.setWindowTitle('Prizma board ordinary fixture')
window.createWinId(); window.windowHandle().setScreen(screen)
window.setGeometry(screen.geometry()); window.showMaximized()
print('ready',flush=True); app.exec()
"""


def isolated_run(root, binary):
    children = []
    paths = [root / name for name in ('kwin.log', 'board.log', 'receiver.log', 'normal.log')]
    kwin_log, log, reports, normal_log = paths
    try:
        with virtual_kwin(root, kwin_log, socket="prizma-board-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", QSG_RENDER_LOOP="basic")
            def spawn(command, path, **extra):
                with path.open("wb") as out:
                    child = subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out)
                children.append(child)
                return child
            receiver = spawn([sys.executable, "-c", RECEIVER], reports)
            wait_for("private observation receiver not ready", lambda: "ready" in reports.read_text(), 5, receiver)
            def bus(*args):
                return subprocess.run(["busctl", "--user", "call", "org.kde.KWin", *args],
                                      env=env, check=True, capture_output=True, text=True, timeout=5).stdout.split()
            wait_for("private KWin D-Bus service unavailable",
                     lambda: subprocess.run(["busctl","--user","status","org.kde.KWin"],env=env,
                                            capture_output=True,timeout=3).returncode == 0, 8)
            serial = 0
            def observe(move_fixture=False):
                nonlocal serial
                serial += 1
                code = root / f"observe-{serial}.js"
                placement = """
const windows = workspace.windowList().filter(w => String(w.desktopFileName) === 'prizma-board-normal-fixture')
const target = workspace.screens.find(s => s.name === 'Virtual-1')
if (windows.length === 1 && target && windows[0].output !== target)
    workspace.sendClientToScreen(windows[0], target)
""" if move_fixture else ""
                code.write_text(f"""
{placement}
const rect = r => [r.x,r.y,r.width,r.height]
const screens = {{}}
for (const s of workspace.screens) screens[s.name] = {{geometry:rect(s.geometry),
    workArea:rect(workspace.clientArea(KWin.MaximizeArea,s,workspace.currentDesktop))}}
const row = w => ({{id:String(w.internalId),name:String(w.desktopFileName),caption:String(w.caption),
    resource:String(w.resourceClass),output:w.output?.name,frame:rect(w.frameGeometry),
    desktop:w.desktopWindow,dock:w.dock,active:w.active,minimized:w.minimized,hidden:w.hidden}})
const order = Array.from(workspace.stackingOrder ?? []).map(row)
const result = {{serial:{serial},screens,windows:workspace.windowList().map(row),order,showDesktop:workspace.showingDesktop}}
callDBus('app.prizma.BoardFixture','/BoardFixture','app.prizma.BoardFixture','report',JSON.stringify(result))
""")
                script = bus("/Scripting", "org.kde.kwin.Scripting", "loadScript",
                             "ss", str(code), f"board-observe-{serial}")[1]
                bus(f"/Scripting/Script{script}", "org.kde.kwin.Script", "run")
                def received():
                    for line in reports.read_text().splitlines():
                        if line.startswith("{"):
                            result = json.loads(line)
                            if result["serial"] == serial:
                                return result
                return wait_for("private compositor did not answer", received, 5, receiver)
            before = observe()
            board = spawn([str(binary), "--private-desktop-fixture"], log, WAYLAND_DEBUG="client",
                          PRIZMA_DESKTOP_LAYER_TEST_ROOT=str(root))
            def read():
                return log.read_text(errors="replace")
            wait_for("synthetic board did not render", lambda: "BOARD_READY" in read(), 8, board)
            wire = read()
            made = LAYER.findall(wire)
            assert len(made) == 1, made
            layer_id, surface_id, output_id, protocol_layer = made[0]
            assert dict(OUTPUT_NAME.findall(wire)).get(output_id) == "Virtual-1", made
            assert protocol_layer == "1", made
            wait_for("board did not attach a real Wayland buffer",
                     lambda: re.search(rf"wl_surface#{surface_id}\.attach\(wl_buffer#\d+", read()),5,board)
            wire = read()
            prefix = rf"zwlr_layer_surface_v1#{layer_id}\."
            assert re.search(prefix + r"set_anchor\(9\)", wire), wire
            assert re.search(prefix + r"set_exclusive_zone\(0\)", wire), wire
            assert not re.search(prefix + r"set_exclusive_zone\([1-9]\d*\)", wire), wire
            assert re.search(prefix + r"set_keyboard_interactivity\(0\)", wire), wire
            assert not re.search(prefix + r"set_keyboard_interactivity\([12]\)", wire), wire
            time.sleep(.3)
            actual = observe()
            print("BOARD ONLY", json.dumps(actual), flush=True)
            assert actual["screens"] == before["screens"] and len(actual["windows"])==1, (before, actual)
            def board_row(observation):
                matches = [w for w in observation["windows"] if w["resource"] == "desktop-layer-probe"]
                assert len(matches) == 1, matches
                return matches[0]
            b = board_row(actual)
            assert b["output"] == "Virtual-1" and not b["active"], b
            x,y,w,h = b["frame"]
            sx,sy,sw,sh = actual["screens"]["Virtual-1"]["geometry"]
            assert w > 0 and h > 0 and abs(x-(sx+sw-w-20)) <= 1 and abs(y-(sy+20)) <= 1, b
            ordinary = spawn([sys.executable, "-c", NORMAL], normal_log)
            wait_for("ordinary window did not start", lambda: "ready" in normal_log.read_text(), 5, ordinary)
            def stacked():
                sample = observe(move_fixture=True)
                normal = next((row for row in sample["windows"] if row["name"] == "prizma-board-normal-fixture"), None)
                if normal and normal["active"] and normal["output"]=="Virtual-1":
                    return sample,normal
            stacked_sample,normal = wait_for("ordinary fixture never became active", stacked, 8, ordinary)
            print("WITH NORMAL", json.dumps(stacked_sample), flush=True)
            order = [row["id"] for row in stacked_sample["order"]]
            assert b["id"] in order and normal["id"] in order and order.index(b["id"]) < order.index(normal["id"]), order
            assert stacked_sample["screens"] == before["screens"]
            assert normal["frame"] == before["screens"]["Virtual-1"]["geometry"], normal
            # Observe, do not promise, KWin's Show Desktop policy for an
            # arbitrary bottom-layer surface. Its behavior is a product gate.
            bus("/KWin", "org.kde.KWin", "showDesktop", "b", "true")
            def showing_desktop():
                return subprocess.run(["busctl","--user","get-property","org.kde.KWin","/KWin","org.kde.KWin","showingDesktop"],
                                      env=env,check=True,capture_output=True,text=True,timeout=3).stdout.strip() == "b true"
            try:
                wait_for("show desktop did not activate",showing_desktop,3)
            except TimeoutError:
                # No Plasma shell/desktop window is running in this harness.
                # A rejected private request is a recorded capability limit,
                # not evidence of actual Show Desktop behavior.
                print("UNVERIFIED: Show Desktop request not latched by shell-less virtual KWin", flush=True)
            else:
                desktop = observe()
                desktop["showDesktopDBus"] = True
                print("SHOW DESKTOP", json.dumps(desktop), flush=True)
                assert desktop["screens"] == before["screens"]
            bus("/KWin", "org.kde.KWin", "showDesktop", "b", "false")
            wait_for("show desktop did not deactivate", lambda: not showing_desktop(),5)
            terminate(ordinary)
            subprocess.run(["kscreen-doctor", "output.Virtual-1.disable"], env=env,
                           check=True, capture_output=True, timeout=7)
            assert board.wait(timeout=7) == 0, read()
            assert "BOARD_CLOSED" in read(), read()
            assert len(LAYER.findall(read())) == 1, "unrequested remap after output removal"
            assert not any(row["id"]==b["id"] for row in observe()["windows"]), "native surface not removed"
            print("PASS: synthetic board mapped bottom layer on exact output, no reservation or focus; ordinary application higher; target removal closes without remap")
        return 0
    except (AssertionError, StopIteration, KeyError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print("FAIL:", repr(exc), getattr(exc,"stderr",None), file=sys.stderr)
        for p in paths:
            if p.exists():
                lines=p.read_text(errors="replace").splitlines()
                focused=[line for line in lines if "BOARD_" in line or "prizma-board-layer-fixture" in line or "qml" in line.lower() or "warning" in line.lower()]
                print(f"--- {p.name} ---\n" + "\n".join(focused[-25:] + lines[-30:]), file=sys.stderr)
        return 1
    finally:
        for child in reversed(children):
            terminate(child)


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(Path(sys.argv[2]), Path(sys.argv[3]))
    if len(sys.argv) != 2:
        print(__doc__,file=sys.stderr)
        return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session", "kscreen-doctor", "busctl") if not shutil.which(tool)]
    if missing:
        print("Missing fixture dependencies:", ", ".join(missing),file=sys.stderr)
        return 2
    binary = Path(sys.argv[1]).resolve(strict=True)
    # The executable refuses direct invocations before constructing Qt.
    for args in ([], ["--private-desktop-fixture"]):
        assert subprocess.run([str(binary), *args],capture_output=True,timeout=5).returncode==2
    return run_in_isolated_session(lambda root: [sys.executable,str(Path(__file__).resolve()),
                                                "--isolated",str(root),str(binary)])


if __name__ == "__main__":
    sys.exit(main())

"""Check real per-output dock anchors and geometry in a private virtual KWin.

Usage: python tests/kwin_dock_output_profile_smoke.py /path/to/prizma-preview
"""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import OUTPUT_NAME, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for

EXPECTED = {"Virtual-0": 5, "Virtual-1": 10}  # layer-shell top+left, bottom+right
LAYER = re.compile(r'get_layer_surface\(new id zwlr_layer_surface_v1#(\d+), wl_surface#(\d+), (wl_output#\d+), 2, "dock"\)')
ACTION = re.compile(r"zwlr_layer_surface_v1#(\d+)\.(set_anchor|configure|set_exclusive_zone|set_keyboard_interactivity|destroy)\(([^)]*)\)")
CREATE = re.compile(r"create_region\(new id wl_region#(\d+)\)")
ADD = re.compile(r"wl_region#(\d+)\.add\((-?\d+), (-?\d+), (\d+), (\d+)\)")
MASK = re.compile(r"wl_surface#(\d+)\.set_input_region\(wl_region#(\d+)\)")

SEED = """
import json, sys
from PySide6.QtCore import QSettings
from PySide6.QtGui import QGuiApplication
app = QGuiApplication([])
screens = app.screens()
assert sorted(screen.name() for screen in screens) == ['Virtual-0', 'Virtual-1']
entries = []
for screen in screens:
    name = screen.name()
    entries.append(dict(name=name, manufacturer=screen.manufacturer().strip(),
        model=screen.model().strip(), size=85, gap=3,
        edge='top' if name=='Virtual-0' else 'bottom',
        alignment='left' if name=='Virtual-0' else 'right'))
settings = QSettings(sys.argv[1], QSettings.IniFormat)
settings.setValue('notch/dockOnAllOutputs', True)
settings.setValue('notch/notchOnAllOutputs', False)
settings.setValue('runtime/dockAppearance/profiles', json.dumps(dict(version=1, entries=entries), separators=(',',':')))
settings.sync()
assert settings.status() == QSettings.NoError
"""

RECEIVER = """
from PySide6.QtCore import QCoreApplication, QObject, Slot, ClassInfo
from PySide6.QtDBus import QDBusConnection
app = QCoreApplication([])
@ClassInfo(**{'D-Bus Interface': 'app.prizma.EdgeFixture'})
class Receiver(QObject):
    @Slot(str)
    def report(self, data):
        print(data, flush=True)
receiver = Receiver()
bus = QDBusConnection.sessionBus()
assert bus.registerService('app.prizma.EdgeFixture')
assert bus.registerObject('/EdgeFixture', receiver, QDBusConnection.ExportAllSlots)
print('ready', flush=True)
app.exec()
"""

FULLSCREEN = """
import sys
from PySide6.QtWidgets import QApplication, QLabel
app = QApplication([])
app.setDesktopFileName('prizma-edge-fixture')
target = next(screen for screen in app.screens() if screen.name() == sys.argv[1])
window = QLabel('Private dock-edge test fixture')
window.createWinId()
window.windowHandle().setScreen(target)
window.setGeometry(target.geometry())
window.showFullScreen()
print(target.name(), flush=True)
app.exec()
"""


def surfaces(log):
    """Track actual layer surface generations, bound outputs and input masks."""
    names, active, regions, by_window, result = {}, {}, {}, {}, []
    for line in log.splitlines():
        if match := OUTPUT_NAME.search(line):
            names[match[1]] = match[2]
        elif match := LAYER.search(line):
            record = dict(id=match[1], output=names.get(match[3]), anchor=None,
                          size=None, zone=None, keyboard=None, mask=None, destroyed=False,
                          anchors=set(), unsafe=False)
            active[match[1]] = by_window[match[2]] = record
            result.append(record)
        elif match := ACTION.search(line):
            record = active.get(match[1])
            if record is None:
                continue
            event, args = match[2], match[3]
            if event == "destroy":
                record["destroyed"] = True
                del active[match[1]]
            elif event == "configure":
                record["size"] = tuple(map(int, args.split(", ")[-2:]))
            else:
                field = {"set_anchor": "anchor", "set_exclusive_zone": "zone",
                         "set_keyboard_interactivity": "keyboard"}[event]
                record[field] = int(args)
                if field == "anchor":
                    record["anchors"].add(int(args))
                elif int(args) != 0:
                    record["unsafe"] = True
        elif match := CREATE.search(line):
            regions[match[1]] = []
        elif match := ADD.search(line):
            regions.setdefault(match[1], []).append(tuple(map(int, match.groups()[1:])))
        elif match := MASK.search(line):
            if match[1] in by_window and regions.get(match[2]):
                by_window[match[1]]["mask"] = list(regions[match[2]])
    return result


def configured(record):
    return all(record[key] is not None for key in ("size", "zone", "keyboard", "mask"))


def tracked(log, output):
    return [row for row in surfaces(log) if row["output"] == output and row["anchor"] == EXPECTED[output]]


def assert_surface(record):
    width, height = record["size"]
    assert width > 0 and height > 0, record
    assert record["zone"] == record["keyboard"] == 0 and not record["unsafe"], record
    assert record["anchors"] == {EXPECTED[record["output"]]}, record
    assert record["mask"] and all(x >= 0 and y >= 0 and x+w <= width and y+h <= height
                                  and w > 0 and h > 0 for x,y,w,h in record["mask"]), record


def frame_of(observation, record):
    output = record["output"]
    screen = observation["screens"][output]
    candidates = [row for row in observation["docks"] if row["output"] == output
                  and tuple(row["frame"][2:]) == record["size"]]
    assert len(candidates) == 1, (output, record, observation)
    row = candidates[0]
    x, y, w, h = row["frame"]
    sx, sy, sw, sh = screen
    assert w <= sw and h <= sh, (row, screen)
    anchor = record["anchor"]
    assert abs(x - (sx if anchor & 4 else sx+sw-w)) <= 1, (row, screen)
    assert abs(y - (sy if anchor & 1 else sy+sh-h)) <= 1, (row, screen)
    return row


def isolated_run(root, binary):
    log, results = root/"panel.log", root/"receiver.log"
    children = []
    number = 0
    try:
        with virtual_kwin(root, root/"kwin.log", socket="prizma-edge-smoke") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software")
            subprocess.run([sys.executable, "-c", SEED, str(root/"config/Prizma/Prizma.conf")],
                           env=env, check=True, timeout=8)
            def spawn(command, path, **extra):
                with path.open("wb") as out:
                    child = subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out)
                children.append(child)
                return child
            receiver = spawn([sys.executable, "-c", RECEIVER], results)
            wait_for("private observation receiver not ready", lambda: "ready" in results.read_text(),
                     timeout=5, process=receiver)
            panel = spawn([str(binary), "--live-probe", "--normal-mode"], log, WAYLAND_DEBUG="client")
            def read():
                return log.read_text(errors="replace")
            def bus(*args):
                return subprocess.run(["busctl", "--user", "call", "org.kde.KWin", *args],
                                      env=env, check=True, capture_output=True, text=True, timeout=5).stdout.split()
            def observe():
                nonlocal number
                number += 1
                code = root/f"observe-{number}.js"
                code.write_text(f"""
const rect = r => [r.x,r.y,r.width,r.height];
const screens = {{}};
for (const s of workspace.screens) screens[s.name] = rect(s.geometry);
const docks = workspace.windowList().filter(w => w.dock && String(w.resourceClass)==='prizma-preview')
    .map(w => ({{id:String(w.internalId),output:w.output.name,frame:rect(w.frameGeometry)}}));
callDBus('app.prizma.EdgeFixture','/EdgeFixture','app.prizma.EdgeFixture','report',
    JSON.stringify({{serial:{number},screens,docks}}));
""")
                script = bus("/Scripting", "org.kde.kwin.Scripting", "loadScript",
                             "ss", str(code), f"prizma-edge-observe-{number}")[1]
                bus(f"/Scripting/Script{script}", "org.kde.kwin.Script", "run")
                def received():
                    for line in results.read_text().splitlines():
                        if line.startswith("{"):
                            row = json.loads(line)
                            if row["serial"] == number:
                                return row
                return wait_for("KWin geometry query did not finish", received, timeout=5, process=receiver)
            def initial_ready():
                pairs = {n: tracked(read(), n) for n in EXPECTED}
                if all(len(rows)==1 and configured(rows[0]) for rows in pairs.values()):
                    return {n: rows[0] for n,rows in pairs.items()}
            initial = wait_for("expected different local dock anchors did not configure",
                               initial_ready, timeout=12, process=panel)
            # Let the compositor commit the buffers before reading managed geometry.
            time.sleep(.5)
            before = observe()
            for output,row in initial.items():
                assert_surface(row)
                frame = frame_of(before,row)
                print(f"initial {output}: anchor={row['anchor']} frame={frame['frame']} mask={row['mask']}")
            # Each target fullscreen window must hide only its own dock. The
            # unrelated output must retain the same layer surface and frame.
            for target in EXPECTED:
                other = next(name for name in EXPECTED if name != target)
                baseline = {n: tracked(read(),n) for n in EXPECTED}
                counts = {n: len(rows) for n,rows in baseline.items()}
                snapshot = observe()
                other_frame = frame_of(snapshot,baseline[other][-1])
                fixture = spawn([sys.executable, "-c", FULLSCREEN, target], root/f"{target}.log")
                wait_for("fullscreen fixture not started", lambda: target in (root/f"{target}.log").read_text(),
                         timeout=5, process=fixture)
                wait_for(f"{target} dock did not hide", lambda: tracked(read(),target)[-1]["destroyed"],
                         timeout=9, process=panel)
                for name in EXPECTED:
                    rows = tracked(read(),name)
                    assert len(rows)==counts[name], (name, rows)
                    assert rows[-1]["destroyed"] == (name==target), (name, rows)
                hidden = observe()
                assert frame_of(hidden,baseline[other][-1])==other_frame, (snapshot,hidden)
                assert not any(row["output"]==target and tuple(row["frame"][2:])==baseline[target][-1]["size"]
                               for row in hidden["docks"]), hidden
                terminate(fixture)
                restored = wait_for(f"{target} dock did not remap",
                    lambda: (rows[-1] if len(rows:=tracked(read(),target))==counts[target]+1
                             and configured(rows[-1]) and not rows[-1]["destroyed"] else None),
                    timeout=10, process=panel)
                assert_surface(restored)
                time.sleep(.4)
                after = observe()
                restored_frame = frame_of(after,restored)
                assert restored_frame["frame"] == frame_of(snapshot,baseline[target][-1])["frame"], (snapshot,after)
                assert frame_of(after,baseline[other][-1])==other_frame, (snapshot,after)
                assert len(tracked(read(),other))==counts[other] and not tracked(read(),other)[-1]["destroyed"]
                print(f"{target}: fullscreen hid and remapped only this dock, restored {restored_frame['frame']}")
            # The primary/mirrored rail uses anchor 1. Every other layer dock
            # generation must have retained the expected local edge/alignment.
            docks = [row for row in surfaces(read()) if row["anchor"] != 1]
            assert len(docks) == 4, docks
            for row in docks:
                assert_surface(row)
            print("PASS: real KWin local anchors, frame bounds, input masks, zero reserve and isolated fullscreen lifecycle")
            return 0
    except (AssertionError, OSError, RuntimeError, TimeoutError, ValueError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        for path in (root/"kwin.log",log,results):
            print(f"--- {path.name} ---\n{tail(path)[-4000:]}", file=sys.stderr)
        return 1
    finally:
        for child in reversed(children):
            terminate(child)


def main():
    if len(sys.argv)==4 and sys.argv[1]=="--isolated":
        return isolated_run(Path(sys.argv[2]),Path(sys.argv[3]))
    if len(sys.argv)!=2:
        print(__doc__,file=sys.stderr)
        return 2
    missing=[tool for tool in ("kwin_wayland","dbus-run-session","busctl") if not shutil.which(tool)]
    if subprocess.run([sys.executable,"-c","from PySide6.QtWidgets import QApplication; from PySide6.QtDBus import QDBusConnection"],
                      stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode:
        missing.append("PySide6 QtWidgets/QtDBus")
    if missing:
        print("SKIP: missing "+", ".join(missing),file=sys.stderr)
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS")=="1")
    binary=Path(sys.argv[1]).resolve(strict=True)
    return run_in_isolated_session(lambda root:[sys.executable,str(Path(__file__).resolve()),
                                                "--isolated",str(root),str(binary)])


if __name__=="__main__":
    sys.exit(main())

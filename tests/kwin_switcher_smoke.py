"""Hold Alt+Tab in private Wayland and see Prizma's window switcher choose a window.

Usage: python tests/kwin_switcher_smoke.py /path/to/session-route-probe
Set PRIZMA_SWITCHER_CAROUSEL_CHECK=1 to test the centered carousel geometry too.
"""
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import run_in_isolated_session, terminate, virtual_kwin, wait_for

SKIN = Path(__file__).resolve().parents[1] / "integration/switcher"
FIXTURE = """
import sys
from PySide6.QtCore import QEvent
from PySide6.QtWidgets import QApplication, QLabel
name, colour = sys.argv[1:]
class Window(QLabel):
    def changeEvent(self, event):
        if event.type() == QEvent.ActivationChange and self.isActiveWindow():
            print("active", name, flush=True)
app = QApplication([])
window = Window(name)
window.setWindowTitle("Pencere " + name + " - Deneme")
window.setStyleSheet(f"background: {colour}; color: white; font-size: 60px")
window.resize(700, 420)
window.show()
app.exec()
"""
CAPTURE = """
import os, sys, threading
import dbus
from PySide6.QtGui import QImage
reader, writer = os.pipe()
data = []
def drain():
    while part := os.read(reader, 1 << 20): data.append(part)
thread = threading.Thread(target=drain)
thread.start()
call = dbus.Interface(dbus.SessionBus().get_object("org.kde.KWin", "/org/kde/KWin/ScreenShot2"), "org.kde.KWin.ScreenShot2")
found = call.CaptureScreen("Virtual-0", dbus.Dictionary(signature="sv"), dbus.types.UnixFd(writer))
os.close(writer)
thread.join(5)
QImage(b"".join(data), int(found["width"]), int(found["height"]), int(found["stride"]), QImage.Format(int(found["format"]))).save(sys.argv[1])
"""
ALT, TAB, RIGHT = "56", "15", "106"


def assert_carousel(picture, last=False):
    # The private fixture draws three distinct solid colors. At the output's
    # vertical midpoint the selected blue thumbnail must be centered, with
    # shorter green/magenta runs on either side. The default top grid cannot
    # satisfy this check, and the exposed blue window behind it cannot fake
    # all three neighboring thumbnails.
    from PySide6.QtGui import QImage
    frame = QImage(str(picture))
    if frame.isNull():
        raise AssertionError("carousel screenshot is unavailable")
    y = frame.height() // 2
    colors = {"green": (32, 128, 80), "blue": (32, 96, 176), "magenta": (176, 48, 96)}

    def longest(target):
        runs = []
        start = None
        for x in range(frame.width() + 1):
            if x < frame.width():
                color = frame.pixelColor(x, y)
                sample = (color.red(), color.green(), color.blue())
                matched = all(abs(a - b) <= 18 for a, b in zip(sample, target))
            else:
                matched = False
            if matched and start is None:
                start = x
            elif not matched and start is not None:
                runs.append((start, x))
                start = None
        return max(runs, key=lambda run: run[1] - run[0], default=(0, 0))

    runs = {key: longest(target) for key, target in colors.items()}
    width = lambda run: run[1] - run[0]
    selected = runs["magenta" if last else "blue"]
    center = (selected[0] + selected[1]) / 2
    if last:
        left = runs["green"]
        ok = (width(left) >= 100 and width(selected) > 1.1 * width(left)
              and left[1] < selected[0])
    else:
        left, right = runs["green"], runs["magenta"]
        ok = (width(left) >= 100 and width(right) >= 100
              and width(selected) > 1.1 * max(width(left), width(right))
              and left[1] < selected[0] < selected[1] < right[0])
    # PixelPerch's selected card spans about 42% of the screen.
    # The screenshot measures the inner thumbnail, excluding its frame.
    share = width(selected) / frame.width()
    if not ok or abs(center - frame.width() / 2) > 15 or not 0.38 <= share <= 0.46:
        raise AssertionError(f"expected centered larger thumbnail and visible neighbors: {last=} {share=} {runs=}")
    if not last:
        # The underlying blue window is visible but dimmed between the
        # shorter adjacent card and the selected card's edge. It cannot
        # masquerade as the live thumbnail.
        sample = frame.pixelColor(int(frame.width() * 0.25), int(frame.height() * 0.28))
        rgb = (sample.red(), sample.green(), sample.blue())
        if not all(abs(a - b) <= 18 for a, b in zip(rgb, (15, 45, 82))):
            raise AssertionError(f"expected dimmed desktop outside the card: {rgb=}")


def isolated_run(root, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    os.environ["KWIN_SCREENSHOT_NO_PERMISSION_CHECKS"] = "1"
    # This fixture needs no desktop portal. Avoid an orphan document FUSE
    # mount racing deletion of the isolated runtime directory at bus shutdown.
    os.environ["QT_NO_XDG_DESKTOP_PORTAL"] = "1"
    shutil.copytree(SKIN, root / "data/kwin/tabbox/prizma")
    drawing = root / "data/kwin/tabbox/prizma/contents/ui/main.qml"
    look = os.environ.get("PRIZMA_SWITCHER_LOOK")
    carousel = os.environ.get("PRIZMA_SWITCHER_CAROUSEL_CHECK") == "1"
    if carousel:
        default = re.search(r"(?m)^    readonly property var look: \((.+)\)$", drawing.read_text())
        parsed = json.loads(look or default.group(1))
        parsed["carousel"] = True
        look = json.dumps(parsed)
    if look:  # A theme, as Look.switcher writes it.
        # Same explicit boolean dispatch as WindowSwitcher::drawing; the
        # production default main.qml is not changed by the alternate.
        if json.loads(look).get("carousel") is True:
            shutil.copyfile(SKIN / "contents/ui/carousel.qml", drawing)
        drawing.write_text(re.sub(r"(?m)^    readonly property var look: .*$", lambda _: f"    readonly property var look: ({look})", drawing.read_text()))
    (root / "config/kwinrc").write_text("[TabBox]\nLayoutName=prizma\n")
    log = root / "kwin.log"
    processes, logs = [], {}

    def active():
        latest = [(path.stat().st_mtime_ns, name) for name, path in logs.items() if "active" in path.read_text()]
        return max(latest)[1] if latest else ""

    try:
        with virtual_kwin(root, log, socket="prizma-switcher-smoke") as client:
            env = dict(os.environ, **client)
            for name, colour in (("bir", "#b03060"), ("iki", "#2060b0"), ("uc", "#208050")):
                logs[name] = root / f"{name}.log"
                with logs[name].open("wb") as out:
                    processes.append(subprocess.Popen([sys.executable, "-c", FIXTURE, name, colour], env=env, stdout=out, stderr=out))
                wait_for(f"{name} did not come to the front", lambda: active() == name, timeout=8, process=processes[-1])

            def keys(*steps):
                return subprocess.Popen([str(probe), "--pointer", *steps], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                        env=dict(env, PRIZMA_KWIN_LAYOUT_SMOKE="private"))

            holding = keys("key", ALT, "1", "key", TAB, "1", "key", TAB, "0", "wait", "3500", "0", "key", ALT, "0")
            processes.append(holding)
            picture = os.environ.get("PRIZMA_SWITCHER_CAPTURE") or (root / "carousel.png" if carousel else None)
            if picture:
                time.sleep(2.6)
                subprocess.run([sys.executable, "-c", CAPTURE, str(picture)], env=env, timeout=10, check=True)
                if carousel:
                    assert_carousel(picture)
            holding.wait(timeout=20)
            wait_for("Alt+Tab did not go to the previous window", lambda: active() == "iki", timeout=4)
            # The list is now: iki, uc, bir. Tab stands on uc; the arrow moves on to bir.
            final = keys("key", ALT, "1", "key", TAB, "1", "key", TAB, "0", "wait", "900", "0", "key", RIGHT, "1", "key", RIGHT, "0",
                         "wait", "3500" if carousel else "300", "0", "key", ALT, "0")
            processes.append(final)
            if carousel:
                endpoint = root / "carousel-last.png"
                time.sleep(2.6)
                subprocess.run([sys.executable, "-c", CAPTURE, str(endpoint)], env=env, timeout=10, check=True)
                assert_carousel(endpoint, last=True)
                if os.environ.get("PRIZMA_SWITCHER_CAPTURE"):
                    target = Path(os.environ["PRIZMA_SWITCHER_CAPTURE"])
                    shutil.copyfile(endpoint, target.with_name(target.stem + "-last.png"))
            final.wait(timeout=20)
            wait_for("the arrow did not move the choice", lambda: active() == "bir", timeout=4)
        problems = [line for line in log.read_text(errors="replace").splitlines()
                    if "tabbox" in line.lower() or "prizma/contents" in line or "switcher" in line.lower()]
        if problems:
            raise AssertionError("KWin complains about the switcher:\n" + "\n".join(problems[:8]))
        print("PASS: Alt+Tab shows Prizma's switcher; the order, Alt's release and the arrows work")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n" + "\n".join(log.read_text(errors="replace").splitlines()[-25:]), file=sys.stderr)
        return 1
    finally:
        for process in processes:
            terminate(process)


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(*map(Path, sys.argv[2:]))
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session") if shutil.which(tool) is None]
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    probe = str(Path(sys.argv[1]).resolve(strict=True))
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()), "--isolated", str(root), probe])


if __name__ == "__main__":
    sys.exit(main())

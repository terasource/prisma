"""Real KWin media hover regression, entirely private compositor and MPRIS fixture.

Usage: python tests/kwin_media_hover_smoke.py /path/to/prizma-preview /path/to/session-route-probe
"""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import named, run_in_isolated_session, tail, terminate, virtual_kwin, wait_for
from kwin_notch_smoke import TYPIST
from kwin_panel_output_smoke import region_bounds


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    log = root / "panel.log"
    (root / "config/Prizma/Prizma.conf").write_text(
        "[notch]\nnotchOnAllOutputs=false\ndockStatus=false\nsystemWarnings=false\nopenMusic=false\nrememberTab=false\n")
    children = []
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-media-hover") as client:
            env = dict(os.environ, **client, QT_QUICK_BACKEND="software", PRIZMA_KWIN_LAYOUT_SMOKE="private")
            def spawn(command, path, **extra):
                with path.open("wb") as out:
                    children.append(subprocess.Popen(command, env=dict(env, **extra), stdout=out, stderr=out))
                return children[-1]
            def region():
                return region_bounds(named(log.read_text(errors="replace")))[0]
            def expect(label, predicate, timeout=7):
                try:
                    wait_for(label, lambda: (bounds := region()) and predicate(*bounds), timeout=timeout, process=panel)
                except TimeoutError:
                    raise AssertionError(f"{label}: {region()}") from None
                print(f"{label}: {region()}", flush=True)
            marker = root / "next-track"
            player = spawn([str(probe), "--media-fixture", str(marker)], root / "player.log")
            wait_for("fake player ready", lambda: "ready" in (root / "player.log").read_text(), timeout=6, process=player)
            panel = spawn([str(binary), "--live-probe", "--normal-mode"], log, WAYLAND_DEBUG="client")
            expect("rail visible", lambda l,t,r,b: l < 40 and r > 1060 and b < 90)
            typist_log = root / "typed.log"
            typist = spawn([sys.executable, "-c", TYPIST], typist_log)
            wait_for("typist ready", lambda: "ready" in typist_log.read_text(), timeout=8, process=typist)
            time.sleep(2)
            hidden = lambda l,t,r,b: l > 300 and r < 800 and 27 <= b <= 39
            compact = lambda l,t,r,b: l > 200 and r < 900 and 45 <= b < 200
            page = lambda l,t,r,b: l > 60 and r < 1040 and b > 300
            expect("maximized hides rail", hidden)
            away = ("hover", "550", "700")
            # The real seat rests at y=14, not the topmost two pixels.
            moves = spawn([str(probe), "--pointer", "hover", "550", "14", "wait", "3600", "0",
                "key", "30", "1", "key", "30", "0", "glide", "550", "150", "wait", "1800", "0", *away * 2], root / "pointer.log")
            expect("brief hover shows music", compact)
            expect("sustained media hover opens full landing", page, timeout=4)
            time.sleep(2)
            expect("dwell and movement retain page", page, timeout=2)
            expect("leaving dismisses", hidden)
            moves.wait(timeout=15)
            if [line for line in typist_log.read_text().splitlines() if line != "ready"] != ["a"]:
                raise AssertionError("media hover stole the focused app's typing")
            # Update only synthetic metadata. A track-card flashed without peeking
            # must also expand when hovered and not execute any transport action.
            marker.touch()
            expect("new-song card is visible", compact)
            moves = spawn([str(probe), "--pointer", "hover", "550", "14", "wait", "3100", "0", *away * 2], root / "pointer.log")
            expect("new-song card sustained hover opens landing", page, timeout=4)
            expect("new-song page leaves cleanly", hidden)
            moves.wait(timeout=12)
            if "UNEXPECTED COMMAND" in (root / "player.log").read_text():
                raise AssertionError("hover sent a media command")
        print("PASS: media hover expands after a deliberate dwell, retains focus, and dismisses")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}\n{tail(log)[-1500:]}", file=sys.stderr)
        return 1
    finally:
        for child in reversed(children): terminate(child)


def main():
    if len(sys.argv) == 5 and sys.argv[1] == "--isolated":
        return isolated_run(*map(Path, sys.argv[2:]))
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr); return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session") if shutil.which(tool) is None]
    if missing:
        print("SKIP: missing " + ", ".join(missing)); return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    binaries = [str(Path(path).resolve(strict=True)) for path in sys.argv[1:]]
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()), "--isolated", str(root), *binaries])

if __name__ == "__main__":
    sys.exit(main())

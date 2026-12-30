"""Real KWin microphone hover regression with synthetic audio only.

Usage: python tests/kwin_activity_hover_smoke.py /path/to/prizma-preview /path/to/session-route-probe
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


FAKE_PACTL = r"""#!/usr/bin/env python3
import json, os, sys, time
args = sys.argv[1:]
with open(os.environ["PRISMA_FIXTURE_AUDIO_LOG"], "a") as log:
    if args == ["-f", "json", "list"]:
        log.write("READ_LIST\n")
    elif args == ["-f", "json", "info"]:
        log.write("READ_INFO\n")
    elif args == ["subscribe"]:
        log.write("SUBSCRIBE\n")
    else:
        log.write("UNEXPECTED " + repr(args) + "\n")
        sys.exit(2)
if args == ["subscribe"]:
    time.sleep(3600)
elif args == ["-f", "json", "list"]:
    print(json.dumps({"sources":[{"index":1,"name":"fixture_mic","description":"Synthetic mic","mute":False}],
        "sinks":[], "source_outputs":[{"index":9+i,"source":1,"mute":False,"corked":False,
        "properties":{"application.name":name,
                      "application.process.binary":name.lower(),
                      "application.process.id":"0","media.name":"Synthetic"}}
        for i, name in enumerate(os.environ.get("PRISMA_FIXTURE_MIC_APP", "OBS").split(","))], "sink_inputs":[]}))
else:
    print(json.dumps({"default_source_name":"fixture_mic","default_sink_name":""}))
"""


def isolated_run(root, binary, probe):
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"
    log = root / "panel.log"
    audio = root / "audio.log"
    app = os.environ.get("PRISMA_FIXTURE_MIC_APP", "OBS")
    fake_bin = root / "fixture-bin"
    fake_bin.mkdir()
    for name, contents in (("pactl", FAKE_PACTL), ("pw-dump", "#!/bin/sh\nprintf '[]\\n'\n")):
        command = fake_bin / name
        command.write_text(contents)
        command.chmod(0o700)
    (root / "config/Prizma/Prizma.conf").write_text(
        "[notch]\nnotchOnAllOutputs=false\ndockStatus=false\nsystemWarnings=false\nopenMusic=false\nrememberTab=false\ntourSeen=true\n")
    children = []
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-activity-hover") as client:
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
            panel = spawn([str(binary), "--live-probe", "--normal-mode"], log,
                WAYLAND_DEBUG="client", PATH=str(fake_bin)+os.pathsep+env["PATH"], PRISMA_FIXTURE_AUDIO_LOG=str(audio))
            wait_for("synthetic mic queried", lambda: audio.exists() and "READ_LIST" in audio.read_text()
                and "READ_INFO" in audio.read_text(), timeout=10, process=panel)
            rail = lambda l,t,r,b: l < 40 and r > 1060 and b < 90
            hidden = lambda l,t,r,b: l > 300 and r < 800 and 27 <= b <= 39
            compact = lambda l,t,r,b: l > 200 and r < 900 and 40 <= b < 200
            page = lambda l,t,r,b: b > 300
            away = ("hover", "550", "700")
            for covered in (False, True):
                name = "covered" if covered else "normal"
                fixture = TYPIST if covered else TYPIST.replace("window.showMaximized()", "window.resize(420, 260)\nwindow.show()")
                typed = root / f"{name}-typed.log"
                typist = spawn([sys.executable, "-c", fixture], typed)
                wait_for("typist ready", lambda: "ready" in typed.read_text(), timeout=8, process=typist)
                expect(f"{name} rail state", hidden if covered else rail)
                started = time.monotonic()
                moves = spawn([str(probe), "--pointer", "hover", "550", "14", "wait", "3600", "0",
                    "key", "30", "1", "key", "30", "0", "glide", "550", "150",
                    "wait", "1800", "0", *away * 2], root / f"{name}-pointer.log")
                if covered:
                    expect(f"brief {app} hover shows compact mic", compact, timeout=1)
                else:
                    time.sleep(.12)
                    expect(f"brief {app} hover stays compact on rail", rail, timeout=.4)
                expect(f"{name} sustained {app} hover opens landing", page, timeout=1)
                elapsed = time.monotonic() - started
                print(f"{name} {app} landing after {elapsed:.3f}s", flush=True)
                assert elapsed < 1.2, f"{name} real hover took {elapsed:.3f}s"
                time.sleep(2)
                expect(f"{name} page remains open", page, timeout=2)
                expect(f"{name} leaving dismisses", hidden if covered else rail)
                if moves.wait(timeout=15) != 0:
                    raise AssertionError("pointer fixture failed")
                if [line for line in typed.read_text().splitlines() if line != "ready"] != ["a"]:
                    raise AssertionError(f"{name} microphone hover stole typing")
                terminate(typist)
            if "UNEXPECTED" in audio.read_text():
                raise AssertionError(f"hover issued audio commands: {audio.read_text()}")
        print(f"PASS: synthetic {app} microphone expands on both rails, retains focus and never sends audio commands")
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

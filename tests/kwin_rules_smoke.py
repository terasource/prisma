"""Verify monitor suggestions through real output changes in private Wayland."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

from kwin_dock_smoke import named, run_in_isolated_session, terminate, virtual_kwin, wait_for


def isolated_run(root, binary):
    config = root / "config" / "Prizma"
    (config / "Prizma.conf").write_text(
        "[notch]\ndockOnAllOutputs=true\nsuggestOnSecondMonitor=true\n"
        "monitorSuggestionProfile=prizma-test-fixture\nadaptOnDisconnect=false\n"
    )
    profile_dir = config / "Prizma"
    profile_dir.mkdir()
    (profile_dir / "window-profiles.json").write_text(json.dumps({
        "version": 1,
        "profiles": [{"id": "prizma-test-fixture", "name": "Monitor fixture", "windows": []}],
    }))
    log = root / "rules.log"

    try:
        with virtual_kwin(root, root / "kwin.log") as client:
            env = dict(os.environ, **client, QT_FORCE_STDERR_LOGGING="1",
                       QT_LOGGING_RULES="*.info=true", QT_QUICK_BACKEND="software", WAYLAND_DEBUG="client")
            with log.open("wb") as stream:
                panel = subprocess.Popen([str(binary), "--live-probe"], env=env, stdout=stream, stderr=stream)
            try:
                def content():
                    return named(log.read_text(errors="replace"))

                def output(command):
                    subprocess.run(["kscreen-doctor", f"output.Virtual-1.{command}"], env=env,
                                   check=True, capture_output=True, timeout=7)

                # Wait for QML to load, the initial two-output state to settle,
                # and the instance to claim its private bus name.
                wait_for("Prizma did not claim its private instance name", lambda:
                         "app.prizma.DesktopInstance" in subprocess.run(
                             ["busctl", "--user", "list", "--no-pager"], env=env,
                             capture_output=True, text=True, timeout=3).stdout, timeout=7, process=panel)
                wait_for("Prizma did not map both dock layers", lambda:
                         content().count('prizma-bottom-dock') >= 2, timeout=7, process=panel)
                output("disable")
                wait_for("Qt did not observe the disabled output", lambda:
                         'Prizma live probe output removed: Virtual-1' in content(), timeout=7, process=panel)
                if "suggestion active: true" in content():
                    raise AssertionError("output removal should not suggest a profile")
                # Match the real use case: let the layout reach a stable
                # one-screen state before bringing the second output back.
                time.sleep(0.8)
                output("enable")
                wait_for("Qt did not observe the returning output", lambda:
                         'Prizma live probe output added: Virtual-1' in content(), timeout=7, process=panel)
                wait_for("Prizma did not show the explicit profile suggestion", lambda:
                         "suggestion active: true" in content(), timeout=7, process=panel)
                output("disable")
                wait_for("Prizma did not clear the suggestion with one screen", lambda:
                         "suggestion active: false" in content(), timeout=7, process=panel)
            finally:
                terminate(panel)
        print("PASS: live Prizma suggested the configured profile on virtual Wayland reconnect, then cleared it")
        return 0
    except (AssertionError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        for path in (log, root / "kwin.log"):
            if path.exists():
                lines = named(path.read_text(errors="replace")).splitlines()
                relevant = [line for line in lines if "Prizma live probe" in line or "wl_output" in line]
                print("\n".join((relevant or lines)[-35:]), file=sys.stderr)
        return 1


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(Path(sys.argv[2]), Path(sys.argv[3]))
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} /path/to/prizma-preview", file=sys.stderr)
        return 2
    required = ("kwin_wayland", "dbus-run-session", "kscreen-doctor", "busctl")
    missing = [name for name in required if not shutil.which(name)]
    if missing:
        print(f"Missing monitor rule test tools: {', '.join(missing)}", file=sys.stderr)
        return 2 if os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1" else 0
    binary = Path(sys.argv[1]).resolve(strict=True)
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), str(binary)])


if __name__ == "__main__":
    sys.exit(main())

"""Verify startup recovery in a private virtual display; never quit live Prizma."""

import configparser
import os
from pathlib import Path
import shutil
import subprocess
import sys

from kwin_dock_smoke import run_in_isolated_session, tail, terminate, virtual_kwin, wait_for


def isolated_run(root, binary):
    config = root / "config" / "Prizma" / "Prizma.conf"
    logs = [root / f"{name}.log" for name in ("kwin", "interrupted", "recovery", "retry")]
    children = []

    def marker():
        settings = configparser.ConfigParser()
        settings.read(config)
        return settings.getboolean("runtime", "startupInProgress", fallback=False)

    def spawn(log, flags, client):
        with log.open("wb") as sink:
            process = subprocess.Popen([str(binary), *flags], stdout=sink, stderr=sink,
                                       env=dict(os.environ, **client, QT_QUICK_BACKEND="software"))
        children.append(process)
        return process

    try:
        with virtual_kwin(root, logs[0]) as client:
            interrupted = spawn(logs[1], [], client)
            wait_for("normal startup did not mark recovery state", marker, timeout=6, process=interrupted)
            interrupted.kill()
            interrupted.wait(timeout=3)
            assert marker(), "an interrupted startup must keep the marker"

            recovering = spawn(logs[2], [], client)
            wait_for("automatic safe mode did not start",
                     lambda: "using safe mode" in logs[2].read_text(errors="replace"), timeout=8, process=recovering)
            assert marker(), "safe mode must preserve the normal retry marker"
            terminate(recovering)

            retry = spawn(logs[3], ["--normal-mode"], client)
            wait_for("healthy normal retry did not clear marker", lambda: not marker(),
                     timeout=24, process=retry)
            assert "using safe mode" not in logs[3].read_text(errors="replace")
        print("PASS: interrupted startup entered safe mode; healthy normal retry cleared it")
        return 0
    except (AssertionError, OSError, ValueError, TimeoutError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        for log in logs:
            print(f"--- {log.name} ---\n{tail(log)}", file=sys.stderr)
        return 1
    finally:
        for child in reversed(children):
            terminate(child)


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(Path(sys.argv[2]), Path(sys.argv[3]))
    if len(sys.argv) != 2:
        print("Usage: python tests/kwin_recovery_smoke.py /path/to/prizma-preview", file=sys.stderr)
        return 2
    binary = Path(sys.argv[1]).resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        print(f"FAIL: not an executable: {binary}", file=sys.stderr)
        return 1
    if any(shutil.which(tool) is None for tool in ("dbus-run-session", "kwin_wayland")):
        print("SKIP: private KWin tools unavailable")
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), str(binary)])


if __name__ == "__main__":
    sys.exit(main())

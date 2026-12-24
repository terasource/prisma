"""Smoke native layout operations using a private two-output virtual KWin.

Usage: python tests/kwin_layout_smoke.py /path/to/kwin-layout-probe
Set PRIZMA_SMOKE_REQUIRE_DEPS=1 to fail when native test tools are missing.
"""

import os
from pathlib import Path
import shutil
import subprocess
import sys

from kwin_dock_smoke import run_in_isolated_session, tail, virtual_kwin


def isolated_run(root, binary):
    kwin_log = root / "kwin-layout.log"
    probe_log = root / "layout-probe.log"
    try:
        with virtual_kwin(root, kwin_log, socket="prizma-layout-smoke") as client:
            with probe_log.open("wb") as out:
                env = dict(os.environ, **client, PRIZMA_KWIN_LAYOUT_SMOKE="private")
                result = subprocess.run([str(binary)], env=env, stdout=out, stderr=out, timeout=145)
            if result.returncode:
                raise RuntimeError(f"native layout probe exited {result.returncode}")
        output = probe_log.read_text(errors="replace").strip()
        if ("PASS: native fixture moved between outputs" not in output
                or "PASS: private virtual output disabled" not in output
                or "PASS: native scale change invalidated the portable preview" not in output
                or "PASS: native profile history applies the selected revision" not in output):
            raise RuntimeError("probe exited successfully without completing the native assertions")
        print(output)
        return 0
    except (OSError, TimeoutError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        for log in (kwin_log, probe_log):
            print(f"--- {log.name} ---\n{tail(log)}", file=sys.stderr)
        return 1


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(Path(sys.argv[2]), Path(sys.argv[3]))
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    binary = Path(sys.argv[1]).resolve()
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session", "kscreen-doctor") if shutil.which(tool) is None]
    if not os.access(binary, os.X_OK):
        missing.append(str(binary))
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), str(binary)])


if __name__ == "__main__":
    sys.exit(main())

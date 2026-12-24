"""Open a fake T3 Code session behind another window in private Wayland.

Usage: python tests/kwin_session_route_smoke.py /path/to/session-route-probe
"""
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys

from kwin_dock_smoke import run_in_isolated_session, tail, terminate, virtual_kwin

SESSION = "11111111-2222-4333-8444-555555555555"


def prepare(root):
    home = root / "home"
    project = home / ".claude/projects/-work"
    project.mkdir(parents=True)
    (project / f"{SESSION}.jsonl").write_text('{"type":"user","entrypoint":"t3-code"}\n')
    userdata = home / ".t3/userdata"
    userdata.mkdir(parents=True)
    (userdata / "environment-id").write_text("env-1")
    store = sqlite3.connect(userdata / "statev2.sqlite")
    store.execute("CREATE TABLE orchestration_v2_projection_provider_threads "
                  "(thread_id TEXT, driver TEXT, updated_at TEXT, payload_json TEXT)")
    store.execute("INSERT INTO orchestration_v2_projection_provider_threads VALUES (?, ?, ?, ?)",
                  ("thread-1", "claudeAgent", "2026", '{"nativeThreadRef":{"nativeId":"%s"}}' % SESSION))
    store.commit()
    store.close()
    handler = root / "t3code"
    # The real second instance also takes a moment to hand over its link.
    handler.write_text(f'#!/bin/sh\nsleep 0.4\nprintf %s "$1" > "{root}/link"\n')
    handler.chmod(0o755)
    applications = root / "data/applications"
    applications.mkdir(parents=True)
    (applications / "com.t3tools.T3Code.desktop").write_text(
        f"[Desktop Entry]\nType=Application\nName=T3 Code\nExec={handler} %U\nNoDisplay=true\n"
        "MimeType=x-scheme-handler/t3code;\n")
    (root / "config/mimeapps.list").write_text(
        "[Default Applications]\nx-scheme-handler/t3code=com.t3tools.T3Code.desktop\n")
    subprocess.run(["update-desktop-database", str(applications)], check=False)


def isolated_run(root, binary):
    prepare(root)
    os.environ["KWIN_WAYLAND_NO_PERMISSION_CHECKS"] = "1"  # allows the test pointer in this private session
    log = root / "route.log"
    children = []
    try:
        with virtual_kwin(root, root / "kwin.log", socket="prizma-route-smoke") as client:
            env = dict(os.environ, **client, PRIZMA_KWIN_LAYOUT_SMOKE="private", PRIZMA_LINK_LOG=str(root / "link"),
                       XDG_CURRENT_DESKTOP="KDE", KDE_SESSION_VERSION="6")
            with log.open("wb") as out:
                for name in ("com.t3tools.T3Code", "browser"):
                    children.append(subprocess.Popen([str(binary), "--window", name], env=env, stdout=out, stderr=out))
                    try:
                        children[-1].wait(timeout=1.2)
                    except subprocess.TimeoutExpired:
                        pass
                result = subprocess.run([str(binary)], env=env, stdout=out, stderr=out, timeout=45)
        output = log.read_text(errors="replace")
        if result.returncode or "PASS:" not in output:
            raise RuntimeError(f"route probe exited {result.returncode}")
        print(output.strip().splitlines()[-1])
        return 0
    except (OSError, TimeoutError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        for path in (root / "kwin.log", log):
            print(f"--- {path.name} ---\n{tail(path)}", file=sys.stderr)
        return 1
    finally:
        for child in children:
            terminate(child)


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--isolated":
        return isolated_run(Path(sys.argv[2]), Path(sys.argv[3]))
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    missing = [tool for tool in ("kwin_wayland", "dbus-run-session") if shutil.which(tool) is None]
    if missing:
        print("SKIP: missing " + ", ".join(missing))
        return int(os.environ.get("PRIZMA_SMOKE_REQUIRE_DEPS") == "1")
    binary = Path(sys.argv[1]).resolve(strict=True)
    return run_in_isolated_session(lambda root: [sys.executable, str(Path(__file__).resolve()),
                                                 "--isolated", str(root), str(binary)])


if __name__ == "__main__":
    sys.exit(main())

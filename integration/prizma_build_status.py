#!/usr/bin/env python3
"""Opt-in local build/test reporting. No commands are run by the panel."""
import argparse
import hashlib
import json
import re
import stat
import threading
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import uuid

MAX_LOG_BYTES = 4 * 1024 * 1024
MAX_HISTORY_BYTES = 64 * 1024
MAX_RUNNING = 8
MAX_FINISHED = 16
HEARTBEAT_SECONDS = 5
STALE_MS = 30_000
try:
    import fcntl
except ImportError:
    fcntl = None  # Legacy completed reporting remains available on other platforms.



def project_directory(explicit=None):
    cwd = Path.cwd().resolve()
    if explicit:
        candidate = explicit.resolve(strict=True)
        if not candidate.is_dir() or (candidate != cwd and candidate not in cwd.parents):
            raise ValueError("project root must contain the working directory")
        return candidate
    for candidate in (cwd, *cwd.parents):
        if (candidate / ".git").exists():
            return candidate
    return cwd


def save_result(destination, record):
    destination.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=destination.parent, delete=False) as handle:
            temporary = Path(handle.name)
            json.dump(record, handle)
        temporary.replace(destination)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def record_run(scope, record, cancel=None):
    """Bounded metadata for the explicit wrapper, not command/output contents."""
    if fcntl is None or scope.is_symlink():
        return
    destination = scope / "history-v2.json"
    lock = scope / "history-v2.lock"
    fd = None
    try:
        scope.mkdir(mode=0o700, parents=True, exist_ok=True)
        fd = os.open(lock, os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0), 0o600)
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid():
            return
        # Do not block a real build on a reporter lock held by another producer.
        for _ in range(20):
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                time.sleep(0.025)
        else:
            return
        if cancel is not None and cancel.is_set():
            return
        previous = []
        if not destination.is_symlink() and destination.is_file():
            with destination.open("rb") as handle:
                raw = handle.read(MAX_HISTORY_BYTES + 1)
            if len(raw) <= MAX_HISTORY_BYTES:
                try:
                    index = json.loads(raw)
                    if isinstance(index, dict) and index.get("version") == 2 and isinstance(index.get("runs"), list):
                        previous = index["runs"][:MAX_RUNNING + MAX_FINISHED]
                except (ValueError, TypeError):
                    pass
        def clean(row):
            if not isinstance(row, dict):
                return None
            keys = ("version", "kind", "project", "runId", "state", "startedAt", "updatedAt", "durationMs", "log")
            state = row.get("state")
            if state not in ("running", "finished"):
                return None
            if state == "finished":
                keys += ("finishedAt", "exitCode")
            if any(key not in row for key in keys):
                return None
            if (row["version"] != 2 or row["kind"] not in ("build", "test")
                    or not isinstance(row["project"], str) or not 0 < len(row["project"]) <= 120
                    or not isinstance(row["runId"], str) or not re.fullmatch(r"[0-9a-f]{32}", row["runId"])
                    or row["log"] != row["runId"] + ".log"
                    or any(type(row[key]) is not int or row[key] < 0 for key in ("startedAt", "updatedAt", "durationMs"))
                    or row["startedAt"] > row["updatedAt"]):
                return None
            if state == "finished" and (type(row["finishedAt"]) is not int or row["finishedAt"] < row["startedAt"]
                                      or type(row["exitCode"]) is not int):
                return None
            return {key: row[key] for key in keys}
        rows = {row["runId"]: row for item in previous if (row := clean(item)) is not None}
        old = rows.get(record["runId"])
        if old is None or old["state"] != "finished" or record["state"] == "finished":
            rows[record["runId"]] = record
        now = round(time.time() * 1000)
        active = sorted((row for row in rows.values() if row["state"] == "running" and now - STALE_MS < row["updatedAt"] <= now + 1000),
                        key=lambda row: (row["startedAt"], row["runId"]), reverse=True)[:MAX_RUNNING]
        finished = sorted((row for row in rows.values() if row["state"] == "finished"),
                          key=lambda row: (row["finishedAt"], row["runId"]), reverse=True)[:MAX_FINISHED]
        save_result(destination, {"version": 2, "runs": active + finished})
    except OSError:
        pass  # Reporting failure must not alter the actual build/test exit code.
    finally:
        if fd is not None:
            os.close(fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project-root", type=Path, help="Explicit containing project directory")
    parser.add_argument("kind", choices=["build", "test"])
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("provide an explicit command after --")
    try:
        project = project_directory(args.project_root)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    data = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share")
    directory = data / "prizma" / "build-status"
    logs = directory / "logs"
    if directory.is_symlink() or logs.is_symlink():
        parser.error("build status directory must not be a symbolic link")
    logs.mkdir(mode=0o700, parents=True, exist_ok=True)
    run_id = uuid.uuid4().hex
    log_name = run_id + ".log"
    started = time.monotonic()
    started_at = round(time.time() * 1000)
    project_key = hashlib.sha256(os.fsencode(project)).hexdigest()
    project_results = directory / "projects"
    scoped = project_results / project_key
    scopes = [directory]
    if not project_results.is_symlink() and not scoped.is_symlink():
        scopes.append(scoped)
    def report(state, code=None):
        now = round(time.time() * 1000)
        row = {"version": 2, "kind": args.kind, "project": (project.name or "/")[:120], "runId": run_id,
               "state": state, "startedAt": started_at, "updatedAt": max(started_at, now),
               "durationMs": round((time.monotonic() - started) * 1000), "log": log_name}
        if state == "finished":
            row.update(finishedAt=max(started_at, now), exitCode=code)
        for scope in scopes:
            if scope == directory or not project_results.is_symlink():
                record_run(scope, row, done if state == "running" else None)
    done = threading.Event()
    def heartbeat():
        while not done.wait(HEARTBEAT_SECONDS):
            report("running")
    with open(os.open(logs / log_name, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as log:
        report("running")
        pulse = threading.Thread(target=heartbeat, daemon=True)
        pulse.start()
        try:
            with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as child:
                remaining = MAX_LOG_BYTES
                while chunk := child.stdout.read1(16384):
                    if remaining:
                        logged = log.write(chunk[:remaining])
                        remaining -= logged
                        if not remaining:
                            log.write(b"\n[Prizma: log limit reached]\n")
                    try:
                        sys.stdout.buffer.write(chunk)
                        sys.stdout.buffer.flush()
                    except BrokenPipeError:
                        pass
                code = child.wait()
        except OSError as exc:
            message = str(exc)
            print(message, file=sys.stderr)
            log.write(message.encode("utf-8", errors="replace"))
            code = 127
        finally:
            done.set()
            pulse.join(timeout=2)
    report("finished", code)

    record = {"version": 1, "kind": args.kind, "project": project.name or "/",
              "exitCode": code, "durationMs": round((time.monotonic() - started) * 1000),
              "finishedAt": round(time.time() * 1000), "log": log_name}
    if not project_results.is_symlink() and not scoped.is_symlink():
        save_result(scoped / f"latest-{args.kind}.json", record)
        save_result(scoped / "latest.json", record)
    save_result(directory / f"latest-{args.kind}.json", record)
    save_result(directory / "latest.json", record)
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    raise SystemExit(main())

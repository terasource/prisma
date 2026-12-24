#!/usr/bin/env python3
"""Opt-in local build/test reporting. No commands are run by the panel."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import uuid

MAX_LOG_BYTES = 4 * 1024 * 1024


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
    log_name = uuid.uuid4().hex + ".log"
    started = time.monotonic()
    with open(os.open(logs / log_name, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as log:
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

    record = {"version": 1, "kind": args.kind, "project": project.name or "/",
              "exitCode": code, "durationMs": round((time.monotonic() - started) * 1000),
              "finishedAt": round(time.time() * 1000), "log": log_name}
    project_key = hashlib.sha256(os.fsencode(project)).hexdigest()
    project_results = directory / "projects"
    scoped = project_results / project_key
    if not project_results.is_symlink() and not scoped.is_symlink():
        save_result(scoped / f"latest-{args.kind}.json", record)
        save_result(scoped / "latest.json", record)
    save_result(directory / f"latest-{args.kind}.json", record)
    save_result(directory / "latest.json", record)
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    raise SystemExit(main())

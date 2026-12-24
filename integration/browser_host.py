#!/usr/bin/env python3
"""Relay one-shot Prizma requests to a browser's native messaging port."""

import json
import os
from pathlib import Path
import select
import socket
import stat
import struct
import sys
import time
import uuid


def read_exact(length, deadline):
    result = bytearray()
    while len(result) < length:
        timeout = None if deadline is None else max(0, deadline - time.monotonic())
        if not select.select([sys.stdin], [], [], timeout)[0]:
            raise TimeoutError
        piece = os.read(sys.stdin.fileno(), length - len(result))
        if not piece:
            raise EOFError
        result.extend(piece)
    return result


def read_frame(deadline=None):
    size, = struct.unpack("=I", read_exact(4, deadline))
    if not 0 < size <= 1024 * 1024:
        raise ValueError("Invalid message length")
    return json.loads(read_exact(size, deadline))


def write_frame(message):
    payload = json.dumps(message).encode()
    sys.stdout.buffer.write(struct.pack("=I", len(payload)) + payload)
    sys.stdout.buffer.flush()


def browser_kind():
    if any(argument == "prizma-tabs@local" for argument in sys.argv[1:]):
        return "firefox"
    try:
        parent = os.readlink(f"/proc/{os.getppid()}/exe")
    except OSError:
        parent = ""
    return "chromium" if "chromium" in parent.lower() else "chrome"


def main():
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    directory = runtime / "prizma-tabs"
    directory.mkdir(mode=0o700, exist_ok=True)
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        return
    kind = browser_kind()
    path = directory / f"{kind}.{os.getpid()}.{uuid.uuid4().hex[:8]}.sock"
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as listener:
        listener.bind(str(path))
        listener.listen(4)
        try:
            while True:
                readable, _, _ = select.select([listener, sys.stdin], [], [])
                if sys.stdin in readable:
                    read_frame()
                if listener not in readable:
                    continue
                client, _ = listener.accept()
                with client:
                    client.settimeout(0.5)
                    request = uuid.uuid4().hex
                    write_frame({"type": "snapshot", "id": request})
                    deadline = time.monotonic() + 1.4
                    try:
                        while True:
                            response = read_frame(deadline)
                            if isinstance(response, dict) and response.get("id") == request:
                                break
                        response["kind"] = kind
                        client.sendall(json.dumps(response).encode())
                    except (TimeoutError, BrokenPipeError, ConnectionResetError):
                        pass
        except (EOFError, ValueError, BrokenPipeError):
            pass
        finally:
            path.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main()
    except (KeyError, OSError):
        sys.exit(1)

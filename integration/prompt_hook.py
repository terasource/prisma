#!/usr/bin/env python3

import json
import os
from pathlib import Path
import re
import shlex
import stat
import sys
import tempfile
import time
import uuid


EVENTS = {"PermissionRequest": "approval", "UserPromptSubmit": "route"}
GEMINI_EVENTS = {"Notification": "approval", "AfterAgent": "finished"}
PROVIDERS = {
    "codex": (Path(".codex/hooks.json"), "CODEX_HOME"),
    "claude": (Path(".claude/settings.json"), "CLAUDE_CONFIG_DIR"),
    "gemini": (Path(".gemini/settings.json"), "GEMINI_CLI_HOME"),
}


def write_event(provider, payload):
    events = GEMINI_EVENTS if provider == "gemini" else EVENTS
    kind = events.get(payload["hook_event_name"])
    if kind is None:
        return
    if provider == "gemini" and kind == "approval" and payload.get("notification_type") != "ToolPermission":
        return
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    if not runtime.is_absolute():
        return
    session = str(uuid.UUID(payload["session_id"]))
    service = os.environ.get("KONSOLE_DBUS_SERVICE", "")
    tab = os.environ.get("KONSOLE_DBUS_SESSION", "")
    if not (re.fullmatch(r":[0-9]+\.[0-9]+", service) and re.fullmatch(r"/Sessions/[0-9]+", tab)):
        service = tab = ""
    if kind == "route" and not service:
        return
    cwd = payload.get("cwd") or ""
    if not isinstance(cwd, str) or not os.path.isabs(cwd):
        cwd = ""
    destination = runtime / "prizma-llm-events"
    destination.mkdir(mode=0o700, exist_ok=True)
    info = destination.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        return
    event = {
        "provider": provider, "kind": kind, "session": session, "cwd": cwd,
        "service": service, "tab": tab, "at": time.time_ns() // 1_000_000,
    }
    atomic_json(destination / (uuid.uuid4().hex + ".json"), event, 0o600)


def atomic_json(path, data, mode):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                     prefix=".prizma-", delete=False) as pending:
        temp = Path(pending.name)
        try:
            os.fchmod(pending.fileno(), mode)
            json.dump(data, pending, ensure_ascii=False, indent=2)
            pending.write("\n")
            pending.close()
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def install_hooks(selected):
    configs = []
    for provider, (relative, env_name) in PROVIDERS.items():
        if selected and provider not in selected:
            continue
        root = os.environ.get(env_name)
        if root:
            path = Path(root).expanduser() / (relative if provider == "gemini" else relative.name)
        else:
            path = Path.home() / relative
        current = path.exists()
        if current:
            path = path.resolve(strict=True)
        settings = json.loads(path.read_text(encoding="utf-8")) if current else {}
        mode = stat.S_IMODE(path.stat().st_mode) if current else 0o600
        command = shlex.join([sys.executable, str(Path(__file__).resolve()), provider])
        events = GEMINI_EVENTS if provider == "gemini" else EVENTS
        timeout = 2000 if provider == "gemini" else 2
        changed = False
        for name in events:
            groups = settings.setdefault("hooks", {}).setdefault(name, [])
            if not any(hook.get("command") == command for group in groups for hook in group["hooks"]):
                groups.append({"hooks": [{"type": "command", "command": command, "timeout": timeout}]})
                changed = True
        if changed:
            configs.append((path, settings, mode))
    for path, settings, mode in configs:
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        atomic_json(path, settings, mode)
        print(f"Configured {path}")


if __name__ == "__main__":
    if sys.argv[1:2] == ["--install"] and all(provider in PROVIDERS for provider in sys.argv[2:]):
        install_hooks(sys.argv[2:])
    elif len(sys.argv) == 2 and sys.argv[1] in PROVIDERS:
        try:
            payload = json.load(sys.stdin)
            write_event(sys.argv[1], payload)
        except (OSError, KeyError, ValueError, TypeError, AttributeError):
            # A notification must never interrupt a prompt or influence a permission decision.
            pass
        if sys.argv[1] == "gemini":
            print("{}")

#!/usr/bin/env python3

import json
import os
from pathlib import Path
import re
import shlex
import signal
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


# These need more than a yes or no, so only the assistant's own dialog can answer them.
OWN_DIALOG = {"AskUserQuestion", "ExitPlanMode"}
LONGEST_DETAIL = 60_000
WAIT_SECONDS = 280


def describe(tool, values):
    """The full text of what would happen, and whether it is complete."""
    if tool == "Bash" and isinstance(values.get("command"), str):
        rest = {key: value for key, value in values.items() if key not in ("command", "description")}
        detail = values["command"] + (f"\n\n{json.dumps(rest, ensure_ascii=False, indent=2)}" if rest else "")
    else:
        detail = "\n".join(f"{key}: {value if isinstance(value, str) else json.dumps(value, ensure_ascii=False, indent=2)}"
                           for key, value in values.items())
    return detail[:LONGEST_DETAIL], len(detail) <= LONGEST_DETAIL


def ask_prizma(payload):
    """Wait for an answer from the island. None means the assistant's own dialog decides alone."""
    tool = payload.get("tool_name")
    values = payload.get("tool_input")
    if not isinstance(tool, str) or tool in OWN_DIALOG or not isinstance(values, dict):
        return None
    folder = Path(os.environ["XDG_RUNTIME_DIR"]) / "prizma-approvals"
    info = folder.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        return None

    def listening():
        try:
            return Path("/proc", str(int((folder / "listener").read_text()))).exists()
        except (OSError, ValueError):
            return False

    if not listening():
        return None
    identifier = uuid.uuid4().hex
    request, answer = folder / f"request-{identifier}.json", folder / f"answer-{identifier}.json"
    detail, complete = describe(tool, values)
    note = values.get("description")
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    try:
        atomic_json(request, {
            "pid": os.getpid(), "session": str(payload.get("session_id", "")), "cwd": str(payload.get("cwd", "")),
            "tool": tool, "detail": detail, "complete": complete, "note": note if isinstance(note, str) else "",
        }, 0o600)
        deadline = time.monotonic() + WAIT_SECONDS
        while time.monotonic() < deadline and listening():
            try:
                allow = json.loads(answer.read_text()).get("allow")
            except FileNotFoundError:
                time.sleep(0.12)
                continue
            return allow if isinstance(allow, bool) else None
        return None
    finally:
        request.unlink(missing_ok=True)
        answer.unlink(missing_ok=True)


def decision(allow):
    verdict = {"behavior": "allow"} if allow else {"behavior": "deny", "message": "The user refused this in Prizma."}
    return {"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": verdict}}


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
            # Claude Code runs this hook beside its own dialog, so it may wait for an answer from the island.
            limit = WAIT_SECONDS + 20 if (provider, name) == ("claude", "PermissionRequest") else timeout
            ours = [hook for group in groups for hook in group["hooks"] if hook.get("command") == command]
            if not ours:
                groups.append({"hooks": [{"type": "command", "command": command, "timeout": limit}]})
                changed = True
            for hook in ours:
                if hook.get("timeout") != limit:
                    hook["timeout"] = limit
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
            if sys.argv[1] == "claude" and payload["hook_event_name"] == "PermissionRequest":
                allow = ask_prizma(payload)
                if allow is not None:
                    print(json.dumps(decision(allow)))
        except (OSError, KeyError, ValueError, TypeError, AttributeError):
            # A notification must never interrupt a prompt or influence a permission decision.
            pass
        if sys.argv[1] == "gemini":
            print("{}")

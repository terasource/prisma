import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

HOOK = Path(__file__).resolve().parents[1] / "integration/prompt_hook.py"
SESSION = "42eafdda-faed-4b41-8dfc-bbcecbcf420d"


class PromptHookTest(unittest.TestCase):
    def test_gemini_notification_and_completion_are_distinct(self):
        with tempfile.TemporaryDirectory() as directory:
            env = dict(os.environ, XDG_RUNTIME_DIR=directory, KONSOLE_DBUS_SERVICE=":1.123",
                       KONSOLE_DBUS_SESSION="/Sessions/8")
            for event_name, notification in (("Notification", "ToolPermission"),
                                             ("Notification", "Other"), ("AfterAgent", None)):
                payload = {"session_id": SESSION, "cwd": "/tmp", "hook_event_name": event_name,
                           "notification_type": notification, "prompt_response": "private"}
                result = subprocess.run([sys.executable, HOOK, "gemini"], env=env, capture_output=True,
                                        input=json.dumps(payload).encode(), check=True)
                self.assertEqual(json.loads(result.stdout), {})
            events = [json.loads(path.read_text()) for path in (Path(directory) / "prizma-llm-events").glob("*.json")]
            self.assertCountEqual([event.pop("kind") for event in events], ["approval", "finished"])
            for event in events:
                self.assertGreater(event.pop("at"), 0)
                self.assertEqual(event, {"provider": "gemini", "session": SESSION, "cwd": "/tmp",
                                         "service": ":1.123", "tab": "/Sessions/8"})

    def test_install_gemini_uses_its_home_and_timeout_units(self):
        with tempfile.TemporaryDirectory() as directory:
            gemini = Path(directory) / "custom" / ".gemini" / "settings.json"
            gemini.parent.mkdir(parents=True)
            existing = {"hooks": {"AfterAgent": [{"hooks": [{"type": "command", "command": "existing"}]}]},
                        "hooksConfig": {"notifications": False}}
            gemini.write_text(json.dumps(existing))
            env = dict(os.environ, HOME=directory, GEMINI_CLI_HOME=str(gemini.parent.parent))
            for _ in range(2):
                subprocess.run([sys.executable, HOOK, "--install", "gemini"], env=env, check=True, capture_output=True)
            updated = json.loads(gemini.read_text())
            self.assertEqual(updated["hooksConfig"], existing["hooksConfig"])
            hooks = updated["hooks"]
            self.assertEqual(hooks["AfterAgent"][0], existing["hooks"]["AfterAgent"][0])
            self.assertEqual(len(hooks["AfterAgent"]), 2)
            self.assertEqual(hooks["AfterAgent"][1]["hooks"][0]["timeout"], 2000)
            self.assertIn("Notification", hooks)
            self.assertFalse((Path(directory) / ".codex").exists())

    def test_permission_delivery_only_contains_routing_data(self):
        with tempfile.TemporaryDirectory() as directory:
            env = dict(os.environ, XDG_RUNTIME_DIR=directory, KONSOLE_DBUS_SERVICE=":1.123",
                       KONSOLE_DBUS_SESSION="/Sessions/8")
            result = subprocess.run([sys.executable, HOOK, "claude"], env=env, capture_output=True,
                                    input=json.dumps({"session_id": SESSION, "cwd": "/tmp",
                                                      "hook_event_name": "PermissionRequest",
                                                      "tool_input": {"command": "private"}}).encode())
            self.assertEqual(result.returncode, 0)
            self.assertEqual(result.stdout, b"")
            events = list((Path(directory) / "prizma-llm-events").glob("*.json"))
            self.assertEqual(len(events), 1)
            self.assertEqual(events[0].stat().st_mode & 0o777, 0o600)
            event = json.loads(events[0].read_bytes())
            self.assertEqual(event.pop("kind"), "approval")
            self.assertGreater(event.pop("at"), 0)
            self.assertEqual(event, {"provider": "claude", "session": SESSION, "cwd": "/tmp",
                                     "service": ":1.123", "tab": "/Sessions/8"})

    def ask(self, directory, tool, values, reply):
        folder = Path(directory) / "prizma-approvals"
        folder.mkdir(mode=0o700, exist_ok=True)
        (folder / "listener").write_text(str(os.getpid()))
        payload = {"session_id": SESSION, "cwd": "/tmp", "hook_event_name": "PermissionRequest",
                   "tool_name": tool, "tool_input": values}
        process = subprocess.Popen([sys.executable, HOOK, "claude"], env=dict(os.environ, XDG_RUNTIME_DIR=directory),
                                   stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        process.stdin.write(json.dumps(payload).encode())
        process.stdin.close()
        request = None
        for _ in range(100):
            found = list(folder.glob("request-*.json"))
            if found or process.poll() is not None:
                break
            time.sleep(0.05)
        if found:
            request = json.loads(found[0].read_text())
            self.assertEqual(found[0].stat().st_mode & 0o777, 0o600)
            reply(process, folder, found[0].stem.removeprefix("request-"))
        output = process.stdout.read()
        process.stdout.close()
        process.wait(timeout=5)
        self.assertEqual([path.name for path in folder.iterdir()], ["listener"], "nothing is left behind")
        return request, json.loads(output)["hookSpecificOutput"]["decision"]["behavior"] if output else None

    def test_permission_is_answered_only_by_an_explicit_reply(self):
        def say(allow):
            return lambda _process, folder, name: (folder / f"answer-{name}.json").write_text(json.dumps({"allow": allow}))
        with tempfile.TemporaryDirectory() as directory:
            request, decision = self.ask(directory, "Bash", {"command": "make all", "description": "Build"}, say(True))
            self.assertEqual((request["detail"], request["complete"], request["note"], decision), ("make all", True, "Build", "allow"))
            request, decision = self.ask(directory, "Write", {"file_path": "/a", "content": "x" * 70000}, say(False))
            self.assertEqual((request["complete"], decision), (False, "deny"))
            self.assertIsNone(self.ask(directory, "Bash", {"command": "ls"}, say("yes"))[1], "only true or false decides")
            stopped = self.ask(directory, "Bash", {"command": "ls"}, lambda process, *_: process.terminate())
            self.assertIsNone(stopped[1], "answered elsewhere")
            left = self.ask(directory, "Bash", {"command": "ls"}, lambda _process, folder, _name: (folder / "listener").write_text("999999999"))
            self.assertIsNone(left[1], "Prizma closed while waiting")
            self.assertEqual(self.ask(directory, "AskUserQuestion", {"questions": []}, say(True)), (None, None))

    def test_hook_configuration_preserves_existing_commands(self):
        with tempfile.TemporaryDirectory() as directory:
            env = dict(os.environ, HOME=directory)
            for key in ("CODEX_HOME", "CLAUDE_CONFIG_DIR", "GEMINI_CLI_HOME"):
                env.pop(key, None)
            config = Path(directory) / ".claude/settings.json"
            config.parent.mkdir()
            existing = {"hooks": {"PermissionRequest": [{"matcher": "Bash", "hooks": [
                {"type": "command", "command": "existing"}]}]}, "other": True}
            config.write_text(json.dumps(existing))
            for _ in range(2):
                subprocess.run([sys.executable, HOOK, "--install"], env=env, check=True, capture_output=True)
            updated = json.loads(config.read_text())
            self.assertTrue(updated["other"])
            self.assertEqual(updated["hooks"]["PermissionRequest"][0], existing["hooks"]["PermissionRequest"][0])
            self.assertEqual(len(updated["hooks"]["PermissionRequest"]), 2)
            codex = json.loads((Path(directory) / ".codex/hooks.json").read_text())
            self.assertIn("UserPromptSubmit", codex["hooks"])


if __name__ == "__main__":
    unittest.main()

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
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

    def test_hook_configuration_preserves_existing_commands(self):
        with tempfile.TemporaryDirectory() as directory:
            env = dict(os.environ, HOME=directory)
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

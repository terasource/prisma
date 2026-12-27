"""Synthetic package and environment boundaries; no desktop or private data."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

class ReleaseSafetyTest(unittest.TestCase):
    def test_shell_and_python_preview_profiles_drop_live_provider_locations(self):
        env = dict(os.environ, T3CODE_HOME="/fake/live-t3", CODEX_HOME="/fake/live-codex",
                   OPENAI_API_KEY="fixture-key", PRIZMA_OPENAI_ADMIN_KEY="fixture-admin", OLLAMA_HOST="fake.invalid",
                   PRIZMA_OBS_TEST_PORT="9999", PRIZMA_OBS_TEST_PASSWORD="fixture-password", XDG_STATE_HOME="/fake/live-state",
                   XDG_DATA_DIRS="/fake/live-data", WAYLAND_DISPLAY="fake-live-display", DBUS_SESSION_BUS_ADDRESS="fake-live-bus")
        with tempfile.TemporaryDirectory() as temp:
            shell = subprocess.run(["bash", "-c", 'source "$1"; prizma_use_isolated_profile "$2"; env -0', "test",
                                    str(ROOT / "scripts/isolated-profile.sh"), temp], env=env, check=True, capture_output=True)
            shell_env = dict(entry.decode().split("=", 1) for entry in shell.stdout.split(b"\0") if b"=" in entry)
            from isolated_profile import sanitized_environment
            py_env = sanitized_environment(env)
            for key in ("T3CODE_HOME", "CODEX_HOME", "OPENAI_API_KEY", "PRIZMA_OPENAI_ADMIN_KEY", "OLLAMA_HOST",
                        "PRIZMA_OBS_TEST_PORT", "PRIZMA_OBS_TEST_PASSWORD", "XDG_DATA_DIRS", "WAYLAND_DISPLAY", "DBUS_SESSION_BUS_ADDRESS"):
                self.assertNotIn(key, shell_env)
                self.assertNotIn(key, py_env)
            self.assertEqual(shell_env["XDG_STATE_HOME"], temp + "/state")
            self.assertEqual(env["T3CODE_HOME"], "/fake/live-t3")

    def test_linux_stage_manifest_rejects_missing_extra_and_linked_files(self):
        from release_manifest import LINUX_FILES, inspect_tree
        with tempfile.TemporaryDirectory() as temp:
            stage = Path(temp) / "stage"
            stage.mkdir()
            for name in LINUX_FILES:
                path = stage / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"fixture")
                if name.startswith("bin/"):
                    path.chmod(0o755)
            entries = inspect_tree(stage, "linux")
            self.assertEqual([entry["path"] for entry in entries], sorted(LINUX_FILES))
            self.assertEqual(entries[0]["sha256"], "f16d05ec6b29248d2c61adb1e9263f78e4f7bace1b955014a2d17872cfe4064d")
            (stage / "unexpected.json").write_text("fixture")
            with self.assertRaises(ValueError):
                inspect_tree(stage, "linux")
            (stage / "unexpected.json").unlink()
            outside = Path(temp) / "outside"
            outside.write_text("fixture")
            path = stage / "bin/prizma-preview"
            path.unlink()
            with self.assertRaises(ValueError):
                inspect_tree(stage, "linux")
            path.symlink_to(outside)
            with self.assertRaises(ValueError):
                inspect_tree(stage, "linux")

    def test_mac_bundle_allows_only_internal_relative_framework_links(self):
        from release_manifest import inspect_tree
        with tempfile.TemporaryDirectory() as temp:
            app = Path(temp) / "Prizma.app"
            framework = app / "Contents/Frameworks/QtCore.framework/Versions/A"
            framework.mkdir(parents=True)
            (framework / "QtCore").write_bytes(b"fixture")
            (framework.parent / "Current").symlink_to("A")
            (framework.parent.parent / "QtCore").symlink_to("Versions/Current/QtCore")
            (app / "Contents/MacOS").mkdir()
            (app / "Contents/MacOS/Prizma").write_bytes(b"fixture")
            (app / "Contents/Info.plist").write_bytes(b"fixture")
            entries = inspect_tree(app, "mac-app")
            self.assertEqual(sum("link" in entry for entry in entries), 2)
            (framework.parent / "Current").unlink()
            (framework.parent / "Current").symlink_to("missing")
            with self.assertRaises(ValueError):
                inspect_tree(app, "mac-app")

    def test_native_manifest_rejects_private_file_names_and_escaping_links(self):
        from release_manifest import WINDOWS_REQUIRED, inspect_tree
        with tempfile.TemporaryDirectory() as temp:
            stage = Path(temp) / "dist"
            stage.mkdir()
            for name in WINDOWS_REQUIRED:
                path = stage / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"fixture")
            self.assertEqual(len(inspect_tree(stage, "windows")), len(WINDOWS_REQUIRED))
            secret = stage / ".env"
            secret.write_text("fixture-not-a-real-key")
            with self.assertRaises(ValueError):
                inspect_tree(stage, "windows")
            secret.unlink()
            (stage / "escape.dll").symlink_to("../outside.dll")
            with self.assertRaises(ValueError):
                inspect_tree(stage, "windows")

if __name__ == "__main__":
    unittest.main()

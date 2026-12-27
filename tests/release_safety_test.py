"""Synthetic package and environment boundaries; no desktop or private data."""
import os
from pathlib import Path
import subprocess
import shutil
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

def linux_fixture_bytes(path):
    from release_manifest import LINUX_KDE_PROTOCOL_NOTICES
    if path in LINUX_KDE_PROTOCOL_NOTICES:
        return (ROOT / "packaging/kde-protocol-notices" / Path(path).name).read_bytes()
    return b"fixture"


class ReleaseSafetyTest(unittest.TestCase):
    def test_shell_and_python_preview_profiles_drop_live_provider_locations(self):
        env = dict(os.environ, T3CODE_HOME="/fake/live-t3", CODEX_HOME="/fake/live-codex",
                   OPENAI_API_KEY="fixture-key", PRIZMA_OPENAI_ADMIN_KEY="fixture-admin", OLLAMA_HOST="fake.invalid",
                   PRIZMA_OBS_TEST_PORT="9999", PRIZMA_OBS_TEST_PASSWORD="fixture-password", XDG_STATE_HOME="/fake/live-state",
                   XDG_DATA_DIRS="/fake/live-data", WAYLAND_DISPLAY="fake-live-display", DBUS_SESSION_BUS_ADDRESS="fake-live-bus",
                   NODE_OPTIONS="--require=/fake/preload.js", NODE_PATH="/fake/live-node")
        with tempfile.TemporaryDirectory() as temp:
            shell = subprocess.run(["bash", "-c", 'source "$1"; prizma_use_isolated_profile "$2"; env -0', "test",
                                    str(ROOT / "scripts/isolated-profile.sh"), temp], env=env, check=True, capture_output=True)
            shell_env = dict(entry.decode().split("=", 1) for entry in shell.stdout.split(b"\0") if b"=" in entry)
            from isolated_profile import sanitized_environment
            py_env = sanitized_environment(env)
            for key in ("T3CODE_HOME", "CODEX_HOME", "OPENAI_API_KEY", "PRIZMA_OPENAI_ADMIN_KEY", "OLLAMA_HOST",
                        "PRIZMA_OBS_TEST_PORT", "PRIZMA_OBS_TEST_PASSWORD", "XDG_DATA_DIRS", "WAYLAND_DISPLAY", "DBUS_SESSION_BUS_ADDRESS",
                        "NODE_OPTIONS", "NODE_PATH"):
                self.assertNotIn(key, shell_env)
                self.assertNotIn(key, py_env)
            self.assertEqual(shell_env["XDG_STATE_HOME"], temp + "/state")
            self.assertEqual(env["T3CODE_HOME"], "/fake/live-t3")

    def test_package_builder_pins_recipe_and_never_installs_or_overwrites(self):
        # Tiny synthetic Git fixture and fake makepkg; never invoke a real
        # packaging/build/install command or inspect the host's dist folder.
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp) / "repo"
            (root / "scripts").mkdir(parents=True)
            (root / "packaging/arch").mkdir(parents=True)
            shutil.copyfile(ROOT / "scripts/make-package.sh", root / "scripts/make-package.sh")
            recipe = root / "packaging/arch/PKGBUILD"
            recipe.write_text("pkgver=0\nsha256sums=('SKIP')\n# committed recipe\n")
            (root / ".gitignore").write_text("dist/\n")
            git_env = dict(os.environ, GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null")
            def git(*args):
                return subprocess.run(["git", "-C", str(root), *args], env=git_env,
                                      check=True, capture_output=True, text=True)
            git("init", "-q")
            git("add", ".")
            git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", "commit", "-qm", "fixture")
            recipe.write_text("pkgver=dirty\n# working recipe must not be used\n")
            fake_bin = Path(temp) / "bin"
            fake_bin.mkdir()
            fake = fake_bin / "makepkg"
            fake.write_text("#!" + sys.executable + "\n" + '''
import hashlib, os, pathlib, re, sys, tarfile
assert sys.argv[1:] == ["--nodeps", "--nocheck", "--nosign"], sys.argv
recipe = pathlib.Path("PKGBUILD").read_text()
assert "# committed recipe" in recipe and "working recipe" not in recipe
archive = pathlib.Path("prizma.tar.gz")
digest = hashlib.sha256(archive.read_bytes()).hexdigest()
assert "sha256sums=('" + digest + "')" in recipe
with tarfile.open(archive) as tar:
    assert b"committed recipe" in tar.extractfile("prizma/packaging/arch/PKGBUILD").read()
version = re.search(r"(?m)^pkgver=(.+)$", recipe)[1]
destination = pathlib.Path(os.environ["PKGDEST"])
mode = os.environ.get("PRIZMA_FIXTURE_MODE", "ok")
assert "dist" not in destination.parts
if mode != "missing":
    path = destination / f"prizma-{version}-1-x86_64.pkg.tar.zst"
    if mode == "linked":
        path.symlink_to(archive.resolve())
    else:
        path.write_bytes(b"fixture archive")
    if mode == "duplicate":
        (destination / f"prizma-{version}-2-x86_64.pkg.tar.zst").write_bytes(b"duplicate")
''')
            fake.chmod(0o755)
            env = dict(git_env, PATH=str(fake_bin) + os.pathsep + os.environ["PATH"])
            def build(*args, mode="ok"):
                return subprocess.run(["bash", str(root / "scripts/make-package.sh"), *args],
                                      env=dict(env, PRIZMA_FIXTURE_MODE=mode), capture_output=True, text=True)
            # Legacy passthrough install/sign flags must never reach makepkg.
            for flag in ("--install", "--syncdeps", "--sign", "--force"):
                self.assertEqual(build(flag).returncode, 2)
                self.assertFalse((root / "dist").exists())
            for mode in ("missing", "linked", "duplicate"):
                self.assertNotEqual(build(mode=mode).returncode, 0)
                self.assertFalse((root / "dist").exists())
            built = build()
            self.assertEqual(built.returncode, 0, built.stderr)
            files = list((root / "dist").iterdir())
            self.assertEqual(len(files), 1)
            self.assertEqual(files[0].read_bytes(), b"fixture archive")
            files[0].write_bytes(b"existing fixture")
            again = build()
            self.assertNotEqual(again.returncode, 0)
            self.assertEqual(files[0].read_bytes(), b"existing fixture")
            self.assertEqual(list((root / "dist").iterdir()), files)
            files[0].unlink()
            (root / "dist").rmdir()
            outside = Path(temp) / "outside"
            outside.mkdir()
            (root / "dist").symlink_to(outside, target_is_directory=True)
            self.assertNotEqual(build().returncode, 0)
            self.assertEqual(list(outside.iterdir()), [])

    def test_arch_recipe_checks_the_staged_prefix_and_rejects_extra_root(self):
        from release_manifest import LINUX_FILES
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            source = root / "src/prizma/scripts"
            source.mkdir(parents=True)
            shutil.copyfile(ROOT / "scripts/release_manifest.py", source / "release_manifest.py")
            shutil.copytree(ROOT / "packaging/kde-protocol-notices",
                            source.parent / "packaging/kde-protocol-notices")
            fake_bin = root / "bin"
            fake_bin.mkdir()
            fake = fake_bin / "cmake"
            fake.write_text("#!" + sys.executable + "\n" + '''
import os, pathlib, sys
assert sys.argv[1:] == ["--install", "build"]
stage = pathlib.Path(os.environ["DESTDIR"])
for name in ''' + repr(sorted(LINUX_FILES)) + ''':
    path = stage / "usr" / name
    path.parent.mkdir(parents=True, exist_ok=True)
    if name.startswith("share/licenses/prizma/kde-wayland-protocols/"):
        source = pathlib.Path(os.environ["srcdir"]) / "prizma/packaging/kde-protocol-notices" / path.name
        path.write_bytes(source.read_bytes())
    else:
        path.write_bytes(b"fixture")
    if name.startswith("bin/"):
        path.chmod(0o755)
mode = os.environ.get("PRIZMA_FIXTURE_MODE", "ok")
if mode == "extra-prefix":
    (stage / "usr/private.txt").write_bytes(b"fixture")
if mode == "extra-root":
    (stage / "unexpected").write_bytes(b"fixture")
''')
            fake.chmod(0o755)
            for mode in ("ok", "extra-prefix", "extra-root"):
                package_root = root / mode
                package_root.mkdir()
                env = dict(os.environ, PATH=str(fake_bin) + os.pathsep + os.environ["PATH"],
                           pkgdir=str(package_root), srcdir=str(root / "src"), PRIZMA_FIXTURE_MODE=mode)
                result = subprocess.run(["bash", "-c", 'source "$1"; package', "fixture",
                                         str(ROOT / "packaging/arch/PKGBUILD")], env=env,
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, mode == "ok", (mode, result.stderr))

    def test_linux_kde_protocol_notices_must_be_original_and_complete(self):
        import hashlib
        import xml.etree.ElementTree as ET
        from release_manifest import LINUX_FILES, inspect_tree
        prefix = "share/licenses/prizma/kde-wayland-protocols/"
        source = ROOT / "packaging/kde-protocol-notices"
        original = {
            "LGPL-2.1-or-later.txt": ("1ccf09bf2f598308df4bed9cd8e9657dc5cd0973d2800318f2e241486e2edf3f", "04bb156e77d5714dc2ee29bd0a37f16532ec741c"),
            "MIT-CMU.txt": ("577bcdce29392adc2d1eb2233d999589e2950bd0ea5aa5e6525568794571fead", "81c351b2ef2ed08b1d162852103519dd45f23d0f"),
        }
        names = set(original) | {"ATTRIBUTIONS.txt"}
        self.assertTrue({prefix + name for name in names} <= LINUX_FILES)
        for name, (sha256, blob) in original.items():
            data = (source / name).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(), sha256)
            self.assertEqual(hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest(), blob)
        attribution = (source / "ATTRIBUTIONS.txt").read_text(encoding="utf-8")
        self.assertIn("78fc6ee77334a147986f01c6d3c6e1b99af1a333", attribution)
        notices = {
            "fake-input.xml": ["SPDX-FileCopyrightText: 2015 Martin Gräßlin", "SPDX-License-Identifier: LGPL-2.1-or-later"],
            "kde-output-order-v1.xml": ["SPDX-FileCopyrightText: 2022 Xaver Hugl <xaver.hugl@gmail.com>", "SPDX-License-Identifier: MIT-CMU"],
        }
        for protocol, expected_notice in notices.items():
            self.assertIn(protocol, attribution)
            actual = [line.strip() for line in ET.parse(ROOT / "src/protocols" / protocol).findtext("copyright").splitlines() if line.strip()]
            self.assertEqual(actual, expected_notice)
            for line in expected_notice:
                self.assertIn(line, attribution)
        with tempfile.TemporaryDirectory() as temp:
            stage = Path(temp)
            for path in LINUX_FILES:
                target = stage / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes((source / Path(path).name).read_bytes() if path.startswith(prefix) else b"fixture")
                if path.startswith("bin/"):
                    target.chmod(0o755)
            self.assertEqual(len(inspect_tree(stage, "linux")), len(LINUX_FILES))
            for name in names:
                target = stage / prefix / name
                data = target.read_bytes()
                target.write_bytes(data + b"altered")
                with self.assertRaisesRegex(ValueError, "Notice digest mismatch:.*" + name):
                    inspect_tree(stage, "linux")
                target.unlink()
                with self.assertRaisesRegex(ValueError, "Missing package files:.*" + name):
                    inspect_tree(stage, "linux")
                target.touch()
                with self.assertRaisesRegex(ValueError, "Empty required package file:.*" + name):
                    inspect_tree(stage, "linux")
                target.unlink()
                target.symlink_to(source / name)
                with self.assertRaisesRegex(ValueError, "Unexpected symbolic link:.*" + name):
                    inspect_tree(stage, "linux")
                target.unlink()
                target.write_bytes(data)
        cmake = (ROOT / "CMakeLists.txt").read_text()
        self.assertIn("COMPONENT kde-protocol-notices", cmake)
        for name in names:
            self.assertIn("packaging/kde-protocol-notices/" + name, cmake)
        self.assertIn("DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/prizma/kde-wayland-protocols", cmake)
        self.assertNotIn("kde-protocol-notices", (ROOT / "src/native/platform.cmake").read_text())

    def test_linux_stage_manifest_rejects_missing_extra_and_linked_files(self):
        from release_manifest import LINUX_FILES, inspect_tree
        with tempfile.TemporaryDirectory() as temp:
            stage = Path(temp) / "stage"
            stage.mkdir()
            for name in LINUX_FILES:
                path = stage / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(linux_fixture_bytes(name))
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

    def test_linux_mcp_package_helper_required_executable_and_runtime_probe(self):
        from release_manifest import LINUX_FILES, inspect_tree
        helper_name = "bin/prizma-local-mcp"
        self.assertIn(helper_name, LINUX_FILES)
        with tempfile.TemporaryDirectory() as temp:
            stage = Path(temp) / "stage"
            for name in LINUX_FILES - {helper_name}:
                path = stage / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(linux_fixture_bytes(name))
                if name.startswith("bin/"):
                    path.chmod(0o755)
            with self.assertRaisesRegex(ValueError, "Missing package files:.*prizma-local-mcp"):
                inspect_tree(stage, "linux")
            helper = stage / helper_name
            shutil.copyfile(ROOT / "scripts/local-agent-mcp.js", helper)
            helper.chmod(0o644)
            with self.assertRaisesRegex(ValueError, "Missing executable permission:.*prizma-local-mcp"):
                inspect_tree(stage, "linux")
            helper.chmod(0o755)
            self.assertIn(helper_name, [row["path"] for row in inspect_tree(stage, "linux")])
            node = shutil.which("node")
            if node is None:
                self.skipTest("Node.js not installed; manifest checks completed")
            # No socket arg and no listener: pure interpreter/packaged script probe.
            from isolated_profile import sanitized_environment
            result = subprocess.run([node, str(helper), "--check-runtime"], check=True,
                                    capture_output=True, text=True, timeout=5, cwd=temp, env=sanitized_environment())
            self.assertEqual(result.stdout.strip(), "Prizma MCP helper runtime ready")
            self.assertEqual(result.stderr, "")

    def test_hidapi_notice_copy_preserves_pinned_source_bytes_and_rejects_missing(self):
        names = ("LICENSE.txt", "LICENSE-bsd.txt", "LICENSE-gpl3.txt", "LICENSE-orig.txt")
        with tempfile.TemporaryDirectory() as temp:
            source = Path(temp) / "pinned source"
            source.mkdir()
            destination = Path(temp) / "packaged notices"
            payload = {n: (n + "\r\n").encode() for n in names}
            for name, contents in payload.items():
                (source / name).write_bytes(contents)
            args = ["cmake", f"-DSOURCE_DIR={source}", f"-DDEST_DIR={destination}", "-P",
                    str(ROOT / "src/native/stage_hidapi_notices.cmake")]
            subprocess.run(args, check=True, capture_output=True)
            self.assertEqual({p.name: p.read_bytes() for p in destination.iterdir()}, payload)
            shutil.rmtree(destination)
            (source / names[1]).unlink()
            missing = subprocess.run(args, capture_output=True, text=True)
            self.assertNotEqual(missing.returncode, 0)
            self.assertIn(names[1], missing.stderr)
            self.assertFalse(destination.exists())
            (source / names[1]).touch()
            empty = subprocess.run(args, capture_output=True, text=True)
            self.assertNotEqual(empty.returncode, 0)
            self.assertIn(names[1], empty.stderr)
            self.assertFalse(destination.exists())

    def test_native_manifests_require_all_hidapi_notices_nonempty(self):
        from release_manifest import inspect_tree
        names = ("LICENSE.txt", "LICENSE-bsd.txt", "LICENSE-gpl3.txt", "LICENSE-orig.txt")
        for kind, prefix, base in [
            ("windows", "licenses/hidapi", ("Prizma.exe", "Qt6Core.dll", "Qt6Gui.dll", "Qt6Qml.dll", "Qt6Quick.dll",
                                              "platforms/qwindows.dll", "platforms/qoffscreen.dll")),
            ("mac-app", "Contents/Resources/licenses/hidapi", ("Contents/Info.plist", "Contents/MacOS/Prizma",
                                                                "Contents/PlugIns/platforms/libqcocoa.dylib")),
        ]:
            with self.subTest(kind=kind), tempfile.TemporaryDirectory() as temp:
                stage = Path(temp)
                for filename in base:
                    path = stage / filename
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_bytes(b"synthetic native file")
                with self.assertRaisesRegex(ValueError, "Missing package files:.*LICENSE"):
                    inspect_tree(stage, kind)
                folder = stage / prefix
                folder.mkdir(parents=True)
                for name in names:
                    (folder / name).write_bytes(name.encode())
                paths = {row["path"] for row in inspect_tree(stage, kind)}
                self.assertTrue({prefix + "/" + name for name in names} <= paths)
                for name in names:
                    path = folder / name
                    original = path.read_bytes()
                    path.touch()
                    path.write_bytes(b"")
                    with self.assertRaisesRegex(ValueError, "Empty required package file:.*" + name):
                        inspect_tree(stage, kind)
                    path.unlink()
                    with self.assertRaisesRegex(ValueError, "Missing package files:.*" + name):
                        inspect_tree(stage, kind)
                    path.symlink_to(folder / names[0] if name != names[0] else folder / names[1])
                    with self.assertRaisesRegex(ValueError, "Unexpected symbolic link:.*" + name):
                        inspect_tree(stage, kind)
                    path.unlink()
                    path.write_bytes(original)

    def test_native_hidapi_notice_packaging_routes(self):
        native = (ROOT / "src/native/platform.cmake").read_text()
        workflow = (ROOT / ".github/workflows/native.yml").read_text()
        self.assertIn('stage_hidapi_notices.cmake', native)
        self.assertIn('$<TARGET_BUNDLE_CONTENT_DIR:prizma-preview>/Resources/licenses/hidapi', native)
        self.assertIn('$<TARGET_FILE_DIR:prizma-preview>/licenses/hidapi', native)
        self.assertIn('Copy-Item -Recurse build-native/licenses output/licenses -ErrorAction Stop', workflow)
        self.assertIn('python scripts/release_manifest.py mac-app "$mount/Prizma.app"', workflow)
        self.assertIn('python scripts/release_manifest.py windows output --manifest', workflow)

    def test_mac_bundle_allows_only_internal_relative_framework_links(self):
        from release_manifest import MAC_HIDAPI_NOTICES, inspect_tree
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
            for name in MAC_HIDAPI_NOTICES:
                notice = app / name
                notice.parent.mkdir(parents=True, exist_ok=True)
                notice.write_bytes(b"synthetic notice fixture")

            plugin = app / "Contents/PlugIns/platforms/libqcocoa.dylib"
            plugin.parent.mkdir(parents=True)
            plugin.write_bytes(b"fixture")
            entries = inspect_tree(app, "mac-app")
            self.assertEqual(sum("link" in entry for entry in entries), 2)
            (framework.parent / "Current").unlink()
            (framework.parent / "Current").symlink_to("missing")
            with self.assertRaises(ValueError):
                inspect_tree(app, "mac-app")

    def test_mac_manifest_requires_bundled_cocoa_platform(self):
        from release_manifest import MAC_HIDAPI_NOTICES, inspect_tree
        with tempfile.TemporaryDirectory() as temp:
            app = Path(temp) / "Prizma.app"
            executable = app / "Contents/MacOS/Prizma"
            executable.parent.mkdir(parents=True)
            executable.write_bytes(b"fixture")
            (app / "Contents/Info.plist").write_bytes(b"fixture")
            for name in MAC_HIDAPI_NOTICES:
                notice = app / name
                notice.parent.mkdir(parents=True, exist_ok=True)
                notice.write_bytes(b"synthetic notice fixture")

            plugin = app / "Contents/PlugIns/platforms/libqcocoa.dylib"
            with self.assertRaisesRegex(ValueError, "Missing package files: Contents/PlugIns/platforms/libqcocoa.dylib"):
                inspect_tree(app, "mac-app")
            plugin.parent.mkdir(parents=True)
            plugin.touch()
            with self.assertRaisesRegex(ValueError, "Empty required package file: Contents/PlugIns/platforms/libqcocoa.dylib"):
                inspect_tree(app, "mac-app")
            plugin.write_bytes(b"fixture")
            self.assertIn("Contents/PlugIns/platforms/libqcocoa.dylib", {row["path"] for row in inspect_tree(app, "mac-app")})

    def test_mac_packaged_trial_uses_cocoa_with_bounded_diagnostics(self):
        from check_mac_trial import run_trial
        from unittest.mock import patch
        with tempfile.TemporaryDirectory() as temp:
            app = Path(temp) / "Prizma.app"
            executable = app / "Contents/MacOS/Prizma"
            executable.parent.mkdir(parents=True)
            executable.write_text("#!/bin/sh\nexit 0\n")
            executable.chmod(0o755)
            with self.assertRaisesRegex(RuntimeError, "libqcocoa.dylib"):
                run_trial(app)
            plugin = app / "Contents/PlugIns/platforms/libqcocoa.dylib"
            plugin.parent.mkdir(parents=True)
            plugin.write_bytes(b"fixture")
            executable.write_text("#!/bin/sh\n"
                                  'test "$#" = 2 && test "$1" = --try && test "$2" = --check-try && '
                                  'test "$QT_QPA_PLATFORM" = cocoa && test "$QT_QUICK_BACKEND" = software && '
                                  'test -z "$QT_PLUGIN_PATH" && test -z "$QT_QPA_PLATFORM_PLUGIN_PATH" && '
                                  'test -z "$QML_IMPORT_PATH" && test -z "$DYLD_LIBRARY_PATH"\n')
            with patch.dict(os.environ, {"QT_QPA_PLATFORM":"offscreen", "QT_PLUGIN_PATH":"/fake/sdk", "QT_QPA_PLATFORM_PLUGIN_PATH":"/fake/platforms", "QML_IMPORT_PATH":"/fake/qml", "DYLD_LIBRARY_PATH":"/fake/lib"}):
                run_trial(app)
            executable.write_text("#!/bin/sh\necho synthetic-launch-failure >&2\nexit 7\n")
            with self.assertRaisesRegex(RuntimeError, "exit 7.*synthetic-launch-failure"):
                run_trial(app)
            executable.write_text("#!/bin/sh\necho synthetic-timeout >&2\nexec sleep 10\n")
            with self.assertRaisesRegex(RuntimeError, "timed out.*synthetic-timeout"):
                run_trial(app, timeout=0.3)

    def test_windows_manifest_requires_headless_trial_platform_plugin(self):
        from release_manifest import WINDOWS_REQUIRED, inspect_tree
        # Run 18 deployed only the normal platform plugin. The isolated
        # packaged --try --check-try needs the offscreen plugin as well.
        plugin = "platforms/qoffscreen.dll"
        with tempfile.TemporaryDirectory() as temp:
            stage = Path(temp)
            for name in WINDOWS_REQUIRED - {plugin}:
                path = stage / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(b"fixture")
            with self.assertRaisesRegex(ValueError, "Missing package files: platforms/qoffscreen.dll"):
                inspect_tree(stage, "windows")
            offscreen = stage / plugin
            offscreen.touch()
            with self.assertRaisesRegex(ValueError, "Empty required package file: platforms/qoffscreen.dll"):
                inspect_tree(stage, "windows")
            offscreen.write_bytes(b"fixture")
            self.assertIn(plugin, {item["path"] for item in inspect_tree(stage, "windows")})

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
            for name in ("window-profiles.json", "control.sock", "control.sock.lock"):
                private = stage / name
                private.write_text("synthetic, not personal data")
                with self.assertRaisesRegex(ValueError, "Potential private file"):
                    inspect_tree(stage, "windows")
                private.unlink()
            runtime = stage / "prizma-mcp-ABC123"
            runtime.mkdir()
            with self.assertRaisesRegex(ValueError, "Potential private file"):
                inspect_tree(stage, "windows")
            runtime.rmdir()
            (stage / "escape.dll").symlink_to("../outside.dll")
            with self.assertRaises(ValueError):
                inspect_tree(stage, "windows")

if __name__ == "__main__":
    unittest.main()

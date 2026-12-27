#!/usr/bin/env python3
"""Native --check-panels must not reuse or write a caller's temporary profile."""
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from isolated_profile import isolated_environment


def profile_files(root):
    return {p.relative_to(root).as_posix(): p.read_bytes() for p in root.rglob("*") if p.is_file()}


def main(binary):
    binary = Path(binary).resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="prizma-native-check-") as temp:
        root = Path(temp)
        env = isolated_environment(root)
        env.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", QT_QPA_PLATFORMTHEME="generic",
                   QT_FORCE_STDERR_LOGGING="1")
        # QSettings uses NativeFormat (.conf on Unix) by default; include the
        # QStandardPaths test-mode and ordinary config roots as stale fixtures.
        for directory in (root / "config" / "Prizma", root / "home/.qttest/config/Prizma"):
            directory.mkdir(parents=True, exist_ok=True)
            (directory / "PrizmaTest.conf").write_text("[notch]\nreducedMotion=false\n", encoding="utf-8")
            (directory / "Prizma.conf").write_text("[notch]\nreducedMotion=false\n", encoding="utf-8")
        before = profile_files(root)
        for mode in (["--check-panels", "--island-only"], ["--try", "--check-try"], ["--try", "--check-try", "--island-only"]):
            result = subprocess.run([str(binary), *mode], env=env, cwd=root, timeout=30, capture_output=True, text=True)
            if result.returncode:
                raise RuntimeError(result.stderr or f"native check returned {result.returncode}")
            after = profile_files(root)
            if after != before:
                changed = sorted(path for path in before.keys() | after.keys() if before.get(path) != after.get(path))
                raise RuntimeError(f"Native check changed {len(changed)} caller profile files: " + ", ".join(changed[:8]))
        print("PASS: native smoke and visual trials left ordinary and stale test preferences unchanged")


if __name__ == "__main__":
    main(sys.argv[1])

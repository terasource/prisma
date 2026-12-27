"""Exercise a deployed macOS bundle's synthetic visual trial on Cocoa.

macdeployqt intentionally deploys Cocoa, not the SDK's offscreen QPA plugin.
CTest still exercises offscreen; this check tests the actual packaged entry point.
"""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from release_manifest import MAC_COCOA_PLUGIN
EXECUTABLE = "Contents/MacOS/Prizma"
TRIAL_TIMEOUT = 30
DIAGNOSTIC_LIMIT = 16_384
SDK_ENVIRONMENT = ("QT_PLUGIN_PATH", "QT_QPA_PLATFORM_PLUGIN_PATH", "QML2_IMPORT_PATH",
                   "QML_IMPORT_PATH", "DYLD_LIBRARY_PATH", "DYLD_FRAMEWORK_PATH",
                   "DYLD_FALLBACK_LIBRARY_PATH", "DYLD_FALLBACK_FRAMEWORK_PATH")


def diagnostic_tail(log):
    # Keep startup/plugin diagnostics out of the deployed bundle and bound the
    # amount of failure output sent to CI, even with QT_DEBUG_PLUGINS enabled.
    log.seek(0, os.SEEK_END)
    log.seek(max(0, log.tell() - DIAGNOSTIC_LIMIT))
    return log.read().decode("utf-8", errors="replace").strip() or "no startup diagnostics"


def run_trial(app, timeout=TRIAL_TIMEOUT):
    app = Path(app).resolve(strict=True)
    plugin = app / MAC_COCOA_PLUGIN
    executable = app / EXECUTABLE
    for path in (plugin, executable):
        if path.is_symlink() or not path.is_file() or path.stat().st_size == 0:
            raise RuntimeError(f"Missing or empty required bundle file: {path.relative_to(app)}")
    env = dict(os.environ)
    for name in SDK_ENVIRONMENT:
        env.pop(name, None)
    env.update(QT_QPA_PLATFORM="cocoa", QT_QUICK_BACKEND="software",
               QT_FORCE_STDERR_LOGGING="1", QT_DEBUG_PLUGINS="1")
    with tempfile.TemporaryDirectory(prefix="prizma-mac-trial-") as work, tempfile.TemporaryFile() as log:
        try:
            result = subprocess.run([str(executable), "--try", "--check-try"],
                                    stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                    env=env, cwd=work, timeout=timeout, check=False)
        except subprocess.TimeoutExpired:
            # subprocess.run kills and reaps its process before raising.
            raise RuntimeError(f"Packaged Cocoa visual trial timed out: {diagnostic_tail(log)}") from None
        if result.returncode:
            raise RuntimeError(f"Packaged Cocoa visual trial failed (exit {result.returncode}): {diagnostic_tail(log)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path, help="path to the mounted Prizma.app")
    args = parser.parse_args()
    try:
        run_trial(args.app)
    except (OSError, RuntimeError) as error:
        print(error, file=sys.stderr)
        return 1
    print("Packaged macOS Cocoa visual trial PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())

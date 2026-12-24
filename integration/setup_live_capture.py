#!/usr/bin/env python3
"""Register the installed Prizma browser host and Kate launcher for this user."""

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=path.parent, delete=False) as file:
        file.write(text)
        replacement = Path(file.name)
    replacement.replace(path)


def chrome_id(key):
    digest = hashlib.sha256(base64.b64decode(key)).hexdigest()[:32]
    return digest.translate(str.maketrans("0123456789abcdef", "abcdefghijklmnop"))


def enable_kate_plugin(data):
    editor = shutil.which("kwriteconfig6")
    if not editor:
        raise SystemExit("kwriteconfig6 is required to enable the Kate plugin")
    directory = data / "kate"
    directory.mkdir(parents=True, exist_ok=True)
    for session in (directory / "anonymous.katesession", *(directory / "sessions").glob("*.katesession")):
        subprocess.run([editor, "--file", str(session), "--group", "Kate Plugins",
                        "--key", "prizma_kate", "--type", "bool", "true"], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prefix", type=Path, default=Path.home() / ".local")
    parser.add_argument("--firefox-host-dir", type=Path, default=Path.home() / ".mozilla/native-messaging-hosts")
    options = parser.parse_args()
    prefix = options.prefix.resolve()
    config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    data = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    root = prefix / "share/prizma"
    host = prefix / "bin/prizma-browser-host"
    manifest = json.loads((root / "browser/chrome/manifest.json").read_text())
    common = {"name": "app.prizma.tabs", "description": "Prizma Live Tabs",
              "path": str(host), "type": "stdio"}
    chrome = dict(common, allowed_origins=[f"chrome-extension://{chrome_id(manifest['key'])}/"])
    firefox = dict(common, allowed_extensions=["prizma-tabs@local"])
    for browser in ("google-chrome", "chromium"):
        write(config / browser / "NativeMessagingHosts/app.prizma.tabs.json", json.dumps(chrome, indent=2) + "\n")
    write(options.firefox_host_dir / "app.prizma.tabs.json", json.dumps(firefox, indent=2) + "\n")

    launcher = data / "applications/org.kde.kate.desktop"
    system_launcher = Path("/usr/share/applications/org.kde.kate.desktop")
    if system_launcher.exists():
        original = launcher.read_text() if launcher.exists() else system_launcher.read_text()
        wrapper = prefix / "bin/prizma-kate"
        # Desktop Exec requires quoting for paths containing spaces.
        executable = str(wrapper).replace("\\", "\\\\\\\\").replace('"', '\\\\"').replace("$", "\\\\$").replace("`", "\\\\`").replace("%", "%%")
        updated = re.sub(r"^Exec=(?:/usr/bin/)?kate(?=\s|$)", lambda _: f'Exec="{executable}"', original, flags=re.MULTILINE)
        if updated != original:
            write(launcher, updated)
        enable_kate_plugin(data)
    print("Prizma native browser hosts and Kate launcher are registered")


if __name__ == "__main__":
    main()

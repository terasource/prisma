#!/usr/bin/env python3
"""Validate staged Prizma outputs, then inventory file SHA-256 and byte counts.

This does not scan file contents for secrets, authenticate a publisher or prove
license compliance. It only inspects the explicitly supplied package tree.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import stat
import sys

# Exact source-reviewed notice bytes; separate from the project license or
# any unbundled Qt/KDE system package. These files are Linux-only.
LINUX_KDE_PROTOCOL_NOTICES = {
    "share/licenses/prizma/kde-wayland-protocols/ATTRIBUTIONS.txt":
        "24326604b71771fc87cd5c85cffdef52e8385e0effc77fa3a9bca52c2dad4eda",
    "share/licenses/prizma/kde-wayland-protocols/LGPL-2.1-or-later.txt":
        "1ccf09bf2f598308df4bed9cd8e9657dc5cd0973d2800318f2e241486e2edf3f",
    "share/licenses/prizma/kde-wayland-protocols/MIT-CMU.txt":
        "577bcdce29392adc2d1eb2233d999589e2950bd0ea5aa5e6525568794571fead",
}

LINUX_FILES = frozenset({
    "bin/prizma-preview", "bin/prizma-build-status", "bin/prizma-browser-host",
    "bin/prizma-prompt-hook", "bin/prizma-kate", "bin/prizma-local-mcp",
    "share/applications/prizma-preview.desktop",
    "share/prizma/qt-plugins/kf6/ktexteditor/prizma_kate.so",
    "share/prizma/blender/prizma_render.py",
    "share/prizma/browser/chrome/background.js", "share/prizma/browser/chrome/manifest.json",
    "share/prizma/browser/firefox/background.js", "share/prizma/browser/firefox/manifest.json",
    "share/plasma/plasmoids/app.prizma.panelbridge/contents/ui/main.qml",
    "share/plasma/plasmoids/app.prizma.panelbridge/metadata.json",
}) | frozenset(LINUX_KDE_PROTOCOL_NOTICES)
HIDAPI_NOTICE_NAMES = frozenset({"LICENSE.txt", "LICENSE-bsd.txt", "LICENSE-gpl3.txt", "LICENSE-orig.txt"})
WINDOWS_HIDAPI_NOTICES = frozenset(f"licenses/hidapi/{name}" for name in HIDAPI_NOTICE_NAMES)
MAC_HIDAPI_NOTICES = frozenset(f"Contents/Resources/licenses/hidapi/{name}" for name in HIDAPI_NOTICE_NAMES)
WINDOWS_REQUIRED = frozenset({
    "Prizma.exe", "Qt6Core.dll", "Qt6Gui.dll", "Qt6Qml.dll", "Qt6Quick.dll", "platforms/qwindows.dll",
    "platforms/qoffscreen.dll",
}) | WINDOWS_HIDAPI_NOTICES
MAC_COCOA_PLUGIN = "Contents/PlugIns/platforms/libqcocoa.dylib"
REQUIRED = {
    "linux": LINUX_FILES,
    "windows": WINDOWS_REQUIRED,
    "mac-app": frozenset({"Contents/Info.plist", "Contents/MacOS/Prizma", MAC_COCOA_PLUGIN}) | MAC_HIDAPI_NOTICES,
    "mac-dmg": frozenset({"Prizma.dmg"}),
}
# Catch common accidental profile, key and checkout files by path only.
_PRIVATE_NAMES = frozenset({".git", ".ssh", ".gnupg", ".codex", ".claude", ".gemini", ".t3", ".kube",
                           "credentials.json", "auth.json", "notes.json", "prizma.conf", "panel.lock",
                           "window-profiles.json", "control.sock", "control.sock.lock",
                           "id_rsa", "id_ed25519", "cookies", "cookies.sqlite", "login data", "prizma-check.log"})
_PRIVATE_SUFFIXES = frozenset({".p12", ".pfx", ".key"})


def private_name(name):
    path = Path(name)
    case = name.casefold()
    return case in _PRIVATE_NAMES or case == ".env" or case.startswith(".env.") or case.startswith("prizma-mcp-") or path.suffix.casefold() in _PRIVATE_SUFFIXES


def digest(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def inspect_tree(root, kind):
    """Return deterministic metadata, fail closed on missing/extra unsafe paths."""
    root = Path(root)
    if root.is_symlink() or not root.is_dir():
        raise ValueError("Package root must be a real directory")
    root = root.resolve(strict=True)
    entries = []
    present = set()
    expected = REQUIRED[kind]
    allowed_directories = {p.as_posix() for file in expected for p in Path(file).parents if p != Path(".")}

    def visit(parent):
        for path in sorted(parent.iterdir()):
            relative = path.relative_to(root).as_posix()
            if private_name(path.name):
                raise ValueError(f"Potential private file in release: {relative}")
            info = path.lstat()
            if stat.S_ISLNK(info.st_mode):
                # Framework bundle symlinks are normal on macOS, but cannot
                # point outside the selected app or leave a dangling reference.
                if kind != "mac-app" or relative in expected or os.path.isabs(os.readlink(path)):
                    raise ValueError(f"Unexpected symbolic link: {relative}")
                try:
                    lexical = Path(os.path.abspath(path.parent / os.readlink(path)))
                    lexical.relative_to(root)
                    target = path.resolve(strict=True)
                    target.relative_to(root)
                except (ValueError, OSError, RuntimeError):
                    raise ValueError(f"Unsafe bundle link: {relative}") from None
                entries.append({"path": relative, "link": os.readlink(path)})
                present.add(relative)
            elif stat.S_ISDIR(info.st_mode):
                if kind in ("linux", "mac-dmg") and relative not in allowed_directories:
                    raise ValueError(f"Unexpected package directory: {relative}")
                visit(path)
            elif stat.S_ISREG(info.st_mode):
                if info.st_size == 0 and relative in expected:
                    raise ValueError(f"Empty required package file: {relative}")
                if kind == "linux" and relative.startswith("bin/") and not info.st_mode & 0o111:
                    raise ValueError(f"Missing executable permission: {relative}")
                sha256 = digest(path)
                if kind == "linux" and relative in LINUX_KDE_PROTOCOL_NOTICES and sha256 != LINUX_KDE_PROTOCOL_NOTICES[relative]:
                    raise ValueError(f"Notice digest mismatch: {relative}")
                entries.append({"path": relative, "bytes": info.st_size, "sha256": sha256})
                present.add(relative)
            else:
                raise ValueError(f"Unsupported file type: {relative}")

    visit(root)
    if missing := expected - present:
        raise ValueError("Missing package files: " + ", ".join(sorted(missing)))
    if kind in ("linux", "mac-dmg") and present != expected:
        raise ValueError("Unexpected package files: " + ", ".join(sorted(present - expected)))
    return sorted(entries, key=lambda entry: entry["path"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=REQUIRED)
    parser.add_argument("root", type=Path, help="staged install or unpacked artifact directory")
    parser.add_argument("--manifest", type=Path, help="write sorted inventory after successful validation")
    args = parser.parse_args()
    try:
        entries = inspect_tree(args.root, args.kind)
        if args.manifest:
            # Output may be beside the release assets, but cannot silently
            # replace an inventoried file or include itself in the inventory.
            target = args.manifest.resolve()
            root = args.root.resolve()
            if target.is_relative_to(root) and target.relative_to(root).as_posix() in {row["path"] for row in entries}:
                raise ValueError("Manifest path would overwrite an artifact")
            if args.manifest.exists() or args.manifest.is_symlink():
                raise ValueError("Manifest already exists; choose a new output path")
            with args.manifest.open("x", encoding="utf-8") as sink:
                json.dump({"format": 1, "platform": args.kind, "files": entries}, sink, indent=2, ensure_ascii=False)
                sink.write("\n")
        print(f"Validated {args.kind}: {len(entries)} package entries")
    except (ValueError, OSError, RuntimeError) as error:
        print(f"Package validation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

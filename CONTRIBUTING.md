# Contributing to Prizma

Prizma is a Qt/C++ desktop companion with shared QML design components and platform-specific desktop services. The goal is KDE/Wayland and Windows dock + island, and an island on macOS; do not imply features work on all three until the corresponding API and test are implemented. The project license and distribution permissions are still to be finalized by the maintainer. Please do not redistribute builds or presume a license from this document.

## First contribution

- Start with [community theme packs](docs/THEME_PACKS.md) or one small issue in the [reference parity roadmap](docs/REFERANS_PARITE.md). New modules should use the common `Look.qml` colors, spacing, typography and motion tokens.
- Keep platform-specific calls behind the appropriate C++ boundary. Show a clear unsupported state, not invented device or account data. Do not use broad accessibility, capture or notification permissions unless the feature needs them and the user enables it.
- Keep screenshots and fixtures synthetic. Never commit notification text, real credentials, user logs, account identifiers, files from a home directory, binaries or generated build trees.
- Include a concise before/after description, screenshots if the UI changes, actual tests and platform limitations. Avoid wholesale refactors, vendor code or assets without attribution and redistribution rights.

## Test without touching your running desktop

See [README.md](README.md) for prerequisites and `scripts/verify-local.sh`. Linux checks build the real KDE backend, use separate offscreen profiles and D-Bus sessions, and stage installation in a temporary directory. For shared native panel layout tests without platform hardware:

```sh
cmake -S . -B build-native -G Ninja -DPRIZMA_NATIVE_PREVIEW=ON
cmake --build build-native --parallel 2
ctest --test-dir build-native --output-on-failure
```

On Windows and macOS, run the native build command in the README on that OS, then verify the deployment artifact. Distinguish shared UI simulation from true hardware, window/taskbar, privacy and display tests. Headless CI does not prove those integrations; physical tests must be opted in and not operate on personal windows or data.

## Review gates

The Linux and native GitHub Actions jobs run on pull requests and `main`. They have read-only repository permissions, no release credentials, and do not publish anything. Native preview packages can be built with a manual workflow. They are unsigned artifacts, not user-ready signed releases. Package validation checks known deployment layout and risky filenames, then generates a SHA-256 file inventory; it does not substitute for secret scanning, signing, legal license review or dependency provenance review.

See [release checklist](docs/RELEASE_CHECKLIST.md) and [security reporting](SECURITY.md).

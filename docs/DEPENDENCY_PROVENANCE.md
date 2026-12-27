# Direct dependency provenance (release preparation)

Baseline: source revision `3e244da`, inspected 27 December 2026.
This is a source/build inventory, not an SBOM of a shipped artifact, a legal
review, a selected project license or permission to distribute. The
[asset inventory](ASSET_PROVENANCE.md) and
[release checklist](RELEASE_CHECKLIST.md) remain separate release gates.

## Build and distribution boundaries

| Dependency | Where used | Distribution / version evidence |
| --- | --- | --- |
| Qt 6.8+ (KDE and native) | `Quick`, `QuickControls2`, `Concurrent`, `Network`, `Multimedia` | Both [CMake build paths](../CMakeLists.txt); Arch system packages; native deployment bundles selected Qt SDK libraries/plugins/QML. |
| Additional KDE Qt modules | `DBus`, `WebSockets`, `WaylandClient`, `Sql` | [KDE target](../CMakeLists.txt); Arch qt6-base, qt6-websockets, qt6-declarative; Qt Wayland client library is supplied by qt6-base on the inspected local version. No Qt Wayland Compositor module is explicitly linked. |
| Additional native Qt modules | `Svg`, `Widgets` | [Native target](../src/native/platform.cmake), plus shared UI imports of QtCore, QtQuick, Controls, Dialogs, Layouts, Shapes, Window and QtMultimedia. KDE-specific `PhoneShortcuts.qml` imports org.kde.kdeconnect and is excluded in native build. |
| Optional QtPdf | `Qt6::Pdf`; `PRIZMA_STASH_PDF=ON` and an available module | Default OFF in package and CI; local `libQt6Pdf.so` owned by qt6-webengine, also CI's optional install. [Qt Pdf documentation](https://doc.qt.io/qtpdf/qtpdf-index.html) identifies PDFium; enabling changes the dependency/notice inventory. |
| KDE libraries | LayerShellQt::Interface, PW::KWorkspace (LibKWorkspace), KF6::ConfigCore, CoreAddons, WindowSystem (>=6.19), GlobalAccel, IdleTime, GuiAddons, Archive, IconThemes; separate Kate module links KF6::TextEditor, CoreAddons, Qt6::DBus | [KDE CMake](../CMakeLists.txt); [Arch recipe](../packaging/arch/PKGBUILD) requires layer-shell-qt, kwin, plasma-workspace and the corresponding KF6 packages; ktexteditor is both a build dependency and optional Kate integration. These are not native Qt-only dependencies. |
| Linux GIO, Wayland, LZ4 | pkg-config imported targets gio-unix-2.0, wayland-client, liblz4 | Linux links against system glib2, wayland, lz4. Local package metadata and upstream library evidence below. |
| Linux runtime services | KWin/Plasma, libpulse (`parec`), Python 3, Inter font, Qt multimedia FFmpeg backend | Required by the Arch recipe; `parec` is an external process, not a direct PulseAudio link. QML font family is Inter Variable, no tracked font binary found. |
| Windows SDK / OS libraries | user32, ole32, oleaut32, wbemuuid, shell32, dwmapi, dxva2, windowsapp, psapi, advapi32 | Native CMake links against the SDK. Audit actual deployment/redistributables separately. |
| macOS system frameworks | CoreGraphics, CoreWLAN, UserNotifications, ServiceManagement, AppKit, IOKit, CoreAudio; helper also CoreDisplay and Foundation | Native CMake uses OS frameworks, not an assertion that they are separately redistributed. |
| Native HIDAPI | `FetchContent` for Windows/macOS, tag `hidapi-0.15.0`, hash `5d84dec684c27b97b921d2f3b73218cb773cf4ea915caee317ac8fc73cef8136`; builds with `BUILD_SHARED_LIBS OFF` and links `hidapi` into the executable | [Native CMake](../src/native/platform.cmake), [pinned upstream license](https://github.com/libusb/hidapi/blob/hidapi-0.15.0/LICENSE.txt). Upstream lists GPLv3, BSD-style and original HIDAPI alternatives. CMake copies the exact four upstream license files from the fetched source; native packaging and manifest require their presence. **Record selected dependency terms and verify the corresponding notices in the actual native artifact before release.** |
| Apple Silicon m1ddc | `PRIZMA_MAC_DDC=ON` (default, arm64 only); helper source commit `13d3c78010cf0d6e04cbfd5875cf55c2eaa2d5c7`, hash `1f2740682580ff4403fa38e3140ea7fa624e9292d44eacbdaa1508a12eae589a` | [Native CMake](../src/native/platform.cmake) builds and copies m1ddc into the app and its MIT [pinned license](https://github.com/waydabber/m1ddc/blob/13d3c78010cf0d6e04cbfd5875cf55c2eaa2d5c7/LICENSE) to `Contents/Resources/m1ddc-LICENSE.txt`. [Native CI](../.github/workflows/native.yml) checks the notice and runs helper usage on ARM64. No actual Mac artifact was inspected here. |

KDE builds use C++17, native C++20 / Objective-C++ on Apple. CMake 3.22+,
compiler, Ninja, pkgconf and Qt tools are build tooling. Tests add Qt Test,
Python/PySide6, Node.js, fd, D-Bus, KWin and optional tools detailed in
[Linux workflow](../.github/workflows/linux.yml) and [README](../README.md).
CI's native SDK is Qt 6.9.3, with Windows MSVC and macOS toolchains; the local
system versions below are not its binary inventory. Qt-only Linux preview does
not fetch native HIDAPI or m1ddc. Qt's own multimedia, QML and other plugin
dependencies can be transitive; review actual deployed components rather than
assuming this direct list contains all of them.

## License metadata observed (not a license choice)

Source of the following package metadata: read-only local `pacman -Qi`,
`pacman -Qo` and existing `/usr/share/licenses` files. This records the
installed package reports, not per-file SPDX expressions or a guarantee of
other distributions' terms.

| Package or library group | Observed metadata / upstream evidence |
| --- | --- |
| qt6-base 6.12.1-2; qt6-declarative, qt6-multimedia, qt6-multimedia-ffmpeg, qt6-websockets and qt6-svg 6.12.1; qt6-webengine 6.140.1-1 | Package fields list GPL-3.0-only, LGPL-3.0-only, LicenseRef-Qt-Commercial, Qt-GPL-exception-1.0. Local `/usr/share/licenses/qt6-base/` contains these plus third-party notices. [Qt licensing](https://doc.qt.io/qt-6/licensing.html) distinguishes modules/tools and provides upstream third-party/SBOM references. Check the SDK version and exact components actually distributed; do not extrapolate to all Qt modules. |
| layer-shell-qt 6.8.4 | GPL-2.0-or-later and LGPL-2.0-or-later in package metadata. |
| kwin, plasma-workspace 6.8.4 | LGPL-2.0-or-later in package metadata. |
| karchive, kiconthemes, kconfig, kcoreaddons, kglobalaccel, kguiaddons, kidletime, kwindowsystem, ktexteditor 6.33.0 | LGPL-2.0-only and LGPL-3.0-only in package metadata; review library/file-specific notices. |
| glib2 2.90.3; wayland 1.26.0; libpulse 17.0+r134 | LGPL-2.1-or-later; MIT (local `/usr/share/licenses/wayland/COPYING`); LGPL-2.1-or-later respectively. |
| LZ4 1.11.1 | Local whole-package field says GPL-2.0-or-later; the linked `liblz4.so` belongs to this package. Pinned upstream [library-specific license](https://github.com/lz4/lz4/blob/v1.11.1/lib/LICENSE) states BSD-2-Clause-style terms. Reconcile package vs library and exact source when preparing notices; do not apply the package-wide GPL field to the library by inference. |
| Python 3.14.10; fd 10.5.2; Node.js locally 20.20.2 (nodejs-lts-iron-bin) | PSF-2.0; MIT OR Apache-2.0 (local `/usr/share/licenses/fd/LICENSE-MIT`); MIT package field respectively. Node builds include their own third-party notices; Linux CI uses nodejs-lts-jod, not the inspected local package. |
| Inter font | [Upstream OFL-1.1](https://github.com/rsms/inter/blob/master/LICENSE.txt); recipe uses system `inter-font`, not a tracked font file. Check exact font if a future release embeds one. CI uses ttf-dejavu only as test environment font. |

## Packaged scripts and optional external integrations

Linux installation rules package the following repository files (not an
authorization to distribute their source). Python scripts below use standard
library imports; the Blender add-on additionally uses Blender's host API. The
MCP helper uses Node built-ins (`node:net`, `node:crypto`, `node:util`); no
npm package manifest/dependency lockfile was found for it.

| Installed item | Actual source / runtime boundary |
| --- | --- |
| `prizma-browser-host`, `prizma-prompt-hook`, `prizma-build-status` | [browser_host.py](../integration/browser_host.py), [prompt_hook.py](../integration/prompt_hook.py), [prizma_build_status.py](../integration/prizma_build_status.py), Python 3 |
| `prizma-local-mcp` | [local-agent-mcp.js](../scripts/local-agent-mcp.js), optional Node.js >=18; supplied only in Linux package; no network bridge auto-enablement implied |
| `prizma-kate` and `prizma_kate.so` | [Kate integration](../integration/kate/), external Kate runtime if chosen |
| Browser `background.js` / Chrome+Firefox manifests, Blender hook, Plasma panel bridge | [integration](../integration/), installed source/config; external browser, Blender or Plasma host, not bundled host binaries |
| Embedded resources | QML/assets, KWin script, Godot plugin, switcher, compiled wallpapers and Blender integration embedded by CMake. Native resources exclude KDE-only phone shortcuts and macOS dock resources per CMake. |

Arch `optdepends` and source executable lookups identify external runtime
programs. They are not copied by the Linux install rules:

- File search: fd/fdfind; runtime optional, required for the real file-search test.
- Screen tools: Spectacle, Tesseract and Turkish/English recognition data; zbar,
  qrencode, gpu-screen-recorder, FFmpeg; dictation uses whisper-cli, pw-record,
  optional FFmpeg, and an available model. Model/trained-data terms are separate
  and not verified here.
- KDE/desktop: plasma-desktop emoji metadata, UPower, KDE Connect, Kate,
  Konsole, systemsettings; optionally Godot, OBS, Blender and Chrome/Firefox
  installed independently. No provider account or commercial app is bundled.
- System/diagnostics: pacman-contrib (checkupdates, paccache), paru/yay,
  pacman/flatpak/pkexec/systemd-run, WirePlumber (wpctl), NetworkManager (nmcli),
  bluetoothctl, brightnessctl, powerprofilesctl, alsactl/amixer/arecord,
  translate-shell (trans), NVIDIA tooling, other detected system services.
  These are source-discovered integrations, not a new requirement on every
  platform. Optional data/tools absent from the inspected package database
  remain unverified.

Representative local optional-package fields: Spectacle / pacman-contrib /
UPower / KDE Connect GPL-2.0-or-later; gpu-screen-recorder / FFmpeg
GPL-3.0-only; zbar LGPL-2.1-or-later; qrencode package reports GPL (version
not specified); Tesseract reports APACHE (version not specified); WirePlumber
MIT; ALSA utils GPL-2.0-or-later; translate-shell Unlicense; OBS GPL-2.0-only.
These are external programs and versions can differ. Record exact license and
notices if any are ever redistributed, rather than inserting them into a
Prizma notice merely because a feature can invoke them.

## Unresolved release items

- **HIDAPI notice:** CMake stages `LICENSE.txt`, `LICENSE-bsd.txt`,
  `LICENSE-gpl3.txt` and `LICENSE-orig.txt` unchanged from the pinned source.
  Windows output carries `licenses/hidapi/`; macOS bundle carries
  `Contents/Resources/licenses/hidapi/`. The native release validators require
  each as a nonempty regular file. Source and synthetic fixture checks are not
  a real native artifact verification, nor a choice of licensing alternative.
  Review the actual artifact, notice bytes and selected dependency terms.
- **KDE protocol provenance:** `src/protocols/fake-input.xml` and
  `kde-output-order-v1.xml` are tracked abbreviated wire descriptions with
  no SPDX/copyright header and used by `qt_generate_wayland_protocol_client_sources`.
  Upstream [fake-input protocol](https://github.com/KDE/plasma-wayland-protocols/blob/master/src/protocols/fake-input.xml)
  lists LGPL-2.1-or-later; upstream
  [output-order protocol](https://github.com/KDE/plasma-wayland-protocols/blob/master/src/protocols/kde-output-order-v1.xml)
  lists MIT-CMU. They are references, not proof of the tracked files' origin.
  Confirm exact upstream revision/derivation and preserve appropriate notices
  or document independent source provenance before publishing generated bindings.
- **Qt deployment:** `windeployqt` and `macdeployqt` package actual SDK
  libraries, QML plugins and multimedia/transitive dependencies. Capture their
  exact versions, notices, sources and selected licensing path; optional QtPdf
  requires its own dependency review. Inspect SDK/redistributable and plugin
  manifests and native link map, not just the source package. Linux install
  manifests validate files but do not prove license compatibility.
- **Project and media:** project license, contributor rights, logo/image/shader
  origins and permitted distribution remain open; see [assets](ASSET_PROVENANCE.md).
  The Arch `LicenseRef-custom` placeholder has not been changed.
- **Release artifact:** the actual platform manifest and vendor notices, source
  provenance/secret-history audit, licenses and authorization are still required
  before public distribution. No artifact was built, downloaded or published
  for this inventory. Only official metadata pages, tracked paths and local
  package metadata were inspected.

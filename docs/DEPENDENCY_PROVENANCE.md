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

## KDE protocol declarations (pinned source comparison)

Both tracked XML files are abbreviated interface definitions used by
`qt_generate_wayland_protocol_client_sources`. The earliest project commits
containing them (`0af7eef` for output order, `1d348be` for fake input) did not
record the upstream revision. The following audited source reference matches
the complete declared interfaces, not merely similar protocol names.

KDE's official [plasma-wayland-protocols v1.10.0 tag](https://github.com/KDE/plasma-wayland-protocols/tree/v1.10.0)
resolves to commit `78fc6ee77334a147986f01c6d3c6e1b99af1a333` (annotated
tag object `044d3ed5a9749903ceda8cd00fc3d17dc036b4fa`). XML comparison against
the immutable commit confirmed the following:

| Tracked declaration | Pinned KDE source, exact structural match and original notice |
| --- | --- |
| [fake-input.xml](../src/protocols/fake-input.xml) | [Official source](https://github.com/KDE/plasma-wayland-protocols/blob/78fc6ee77334a147986f01c6d3c6e1b99af1a333/src/protocols/fake-input.xml): interface v4, all 11 requests in the same order (opcodes 0–10), all 19 argument names/types and since attributes match. Original notice: 2015 Martin Gräßlin, LGPL-2.1-or-later ([license text](https://github.com/KDE/plasma-wayland-protocols/blob/78fc6ee77334a147986f01c6d3c6e1b99af1a333/LICENSES/LGPL-2.1-or-later.txt)). Source SHA-256 `1013d2b9fae5cdfbb260a1519ae23b9a9f942c4ac2e4b5cd0a7a105a7ff701a2`. |
| [kde-output-order-v1.xml](../src/protocols/kde-output-order-v1.xml) | [Official source](https://github.com/KDE/plasma-wayland-protocols/blob/78fc6ee77334a147986f01c6d3c6e1b99af1a333/src/protocols/kde-output-order-v1.xml): interface v1, both events in the same order and one destructor request, sole argument name/type and request metadata match. Original notice: 2022 Xaver Hugl, MIT-CMU ([license text](https://github.com/KDE/plasma-wayland-protocols/blob/78fc6ee77334a147986f01c6d3c6e1b99af1a333/LICENSES/MIT-CMU.txt)). Source SHA-256 `0fc3b640c6408195547564b73ed95e75c1520f39acf7fa068897dd7c132826b4`. |

The original upstream copyright/SPDX metadata for these matching declarations
is now retained in their standard XML `copyright` elements. Local descriptive
comments remain unchanged. The audited reference is a verified matching
revision, not an assertion that the original project author specifically
fetched that tag.

Reproducibility check: parse the protocol name, interface attributes, ordered
request/event names and attributes, and each argument's attributes (except
documentation-only summary) from both XML files and their pinned sources. Each
complete declaration matches. Generate temporary client-header and private-code
outputs using `wayland-scanner`, and client-header and client-code outputs using
`qtwaylandscanner`, from both the pre-notice and current XML. All eight generated
outputs were identical outside comments; the standard Wayland scanner carries
the restored notice into generated files. The inspected Qt-specific wrapper
generator does not copy the notice, so the Linux install rules now stage the
upstream attributions and full license texts separately. No release artifact
is implied by the scanner comparison.

The three narrowly scoped notice files are tracked under
[packaging/kde-protocol-notices](../packaging/kde-protocol-notices/), and install
under `share/licenses/prizma/kde-wayland-protocols/`. The two upstream license
texts are byte-for-byte copies from the immutable KDE revision verified above;
the exact blob IDs were checked against the pinned upstream Git tree, as well
as SHA-256 and byte length. The attribution text maps original copyright/SPDX
notices to the two declarations; it is local explanatory material, not an
upstream license text. MIT-CMU's upstream template is retained unchanged with
its declaration-specific copyright in the accompanying attribution.

| Staged notice | Bytes | SHA-256 | Upstream Git blob |
| --- | ---: | --- | --- |
| `LGPL-2.1-or-later.txt` | 25906 | `1ccf09bf2f598308df4bed9cd8e9657dc5cd0973d2800318f2e241486e2edf3f` | `04bb156e77d5714dc2ee29bd0a37f16532ec741c` |
| `MIT-CMU.txt` | 1143 | `577bcdce29392adc2d1eb2233d999589e2950bd0ea5aa5e6525568794571fead` | `81c351b2ef2ed08b1d162852103519dd45f23d0f` |
| `ATTRIBUTIONS.txt` | Local | `24326604b71771fc87cd5c85cffdef52e8385e0effc77fa3a9bca52c2dad4eda` | Not an upstream blob |

The Linux-only CMake component `kde-protocol-notices` stages exactly these
three files; a temporary `DESTDIR` component-only install confirmed all
three hashes and byte equality without building an executable or touching
a system install. The normal Arch recipe continues to run its strict staged
manifest check, which now requires all three exact paths and SHA-256 values,
rejecting modified, missing, empty or linked notices. The source fixture
checks both upstream hashes and exact declaration attributions, without
network access. Native packages do not include these two KDE protocol notices
because their native build does not compile the declarations. A complete
Linux artifact still requires verification and the separate distribution
review; no project license or dependency license compatibility is selected
by this step.

## Unresolved release items

- **HIDAPI notice:** CMake stages `LICENSE.txt`, `LICENSE-bsd.txt`,
  `LICENSE-gpl3.txt` and `LICENSE-orig.txt` unchanged from the pinned source.
  Windows output carries `licenses/hidapi/`; macOS bundle carries
  `Contents/Resources/licenses/hidapi/`. The native release validators require
  each as a nonempty regular file. Source and synthetic fixture checks are not
  a real native artifact verification, nor a choice of licensing alternative.
  Review the actual artifact, notice bytes and selected dependency terms.
- **KDE protocol distribution:** exact matching declarations, original
  attributions and complete matching upstream license text copies are now
  tracked and wired into the Linux install/strict staged manifest above.
  Before publishing source or generated bindings, verify the complete
  artifact and review applicable obligations, including the treatment of
  generated bindings. The historical download revision is unrecorded and
  project licensing remains undecided.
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
  before public distribution. No full artifact was built, downloaded or published
  for this inventory. Official metadata pages, pinned upstream protocol
  source and license bytes, tracked paths and local package metadata were
  inspected; temporary scanner output and notice-only staging were used for
  separate source and path verification.

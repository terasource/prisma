# Prisma

> **Experimental Linux shell host:** [Hyprland/Sway Wayland, XFCE/Cinnamon/GNOME Xorg instructions](docs/LINUX_SHELL_PREVIEW.md). The KDE host remains separate. Real compositor acceptance is pending.

Default search shortcut: **Meta + Shift + K**; Ctrl+Space stays available to other apps. Existing KDE bindings are preserved. Legacy package, executable and settings identifiers remain `Prizma`/`prizma` for compatibility.

A compact desktop companion for windows, workspaces, media and daily utilities. Built with Qt Quick/QML and C++, with a shared design system and platform-specific backends.

[🇹🇷 Türkçe](README.md) · [Roadmap](TODO.md) · [Contributing](CONTRIBUTING.md) · [Theme packs](docs/THEME_PACKS.md)

<p align="center">
  <img src="docs/media/structural-gallery-dark.png" alt="Dark structural theme gallery" width="430" />
  <img src="docs/media/media-cover-tinted.png" alt="Compact cover-tinted media player" width="430" />
</p>
<p align="center">
  <img src="docs/media/controls-local-rings-light.png" alt="Light quick controls with ring sliders" width="350" />
  <img src="docs/media/compact-navigation.png" alt="Compact navigation capsule" width="350" />
</p>

<p align="center">
  <img src="docs/media/today-placement-review.png" alt="Explicit before/after preview of the Today column" width="430" />
  <img src="docs/media/settings-navigation-search.png" alt="Bilingual settings navigation without changing preferences" width="430" />
</p>

<p align="center">
  <img src="docs/media/first-use-theme.png" alt="First-use guide with explicit theme preview and apply" width="430" />
  <img src="docs/media/stash-batch-selection.png" alt="Multi-file clipboard reference selection" width="430" />
</p>

<p align="center">
  <img src="docs/media/theme-catalog-comparison.png" alt="Offline local theme comparison before explicit install" width="430" />
  <img src="docs/media/declarative-widget-cards.png" alt="Declarative clock and focus widget cards" width="430" />
</p>

<p align="center">
  <img src="docs/media/today-seven-day-agenda.png" alt="Synthetic Today rail: explicit seven-day agenda" width="215" />
  <img src="docs/media/today-compact-network.png" alt="Synthetic compact Today rail: opted-in measured network-rate example" width="215" />
</p>
<p align="center"><em>Today: the next seven days, and compact cards with sample network values. Optional readings depend on an available, valid local source and the user's opt-in.</em></p>

<p align="center">
  <img src="docs/media/board-reference-grid.png" alt="Synthetic reference board: independent group grid and list views" width="430" />
  <img src="docs/media/dock-output-layout.png" alt="Synthetic offscreen output's independent dock scale, spacing, alignment, edge and group order" width="430" />
</p>
<p align="center"><em>Reference board (a normal Prizma window) and per-output dock appearance editor. Connector DP-1 here is a synthetic Qt screen.</em></p>

*Screenshots from isolated Linux UI fixtures using fictional data, not real accounts, physical displays, or native hardware. New views are cropped only to the relevant UI; see [capture provenance and reproduction](docs/VISUAL_GALLERY.md). Work in progress.*

## What it does

- **Workspace:** project profiles, window search, layout history, explicit restore and selected-window tiling on KDE. A separate draggable groups board organizes references without moving original files, with per-group list/grid, hide/restore and geometry; opted-in folder suggestions are reviewed before applying, with separately confirmed automatic reference-only rules and guarded undo.
- **Dock and island:** configurable readings and tabs, adaptive overflow, compact media controls, timers and notifications.
- **Appearance:** a shared token-based design system, structural theme previews, ring/bar controls, glass and optional wallpaper accents, reduced motion.
- **Personal tools:** typed clipboard history, temporary file stash with explicit bounded image previews and selectable reference batches, local calendar import with supported recurrence exceptions, searchable tagged notes, screenshot editor, configurable Today rail with day/week agenda, compact density, optional valid local readings and existing focus controls, and mail notification activity. Optional first-page PDF preview is built with `-DPRIZMA_STASH_PDF=ON` and requires QtPdf at runtime. Settings search navigates to controls without changing them.
- **AI workflow:** optional local multi-account quota and agent-status feeds, credential-free HTTPS quota source and freshness checks. KDE offers optional session-only local MCP built-in-theme, Today placement and new-file rule preparation; only explicit local actions change a preference or start monitoring. Completed AI replies in local history can be snoozed or explicitly marked read in the current Prizma session, without hiding approvals or system notifications or changing provider/OS read state. Build/test cards can separate running and last results for explicitly recorded project runs. No generic agent action or approval execution.
- **Themes and widget packs:** data-only portable themes, offline example catalog, explicit preview/install and validation. Widget manifests can present existing CPU/RAM/battery, clock and focus data; no executable plugin scripts or new data providers.

## Platform status

| Platform | Surface | Status |
|---|---|---|
| KDE Plasma / Wayland | Top island and dock | Primary development platform; native KDE backend |
| Windows x64 | Top island and dock | Preview; keeps Windows taskbar intact |
| macOS | Top island only | Preview; keeps system Dock and menu bar intact |
| Other Linux environments / X11 | — | Qt-only visual preview is available; compositor integration is not claimed. The KDE host refuses unsupported sessions before loading desktop integrations. |

Cross-platform parity and real Windows/macOS hardware validation are ongoing. See the [platform capability matrix](docs/PLATFORM_SUPPORT.md) and [implementation and test status](docs/REFERANS_PARITE.md), not just the visual previews.

## Build and try

Get Qt 6.8+, Qt Quick Controls, Qt Multimedia, Qt SVG, CMake and Ninja. KDE builds also require the dependencies listed in [CMakeLists.txt](CMakeLists.txt).

```sh
cmake -S . -B build -G Ninja
cmake --build build --parallel 2
ctest --test-dir build --output-on-failure
```

For a Qt-only Linux preview (without real desktop integrations; this build automatically opens the visual-only trial when launched without flags):

```sh
cmake -S . -B build-native -G Ninja -DPRIZMA_NATIVE_PREVIEW=ON
cmake --build build-native --parallel 2
build-native/prizma-preview --try
```

`--try` uses synthetic data in a separate window, does not control devices, open apps, or save settings. The **Desktop groups** button opens a synthetic board and Today rail, not your desktop files. On Linux, a Qt-only build without flags also opens this safe trial; the KDE-specific host does not initialize desktop services under unsupported compositors. Native build and recovery details are in the [Turkish README](README.md). Avoid heavy builds on a system running games; use `--parallel 1` when necessary.

## Contribute a theme

Create a pack from Appearance, or start from the examples. Packs are validated against [the schema](docs/prizma-theme.schema.json) and the runtime's token constraints. Before submitting your own pack:

```sh
node scripts/validate-theme-pack.js --all
```

See [theme documentation](docs/THEME_PACKS.md) for metadata, contrast, previews and the format. Theme packs cannot run code or modify OS preferences.

## Development and release

The project is being prepared for a public open-source release. The project license, asset/dependency audit and verified native release assets are still pending; no license or binary publication is implied by this README. See [contribution notes](CONTRIBUTING.md), [security](SECURITY.md), [release checklist](docs/RELEASE_CHECKLIST.md), and [performance measurements](docs/PERFORMANCE.md).

Local exact phrases such as `Move dock clock left` or `Move dock clock right` open a global dock-group review. Only the clock crosses the apps group; other relative order and per-output overrides remain intact. Apply and Undo are local user actions, not MCP commands.

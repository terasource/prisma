# Prisma Linux shell preview (Hyprland first)

This is an independent Qt Quick host, not a flag that enables KDE services under
a different compositor. The established KDE Plasma/Wayland target and package
remain unchanged. The first experimental host is Hyprland on **native Wayland**.
The additional [Sway and X11 desktop backends](LINUX_SHELL_PREVIEW.md) share
this executable; GNOME Wayland requires a different integration path and currently
opens only a visual trial.

## Build in a separate directory

On Arch/CachyOS, this target uses Qt 6.8+ (Qt Quick/Controls, Network, DBus,
Multimedia, Svg, Widgets), LayerShellQt with its Wayland shell plugin,
Wayland client, GLib/GIO, CMake, Ninja and a C++20 compiler. Install the normal
distribution packages for these libraries if missing. Optional WirePlumber
`wpctl` enables audio controls. No KDE Plasma session, KWin or Plasma panel
bridge is required by this target.

Arch/CachyOS runtime dependencies (install only if missing):
```sh
sudo pacman -S --needed qt6-base qt6-declarative qt6-multimedia qt6-multimedia-ffmpeg qt6-svg qt6-wayland layer-shell-qt glib2 wayland libpulse libx11 libxcb
```
For an Actions artifact, extract its ZIP into a normal directory, then
`chmod +x prisma-linux-shell` and run `./prisma-linux-shell` from your Hyprland terminal.
Check `sha256sum -c SHA256SUMS` first. No installer is run by the artifact.

```sh
cmake -S . -B build-linux-shell -G Ninja -DPRIZMA_LINUX_SHELL=ON -DBUILD_TESTING=ON
cmake --build build-linux-shell --parallel 2
ctest --test-dir build-linux-shell --output-on-failure
build-linux-shell/prisma-linux-shell
```

The safe visual sample is always available with `--try`. Without a verified
live host, normal launch opens the visual sample instead of pretending to be a
desktop backend. The independent settings identity is Prizma/PrismaLinuxShell.
No login entries, compositor config, existing Waybar/panels, global keyboard
shortcuts, Plasma or system settings are changed automatically.

Live mode checks the actual Qt Wayland transport, an unambiguous
Hyprland desktop/session declaration, a compositor layer-shell v4+ registry
global, and a same-user, verified local Hyprland IPC endpoint. Initial source-inspected IPC versions are **0.51.0, 0.54.0, 0.57.1 and 0.57.2**; other versions fall back to the sample until their schema is verified. Check with `hyprctl version`. The experimental
UI places the top island and dock using layer-shell with zero exclusive zone
and only asks for keyboard focus on deliberate input. Window identity/outputs
come from bounded IPC reads; actions use per-row capabilities and verify the
same window again immediately before focus. Hyprland 0.57.1/0.57.2 dispatch via the stable ID selector; 0.51/0.54 use a freshly verified address (no destructive actions enabled). Close, minimize, moving/tile apply
and monitor-memory automation are not enabled by this slice. Unsupported
capabilities are omitted rather than returning synthetic results. MPRIS,
WirePlumber (if present), local app launch and selected common Qt tools reuse
the cross-platform UI. KDE-only capture, tray, layout restore, global hotkeys,
wallpaper and notifications integration are not ported.

The version-pinned upstream [0.57.2 IPC formatter](https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/ipc/s1/Commands.cpp),
[local socket](https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/ipc/s1/Unix.cpp)
and [exact window selector test](https://github.com/hyprwm/Hyprland/blob/v0.57.2/hyprtester/src/tests/main/window.cpp)
confirm the named workspace and stable ID protocol. No other patch versions are implicitly enabled.
Synthetic protocol, native QML and isolated startup tests are not real
Hyprland compositor validation. Ask a tester to report their Hyprland version,
Wayland session, ordinary app focus and output placement; keep existing
desktop bars running and exit Prisma if positioning is incorrect. No actual
compositor or personal config was modified while developing this target.

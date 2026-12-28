# Prisma experimental Linux desktop host

Prisma's existing KDE Plasma Wayland package is separate. The independent
`PRIZMA_LINUX_SHELL=ON` host shares the Qt Quick island, dock, appearance,
media, launcher, and selected common tools. It selects an explicit compositor
and confirms the available protocol, before opening persistent preferences or
creating a desktop surface. It never edits the compositor configuration or
disables another desktop panel.

| Environment | First live preview | Available actions |
| --- | --- | --- |
| KDE Plasma Wayland | Established separate KDE package | Existing KDE capabilities |
| Hyprland Wayland | Layer-shell top island and dock, validated IPC | window list, active window, fullscreen state, version-verified focus; optional audited hyprsunset night light |
| Sway Wayland | Layer-shell top island and dock, validated i3 IPC | window list, focus, close, fullscreen state |
| XFCE X11 | Qt floating island/dock, verified EWMH | window list, focus/minimize/close only if advertised |
| Cinnamon X11 | same EWMH backend | same capability limits |
| GNOME Xorg | same EWMH backend, **not GNOME Wayland** | same capability limits |
| GNOME Wayland, other or mismatched sessions | visual-only trial | no live compositor integration |

These are implementation targets, **not physical compositor acceptance**.
Only synthetic IPC for Hyprland and Sway, offscreen policy/identity tests for
X11, and actual shared Qt check modes have been exercised. XFCE, Cinnamon and
GNOME Xorg share one protocol implementation. No real GNOME Wayland extension,
window-manager bypass, global hotkey installation, physical output hotplug,
or automatic layout moves are included. Custom startup configuration is
neither changed nor installed. Hyprland 0.57.2 is now explicitly reviewed,
in addition to the earlier supported versions. An inherited WAYLAND_SOCKET
disables independent layer-shell probing; no attempt is made to consume a
foreign connection.

The shared dock uses trigger-anchored compact popovers; system notification
capture is not provided by these extra hosts, so the right-side history shows
only Prisma's real local history with a visible limitation. The separate
--try example contains labeled fixtures only. Physical popup placement and
keyboard focus still require compositor/device tests.

## Display controls

The independent Linux host never uses a screen-covering dimming/tint window.
Hardware brightness is exposed only for an unambiguous connected internal
panel and kernel backlight in the active unlocked local logind seat, or an
exact supported DRM connector/DDC route. Optional `ddcutil` package versions
2.2.4 and 3.0.2 are source-reviewed; it must already be installed and the
specific device accessible. Direct connector/bus and valid unique EDID must
match; no scan, permission bypass, unknown MST route, or inferred monitor.
Unverified outputs remain unavailable. Changes require explicit UI input
and readback.

Only Hyprland with a running, identity-verified hyprsunset v0.4.0 daemon
supports the night-light control here; Prisma does not launch a daemon,
install packages, or apply a gamma-overlay workaround. Sway and X11 night
light remain unavailable. No physical display write is claimed by the
synthetic tests. KDE's established implementation remains separate. In X11 the window manager ultimately accepts or
rejects EWMH requests; XWayland in a Wayland session is deliberately rejected.

## Build and run

Arch/CachyOS runtime dependencies, only if missing:
```sh
sudo pacman -S --needed qt6-base qt6-declarative qt6-multimedia qt6-multimedia-ffmpeg qt6-svg qt6-wayland layer-shell-qt glib2 wayland libpulse libx11 libxcb
```
WirePlumber (`wpctl`) is optional for volume and microphone controls. Install
CMake/Ninja, pkgconf and C++20 compiler when building source:
```sh
cmake -S . -B build-linux-shell -G Ninja -DPRIZMA_LINUX_SHELL=ON -DBUILD_TESTING=ON
cmake --build build-linux-shell --parallel 2
ctest --test-dir build-linux-shell --output-on-failure
build-linux-shell/prisma-linux-shell
```
For the GitHub Actions artifact, extract the entire ZIP into a directory,
verify SHA256SUMS, make the executable runnable (`chmod +x prisma-linux-shell`)
and launch `./prisma-linux-shell` from the actual supported session.
`--try` always opens a non-persistent example without real system data.
Unsupported or ambiguous environment automatically uses this same visual-only
trial. Settings are isolated from the KDE host. See the
[Hyprland version-specific instructions](HYPRLAND_PREVIEW.md).

Before any stable release, exercise actual compositor rendering, positioning,
focus, popups, active/fullscreen layout, output changes, recovery and exit on
each named desktop with their real session. Do not equate a display-free CI
test with a full desktop integration test.

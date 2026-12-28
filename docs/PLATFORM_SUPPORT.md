# Platform capability and verification matrix

Prizma is development software, not a certified stable release. This table
describes implemented capability boundaries and the intended test routes,
not a claim that every feature works on every machine. **Backend** means
platform-specific code exists; availability still depends on permissions,
hardware and the host. **Preview** means an intentionally non-mutating
simulation or native development preview. **Unavailable** means do not try
to emulate the missing integration or show fictitious data.

| Capability | KDE Plasma / Wayland | Windows x64 | macOS | Qt-only Linux trial |
| --- | --- | --- | --- | --- |
| Surface | Native island and dock; Plasma panel bridge | Preview island and dock; Windows taskbar remains intact | Preview island only; system Dock and menu bar remain intact | Sample island/dock or island-only |
| Workspace resume, profile previews, verified window restore | KDE backend; selected live windows only | KDE-style restore unavailable | KDE-style restore unavailable | Sample data only |
| Selected-window tiling presets | KDE preview, explicit apply and guarded undo | Preset preview only; not a live apply | Unavailable in island-only host | Sample only |
| Audio, brightness and media | Backend; device/service dependent | Backend; supported device APIs | Backend; supported device APIs and permissions | Sample only, no hardware changes |
| Local calendar, notes, theme/widget packs and daily tools | Shared panels; service-specific gates | Shared panels; service-specific gates | Shared island panels; service-specific gates | Selected shared components with sample data |
| Clipboard, notifications and capture | Available only when the corresponding local integration is enabled and ready | Native implementation and permissions vary; inspect capability status | Native implementation and permissions vary; capture preflight happens on request | Sample only; no real personal data |
| Local session MCP/agent preview control | Explicit, session-scoped KDE opt-in; supported actions only | Unavailable | Unavailable | No listener or live control |
| Native startup recovery | KDE recovery and isolated fixtures | Preview startup recovery | Preview startup recovery | Visual-only trial without persistent preferences |

Linux's full host requires Qt's actual Wayland backend and an existing
KWin session service. X11, GNOME, Hyprland/Sway and other unsupported
compositors are not live-integration targets; use the Qt-only visual trial
instead. See [Linux host boundary](LINUX_HOST_SUPPORT.md).

For live availability, use Settings → General → **Capabilities** or the
integration diagnostic summary. Missing capability, no permission, stale
data and disabled integration must not be treated as equivalent to working
hardware. Never reproduce a bug by forcing permissions or moving someone's
real windows.

## Evidence to attach to a report or contribution

| Evidence | What it establishes | What it does not establish |
| --- | --- | --- |
| Source-only or JS schema tests | Validation rules, resource completeness, bounded pure logic | Rendered UI, OS behavior |
| Offscreen Qt UI fixtures / Qt-only trial | Actual shared QML with synthetic data; compact layouts and explicit controls | Personal accounts, hardware or compositor integration |
| Isolated nested KWin smoke tests | Interaction with a private virtual KDE session | Physical monitor attach/detach or the user's real layout |
| Native CTest and packaged checks on each OS | Build, loading, startup/check-mode behavior of that exact host | Complete hardware or taskbar/Dock behavior, crash/uninstall recovery on a real desktop |
| Reviewed real-device trial | Only the specific device, OS, action and recovery actually observed | Universal support or success on another hardware/OS combination |

The repository defines [Linux CI](../.github/workflows/linux.yml) and
[native CI](../.github/workflows/native.yml). Their existence is not proof
that any particular hosted run passed. Local and actual hardware results
are recorded separately in [FEATURES](../FEATURES.md) and [TODO](../TODO.md).
For testing without altering a live desktop, see the
[contributor guide](../CONTRIBUTING.md) and [try guide](TRY_GUIDE.md).
Signing, distribution, license and real removal verification remain
[release gates](RELEASE_CHECKLIST.md).

The optional separate Linux shell target now has a Hyprland integration preview; see [the separate host guide](HYPRLAND_PREVIEW.md). The KDE packaging and the Qt-only trial retain their original scopes.

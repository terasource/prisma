# Linux host capability boundary

The full Linux host is a KDE/Wayland build, not a generic layer-shell client.
Before registering Prizma's desktop instance, opening persistent preferences,
creating service adapters, installing bridges, or creating layer surfaces,
normal startup now requires:

- Qt's actual native Wayland QPA with an exact recognized plugin key
  (`wayland`, `wayland-egl`, `wayland-brcm`), not XCB/XWayland, offscreen
  or a mere WAYLAND_DISPLAY environment variable. The three keys are the
  installed Qt 6.12 Wayland plugin metadata checked with `qtplugininfo`;
  this is a transport check, not a claim that every key/hardware is supported.
  Unknown `wayland-*` prefixes do not pass;
- an existing session bus with an owner of org.kde.KWin (the bus daemon's
  registration query does not activate KWin);
- no explicit contradictory known non-KDE desktop identity. Known competing
  tokens (e.g. `KDE:GNOME`, `Hyprland:KDE`) are rejected regardless of order,
  case or surrounding whitespace. An unset or custom XDG_CURRENT_DESKTOP
  alone does not reject a valid KWin session.

An unsupported regular startup exits with a static reason (unrecognized Qt
backend, contradictory desktop identity, disconnected bus, or no existing
KWin owner) and directions to the Qt-only preview. Raw environment or bus
identities are not logged. Snapshot and isolated performance fixtures still
use their existing render-only paths. Isolated nested KWin clients are not
required to set XDG_CURRENT_DESKTOP if their private bus owns org.kde.KWin.
No compositor is installed, modified, or selected by the guard. A valid
startup policy is not hardware or full compositor parity certification.
A D-Bus owner alone does not prove the Wayland display and bus owner are
the very same compositor (for example, nested/shared sessions); the
explicit desktop veto is not an adversarial isolation mechanism. Outside this KDE target, the separate [Linux shell preview](LINUX_SHELL_PREVIEW.md)
implements experimental non-KDE live hosts: Hyprland/Sway Wayland and
XFCE/Cinnamon/GNOME Xorg. GNOME Wayland remains visual-only; no APIs are
activated to manufacture a capability. Do not add a same-process PID
assumption without validating compositor/socket-activation and nested
launcher behavior.

Build a portable visual preview with Qt 6.8+, CMake and Ninja:

```sh
cmake -S . -B build-native -G Ninja -DPRIZMA_NATIVE_PREVIEW=ON
cmake --build build-native
build-native/prizma-preview --try
```

The Linux Qt-only build now also opens that same safe sample-data trial
when launched without flags, rather than constructing a persisted desktop
host with stub controls. Explicit --check-panels / --check-devices and
--try --check-try remain available; real Windows/macOS native builds retain
their usual startup. The trial uses its existing temporary settings profile
and does not instantiate actual native service adapters.

Focused verification: linux-host-policy CTest covers Qt Wayland/XCB,
missing bus, missing KWin owner, conflicting mixed desktop tokens and unknown
desktop names, exact platform keys, redacted static rejection reasons, and
native/check/visual-trial/recovery launch modes.
The actual shared QML trial can be exercised without a compositor using
tests/linux_visual_trial_test.py in the repository's isolated offscreen
profile. These checks do not run real compositor/hardware integration.

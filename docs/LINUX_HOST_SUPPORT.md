# Linux host capability boundary

The full Linux host is a KDE/Wayland build, not a generic layer-shell client.
Before registering Prizma's desktop instance, opening persistent preferences,
creating service adapters, installing bridges, or creating layer surfaces,
normal startup now requires:

- Qt's actual native Wayland QPA (not XCB/XWayland, offscreen or a mere
  WAYLAND_DISPLAY environment variable);
- an existing session bus with an owner of org.kde.KWin (the bus daemon's
  registration query does not activate KWin);
- no explicit contradictory known non-KDE desktop identity. An unset or
  custom XDG_CURRENT_DESKTOP alone does not reject a valid KWin session.

An unsupported regular startup exits with a clear diagnostic and directions
to the Qt-only preview. Snapshot and isolated performance fixtures still
use their existing render-only paths. Isolated nested KWin clients are not
required to set XDG_CURRENT_DESKTOP if their private bus owns org.kde.KWin.
No compositor is installed, modified, or selected by the guard. A valid
startup policy is not hardware or full compositor parity certification.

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
missing bus, missing KWin owner, known competing desktops and unknown
desktop names, and native/check/visual-trial/recovery launch modes.
The actual shared QML trial can be exercised without a compositor using
tests/linux_visual_trial_test.py in the repository's isolated offscreen
profile. These checks do not run real compositor/hardware integration.

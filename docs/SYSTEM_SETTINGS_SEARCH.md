# System settings search

On the KDE desktop shell and Windows full shell, open the launcher and type:

- `system settings` / `sistem ayarları`: list available OS settings pages.
- `system settings dis` or `sistem ayarları ekran`: filter those pages.
- `display settings` / `ekran ayarları`, `ses ayarları`, `bluetooth`: direct bilingual aliases.
- `settings` / `ayarlar`: still opens Prizma settings, not the operating system.

Each result is labeled as an OS settings action and opens only after clicking it or pressing Enter. No command or URL is assembled from text input. The UI receives fixed route IDs, names and aliases only; each backend resolves a fresh exact allowlist match, denies unknown or unsupported IDs, and exposes no arbitrary command-execution API. Opening Settings does not change any setting. Presentation mode cancels/hides palette actions.

KDE advertises only routes whose fixed systemsettings executable and KCM plugin are locally present (general, display, sound, network, Bluetooth, power, startup, notifications, look-and-feel, keyboard, shortcuts, mouse, virtual desktops). KCM IDs are matched against installed Qt plugin locations; missing modules are not offered. This uses the existing systemsettings process-opening pattern.

Windows uses fixed documented Settings URI destinations (general, display, sound, network, Bluetooth, power, startup, notifications, personalization, mouse, Windows Update). No query parameters, user-provided URI, or synthetic keystrokes are passed. The OS controls page availability; a requested page can vary with version/policy/hardware. Actual placement/permission is not promised.

The macOS island-only shell deliberately has no app-launcher/search pane. Its Controls page offers the two verified API routes directly: System Settings via the fixed bundle identifier, and (macOS 13+) Login Items via SMAppService. These buttons do not register or unregister login items. They are hidden in presentation mode. Broader macOS settings destinations and searchable island navigation are not enabled.

Official API references: [Windows Settings URI catalog](https://learn.microsoft.com/en-us/windows/apps/develop/launch/launch-settings), [NSWorkspace bundle resolution](https://developer.apple.com/documentation/appkit/nsworkspace/urlforapplication%28withbundleidentifier%3A%29?language=objc), [SMAppService Login Items settings](https://developer.apple.com/documentation/servicemanagement/smappservice).

Tests use a portable allowlist fixture (malformed/external routes, per-host support, metadata isolation, unavailable capabilities), isolated Qt keyboard/control tests with a fake desktop, and offscreen native-host smoke checks. The tests do not launch system settings or mutate the actual desktop. Real Windows/macOS runtime behavior still requires platform-specific validation.

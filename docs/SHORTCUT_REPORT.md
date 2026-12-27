# Read-only shortcut report

Settings → Shortcuts reads the active Prizma action registrations known by KDE
KGlobalAccel. It refreshes on entering this section and via the explicit Refresh
shortcut list control. Every reported alternative is shown; exact matches of the
same complete portable key sequence across distinct action IDs receive a Conflict
badge. Key sequence text is round-tripped through Qt before the model compares it;
a prefix of a multichord shortcut, modifiers in guessed order, or visual/localized
key labels do not establish equality. Repeated alternatives for one action do not
constitute a conflict.

A known registered action with no active alternatives is Unassigned. Missing or
unavailable registration information is Unknown. The report does **not** test
system-wide conflicts and cannot tell why an assignment was dropped:
KGlobalAccel itself can reject or remove conflicting combinations before reporting
the active keys. It does not inspect other applications, stored defaults or
configuration files. The existing Change shortcuts link still opens KDE settings
only on explicit activation; Prizma neither rebinds nor claims to restore a former
OS assignment from this page. Native Windows/macOS hosts do not expose this KDE
registration report.

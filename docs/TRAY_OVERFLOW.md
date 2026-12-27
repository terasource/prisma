# Dock tray overflow

The existing optional KDE StatusNotifierItem dock overflow retains its
stable protocol-ID pin list, available-room cap (up to three pinned items),
and all registrations in the menu. It now has a local case/diacritic-insensitive
multi-term name/stable-key filter (never searches transient bus addresses),
matching/total counts, and a visible distinction between pinned items that
currently fit on the dock and pins currently in overflow.

The search field takes focus on opening. Up/Down select an exact visible
registration; Enter activates only that explicit selected identity. A changed
search or refreshed model drops the selection, so a restarted application
does not receive an activation meant for its old registration. Mouse actions
also check unique current registration before dispatch. Escape clears the
query and returns keyboard focus to the overflow button. Closing or
presentation mode clears the query and selection; no search text is persisted.

This is an existing SNI capability only. Native Windows/macOS tray parity
is not claimed, and no extra polling or OS tray modification is introduced.
Pinning/unpinning does not activate an application. The focused JS and
offscreen fake-tray QML fixture cover query, stable pin behavior, exact
keyboard selection, stale registration rejection, escape, and privacy.

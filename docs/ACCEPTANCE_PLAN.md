# Real-device acceptance plan (after local regression)

Do not treat the Qt-only Linux preview as Windows/macOS hardware validation.
Do not test risky actions against the maintainer's working desktop or personal
files. Establish a throwaway workspace/profile, verify startup/restore and
return to the previous configuration. No release or installation is implied.

## Functional KDE acceptance

| Scenario | Test setup and pass condition |
| --- | --- |
| Three displays | Explicitly use a throwaway panel/profile on the physical displays. Each dock follows its intended output. Disconnect/reconnect and fullscreen game on one screen must not hide the other screen's dock. An unrecognized output inherits global appearance. Customize group ordering independently and reset each display; the narrow fallback must retain the launcher and never overlap controls. |
| Workspace | Two synthetic application windows and two saved layouts. Preview identifies exact windows and unavailable ones; cancel changes nothing, stale preview fails, apply only after local confirmation, undo returns intended geometry. Never use real project windows for this test. |
| Organizer and automatic rule | Pick a scratch directory with synthetic TXT/PDF/image files and a scratch group. Existing files preview without moving. Toggle list/grid independently; collapse/resize, keyboard activation and reference identity stay correct. New matching files remain in place; manual rule produces suggestions, automatic mode requires separate local confirmation, then Stop+Undo removes only the references, preserves every source byte and stops on group/profile integrity changes. |
| Today | Open separate board; switch left/right/off, hide/reorder enabled cards by pointer and keyboard, and Start/Pause/Resume a throwaway countdown. Clock still readable, hidden cards do not show, exact timer state stays correct, privacy closes review. |
| Calendar and notifications | In synthetic local/ICS fixtures use optional exact end time; adjacent or durationless events are not marked overlapping. Preview/copy a selected task without metadata. Mark only verified completed AI replies; protected notifications stay untouched. |
| Themes and widgets | Browse original local catalog, compare before add/wear, install data-only metric/clock/focus manifest, verify unavailable values stay blank, remove and reset. Try dark/light/glass at narrow width and 120% text. |
| Local agent | Separate explicitly opted-in test profile, no remote server. Preview a built-in theme, Today placement, and new-file suffix rule; local confirmation only. File-rule preparation never selects a folder/group or starts watching. Disable/private/game/approval invalidates pending review. |
| Screenshot and stash | Use synthetic image/PDF produced for the test. Select metadata/first-page preview only if enabled, replace the file mid-read to verify stale pixels do not publish. Opaque redaction covers intended pixels, crop output excludes source metadata, save new copy only. |
| Clipboard and search | Use harmless test values and fixture directory. Changing query/presentation/private state clears old results immediately; deleting local history entry cannot change system clipboard/Klipper. |

## Native platform acceptance

Use connected **real Windows and macOS workstations** with a consenting test
profile. Start the portable/visual demo before normal mode and verify the
system taskbar/Dock/menu bar stays unchanged. Validate compile/package startup,
DPI/safe area, display topology, media controls, local permission prompts,
sleep/wake and supported device state; compare to capability UI. Unsupported
KDE services/tray/layout writes must not appear as working native features.
Capture synthetic screenshots only and record exact OS/Qt version and test
case. Do not ship unsigned artifacts as production binaries.

## Provider and publication gates

Test real provider session resume, notifications, inbound mail and phone only
after the maintainer explicitly selects a disposable account/device and
grants minimum needed access. Status-only data is not evidence of inbox or
cross-device control. The local encrypted vault remains design-gated; no user
secrets before an independently reviewed implementation/recovery path.
Project license, media provenance, package signing, repository visibility and
publication are separate maintainer decisions. Performance comparison and any
selective Rust experiment come after the product target, using repeatable
measurements rather than a speculative rewrite.

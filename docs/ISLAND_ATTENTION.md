# Focus timer completion review

A finished focus timer previously had a fixed four-second flag. An active AI session, track card, or other flash could cover the completion for that whole time; the header click could also follow the hidden media/alert route instead of the timer.

The island now uses one deterministic, narrow arbitration rule:

- Actual pending approvals and visible approval/question session statuses keep precedence. The existing focus/presentation filters still decide which session statuses are visible; this rule does not add or remove approval authority. Urgent/critical flashes, system/metrics warnings, dictation and direct device/volume feedback retain precedence. The recording/microphone controls and job progress line retain their existing behavior.
- Otherwise, a finished timer takes the compact header ahead of ordinary running AI, recent completion, music/track cards, capture and job title. A hidden incidental flash retains its original expiry; it is not replayed or turned into notification history.
- The focus timer completion notification is still emitted exactly once by the existing completion branch. Only local review presentation changes. If blocked by a higher-priority event, a hidden surface or an open non-focus page, its short four-second visible window is renewed until the blocker clears, bounded to 30 seconds from completion. A user already on the Focus page can see the completion normally. No indefinite queue, no new notifications, no timer restart.
- Clicking the visible completion leads to Focus, acknowledges the pending review and allows the regular four-second completion display. Resetting the timer dismisses it. Acknowledgement is forwarded to the primary rail from mirrors and does not allow repeated automatic extensions. The underlying timer settings remain unchanged.

Only the timer review arbitration is changed; general-purpose flash replacement, native approval/notification routing, music and call handling, and existing reminder actions remain as before. No assumptions about device or camera state are introduced. Tests cover the pure policy and isolated UI conflicts, not real notifications or a physical device.

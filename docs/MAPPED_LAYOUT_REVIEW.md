# Mapped layout review safety

The **Saved monitor mapping** workflow previews existing matched windows only. A prepared mapping has a monotonic one-minute lifetime and binds the selected profile ID, exact saved window snapshot, monitor selections and KWin-observed plan. Apply rereads the profile store: deleted, changed, unreadable or expired snapshots are rejected before a KWin script starts. A plan is consumed before an apply attempt and is not reusable, even when starting the script fails. Closing the review cancels it. An unrelated layout action or KWin owner change also clears it.

KWin independently checks output identity, mode and work-area stamps and only acts on reviewed live window IDs; disappearing windows are skipped rather than replaced. No application/browser launch or desktop reassignment is introduced here. The UI hides an Apply action with zero matched windows. Rejection clears the old review rows from view and returns the user to monitor selection for a fresh explicit preview; it never retries automatically.

Verification: `layout-projects-test` (isolated profile/store plus snapshot guard fixture), `node --test tests/window_layout.test.js` (synthetic KWin mapping/geometry), and `PanelTest.test_expired_mapping_review_hides_old_rows_and_returns_to_mapping_picker` (synthetic Qt host). No live display configuration changed.

## Combined palette / mapping cancellation audit

An in-flight mapping read is now explicitly marked pending. Closing its picker, entering private/safe/presentation mode, leaving the pane, or losing the KWin owner cancels it; a delayed or duplicate KWin result cannot repopulate a canceled plan or overwrite the declined palette review. A new explicit mapping read can still be reviewed normally. The picker and review are bounded inside the actual panel input region, and stable themed Apply/Close controls replace dynamically rebuilt Qt standard buttons in the review (the latter could retain stale geometry after the palette decline/private transition). Apply remains guarded by the current review type and availability; cancel never invokes a layout mutation.

The regression combines a palette decline, delayed synthetic mapping reply, picker Escape, private-mode transition, and a fresh explicit mapping apply. It verifies that the decline remains declined and the canceled mapping cannot reopen. Existing palette, history, resume/no-matches, report filtering, and mapped stale-review tests also run against the same real offscreen QML component.

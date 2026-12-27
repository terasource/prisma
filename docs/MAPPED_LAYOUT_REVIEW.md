# Mapped layout review safety

The **Saved monitor mapping** workflow previews existing matched windows only. A prepared mapping has a monotonic one-minute lifetime and binds the selected profile ID, exact saved window snapshot, monitor selections and KWin-observed plan. Apply rereads the profile store: deleted, changed, unreadable or expired snapshots are rejected before a KWin script starts. A plan is consumed before an apply attempt and is not reusable, even when starting the script fails. Closing the review cancels it. An unrelated layout action or KWin owner change also clears it.

KWin independently checks output identity, mode and work-area stamps and only acts on reviewed live window IDs; disappearing windows are skipped rather than replaced. No application/browser launch or desktop reassignment is introduced here. The UI hides an Apply action with zero matched windows. Rejection clears the old review rows from view and returns the user to monitor selection for a fresh explicit preview; it never retries automatically.

Verification: `layout-projects-test` (isolated profile/store plus snapshot guard fixture), `node --test tests/window_layout.test.js` (synthetic KWin mapping/geometry), and `PanelTest.test_expired_mapping_review_hides_old_rows_and_returns_to_mapping_picker` (synthetic Qt host). No live display configuration changed.

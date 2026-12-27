# Move an existing organizer reference

In **Desktop organizer**, the arrow on a reference opens its compact move
review. It shows the selected label and exact source group; choose a
destination group with the keyboard or pointer, then explicitly confirm
**Move reference**. No target is preselected. Cancel returns to the source
without changing anything. On success, the organizer selects the destination
so the moved reference is immediately visible.

Only existing app, file or directory reference records are moved. The model
validates the complete current versioned store, exact source group, kind and
canonical reference, distinct destination, per-group capacity, and duplicate
identity. The two group arrays are written as one bounded atomic data change;
other groups, item ordering, IDs and the next-ID counter are preserved. The
destination receives the same existing reference at its end. No actual file,
directory, or application is opened, moved, copied, inspected or recreated.
No new path, URL, file picker, catalog lookup or watcher is introduced.

The preview binds the precise original store, expected result and destination.
An unrelated or selected group change invalidates it rather than silently
rebuilding the preview. Privacy/safe/presentation mode and leaving the pane
clear the review. The move does not retain a second undo snapshot; moving back
requires another explicit review. Full or duplicate destinations are omitted,
and an empty destination list is explained.

Verification: synthetic Node model checks immutable transfer, exact matching,
duplicate/capacity/stale rejection and app/file reference preservation.
The actual offscreen QML test checks keyboard choice/confirmation, no early
mutation, explicit cancel, unrelated change and privacy rejection. No desktop
or real reference paths are used in tests.

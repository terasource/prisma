# Local task checklists

Open **Calendar → Tasks** (Yapılacaklar). Each task now has a compact checklist button; tasks with items show their completed/total count. Open it to add a step, mark individual steps done, move them up/down or remove them. The parent task's ordinary completion checkbox remains independent, even when every checklist item is checked. No calendar event, reminder, notification, or project is automatically created or synchronized.

- One optional flat checklist per existing task; at most 24 items, each with its own local UUID, title (1–160 characters) and checked state.
- Existing task IDs, titles, completion, creation times, project associations and unknown legacy fields are preserved. No storage migration or new file/database is needed. Checklists live in the existing local QSettings task record, and use the existing whole-settings backup path if the user explicitly backs up. Removing the last checklist item removes the optional field again.
- Invalid/malformed optional checklist data is not silently repaired or overwritten. It is masked as unavailable; task deletion remains an explicit operation.
- Separate parent and item UUIDs must match exactly. No task or step is selected by title, and no arbitrary URL, project path, or command is interpreted.

## Rename task or step

Use the pencil action on a task row or a checklist step to open an explicit title editor. Save (or Enter) applies a single title change; Cancel or Escape keeps the original. Renamed task titles are bounded to 2,048 characters, checklist step titles to 160, with nonempty single-line input and control/bidi characters rejected. Legacy oversized or malformed titles are not truncated or silently repaired. The edit verifies the exact task/step ID and the exact current title after refreshing local settings, preserving other fields, due dates, project associations, order and completion. A successful rename invalidates same-task deletion undo only; unrelated undo survives. A stale title or deleted target is rejected, and privacy/closing clears unfinished text. Export reflects saved titles and still carries no additional metadata.

## Reorder steps

Use the up/down arrows on a checklist row to move that exact step one position; the unavailable direction is disabled at each end. The controls are keyboard accessible and focus follows the moved item (or its other available arrow at the boundary). Each move compares the entire reviewed ID order against the current local task after refreshing settings; a stale order, missing target, malformed list, or invalid direction is rejected. Valid moves swap the existing records as-is, preserving checked states, titles, unknown fields and the parent task's metadata (including its due date). No automatic sorting takes place. Reordering does not create an additional undo snapshot; reverse it with the arrows. A successful move invalidates an older deletion undo for the same task, while unrelated-task undo is retained. Privacy or closing the checklist clears the UI action path and prevents pending focus restoration. The same order is reflected in task export.

## Undo

An explicit task deletion or checklist-item deletion offers **Undo deletion**. The most recent deletion holds one in-memory snapshot and one-use token for this session. Undo restores the exact removed task or the exact previous checklist and item order, including task metadata. Unrelated tasks remain unchanged. A later deletion replaces the previous undo. A subsequent edit to the same task invalidates a line-deletion undo, even if the edit is reverted. Before restoration, local settings are refreshed and the exact expected post-deletion state is checked; an externally modified/recreated record is not overwritten. This is local snapshot protection, not multi-writer synchronization or version history.

The undo token contains no title/content, while the snapshot remains in local process memory only; no undo state is written to preferences or exported. It is not available after restarting the planner/application. Ordinary checkbox changes can be reversed by changing them again.

## Privacy and UI

The task list and checklist editor do not display task content, undo controls, or accept mutations in presentation, safe, or private clipboard mode. Entering one of those states dismisses the checklist dialog and clears its unfinished text draft. The existing task data is retained. The checklist popup is bounded inside the panel's input region, with a scrollable list and keyboard-accessible checkboxes/explicit buttons. No extra polling, account, network, or desktop operation is introduced.

This release deliberately does not add nested subtasks, per-item reminders, cloud synchronization, automatic completion, or batch task deletion.

Verification: the focused C++ QtTest fixture covers legacy and project-task compatibility, bounds/malformed data, independent completion, deletion undo, exact stale-state checks, and restart behavior. The offscreen Qt UI test exercises actual Add/check/delete/undo controls and private/safe/presentation transitions; existing calendar, project task and Today task-entry fixtures also pass. Actual native Windows/macOS runtime behavior remains untested.

## Export one task

Open a task's checklist, then **Export**. The editor switches to a read-only
preview inside the same bounded dialog. The plain-text checklist includes
the selected parent title and its independent completion marker, plus its
ordered subtask titles and checked markers. A task without subtasks exports
just its parent line. No IDs, project associations, timestamps, other tasks,
unknown record fields, or unfinished editor text are included. The export
format is a clipboard checklist, not an import format or a database backup.

Click **Copy** only after reviewing the exact text. No external file, network
request, sharing service, note mutation or new storage is involved. The
clipboard adapter reports that a copy was requested; delivery to another app
is not implied. Back returns to the retained editor draft. Changing the
reviewed task's title, completion state, checklist order/content/identity,
or deleting it invalidates the preview. Copy rechecks the current planner
record for the exact selected task, even when no change signal arrived.
Reverting an observed change does not revive a prior preview. This uses the
existing local planner model, not cross-process synchronization. Private clipboard, presentation, safe mode and closing the
dialog clear the review immediately.

The text projection rejects malformed records and non-single-line/control
characters instead of silently truncating, with at most a 2,048-character
parent title and the existing 24 × 160-character checklist limit.
Existing tasks remain untouched. Focused verification: Node
tests/task_export.test.js covers exact projection, order, bounds and stale
identity; the offscreen Calendar checklist fixture exercises preview, copy,
stale suppression and privacy with synthetic records.

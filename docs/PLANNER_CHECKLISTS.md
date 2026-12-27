# Local task checklists

Open **Calendar → Tasks** (Yapılacaklar). Each task now has a compact checklist button; tasks with items show their completed/total count. Open it to add a step, mark individual steps done or remove them. The parent task's ordinary completion checkbox remains independent, even when every checklist item is checked. No calendar event, reminder, notification, or project is automatically created or synchronized.

- One optional flat checklist per existing task; at most 24 items, each with its own local UUID, title (1–160 characters) and checked state.
- Existing task IDs, titles, completion, creation times, project associations and unknown legacy fields are preserved. No storage migration or new file/database is needed. Checklists live in the existing local QSettings task record, and use the existing whole-settings backup path if the user explicitly backs up. Removing the last checklist item removes the optional field again.
- Invalid/malformed optional checklist data is not silently repaired or overwritten. It is masked as unavailable; task deletion remains an explicit operation.
- Separate parent and item UUIDs must match exactly. No task or step is selected by title, and no arbitrary URL, project path, or command is interpreted.

## Undo

An explicit task deletion or checklist-item deletion offers **Undo deletion**. The most recent deletion holds one in-memory snapshot and one-use token for this session. Undo restores the exact removed task or the exact previous checklist and item order, including task metadata. Unrelated tasks remain unchanged. A later deletion replaces the previous undo. A subsequent edit to the same task invalidates a line-deletion undo, even if the edit is reverted. Before restoration, local settings are refreshed and the exact expected post-deletion state is checked; an externally modified/recreated record is not overwritten. This is local snapshot protection, not multi-writer synchronization or version history.

The undo token contains no title/content, while the snapshot remains in local process memory only; no undo state is written to preferences or exported. It is not available after restarting the planner/application. Ordinary checkbox changes can be reversed by changing them again.

## Privacy and UI

The task list and checklist editor do not display task content, undo controls, or accept mutations in presentation, safe, or private clipboard mode. Entering one of those states dismisses the checklist dialog and clears its unfinished text draft. The existing task data is retained. The checklist popup is bounded inside the panel's input region, with a scrollable list and keyboard-accessible checkboxes/explicit buttons. No extra polling, account, network, or desktop operation is introduced.

This release deliberately does not add nested subtasks, per-item reminders, cloud synchronization, automatic completion, or batch task deletion.

Verification: the focused C++ QtTest fixture covers legacy and project-task compatibility, bounds/malformed data, independent completion, deletion undo, exact stale-state checks, and restart behavior. The offscreen Qt UI test exercises actual Add/check/delete/undo controls and private/safe/presentation transitions; existing calendar, project task and Today task-entry fixtures also pass. Actual native Windows/macOS runtime behavior remains untested.

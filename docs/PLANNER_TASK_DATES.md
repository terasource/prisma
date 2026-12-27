# Local task due dates

The calendar's Tasks page supports an optional `YYYY-MM-DD` due date on a task. Leave the date empty when adding a task to create a normal undated task. The date label below the title shows overdue, due today, or upcoming relative to the current local day; completed dated tasks display the date without an overdue classification.

Use the calendar icon on a task to open its explicit date editor. Save the reviewed date, or clear the field and press Save to remove it. Cancel or Escape has no effect. The editor rejects stale dates and disappears in safe, presentation, or private mode. It does not create an event, clock time, notification, reminder, or external calendar entry.

`Planner` stores a single optional canonical date string (`dueDate`) alongside the existing local record. Old undated tasks require no migration. Existing task/checklist/project fields are preserved, whole-task deletion undo restores the date, and changing a date invalidates a stale same-task deletion undo. Corrupt due-date metadata is reported as unavailable and not silently repaired. The backend compares the previous date supplied by the editor after synchronizing settings, rejecting mismatches instead of overwriting them. Qt `QDate` and the pure UI Gregorian model both enforce exact ISO dates, including leap years.

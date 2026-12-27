# Project-linked local notes

Notes can optionally be associated with an explicitly saved project directory
without copying or modifying any project file. The **Active project** control
is offered only when the current project context exactly matches a directory
already bound to the active layout profile and the directory is still an
existing canonical path. An inferred window title, a prefix match, an
unavailable directory or an ambiguous same-name project is not enough.

1. Open a saved note in the Notes pane.
2. Choose **Link note to project**, check the active project's name, then
   confirm. The note text/tags and any unsaved editor draft are unchanged.
3. Use **Only this project** to filter by the exact association; this can
   be combined with normal text search and the existing tag filter.
4. To remove a link, open the saved note, choose **Unlink project**, and confirm.

Changing project context, active profile, selected note or privacy/presentation
state cancels an outstanding review; changing project context also clears the
project-only filter rather than silently retargeting it. A new note is never
linked automatically, even while a project filter is active. A note must be
explicitly unlinked before it can be linked to another project. The feature is
hidden when there is no supporting local backend or in recovery, private
clipboard, and presentation states.

The note stores only a domain-separated SHA-256 key of the canonical directory
path, not the raw path, profile name or project content. This is an opaque
path-based identity (moving a directory does not move the link), not a claim of
persistent filesystem object identity. Note copying/search never includes the
key or path; portable note backup can retain the opaque key but does not add a
raw project path to note data. Editing, tags, pinning, delete/restore and
existing notes remain unchanged. Link mutations use the existing atomic
local note store; invalid or duplicated note IDs do not permit a mutation.
No new filesystem scan, cloud storage, background polling or project file
actions are introduced.

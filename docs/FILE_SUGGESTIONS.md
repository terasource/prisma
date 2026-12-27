# New-file rule suggestions (core)

The Neaty Desk-inspired backend is **reference-only**. Manual suggestions are the default; a separate local opt-in allows automatic reference addition. It is not a file mover,
content indexer, downloader watcher, or recursive crawler. No folder is selected by default.
There is one explicitly chosen folder and one watcher per service. The service itself persists
nothing; the UI must explain what will be watched before activation.

## QML/host integration contract

The regular KDE and Windows/macOS native Qt desktop hosts instantiate one
`FileSuggestions` for the application's lifetime and expose it as `prizmaFileSuggestions`.
Safe mode, demos/checks, live probes, snapshots and Linux Qt-only preview do not instantiate
the service. The primary rail alone has the Tools entry “New-file suggestions”.
The view chooses a folder, existing organizer group and simple extensions before Start.
It displays names/labels only; adding explicitly validates a reference through
`Organizer.addLocal`, updates the organizer store, then dismisses the suggestion on success.
The selected folder and rule are never persisted as settings. The chosen destination group
ID stays in session memory; deleting that group stops the watcher. Native hosts connect
clipboard privacy and presentation directly to the backend stop guard; the QML view also
guards commands and removes private data from the UI. Native Windows/macOS live watcher
behavior remains unverified and is labeled as such in the pane.

- `start(folderUrl, rules)` requires an explicit, local, existing readable directory
  chosen through a folder picker. Never call on an inferred Downloads, Documents, home, or
  drive path. Rules are `[{id: "papers", label: "Papers", extensions: ["pdf"]}]`:
  16 rules max, unique simple IDs, 16 ASCII alphanumeric single suffixes per rule,
  case-insensitive extension match, first matching rule wins. Labels are plain user text,
  not filesystem paths or commands. Only the final filename suffix participates.
- `active`, `status`, `suggestions`, `presentationMode` properties notify via `changed`.
  Status is an enum-like token: `idle`, `watching`, `invalid-folder`, `invalid-rules`,
  `watch-unavailable`, `folder-limit`, `presentation`. Do not log the chosen path or
  suggestion names; present a generic localized error keyed by status.
- Rows are `{id, name, ruleId, label}`; no full file path in the model. Render name and label
  as plain text. Do not put them into global alerts or presentation surfaces.
- `reference(id)` returns a local QUrl only after explicit action on that row and revalidation
  of the currently observed regular file metadata. It does not open/read/move the file.
  A stale, removed, disabled, or presentation-mode reference returns an empty QUrl.
  The UI may hand the reference to an existing explicitly invoked local shelf-add workflow,
  never execute it, move the file, upload it, or add without explicit local permission.
- `dismiss(id)` removes only the suggestion, never the file.
- `stop()` releases watcher/timer and clears names, pending candidates and suggestions.
  `setPresentationMode(true)` immediately does the same and prevents activation.
  Returning to normal mode **does not restart**; a user activation establishes a fresh
  baseline. Disable on safe mode or when the user removes permission. The service has no
  autonomous default path, scan, or startup resume.

## Boundaries

The selected folder is checked for a local known filesystem, readability, and symlink/junction
ancestors; UNC/network/unknown filesystem types fail closed. Windows additionally rejects
mapped network drives. No recursive scan, no file content reads, no network calls, no moves.
Activation baselines immediate **names** (including pre-existing symlinks/directories);
changes to existing names do not become suggestions. Subsequent coalesced directory
events inspect only immediate new matching regular non-symlink filenames, pending and displayed
suggestions; size, mtime and birth time if available are sampled. A candidate must retain
the same metadata across at least 750 ms and two observations. This is a stability heuristic,
not a proof that a producer has closed its handle; a path reference is not a durable file
identity, so later actions must validate it again. Existing names modified in place are
not reclassified. A deletion/recreation not separately observed may be missed by design.

Bounds: 2048 immediate entries (otherwise stop and clear), 128 pending candidates,
32 retained suggestions, 120 s maximum pending lifetime. New names exceeding pending or
queue capacity are dropped rather than buffered; UI should permit dismissal and explicitly
say the queue is capped. There is no polling while idle, stopped, or presenting.
When pending candidates exist only, a bounded single-shot settle timer rechecks their metadata.
An active session also checks the selected folder’s metadata once per second so directory
rename/removal cannot silently leave a dead watcher; no parent/sibling directory is watched or scanned.
A deleted/invalid folder, unavailable watcher or oversized snapshot stops the session
without falling back to another directory. Only synthetic temporary-directory tests cover
the watcher on the tested Linux host; actual Windows/macOS filesystem watcher behavior
still requires native smoke testing.

## Optional automatic references (session only)

The default remains per-file review. In the local pane choose a folder, existing
group and extensions, then enable Add references automatically. A separate
confirmation names the exact selection and confirms no file is copied, moved
or deleted. Changing folder, target/group state or extension revokes confirmation.
An external local-MCP extension draft can never enable this mode or preconfirm it.

The owner rail handles only the existing watcher rows; it validates each ID
through the live metadata service immediately before constructing one bounded
atomic organizer update. Canonical immediate-child scope, extension and group
ID are checked again. Existing references deduplicate without adding a second
copy. Up to 32 candidate rows per event and organizer limits (24 references
per group, 120 total) apply. Capacity failure stops automatic monitoring and
retains the review of references already added. No new filesystem scanning or
polling is introduced. The watched folder and permission are session memory only,
while the resulting organizer references are saved like manual ones.

The automatic review lists all added references in this run, and offers Stop and
undo or Stop and keep. Undo uses the exact pre-run store and the exact last
committed store as a compare-and-swap boundary: if another organizer edit occurs,
the watcher stops and undo is invalidated rather than rolling back unrelated
changes. New watching requires reviewing the prior batch first. Privacy,
presentation, safe mode or group deletion stops watching and clears temporary
authority; entering privacy also clears any undo data. Previously saved references
remain unless explicitly undone. No automatic restart or persistence of watcher
permission. Undo removes references only, not source files.

The actual file watcher is covered by isolated temporary-directory C++ fixtures;
automatic rule/undo behavior by a fake-boundary actual QML fixture and pure
reference-batch tests. No real user folder or application is used.

# Local note search and tags

The existing Notes pane retains its draft-first behavior (Enter saves, Shift+Enter
adds a line, closing preserves a draft). A compact search field (Ctrl+F while
Notes is open) filters the existing local note model by all typed words, including
tags. Matching ignores Turkish dotted/dotless I, case and common combining accents;
the original pinned/recent ordering is preserved. The tag dropdown filters an exact
normalized tag and can be combined with text search. No search history, tag filter,
or search text is persisted.

Tags are optional, comma-separated labels attached to a note: up to eight tags, each
up to 24 UTF-16 characters, with normalized duplicate labels folded into one while
preserving the first spelling. Controls and comma-containing labels are rejected.
Text and tags are saved together atomically via the same local JSON/QSaveFile
mechanism. Old rows without tags remain valid, no eager migration/rewrite is performed,
and the legacy add/edit path remains available. Pinning, deletion and undo preserve tags.
If an unfinished tag is invalid when closing the pane, the existing plain-text save
preserves draft text without replacing the old tags. Explicit invalid tagged saves
retain the draft and show an error.

Search and tags operate only on the already loaded local model. No cloud/indexing,
background filesystem reads, telemetry, or changes to DayPane are required. Search
queries and filters disappear when the pane is closed, and existing presentation-mode
rules continue to block the notes pane.

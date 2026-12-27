# Selected temporary stash item details

Use the magnifier beside a stash reference to open its file details. The
selected regular file's name, extension, size and modification time are queried
from its local metadata; the list itself never decodes or thumbnails all items.
The extension label is not a guarantee of file content. Existing copy and
drag-out remain explicit copy-only actions.

For a PNG or JPEG candidate of at most 4 MiB, the **Image preview** button
performs one background read on explicit request. It accepts only the selected
stash ID and only a matching PNG/JPEG signature. The same worker enforces
a maximum of 8 Mi pixels, an 8192-pixel side limit, and emits a pixel-only PNG
thumbnail bounded to 320×200. The UI grows modestly only when a thumbnail is
ready. It does not open a browser, PDF/SVG parser, external program, network
resource, or full-file viewer. On Unix the opened descriptor is checked as
a regular file with nonblocking, no-follow open where supported; portable
Qt file checks also reject leaf symlinks and remote-style paths. This is
bounded decoding of explicit user-selected local data, not a hostile-filesystem
sandbox.

One worker per Prizma backend is permitted at a time. Back, selection change,
removal/expiry, clearing the stash, pane close, private mode and presentation
mode discard the in-memory result and cancel or invalidate any pending worker.
A completion from before a private transition cannot revive the preview even
after privacy is disabled. The file itself is never altered, removed, copied
to a thumbnail cache or sent anywhere.

Unsupported candidates retain metadata-only details. PDF/other documents,
folders, OS share sheets and email remain unsupported; no silent sharing
behavior is introduced.

Verified with the isolated offscreen `notch-privacy-shelf-test` target: 10/10
QtTest cases (including new synthetic PNG/JPEG, signature mismatch, PDF,
size limit, original preservation, privacy/presentation cancellation and the
existing screenshot/clipboard/stash fixtures). The focused offscreen panel UI
fixture also passed, and its synthetic thumbnail was visually inspected.
The full application and physical platform host UI have not been rebuilt or
tested for this slice.

## Copy multiple selected file references

The checkmark in the stash header enters explicit multi-selection mode.
Click rows to toggle individual selection, or use the grid button to select
or deselect all available references. The checked rows are visually marked,
and **Copy selected** places the whole selected list into the existing system
clipboard as file URLs. Outside selection mode, single-copy, drag-out,
pin, remove and detail controls work as before. No drag begins while selecting.

A package is at most 24 distinct existing stash IDs. All selected IDs are
validated before the one clipboard replacement, and revalidated immediately
before the operation. Unknown, repeated, expired or inaccessible references
cause the entire operation to fail rather than silently transferring a
partial selection. An expiry/removal/inaccessibility update invalidating any
member clears the package selection, as does private/presentation mode or
leaving the pane. A failed revalidation also clears the UI selection.

This is a **clipboard file-reference package**, not file-content packaging,
archiving, an upload, a share-sheet action, an email draft, or automatic
external sending. Source data is not opened or changed. The receiving
application determines whether it can paste multiple file URLs. Existing
system clipboard contents are not automatically erased when entering the
Prizma privacy modes, consistent with single-file copy. Physical Windows and
macOS receiving-application compatibility is not claimed.

Verification: final isolated `notch-privacy-shelf-test` 11/11 QtTest cases
passed, including ordered URI copying, rejection preserving the old test
clipboard, duplicate/limit/unknown/expiry/privacy cases and original source
file preservation. Two targeted offscreen panel UI tests passed for actual
multi-selection, copy, expiry/removal clearing, privacy, and existing single
copy/preview behavior; the synthetic selected-list screenshot was visually
inspected. The baseline duplicate Main.qml import (fixed separately in main)
was temporarily corrected only for these tests and was not included in this
patch. No full application build or live desktop tests were performed.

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
ready. The raster path does not open a browser, generic document parser, external
program, network resource, or full-file viewer. Optional PDF preview is a
separate in-memory first-page path described below. On Unix the opened descriptor is checked as
a regular file with nonblocking, no-follow open where supported; portable
Qt file checks also reject leaf symlinks and remote-style paths. This is
bounded decoding of explicit user-selected local data, not a hostile-filesystem
sandbox.

One worker per Prizma backend is permitted at a time. Back, selection change,
removal/expiry, clearing the stash, pane close, private mode and presentation
mode discard the in-memory result and cancel or invalidate any pending worker.
A completion from before a private transition cannot revive the preview even
after privacy is disabled. The pending request also binds the selected source
to its initial file stamp (Unix device/inode, size, modification/change
timestamps; portable fallback size and Qt modification/creation timestamps).
The worker rechecks before/after the bounded read and the UI callback checks
again before publishing. A detected replacement or write during that request
discards all decoded pixels and asks the user to reopen details. No file
watcher is added; a change after publication is not continuously monitored.
The portable metadata fallback cannot guarantee exact identity if an external
writer deliberately preserves its observable timestamps and size. The file itself is never altered, removed, copied
to a thumbnail cache or sent anywhere.

Unsupported candidates retain metadata-only details. Other documents,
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

## Optional first-page PDF preview

The normal distributable build deliberately leaves `PRIZMA_STASH_PDF=OFF`.
For a local build with a matching existing QtPdf development/runtime module,
explicitly configure `-DPRIZMA_STASH_PDF=ON`. If QtPdf is found, Prizma links
`Qt6::Pdf`, and the corresponding QtPdf library is then a **required runtime
dependency of that enabled binary** (deploy it with the other Qt libraries).
If the module is absent or the option is off, PDF metadata still works and the
UI explicitly says that PDF preview is unavailable. The Arch recipe explicitly
leaves this option OFF, so its existing dependency list remains correct.
No dependencies are downloaded or installed by this feature.

The explicit **Preview first page** action uses the same single bounded
background worker and selected-reference validation as raster images:
- Maximum 4 MiB local input; strict PDF header; conservative encryption-name
  preflight (including PDF name #xx escapes). Encrypted/protected documents
  remain metadata-only; no password prompt or unlocking is implemented.
- Only a random-access in-memory buffer is handed to QtPdf. A document must
  be ready, contain 1–100 pages, and have a valid first-page size of
  1–8192 points per side. It renders page 0 only, into at most 320×200 pixels.
  The result is a fresh pixel-only PNG on white, with no document bytes,
  text extraction, interactive viewer, link navigation, annotation UI, external
  process, or remote-resource URL.
- Unsupported, malformed, protected, oversized or failed documents keep
  metadata-only details. The user sees the actual first-page count when
  rendering succeeds. Privacy, selection change or expiry discards the
  result even if a decoder call was in progress.

This is not a hostile-document sandbox: input/page/output limits reduce risk
but cannot guarantee a bound on every PDF parser's CPU or allocations;
QtPdf load/render is synchronous inside the worker and cannot be interrupted
mid-library call. Only deliberately selected trusted local documents should
be previewed. Closing or privacy activation invalidates their result, not the
receiving application's existing system clipboard.

The detail body can scroll independently and both preview/copy footer buttons
stay inside the visible popover while the preview expands. The preview pane is
capped to the available window height.

Additional verification: the isolated focused Qt target passed 13/13 cases
both with explicit PDF ON (synthetic two-page colored PDF verifies only the
first page, malformed document and actual synthetic password-protected
fixture, original bytes unchanged, privacy stale result suppressed) and PDF
OFF (metadata-only). The OFF executable was checked to have no QtPdf linkage;
the Linux Qt-only native configuration with explicit ON generated the QtPdf
link target, but that full host was not built. Two focused offscreen UI tests
passed including optional PDF fallback/action, normal and short-window footer
geometry, and existing batch selection. Synthetic screenshots show fully
visible controls; no physical desktop or actual personal document was opened.

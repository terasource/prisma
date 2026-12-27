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
folders, multi-selection sharing packages, OS share sheets and email are not
implemented in this slice; no silent sharing behavior is introduced.

Verified with the isolated offscreen `notch-privacy-shelf-test` target: 10/10
QtTest cases (including new synthetic PNG/JPEG, signature mismatch, PDF,
size limit, original preservation, privacy/presentation cancellation and the
existing screenshot/clipboard/stash fixtures). The focused offscreen panel UI
fixture also passed, and its synthetic thumbnail was visually inspected.
The full application and physical platform host UI have not been rebuilt or
tested for this slice.

# Portable screenshot preview and editor

Open the file shelf and choose its camera button. Select a local PNG, JPEG,
WebP or BMP image explicitly. This opens a compact, dismissible preview card
with edit, copy and copy-only file drag-out. There is no background image
scan, automatic capture, or write as a consequence of choosing the image.
The trash action is exclusive to Prizma's own capture card, not a selected
source. KDE's existing Spectacle capture flow remains available; Windows and
macOS can select screenshots made with their own platform tools.

The editor provides the existing arrow, frame, pen, marker, text, numbered
and pixelation marks and adds a crop selection. Drag a rectangle to select
the export area; a new crop replaces the previous rectangle, and undo/redo
includes cropping. The rest of the picture is dimmed in the editor, not
included in the copied/saved result. Save copy writes a distinct numbered PNG
beside the original on explicit action, using exclusive creation so an existing
file is not overwritten. Copy exports the final image to the system clipboard
only on explicit action. Pixelation is a cosmetic effect, not guaranteed
redaction; crop or remove sensitive content before sharing.

Private and presentation mode close previews and editors, close the chooser
and block preview/copy/discard. Existing system clipboard contents and source
images are not erased. The optional Qt-only native host uses Qt clipboard and
desktop positioning, while KDE retains its clipboard and layer-shell path.

Automated tests use only a synthetic image in a temporary directory and an
offscreen clipboard. The Qt-only host's native-panel and native-island checks
open both real QML windows from this fixture and assert privacy blocking.
Physical Windows/macOS window positioning, OS file-dialog and inter-app drag
and drop still require manual host testing.

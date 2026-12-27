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

## Optional native screen capture

On Windows (Qt windows platform) or macOS (Qt cocoa platform), choose
**Capture this screen** in the shelf camera menu. A single explicit click
closes the panel popover, waits 260 ms for it to retract and captures the
screen containing the panel. There is no periodic recording, automatic
capture, permission prompt, or automatic clipboard write. On macOS the
system screen-capture permission is checked before accessing the screen;
if denied, Prizma explains where to enable it. On unsupported hosts and
offscreen test platforms, use the operating system's screenshot shortcut
and select that saved image instead.

The native capture is a fresh temporary PNG, and the preview card expires
after eight seconds of inactivity. Temporary files last until the session
ends, the owner selects **Clear temporary captures**, deletes the individual
temporary capture, or enables private/presentation mode. A maximum of 20
captures is retained; clearing allows new ones. Privacy activation also
cancels a capture still waiting for the popover to retract. Temporary images
are not moved to the trash. Editing a temporary capture offers a Save Copy
dialog for an explicitly chosen permanent PNG destination; existing files
are never overwritten. Dragging the original capture out is a copy action.
There is no claim of secure erasure of system-level temporary storage.

The tests inject synthetic images and permission failures into the storage
boundary; the offscreen native smoke confirms actual capture is unavailable
there. Physical macOS and Windows screen capture has not been tested.

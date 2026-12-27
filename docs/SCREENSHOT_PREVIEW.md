# Portable screenshot preview and editor

Open the file shelf and choose its camera button. Select a local PNG, JPEG,
WebP or BMP image explicitly. This opens a compact, dismissible preview card
with edit, copy and copy-only file drag-out. There is no background image
scan, automatic capture, or write as a consequence of choosing the image.
The trash action is exclusive to Prizma's own capture card, not a selected
source. KDE's existing Spectacle capture flow remains available; Windows and
macOS can select screenshots made with their own platform tools.

The editor provides arrow, frame, pen, marker, text, numbered, pixelation
and opaque-redaction marks, plus a crop selection. Drag a rectangle to select
the export area; a new crop replaces the previous rectangle, and undo/redo
includes cropping. The rest of the picture is dimmed in the editor, not
included in the copied/saved result. Save copy writes a distinct numbered PNG
beside the original on explicit action, using exclusive creation so an existing
file is not overwritten. Copy exports the final image to the system clipboard
only on explicit action. Pixelation is a cosmetic effect, not guaranteed
redaction; a persistent warning is shown while pixelation is present.
The distinct opaque-redaction tool replaces all aligned pixels in the
selected rectangle with opaque black, including earlier annotations and alpha.
Cover the entire sensitive region and inspect the result before sharing.

"Preview output" shows exactly the committed flattened/cropped pixels at
their correct aspect ratio, not the dimmed original or a draft mark.
Output dimensions stay visible; return to editing to change marks, crop,
undo or redo. Both Copy and Save use a fresh cropped pixel buffer, without
the source image's text metadata or pixels outside the crop. Existing files
and the original screenshot are unchanged.

Private and presentation mode close previews and editors, close the chooser
and block preview/copy/discard. Existing system clipboard contents and source
images are not erased. The optional Qt-only native host uses Qt clipboard and
desktop positioning, while KDE retains its clipboard and layer-shell path.

Automated tests use only a synthetic image in a temporary directory and an
offscreen clipboard. The Qt-only host's native-panel and native-island checks
open both real QML windows from this fixture and assert privacy blocking.
The focused portable fixture also exercises real editor redaction and crop
gestures, undo/redo, preview rendering, metadata-free export/copy, and
blocked output on an offscreen synthetic image.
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

## KDE capture privacy transaction

KDE's explicit Spectacle full-screen/region capture retains its normal
Pictures/Prizma PNG, clipboard copy and preview workflow. The external process
now receives a unique output path in an owned temporary directory; a valid
current completion promotes that file to a new numbered PNG when a destination
already exists, rather than overwriting another file. Entering private or
presentation mode invalidates the capture epoch, cancels an owned screenshot
process if still pending, and cleans only its staging directory. Ending the
mode does not revive an earlier timer or completion. An earlier successfully
saved screenshot is untouched. Cleanup is ordinary file removal, not secure
erasure. Existing OS-wide Spectacle sessions or recordings are not stopped.

Starting a region recording is also gated before the 260 ms popover delay and
again at actual launch. An intervening privacy/presentation transition
invalidates that request; a recording already launched by the user remains
under their existing system controls.

Synthetic C++ tests in the notch-privacy-shelf target cover invalidated
capture/record epochs, rejected stale promotion, cleanup, distinct destination
names and prior-file preservation. They were added but deliberately not
compiled or executed during the user's gaming session. Physical Spectacle
region-selection cancellation and the live process/clipboard flow require
later isolated verification.

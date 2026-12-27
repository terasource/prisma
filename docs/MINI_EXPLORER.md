# Read-only mini explorer

Open "Mini file explorer" from the Tools shelf. No directory is inferred,
read at startup, or restored when the pane opens. The explicitly chosen local
folder is scanned through the existing OrganizerFolderListing service. It reads
immediate directory entry metadata only: name, kind and known regular-file
size in bytes. Folder size is intentionally unknown.

The same safety boundary applies: at most 512 immediate entries before a
fail-closed error, 120 eligible references returned, with visible skipped or
truncated counts. Hidden, nonregular, symlink/junction, launcher/script and
executable entries are excluded; remote or unknown filesystems are rejected.
No recursive traversal, content reading, file previews, watch/background
polling, OS explorer integration, or file mutation.

Search and name/size ordering are local to the shown review. Folders stay
grouped above files; zero byte files are distinct from unknown size. The footer
view switch toggles the default list and a compact icon grid (one to four
columns based on available width), using the same shown rows and the same
explicit Enter/Open/Copy controls. Icons are generic file/folder symbols, not
thumbnails: changing modes never reads or opens files. The view preference
lasts only while this pane is open, including navigation; privacy or cancel
resets it. Keyboard-accessible action labels include the reviewed basename,
and clipped names can be read in a hover tooltip. Actions must still match
the active review and an exact visible reference. An explicit
child-folder button revalidates the selected row before a new one-shot scan.
Back and Forward share the same explicitly selected-root ancestry, capped
at 12 levels. Back remembers only successful child visits. Forward performs
one new bounded scan after the exact destination is still present as an
immediate child in the current review and passes backend revalidation; a
historical reference alone never authorizes a read. Choosing a new child
branch discards the prior forward path. Manual Refresh preserves the route,
but no rows are cached, and a missing or changed child cannot be reopened
from Forward. A failed child scan does not retain stale results but permits
explicitly returning to its visited parent. The scrollable breadcrumb shows
only selected-root folder names, not arbitrary parent paths above the root.
Each visited ancestor can be selected directly (also by keyboard); the exact
current review token, ancestor index and reference must still match. One new
bounded listing is requested and the skipped visited descendants remain
available to Forward; no intermediate reads or cached directory contents. The explicit copy button revalidates the current reference and
copies its local URL string through the existing clipboard route; it never
copies file contents or launches an application. A separate explicit Open file
button is shown for reviewed PDF, TXT, PNG, JPEG, WebP, GIF, BMP and TIFF regular
files only. The backend checks the original review token, matching file stamp,
local parent, readability and eligibility again immediately before dispatch
through the existing guarded OS file-opening route. Unknown types, scripts,
shortcuts and folders cannot use this action. This is a normal OS open, not a
sandboxed viewer: the chosen external application may read or edit the file;
Prizma does not modify it. Metadata revalidation narrows but cannot eliminate
the OS-level race between path verification and dispatch. Normal OS clipboard history
may retain a copied reference after that explicit action.

The shared listing review token, rows, query, and navigation history are
session-local, canceled on close/private/presentation mode; late results are
ignored. There is no automatic restart or persistence. The entry point is
unavailable in safe/demo/probe or unsupported native hosts, matching the
existing OrganizerFolderListing host guard.

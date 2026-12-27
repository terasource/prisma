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
grouped above files; zero byte files are distinct from unknown size. An explicit
child-folder button revalidates the selected row before a new one-shot scan.
Back is restricted to folders explicitly visited in this pane, capped at
12 levels. A failed child scan does not retain stale results but permits
explicitly returning to its visited parent. Manual Refresh performs a new
bounded scan. The explicit copy button revalidates the current reference and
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

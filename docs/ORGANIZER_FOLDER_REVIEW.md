# Explicit folder grouping review

The existing Organizer's “Scan folder” action is available only with the regular desktop
host listing service. It asks for a folder; it does not infer Desktop/Downloads or scan on
opening. In hosts without the service the existing “Suggest folder” action continues to add
only the explicitly selected directory reference, not enumerate it.

One asynchronous metadata-only request finds immediate eligible files and directories on the
explicitly selected, validated local volume. No recursion, file contents, process launches,
network requests, file moves or edits. The shared `LocalFolderGuard` rejects remote/unknown
filesystems, UNC/mapped network paths, symlink/junction ancestors, and dot segments.
Symlink/junction children, hidden entries, nonregular entries, launcher/script suffixes,
and executable files (including POSIX execute bits) are excluded. Names are sorted
case-insensitively with a deterministic tie break.

- At most 512 immediate entries including skipped; oversized directory returns a generic
  error and no partial listing.
- At most 120 eligible references are returned. Truncation and skipped count are visible.
- One worker request at a time; no periodic scans. Request cancellation stops the worker
  as soon as possible and drops late results. Private/presentation/safe boundaries revoke
  results and prevent new requests; closing the organizer discards the active review.
- Existing data-only `DesktopGrouping` classifies eligible document suffixes as Work
  and directory references as Projects. Other files are unmatched (not silently grouped).
- Directory reviews start with **no selection**, avoiding unexpected bulk reference writes
  or exceeding existing group capacities. Users explicitly check entries. On Apply,
  backend review token, local folder identity, exact selected filename/kind/metadata
  (mtime, birth time when available, size for files), and existing organizer revision are
  revalidated. Stale review returns to an explicit new scan; failed validation adds nothing.
- Only organizer reference records change on successful Apply. Existing Undo restores the
  previous organizer store atomically. Nothing is opened by scanning or applying. File
  references are not promises about future filesystem identity; users may later explicitly
  open a reference through existing organizer behavior.

The Qt-only dedicated fixture covers temporary directories on Linux. Native Windows/macOS
regular hosts share the guarded implementation; their actual local filesystem behavior
still needs platform smoke testing.

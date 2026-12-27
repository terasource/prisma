# Launcher file-search lifecycle

The launcher searches local names on a typed query of at least three characters
using the existing bounded fd backend. The current query owns its result set:
editing or clearing it immediately removes previous results and cancels the old
search. Enter and the folder action cannot open a result from the former query.
Only one finder process can run; a superseding query waits for its old process
to stop and for the existing typing debounce. The original 2.5-second search
deadline and 300-result finder limit are unchanged. Completed current records
can still be shown after a deadline, but unterminated filename fragments and
paths outside the configured root are rejected. NUL-delimited finder output
keeps names containing newlines from becoming fabricated distinct records.

Private clipboard, presentation, safe mode and closing the launcher hide
local file results; privacy changes clear the query instead of replaying it.
The KDE backend is disabled for safe, render and live-probe sessions, and
rejects searches/opens while blocked. Entering private or presentation mode
invalidates any in-flight output. No new background scan or content reads,
clipboard writes, or external-file actions are added. Native hosts without a
finder retain their prior capabilities. The file-root filter is lexical, not a
hostile-filesystem sandbox.

Verification: use the focused file-search-lifecycle-test Qt target. It
substitutes a tiny local synthetic finder and temp fixture records; it never
scans the actual user's home. The offscreen launcher fixture also checks
private transition, stale simulated rows, query clearing, existing Enter-to-open
and explicit unit conversion behavior.

# Read-only process mini

Open **System → Process list** or type `processes`, `process list` or
`süreçler` in the launcher. The first Linux/KDE slice shows only verified
current-user process names (kernel comm), numeric PID, validated CPU share and
resident memory. Search by visible name/PID, sort by CPU, RSS, or name.
There is no process action, signal, kill, restart, renice, resource limit,
command execution, command-line argument, environment, path, network/disk
sampling or other-user row. Windows, macOS and the native preview host show
an unsupported state rather than simulated live process data. Safe mode and
private/presentation modes prevent reading; root-owned desktop sessions are
not enabled.

The process reader is separate from the system-temperature/application
aggregation because that aggregation has a different data contract. The
mini reader opens only numeric, no-follow process directories owned by the
current UID, rejects special files, verifies all four UID fields before and
after the bounded stat read, and emits only four fields. Names are plain-text,
bounded and stripped of control/path-separator characters. UID, startup
identity and CPU counters are never exported. Unreadable, changing or
unverified entries are skipped; a capped/partial sample is explicitly labeled.

CPU is the share of **all** CPU capacity between consecutive valid aggregate
kernel tick and per-process tick measurements. Guest ticks are not double
counted. First samples, PID reuse/start-time changes, counter rollback,
invalid aggregate or impossible deltas are unavailable (–), not guessed.
RAM is RSS pages multiplied by the system page size with bounds checks;
shared memory may appear in multiple processes, so it is not unique ownership.
Unknown or negative RSS is unavailable (–).

A subscription begins only when the pane is explicitly opened and visible.
At most one bounded background sample is active, every two seconds while
visible. The reader caps work at 128 rows, 2048 numeric candidates, bounded
status/stat reads and a 120 ms soft scan budget. The budget is checked between
reads, not a guarantee that a particular kernel syscall can be interrupted.
Closing, hiding, entering privacy/presentation or safe mode stops scheduling,
clears rows and the CPU baseline, and invalidates a pending completion. A
reopened pane obtains a fresh sample and does not reuse old CPU data. Nothing
is written to disk or retained as process history.

Verification: `process-mini-test` passed 5/5 QtTest cases on synthetic temporary
proc roots only, including current UID exclusion, exact emitted fields, malformed
aggregate/RSS, CPU delta/PID reuse, symlink rejection, sample cap, cancellation,
close/reopen and privacy invalidation. Two targeted offscreen panel UI tests
passed with fake process data (explicit system button, sorting/search, private
clear, unsupported launcher route, existing system page); a synthetic screenshot
was visually inspected. The full application and physical Linux/Windows/macOS
hosts were not built or tested for this slice, and no actual process records
were accessed during verification.

# Read-only process mini

Open **System → Process list** or type `processes`, `process list` or
`süreçler` in the launcher. The first Linux/KDE slice shows only verified
current-user process names (kernel comm), numeric PID, validated CPU share and
resident memory. Search by visible name/PID, sort by CPU, RSS, or name.
There is no process action, signal, kill, restart, renice, resource limit,
command execution, command-line argument, environment, path, network/disk
sampling or other-user row. The Windows adapter is a read-only pilot for
verified non-elevated interactive sessions (native Windows validation pending).
A separate macOS pilot exposes verified same-session PID, basename and RSS,
with CPU enabled only on source-audited native clock/release combinations
and explicitly unavailable otherwise. Native positive CPU validation is pending. The Linux
Qt-only native preview host remains unsupported rather than simulating data. Safe mode and
private/presentation modes prevent reading; root-owned desktop sessions are
not enabled.

The process reader is separate from the system-temperature/application
aggregation because that aggregation has a different data contract. The
Linux reader opens only numeric, no-follow process directories owned by the
current UID, rejects special files, verifies all four UID fields before and
after the bounded stat read, and emits only four fields. Names are plain-text,
bounded and stripped of control/path-separator characters. UID, startup
identity and CPU counters are never exported. Unreadable, changing or
unverified entries are skipped; a capped/partial sample is explicitly labeled.

CPU is the share of **all** CPU capacity between consecutive valid aggregate
kernel tick and per-process tick measurements. Guest ticks are not double
counted. First samples, PID reuse/start-time changes, counter rollback,
invalid aggregate or impossible deltas are unavailable (–), not guessed.
On Linux, RAM is RSS pages multiplied by the system page size with bounds checks;
shared memory may appear in multiple processes, so it is not unique ownership.
Unknown or negative RSS is unavailable (–).

A subscription begins only when the pane is explicitly opened and visible.
At most one bounded background sample is active, every two seconds while
visible. Each reader caps work at 128 rows, 2048 numeric candidates and a 120 ms
soft scan budget. Linux additionally bounds status/stat reads. The budget is checked between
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

## Windows read-only pilot

The adapter is constructed only for regular native Windows sessions (never
safe mode, packaged trial, or native check). It uses the existing pane
subscription and cancellation generation; opening the application or another
pane never enumerates processes. First, the current token must prove a
non-elevated, non-UIAccess, low/medium integrity interactive session. A worker
enumerates a bounded numeric PID set and opens only
`PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE` handles with no inheritance.
A process token must match the current binary user SID and session ID while
also meeting the non-elevated/integrity/UIAccess restrictions. Inaccessible,
unverified, elevated, and other-session/user processes are skipped.

Only after establishing that scope does the worker obtain a Toolhelp process
snapshot for executable basenames. It copies names only for previously
authorized, still-live handles; the handle is held and the token/liveness
checked around the snapshot and metrics. No module enumeration, image path,
command line, process-memory read, token adjustment, debug privilege, or control
access is used. Unexpected path-like names are rejected. The first phase
reserves part of the existing scan budget for the basename snapshot; the
worker checks cancellation again before and after the OS calls. In-flight
calls may take longer than the soft budget but are never exposed after hiding
or privacy cancellation.

Start identity and process kernel/user times come from
[GetProcessTimes](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getprocesstimes).
For single-processor-group systems the aggregate is kernel (including idle)
plus user from [GetSystemTimes](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getsystemtimes);
multi-group hosts return unavailable CPU rather than a misleading percentage.
Resident memory is the working-set size from
[GetProcessMemoryInfo](https://learn.microsoft.com/en-us/windows/win32/api/psapi/nf-psapi-getprocessmemoryinfo),
which supports the limited query handle. Unavailable metrics remain dashes.
The shared delta rejects PID reuse and impossible CPU samples. Windows
[PROCESSENTRY32W](https://learn.microsoft.com/en-us/windows/win32/api/tlhelp32/ns-tlhelp32-processentry32w)
provides the basename; the separate full-path API is not used.

The shared lifecycle and owner policy have synthetic tests on Linux; Linux
does not scan Windows or actual host processes. The Windows-only CTest
`windows-process-monitor` uses only its own test PID (plus 0), not a general
host enumeration, to check name/identity/CPU/RSS/field count. If the CI runner
is elevated or otherwise lacks an eligible interactive current token, it
asserts refusal then explicitly skips positive Windows measurement. A passing
policy/refusal test does not establish positive native process coverage.
Windows hosted compilation/execution and physical Windows validation remain
pending until evidence is available.

## macOS read-only pilot

The native macOS adapter uses the same explicit-pane lifecycle and cancellation
generation as Linux/Windows. It requires a regular non-root current process
whose real/effective/saved UID and GID agree, no set-ID/system/exit flag, a
positive POSIX session ID, and a logged-in active console GUI session whose
numeric UID matches the current process. The
[Core Graphics session dictionary](https://developer.apple.com/documentation/coregraphics/window-server-session-properties?language=objc)
is checked before any scan and again before exposure. Fast-user-switched,
headless/SSH, root, incomplete-login, and unverified sessions are refused.

The SDK libproc reader uses `proc_listpids(PROC_UID_ONLY, uid,…)`, which selects
effective UID in the kernel. It bounds the candidate list (2048), rows (128)
and a 120 ms soft scan budget, filtering each candidate to the same POSIX
session and exact real/effective/saved UID and GID; set-ID/system/exiting/zombie
or unverified entries are skipped. This intentionally omits other POSIX
sessions even for the same user. A bounded `PROC_PIDTBSDINFO` identity read
precedes `PROC_PIDTASKALLINFO`; the combined BSD/task record and a final BSD
read must agree on exact PID and start time (seconds + microseconds, checked
for overflow), owner, group and session. A changing or reused PID is not a
row. The only published name is a bounded kernel basename, not the executable
path; path-like values are rejected. No path/argv/environment, signal, control,
token escalation or kernel task-port request is made.

Apple's [libproc SDK interface](https://github.com/apple-oss-distributions/xnu/blob/main/libsyscall/wrappers/libproc/libproc.h)
warns that these interfaces may change. The reader therefore demands exact
record lengths and fails closed rather than guessing. The
[SDK data structures](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/sys/proc_info.h)
explicitly label resident memory size in bytes; the task CPU fields do not
specify portable units. CPU therefore requires the narrower audited clock
model below, and is never inferred on other releases.

The Linux common tests cover synthetic owner/session/privilege/start-identity
rejection, the audited timebase and aggregate math, masked wrap/domain/CPU
count change, and the unavailable CPU state. The conditional macOS-only CTest
`mac-process-monitor` uses only its own test PID plus invalid PID 0, never
a broad process scan. If the runner lacks a verified active console user
session, it verifies explicit refusal then skips the positive measurements.
Successful refusal/policy verification is not positive native process
coverage. The earlier RSS-only Mac pilot compiled and packaged in hosted CI.
This new CPU calculation's native compilation and physical calibration
remain pending; the self-only test can assert positive CPU values only on an
eligible, source-audited native host.

### Source-audited Mac CPU clock

The following exact published Apple XNU releases were inspected for
`fill_taskprocinfo`, `processor_cpu_load_info`, and `clock_timebase_init`
and their native timer/timebase implementation:

- [8020.140.41](https://github.com/apple-oss-distributions/xnu/tree/xnu-8020.140.41),
  [8796.141.3](https://github.com/apple-oss-distributions/xnu/tree/xnu-8796.141.3),
  [10063.141.1](https://github.com/apple-oss-distributions/xnu/tree/xnu-10063.141.1),
  [11215.81.4](https://github.com/apple-oss-distributions/xnu/tree/xnu-11215.81.4).
- Tahoe updates: [12377.1.9](https://github.com/apple-oss-distributions/xnu/tree/xnu-12377.1.9),
  [12377.41.6](https://github.com/apple-oss-distributions/xnu/tree/xnu-12377.41.6),
  [12377.61.12](https://github.com/apple-oss-distributions/xnu/tree/xnu-12377.61.12),
  [12377.81.4](https://github.com/apple-oss-distributions/xnu/tree/xnu-12377.81.4),
  [12377.101.15](https://github.com/apple-oss-distributions/xnu/tree/xnu-12377.101.15),
  [12377.121.6](https://github.com/apple-oss-distributions/xnu/tree/xnu-12377.121.6).

In [older 8020 task accounting](https://github.com/apple-oss-distributions/xnu/blob/xnu-8020.140.41/osfmk/kern/bsd_kern.c),
the task sums accumulated native timer values, and the
[scheduler](https://github.com/apple-oss-distributions/xnu/blob/xnu-8020.140.41/osfmk/kern/sched_prim.c)
updates these with absolute-time timestamps. In
[12377.121.6 task accounting](https://github.com/apple-oss-distributions/xnu/blob/xnu-12377.121.6/osfmk/kern/bsd_kern.c),
the same two task fields are filled from the recount native Mach-time totals.
The [per-CPU accounting](https://github.com/apple-oss-distributions/xnu/blob/xnu-12377.121.6/osfmk/kern/processor.c)
exports user/system/idle BSD ticks by dividing its native time counters by the
clock interval; [the interval](https://github.com/apple-oss-distributions/xnu/blob/xnu-12377.121.6/osfmk/kern/clock.c)
is initialized from 10 ms using native absolute-time conversion.
[ARM](https://github.com/apple-oss-distributions/xnu/blob/xnu-12377.121.6/osfmk/arm/rtclock.c)
uses the hardware frequency; [Intel](https://github.com/apple-oss-distributions/xnu/blob/xnu-12377.121.6/osfmk/i386/rtclock.c)
uses one nanosecond per native unit. Apple's
[timebase Q&A](https://developer.apple.com/library/archive/qa/qa1643/_index.html)
specifies the runtime numerator/denominator conversion. Apple's
[Rosetta documentation](https://developer.apple.com/documentation/apple-silicon/about-the-rosetta-translation-environment)
and [WWDC architecture session](https://developer.apple.com/videos/play/wwdc2020/10686/?time=1078)
describe the translated-process clock difference.

Runtime CPU enablement requires an exact reviewed release tag and matching
native RELEASE architecture (not merely a major version), nontranslated
caller, and a runtime `mach_timebase_info` ratio that yields an integer
native frequency. Its BSD tick quantum is
`floor((1,000,000,000 × denom / numer) / 100)` native time units; zero,
overflow, unknown, debug, or translated clocks are rejected. Intel 1:1
therefore gives 10,000,000 units/tick; a 125:3 ARM ratio yields 240,000.
This exact-tag restriction is deliberate: the underlying libproc header
does not promise stable units across unreviewed patches or future kernels.
A newer kernel without an audited source release (including macOS 27 if
unreviewed) still gets PID/name/RSS and shows CPU unavailable, not a guess.
The reviewer may extend the small table when the exact source is checked.

Only while the existing pane is actively sampled, non-privileged
`host_processor_info(PROCESSOR_CPU_LOAD_INFO)` supplies actual per-CPU
user/system/idle/nice counters for at most 256 logical CPUs (four unsigned
32-bit values per CPU). The adapter sums them in 64 bit, converts the BSD
aggregate to native Mach units using the checked quantum, and compares it
with process user+system deltas in the same clock domain. CPU percent is the
process's share of all sampled processor time, not a clock-frequency estimate.
These are quantized 10 ms aggregate counters, so this remains a sampled
percentage, not a physical calibration or exact instantaneous reading.
The optional per-counter baseline is in memory only, cleared with the
existing scope; any per-counter rollback/wrap, changed counter count or
quantum, unavailable aggregate, changed process start or impossible delta
produces a dash and fresh baseline rather than an invented value.
No additional process scan, persistent history, permission or control path
was introduced.

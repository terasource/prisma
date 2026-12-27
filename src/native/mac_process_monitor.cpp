#include "mac_process_monitor.h"
#include "mac_process_scope.h"
#include "mac_cpu_clock.h"

#include <CoreGraphics/CoreGraphics.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach/mach_host.h>
#include <mach/mach_time.h>
#include <mach/processor_info.h>
#include <sys/sysctl.h>
#include <sys/proc.h>
#include <sys/proc_info.h>
#include <unistd.h>

#include <QElapsedTimer>
#include <QSet>
#include <array>
#include <algorithm>
#include <cerrno>
#include <iterator>
#include <limits>
#include <utility>

namespace {
constexpr int maxRows = 128;
constexpr int maxCandidates = 2048;
constexpr int scanBudgetMs = 120;

bool stopped(const std::atomic_bool *cancelled) { return cancelled && cancelled->load(); }

quint64 auditedInterval()
{
    // Called once per native process. This reads only OS version/clock
    // metadata; no process or processor-load scan occurs until watch(true).
    static const quint64 result = []() -> quint64 {
        int translated = 0;
        size_t translatedSize = sizeof(translated);
        if (sysctlbyname("sysctl.proc_translated", &translated, &translatedSize, nullptr, 0) != 0) {
            if (errno != ENOENT) return 0; // Apple's documented native Intel absence
            translated = 0;
        } else if (translatedSize != sizeof(translated) || translated != 0) {
            return 0; // Rosetta clock domain is different; fail closed
        }
        std::array<char, 1024> version{};
        size_t size = version.size();
        if (sysctlbyname("kern.version", version.data(), &size, nullptr, 0) != 0
            || size < 2 || size > version.size() || version[size - 1] != '\0') return 0;
        const QByteArray kernel(version.data(), qsizetype(size - 1));
        if (kernel.contains('\0')) return 0;
        mach_timebase_info_data_t timebase{};
        if (mach_timebase_info(&timebase) != KERN_SUCCESS) return 0;
#if defined(__arm64__) || defined(__aarch64__)
        return macAuditedCpuInterval(kernel, MacCpuArchitecture::Arm, false, timebase.numer, timebase.denom);
#elif defined(__x86_64__)
        return macAuditedCpuInterval(kernel, MacCpuArchitecture::Intel, false, timebase.numer, timebase.denom);
#else
        return 0;
#endif
    }();
    return result;
}

void readAggregate(ProcessFrame &frame)
{
    const auto interval = auditedInterval();
    if (!interval) return;
    static_assert(CPU_STATE_MAX == macCpuStates);
    static_assert(PROCESSOR_CPU_LOAD_INFO_COUNT == macCpuStates);
    const mach_port_t host = mach_host_self();
    if (!MACH_PORT_VALID(host)) return;
    natural_t processors = 0;
    processor_info_array_t data = nullptr;
    mach_msg_type_number_t count = 0;
    const auto result = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &processors, &data, &count);
    mach_port_deallocate(mach_task_self(), host);
    QList<quint32> counters;
    if (result == KERN_SUCCESS && data && processors > 0 && processors <= macMaximumCpus
        && count == processors * macCpuStates) {
        counters.reserve(count);
        for (mach_msg_type_number_t i = 0; i < count; ++i)
            counters.append(quint32(data[i])); // SDK cpu_ticks is unsigned 32-bit
    }
    if (data) vm_deallocate(mach_task_self(), reinterpret_cast<vm_address_t>(data), vm_size_t(count) * sizeof(integer_t));
    const auto total = macAggregateMachTicks(counters, interval);
    if (!total) return;
    frame.total = total;
    frame.totalValid = true;
    frame.aggregateCounters = std::move(counters);
    frame.aggregateQuantum = interval;
}

bool onConsole(uid_t uid)
{
    // Apple documents these exact typed properties. A GUI session alone is
    // insufficient: fast-user-switched or incomplete login sessions refuse.
    const CFDictionaryRef dictionary = CGSessionCopyCurrentDictionary();
    if (!dictionary) return false;
    const auto user = CFDictionaryGetValue(dictionary, kCGSessionUserIDKey);
    const auto active = CFDictionaryGetValue(dictionary, kCGSessionOnConsoleKey);
    const auto loggedIn = CFDictionaryGetValue(dictionary, kCGSessionLoginDoneKey);
    qint64 consoleUid = -1;
    const bool valid = user && CFGetTypeID(user) == CFNumberGetTypeID()
        && CFNumberGetValue(static_cast<CFNumberRef>(user), kCFNumberSInt64Type, &consoleUid)
        && consoleUid == qint64(uid)
        && active && CFGetTypeID(active) == CFBooleanGetTypeID() && CFBooleanGetValue(static_cast<CFBooleanRef>(active))
        && loggedIn && CFGetTypeID(loggedIn) == CFBooleanGetTypeID() && CFBooleanGetValue(static_cast<CFBooleanRef>(loggedIn));
    CFRelease(dictionary);
    return valid;
}

MacProcessIdentity identity(const proc_bsdinfo &bsd, pid_t session)
{
    const bool unsafe = session <= 0 || bsd.pbi_status == SZOMB || bsd.pbi_status == SIDL
        || bsd.pbi_status == 0 || (bsd.pbi_flags & (PROC_FLAG_SYSTEM | PROC_FLAG_INEXIT | PROC_FLAG_PSUGID));
    return {bsd.pbi_pid, quint32(bsd.pbi_uid), quint32(bsd.pbi_ruid), quint32(bsd.pbi_svuid),
            quint32(bsd.pbi_gid), quint32(bsd.pbi_rgid), quint32(bsd.pbi_svgid), session > 0 ? quint32(session) : 0,
            bsd.pbi_start_tvsec, bsd.pbi_start_tvusec, unsafe};
}

bool readBsd(pid_t pid, proc_bsdinfo &info)
{
    return pid > 0 && proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, int(sizeof(info))) == int(sizeof(info))
        && info.pbi_pid == quint32(pid);
}

MacProcessScope currentScope()
{
    const auto uid = getuid(), group = getgid();
    const auto session = getsid(0);
    if (!uid || !group || uid != geteuid() || group != getegid() || session <= 0 || !onConsole(uid)) return {};
    MacProcessScope scope{quint32(uid), quint32(group), quint32(session), true};
    proc_bsdinfo self{};
    // Also verify saved IDs and set-ID/system flags on our own process.
    if (!readBsd(getpid(), self) || !macProcessAllowed(scope, identity(self, getsid(0)))) return {};
    return scope;
}

template <size_t N> QString safeName(const char (&name)[N])
{
    const auto end = std::find(std::begin(name), std::end(name), '\0');
    if (end == std::end(name)) return {};
    const QString source = QString::fromUtf8(name, qsizetype(end - std::begin(name)));
    if (source.contains(u'/') || source.contains(u'\\') || source.contains(u':')) return {};
    QString result;
    for (const auto ch : source.left(32))
        if (ch.isPrint() && ch.category() != QChar::Other_Format) result.append(ch);
    return result.trimmed();
}

QString safeBaseName(const proc_bsdinfo &info)
{
    // These are kernel command names; no proc_pidpath, argv, environment,
    // process title, or executable path is requested or reconstructed.
    const QString longName = safeName(info.pbi_name);
    return longName.isEmpty() ? safeName(info.pbi_comm) : longName;
}

ProcessFrame readOwned(const MacProcessScope &own, const QList<uint> &pids, QElapsedTimer &budget,
                       bool partial, const std::atomic_bool *cancelled)
{
    ProcessFrame frame;
    if (!own.allowed() || stopped(cancelled)) return frame;
    frame.available = true;
    frame.partial = partial;
    // Known native clocks only. The actual system aggregate is sampled in the
    // same watch cycle and converted to the process counter's Mach units.
    if (!stopped(cancelled) && budget.elapsed() < scanBudgetMs) readAggregate(frame);
    QSet<uint> seen;
    for (const uint raw : pids) {
        if (stopped(cancelled)) return {};
        if (budget.elapsed() >= scanBudgetMs || seen.size() >= maxCandidates || frame.processes.size() >= maxRows) {
            frame.partial = true;
            break;
        }
        if (!raw || raw > uint(std::numeric_limits<pid_t>::max()) || seen.contains(raw)) continue;
        seen.insert(raw);
        const auto pid = pid_t(raw);
        const auto sessionBefore = getsid(pid);
        if (sessionBefore <= 0 || quint32(sessionBefore) != own.session) continue;
        proc_bsdinfo before{};
        if (!readBsd(pid, before)) continue;
        const auto first = identity(before, sessionBefore);
        if (!macProcessAllowed(own, first) || stopped(cancelled)) continue;

        // One bounded call pairs BSD identity with task resident bytes. Compare
        // exact start/owner/session on both sides to reject a reused PID or
        // a credential change before any row is appended.
        proc_taskallinfo sample{};
        if (proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &sample, int(sizeof(sample))) != int(sizeof(sample))
            || sample.pbsd.pbi_pid != raw || stopped(cancelled)) continue;
        const auto middle = identity(sample.pbsd, getsid(pid));
        if (!sameMacProcess(own, first, middle)) continue;
        proc_bsdinfo after{};
        if (!readBsd(pid, after) || stopped(cancelled)) continue;
        const auto last = identity(after, getsid(pid));
        if (!sameMacProcess(own, middle, last)) continue;
        const QString name = safeBaseName(sample.pbsd);
        if (name.isEmpty() || name != safeBaseName(after)) continue;

        ProcessCounter record;
        record.pid = raw;
        record.name = name;
        record.start = macProcessStart(middle);
        if (frame.totalValid && sample.ptinfo.pti_total_user <= std::numeric_limits<quint64>::max() - sample.ptinfo.pti_total_system) {
            record.ticks = sample.ptinfo.pti_total_user + sample.ptinfo.pti_total_system;
            record.ticksValid = true;
        }
        if (sample.ptinfo.pti_resident_size <= quint64(std::numeric_limits<qint64>::max()))
            record.ramBytes = qint64(sample.ptinfo.pti_resident_size);
        frame.processes.append(record);
    }
    if (stopped(cancelled)) return {};
    const auto after = currentScope();
    if (!after.allowed() || after.user != own.user || after.group != own.group || after.session != own.session) return {};
    return stopped(cancelled) ? ProcessFrame{} : frame;
}
}

bool macProcessMonitorSupported()
{
    return currentScope().allowed();
}

bool macProcessCpuSupported()
{
    return auditedInterval() != 0;
}

ProcessFrame readMacProcessFrame(const std::atomic_bool *cancelled)
{
    if (stopped(cancelled)) return {};
    QElapsedTimer budget;
    budget.start();
    const auto own = currentScope();
    if (!own.allowed() || stopped(cancelled)) return {};
    // The kernel's PROC_UID_ONLY filter is effective UID. Real and saved UID
    // still have to match in the per-process identity before reading metrics.
    std::array<pid_t, maxCandidates> ids{};
    const int bytes = proc_listpids(PROC_UID_ONLY, own.user, ids.data(), int(sizeof(ids)));
    if (bytes <= 0 || bytes > int(sizeof(ids)) || bytes % int(sizeof(pid_t))) return {};
    QList<uint> pids;
    pids.reserve(bytes / int(sizeof(pid_t)));
    for (int i = 0; i < bytes / int(sizeof(pid_t)); ++i)
        if (ids[size_t(i)] > 0) pids.append(uint(ids[size_t(i)]));
    return readOwned(own, pids, budget, bytes == int(sizeof(ids)), cancelled);
}

ProcessFrame readMacProcessFrameForPids(const QList<uint> &pids, const std::atomic_bool *cancelled)
{
    if (stopped(cancelled)) return {};
    QElapsedTimer budget;
    budget.start();
    return readOwned(currentScope(), pids, budget, false, cancelled);
}

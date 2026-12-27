#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#include <windows.h>
#include <psapi.h>
#include <tlhelp32.h>

#include "windows_process_monitor.h"
#include "windows_process_scope.h"
#include <QElapsedTimer>
#include <QSet>
#include <array>
#include <cstring>
#include <algorithm>
#include <iterator>
#include <limits>
#include <utility>
#include <vector>

namespace {
constexpr int maxRows = 128;
constexpr int maxCandidates = 2048;
constexpr int candidateBudgetMs = 70;
constexpr int scanBudgetMs = 120;
constexpr int maxNameEntries = 4096;

class Handle final {
public:
    explicit Handle(HANDLE value = nullptr) : m_value(value) {}
    ~Handle() { if (valid()) CloseHandle(m_value); }
    Handle(const Handle &) = delete;
    Handle &operator=(const Handle &) = delete;
    Handle(Handle &&other) noexcept : m_value(std::exchange(other.m_value, nullptr)) {}
    bool valid() const { return m_value && m_value != INVALID_HANDLE_VALUE; }
    HANDLE get() const { return m_value; }
private:
    HANDLE m_value;
};

bool stopped(const std::atomic_bool *cancelled) { return cancelled && cancelled->load(); }

WindowsProcessScope tokenScope(HANDLE process)
{
    HANDLE rawToken = nullptr;
    if (!OpenProcessToken(process, TOKEN_QUERY, &rawToken)) return {};
    const Handle token(rawToken);
    // TOKEN_USER and TOKEN_MANDATORY_LABEL both carry a bounded SID.
    alignas(void *) std::array<BYTE, 1024> user{}, integrity{};
    DWORD returned = 0, session = 0, uiAccess = 0;
    TOKEN_ELEVATION elevation{};
    if (!GetTokenInformation(token.get(), TokenUser, user.data(), DWORD(user.size()), &returned)
        || returned < sizeof(TOKEN_USER)) return {};
    const auto *owner = reinterpret_cast<const TOKEN_USER *>(user.data());
    if (!owner->User.Sid || !IsValidSid(owner->User.Sid)) return {};
    const DWORD sidLength = GetLengthSid(owner->User.Sid);
    if (!sidLength || sidLength > SECURITY_MAX_SID_SIZE) return {};
    if (!GetTokenInformation(token.get(), TokenSessionId, &session, sizeof(session), &returned)
        || returned != sizeof(session)
        || !GetTokenInformation(token.get(), TokenElevation, &elevation, sizeof(elevation), &returned)
        || returned != sizeof(elevation)
        || !GetTokenInformation(token.get(), TokenUIAccess, &uiAccess, sizeof(uiAccess), &returned)
        || returned != sizeof(uiAccess)
        || !GetTokenInformation(token.get(), TokenIntegrityLevel, integrity.data(), DWORD(integrity.size()), &returned)
        || returned < sizeof(TOKEN_MANDATORY_LABEL)) return {};
    const auto *label = reinterpret_cast<const TOKEN_MANDATORY_LABEL *>(integrity.data());
    if (!label->Label.Sid || !IsValidSid(label->Label.Sid)) return {};
    const SID_IDENTIFIER_AUTHORITY mandatory = SECURITY_MANDATORY_LABEL_AUTHORITY;
    const auto *authority = GetSidIdentifierAuthority(label->Label.Sid);
    if (!authority || std::memcmp(authority, &mandatory, sizeof(mandatory)) != 0
        || *GetSidSubAuthorityCount(label->Label.Sid) != 1) return {};
    const DWORD level = *GetSidSubAuthority(label->Label.Sid, 0);
    return {QByteArray(reinterpret_cast<const char *>(owner->User.Sid), qsizetype(sidLength)),
            quint32(session), true, elevation.TokenIsElevated != 0, level <= SECURITY_MANDATORY_MEDIUM_RID, uiAccess != 0};
}

bool alive(HANDLE process, DWORD pid)
{
    // A live held handle on both sides of the name snapshot prevents a PID
    // reused between enumeration and inspection from inheriting a stale name.
    return GetProcessId(process) == pid && WaitForSingleObject(process, 0) == WAIT_TIMEOUT;
}

quint64 timeValue(const FILETIME &value)
{
    return (quint64(value.dwHighDateTime) << 32) | quint64(value.dwLowDateTime);
}
bool sumTimes(const FILETIME &kernel, const FILETIME &user, quint64 &sum)
{
    const auto k = timeValue(kernel), u = timeValue(user);
    if (k > std::numeric_limits<quint64>::max() - u) return false;
    sum = k + u;
    return true;
}
bool readCounters(HANDLE process, ProcessCounter &record)
{
    FILETIME created{}, exited{}, kernel{}, user{};
    if (!GetProcessTimes(process, &created, &exited, &kernel, &user)) return false;
    record.start = timeValue(created);
    if (!record.start) return false;
    record.ticksValid = sumTimes(kernel, user, record.ticks);
    PROCESS_MEMORY_COUNTERS memory{};
    memory.cb = sizeof(memory);
    if (GetProcessMemoryInfo(process, &memory, sizeof(memory))
        && quint64(memory.WorkingSetSize) <= quint64(std::numeric_limits<qint64>::max()))
        record.ramBytes = qint64(memory.WorkingSetSize);
    return true;
}
QString safeBaseName(const PROCESSENTRY32W &entry)
{
    const auto end = std::find(std::begin(entry.szExeFile), std::end(entry.szExeFile), L'\0');
    if (end == std::end(entry.szExeFile)) return {};
    const QString source = QString::fromWCharArray(entry.szExeFile, qsizetype(end - std::begin(entry.szExeFile)));
    // Toolhelp exposes executable basename, not a path. Fail closed if an
    // unexpected platform result resembles a path; never trim a path into UI.
    if (source.contains(u'/') || source.contains(u'\\') || source.contains(u':')) return {};
    QString name;
    for (const auto ch : source.left(32))
        if (ch.isPrint() && ch.category() != QChar::Other_Format) name.append(ch);
    return name.trimmed();
}

struct Candidate {
    DWORD pid;
    Handle process;
};

ProcessFrame readOwned(const WindowsProcessScope &own, const QList<uint> &pids, QElapsedTimer &budget,
                       bool partial, const std::atomic_bool *cancelled)
{
    ProcessFrame frame;
    if (!own.allowed() || stopped(cancelled)) return frame;
    frame.available = true;
    frame.partial = partial;
    // The aggregate from GetSystemTimes is all CPU capacity on one processor
    // group only. Multi-group hosts must show CPU as unavailable, not estimate.
    if (GetActiveProcessorGroupCount() == 1) {
        FILETIME idle{}, kernel{}, user{};
        frame.totalValid = GetSystemTimes(&idle, &kernel, &user)
            && sumTimes(kernel, user, frame.total) && frame.total > 0;
    }

    std::vector<Candidate> candidates;
    candidates.reserve(maxRows);
    QSet<uint> seen;
    for (uint pid : pids) {
        if (stopped(cancelled)) return {};
        if (budget.elapsed() >= candidateBudgetMs || seen.size() >= maxCandidates || candidates.size() >= maxRows) {
            frame.partial = true;
            break;
        }
        if (!pid || seen.contains(pid)) continue;
        seen.insert(pid);
        Handle process(OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE, FALSE, DWORD(pid)));
        if (!process.valid() || !alive(process.get(), DWORD(pid))
            || !sameWindowsProcessScope(own, tokenScope(process.get()))) continue;
        candidates.push_back(Candidate{DWORD(pid), std::move(process)});
    }
    if (stopped(cancelled)) return {};
    if (candidates.empty()) return frame;
    if (budget.elapsed() >= scanBudgetMs) { frame.partial = true; return frame; }

    // Only numeric PIDs were enumerated initially. Obtain the executable
    // basename snapshot after opening/authorizing handles. Copy a name only
    // for a verified candidate still alive after this snapshot.
    Handle snapshot(CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0));
    if (stopped(cancelled)) return {};
    if (!snapshot.valid()) return {};
    PROCESSENTRY32W entry{};
    entry.dwSize = sizeof(entry);
    if (!Process32FirstW(snapshot.get(), &entry)) return {};
    int visited = 0;
    do {
        if (stopped(cancelled)) return {};
        if (budget.elapsed() >= scanBudgetMs || visited++ >= maxNameEntries) {
            frame.partial = true;
            break;
        }
        const auto found = std::find_if(candidates.begin(), candidates.end(),
            [&](const Candidate &candidate) { return candidate.pid == entry.th32ProcessID; });
        if (found == candidates.end()) continue;
        const auto handle = found->process.get();
        if (!alive(handle, found->pid) || !sameWindowsProcessScope(own, tokenScope(handle))) continue;
        ProcessCounter record;
        record.pid = uint(found->pid);
        record.name = safeBaseName(entry);
        if (record.name.isEmpty() || !readCounters(handle, record)) continue;
        if (!alive(handle, found->pid) || !sameWindowsProcessScope(own, tokenScope(handle))) continue;
        frame.processes.append(record);
    } while (Process32NextW(snapshot.get(), &entry));
    if (GetLastError() != ERROR_NO_MORE_FILES) frame.partial = true;
    if (stopped(cancelled) || !sameWindowsProcessScope(own, tokenScope(GetCurrentProcess()))) return {};
    return frame;
}
}

bool windowsProcessMonitorSupported()
{
    return tokenScope(GetCurrentProcess()).allowed();
}

ProcessFrame readWindowsProcessFrame(const std::atomic_bool *cancelled)
{
    if (stopped(cancelled)) return {};
    QElapsedTimer budget;
    budget.start();
    const auto own = tokenScope(GetCurrentProcess());
    if (!own.allowed() || stopped(cancelled)) return {};
    std::array<DWORD, maxCandidates> ids{};
    DWORD bytes = 0;
    if (!EnumProcesses(ids.data(), DWORD(sizeof(ids)), &bytes) || bytes > sizeof(ids) || bytes % sizeof(DWORD)) return {};
    QList<uint> pids;
    pids.reserve(qsizetype(bytes / sizeof(DWORD)));
    for (DWORD i = 0; i < bytes / sizeof(DWORD); ++i) pids.append(uint(ids[i]));
    return readOwned(own, pids, budget, bytes == sizeof(ids), cancelled);
}

ProcessFrame readWindowsProcessFrameForPids(const QList<uint> &pids, const std::atomic_bool *cancelled)
{
    if (stopped(cancelled)) return {};
    QElapsedTimer budget;
    budget.start();
    return readOwned(tokenScope(GetCurrentProcess()), pids, budget, false, cancelled);
}

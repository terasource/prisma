#include "process_monitor.h"

#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <cerrno>
#include <limits>
#include <utility>

namespace {
constexpr int maxRows = 128;
constexpr int maxCandidates = 2048;
constexpr int scanBudgetMs = 120;

class Descriptor final
{
public:
    explicit Descriptor(int fd) : fd(fd) {}
    ~Descriptor() { if (fd >= 0) ::close(fd); }
    Descriptor(const Descriptor &) = delete;
    Descriptor &operator=(const Descriptor &) = delete;
    const int fd;
};
bool stopped(const std::atomic_bool *cancelled) { return cancelled && cancelled->load(); }

QByteArray readAt(int directory, const char *name, qsizetype limit,
                  const std::atomic_bool *cancelled, uint expectedOwner = uint(-1))
{
    if (stopped(cancelled)) return {};
    Descriptor file(::openat(directory, name, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC));
    struct stat info {};
    if (file.fd < 0 || ::fstat(file.fd, &info) != 0 || !S_ISREG(info.st_mode)
        || (expectedOwner != uint(-1) && info.st_uid != expectedOwner)) return {};
    QByteArray result;
    char buffer[1024];
    while (result.size() < limit && !stopped(cancelled)) {
        const auto count = ::read(file.fd, buffer, qMin<qsizetype>(sizeof(buffer), limit - result.size()));
        if (count < 0) return {};
        if (!count) return result;
        result.append(buffer, count);
    }
    return {}; // Fail closed on truncation or cancellation.
}

bool unsignedNumber(const QByteArray &text, quint64 &value)
{
    if (text.isEmpty()) return false;
    for (char c : text) if (c < '0' || c > '9') return false;
    bool valid = false;
    value = text.toULongLong(&valid);
    return valid;
}

bool ownedStatus(const QByteArray &status, uint user)
{
    for (const auto &line : status.split('\n')) {
        if (!line.startsWith("Uid:")) continue;
        const auto ids = line.mid(4).simplified().split(' ');
        if (ids.size() != 4) return false;
        for (const auto &id : ids) {
            quint64 parsed = 0;
            if (!unsignedNumber(id, parsed) || parsed != user) return false;
        }
        return true;
    }
    return false;
}

bool cpuTotal(const QByteArray &raw, quint64 &total)
{
    const auto fields = raw.simplified().split(' ');
    if (fields.value(0) != "cpu" || fields.size() < 9) return false;
    total = 0;
    // guest and guest_nice are already included in user and nice.
    for (int i = 1; i < 9; ++i) {
        quint64 value = 0;
        if (!unsignedNumber(fields.at(i), value) || value > std::numeric_limits<quint64>::max() - total) return false;
        total += value;
    }
    return total > 0;
}

bool parseProcess(const QByteArray &raw, uint pid, qint64 pageSize, ProcessCounter &record)
{
    const auto start = raw.indexOf('('), end = raw.lastIndexOf(')');
    quint64 rawPid = 0;
    if (start <= 0 || end <= start || !unsignedNumber(raw.left(start).trimmed(), rawPid) || rawPid != pid)
        return false;
    const auto fields = raw.mid(end + 1).simplified().split(' ');
    // Field 3 is state; fields 14/15 are own CPU ticks, 22 start time, 24 RSS pages.
    if (fields.size() < 22 || fields[0].size() != 1) return false;
    record.pid = pid;
    const QString rawName = QString::fromUtf8(raw.mid(start + 1, end - start - 1)).left(32);
    for (const auto c : rawName)
        if (c.isPrint() && c != u'/' && c != u'\\') record.name.append(c);
    record.name = record.name.trimmed();
    quint64 userTicks = 0, systemTicks = 0;
    record.ticksValid = unsignedNumber(fields[11], userTicks) && unsignedNumber(fields[12], systemTicks)
        && unsignedNumber(fields[19], record.start) && userTicks <= std::numeric_limits<quint64>::max() - systemTicks;
    if (record.ticksValid) record.ticks = userTicks + systemTicks;
    quint64 pages = 0;
    if (pageSize > 0 && unsignedNumber(fields[21], pages) && pages <= quint64(std::numeric_limits<qint64>::max() / pageSize))
        record.ramBytes = qint64(pages) * pageSize;
    return true;
}
}

ProcessFrame readProcessFrame(const QString &root, uint user, qint64 pageSize, const std::atomic_bool *cancelled)
{
    ProcessFrame frame;
    if (stopped(cancelled) || user == uint(-1) || pageSize <= 0) return frame;
    Descriptor directory(::open(QFile::encodeName(root).constData(), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC));
    if (directory.fd < 0) return frame;
    frame.available = true;
    QElapsedTimer budget;
    budget.start();
    // Only the aggregate first CPU line is needed; the per-core table may be large.
    Descriptor stat(::openat(directory.fd, "stat", O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC));
    struct stat aggregateInfo {};
    if (stat.fd >= 0 && ::fstat(stat.fd, &aggregateInfo) == 0 && S_ISREG(aggregateInfo.st_mode)) {
        char buffer[1024];
        const auto size = ::read(stat.fd, buffer, sizeof(buffer));
        if (size > 0) {
            const QByteArray bytes(buffer, size);
            const auto newline = bytes.indexOf('\n');
            if (newline >= 0) frame.totalValid = cpuTotal(bytes.left(newline), frame.total);
        }
    }
    QDirIterator entries(root, QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks);
    int candidates = 0;
    while (entries.hasNext() && !stopped(cancelled)) {
        if (budget.elapsed() >= scanBudgetMs || candidates >= maxCandidates || frame.processes.size() >= maxRows) {
            frame.partial = true;
            break;
        }
        const auto name = QFileInfo(entries.next()).fileName().toLatin1();
        quint64 pid = 0;
        if (!unsignedNumber(name, pid) || !pid || pid > uint(std::numeric_limits<int>::max())) continue;
        ++candidates;
        // Lock identity to an open process directory; do not follow symlinks
        // or open status/stat for a directory owned by another user.
        Descriptor process(::openat(directory.fd, name.constData(), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC));
        struct stat owner {};
        if (process.fd < 0 || ::fstat(process.fd, &owner) != 0 || owner.st_uid != user) continue;
        const auto status = readAt(process.fd, "status", 8192, cancelled, user);
        if (!ownedStatus(status, user)) continue;
        ProcessCounter record;
        if (parseProcess(readAt(process.fd, "stat", 4096, cancelled, user), uint(pid), pageSize, record)
            && ownedStatus(readAt(process.fd, "status", 8192, cancelled, user), user))
            frame.processes.append(record); // Recheck UID across a possible credential change.
    }
    if (stopped(cancelled)) return {};
    return frame;
}


namespace {
ProcessMonitor::Reader linuxReader(QString root, uint user, qint64 pageSize)
{
    if (user == uint(-1)) user = uint(::getuid());
    if (pageSize <= 0) pageSize = ::sysconf(_SC_PAGESIZE);
    if (pageSize <= 0 || (root == QStringLiteral("/proc") && user == 0)) return {};
    return [root = std::move(root), user, pageSize](const std::atomic_bool *cancelled) {
        return readProcessFrame(root, user, pageSize, cancelled);
    };
}
}

ProcessMonitor::ProcessMonitor(bool enabled, QString root, uint user, qint64 pageSize, int intervalMs)
    : ProcessMonitor(enabled, linuxReader(std::move(root), user, pageSize), intervalMs) {}

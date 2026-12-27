#pragma once

#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QSet>

#ifdef Q_OS_UNIX
#include <cerrno>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

// Version-one local window profile storage. Unknown legacy properties are kept;
// only the structural invariants needed for reliable reading/writing are checked.
// Window geometry and portable import privacy are validated at their own boundary.
namespace LayoutProfileStore {
inline constexpr qsizetype maxStoreBytes = 16 * 1024 * 1024;
inline constexpr int maxProfiles = 2048;
inline constexpr int maxWindows = 2048;
inline constexpr int maxHistory = 64; // current writer keeps the last eight
inline constexpr int maxProjects = 2048;
inline constexpr qint64 maxLockBytes = 4096;

enum class Error { None, UnsafePath, TooLarge, Invalid, Io };
enum class WriteMode { LocalStore, ExplicitExport };

inline Error checkPath(const QString &path)
{
    if (path.isEmpty()) return Error::UnsafePath;
    const QFileInfo info(path);
    // Dangling links are not missing files, and a FIFO/device/directory must
    // never be opened or replaced as if it were a profile document.
    if (info.isSymLink() || (info.exists() && !info.isFile())) return Error::UnsafePath;
    return Error::None;
}

inline bool safeLockPath(const QString &path)
{
    // Preserve QLockFile ownership/staleness arbitration for normal lock files.
    // This type/size check is not an adversarial filesystem sandbox.
    return checkPath(path) == Error::None && QFileInfo(path).size() <= maxLockBytes;
}

inline Error validateWindows(const QJsonValue &value)
{
    if (!value.isArray()) return Error::Invalid;
    const auto rows = value.toArray();
    if (rows.size() > maxWindows) return Error::TooLarge;
    for (const auto &row : rows) if (!row.isObject()) return Error::Invalid;
    return Error::None;
}

inline Error validate(const QJsonArray &profiles)
{
    if (profiles.size() > maxProfiles) return Error::TooLarge;
    QSet<QString> ids;
    for (const auto &value : profiles) {
        if (!value.isObject()) return Error::Invalid;
        const auto profile = value.toObject();
        const auto id = profile.value("id");
        const auto name = profile.value("name");
        // Earlier stores used plain strings rather than UUIDs; do not change
        // their spelling or discard unknown metadata while enforcing uniqueness.
        if (!id.isString() || id.toString().isEmpty() || ids.contains(id.toString())
            || !name.isString() || name.toString().isEmpty()) return Error::Invalid;
        ids.insert(id.toString());
        if (const auto error = validateWindows(profile.value("windows")); error != Error::None) return error;
        if (profile.contains("history")) {
            const auto history = profile.value("history");
            if (!history.isArray()) return Error::Invalid;
            const auto entries = history.toArray();
            if (entries.size() > maxHistory) return Error::TooLarge;
            for (const auto &entry : entries) {
                if (!entry.isObject()) return Error::Invalid;
                if (const auto error = validateWindows(entry.toObject().value("windows")); error != Error::None) return error;
            }
        }
        if (profile.contains("projects")) {
            const auto projects = profile.value("projects");
            if (!projects.isArray()) return Error::Invalid;
            const auto entries = projects.toArray();
            if (entries.size() > maxProjects) return Error::TooLarge;
            for (const auto &entry : entries) if (!entry.isString()) return Error::Invalid;
        }
        if (profile.contains("appearance") && !profile.value("appearance").isObject()) return Error::Invalid;
    }
    return Error::None;
}

inline Error read(const QString &path, QJsonArray &profiles, QJsonObject *storedRoot = nullptr)
{
    if (const auto error = checkPath(path); error != Error::None) return error;
    QFile file(path);
#ifdef Q_OS_UNIX
    // Nonblocking + no-follow and descriptor validation avoid a hanging FIFO
    // or a symlink even if path type changes between inspection and open.
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) {
        if (errno == ENOENT) {
            profiles = {};
            if (storedRoot) *storedRoot = {};
            return Error::None;
        }
        return errno == ELOOP ? Error::UnsafePath : Error::Io;
    }
    struct stat state {};
    if (::fstat(fd, &state) != 0) { ::close(fd); return Error::Io; }
    if (!S_ISREG(state.st_mode)) { ::close(fd); return Error::UnsafePath; }
    if (state.st_size > maxStoreBytes) { ::close(fd); return Error::TooLarge; }
    if (!file.open(fd, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle)) { ::close(fd); return Error::Io; }
#else
    if (!QFileInfo::exists(path)) {
        profiles = {};
        if (storedRoot) *storedRoot = {};
        return Error::None;
    }
    if (!file.open(QIODevice::ReadOnly)) return Error::Io;
#endif
    if (file.size() > maxStoreBytes) return Error::TooLarge;
    const auto bytes = file.read(maxStoreBytes + 1);
    if (file.error() != QFileDevice::NoError) return Error::Io;
    if (bytes.size() > maxStoreBytes) return Error::TooLarge;
    QJsonParseError parse;
    const auto document = QJsonDocument::fromJson(bytes, &parse);
    const auto root = document.object();
    if (parse.error != QJsonParseError::NoError || !document.isObject()
        || root.value("version") != QJsonValue(1) || !root.value("profiles").isArray()) return Error::Invalid;
    const auto rows = root.value("profiles").toArray();
    if (const auto error = validate(rows); error != Error::None) return error;
    // Never clear the last valid in-memory data on parse/I/O/limit failure.
    profiles = rows;
    if (storedRoot) *storedRoot = root;
    return Error::None;
}

inline Error write(const QString &path, const QJsonArray &profiles, WriteMode mode = WriteMode::LocalStore)
{
    if (const auto error = validate(profiles); error != Error::None) return error;
    if (const auto error = checkPath(path); error != Error::None) return error;
    QJsonObject root;
    if (mode == WriteMode::LocalStore) {
        QJsonArray previous;
        // The caller holds the QLockFile. Recheck the document before commit,
        // including unknown root metadata; never repair corrupted data silently.
        if (const auto error = read(path, previous, &root); error != Error::None) return error;
    }
    root.insert("version", 1);
    root.insert("profiles", profiles);
    const auto bytes = QJsonDocument(root).toJson(QJsonDocument::Indented);
    if (bytes.size() > maxStoreBytes) return Error::TooLarge;
    if (const auto error = checkPath(path); error != Error::None) return error;
    QSaveFile file(path);
    file.setDirectWriteFallback(false);
    if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner)
        || file.write(bytes) != bytes.size()) return Error::Io;
    if (const auto error = checkPath(path); error != Error::None) return error;
    return file.commit() ? Error::None : Error::Io;
}
} // namespace LayoutProfileStore

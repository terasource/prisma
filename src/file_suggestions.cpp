#include "file_suggestions.h"

#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStorageInfo>
#include <QUuid>
#include <QVariantMap>

#include <algorithm>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace {
constexpr int coalesceMs = 180;
constexpr int settleMs = 750;
constexpr int expireMs = 120000;

bool plain(const QString &text, qsizetype maximum)
{
    return !text.isEmpty() && text.size() <= maximum
        && std::none_of(text.cbegin(), text.cend(), [](QChar ch) {
            return ch.category() == QChar::Other_Control || ch.category() == QChar::Other_Format;
        });
}
}

FileSuggestions::FileSuggestions(QObject *parent) : QObject(parent)
{
    m_clock.start();
    m_scanTimer.setSingleShot(true);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this](const QString &path) {
        if (active() && path == m_folder)
            schedule(coalesceMs);
    });
    connect(&m_scanTimer, &QTimer::timeout, this, &FileSuggestions::scan);
    // Some native watchers do not emit directoryChanged when the watched
    // directory itself is renamed. A metadata-only liveness check on the
    // selected folder avoids watching its parent or enumerating siblings.
    m_folderHealth.setInterval(1000);
    m_folderHealth.setTimerType(Qt::CoarseTimer);
    connect(&m_folderHealth, &QTimer::timeout, this, [this] {
        if (active() && (!m_watcher.directories().contains(m_folder) || !folderUnchanged()))
            reset(QStringLiteral("watch-unavailable"));
    });
}

bool FileSuggestions::localFolder(const QString &path)
{
    if (path.isEmpty() || !QDir::isAbsolutePath(path) || path.startsWith(u"//"))
        return false;
    // Fail closed rather than touching uncertain/network filesystems. In particular,
    // mapped Windows network drives may otherwise report a misleading FS type.
#ifdef Q_OS_WIN
    if (!QRegularExpression(QStringLiteral("^[A-Za-z]:/")).match(path).hasMatch())
        return false;
    const auto root = QDir::toNativeSeparators(path.left(3));
    const auto kind = GetDriveTypeW(reinterpret_cast<LPCWSTR>(root.utf16()));
    if (kind != DRIVE_FIXED && kind != DRIVE_REMOVABLE && kind != DRIVE_RAMDISK)
        return false;
#endif
    // Check ancestors root-first. A symlink in a parent must never cause a
    // scan of its target. Collecting the parent names here is lexical only.
    QStringList ancestors;
    auto parent = path;
    while (true) {
        ancestors.prepend(parent);
        const auto next = QDir::cleanPath(QFileInfo(parent).absolutePath());
        if (next == parent)
            break;
        parent = next;
    }
    for (const auto &ancestor : ancestors) {
        const QFileInfo info(ancestor);
        if (info.isSymLink() || info.isJunction())
            return false;
    }
    const QStorageInfo volume(path);
    static const QSet<QByteArray> localTypes{
        "ext2", "ext3", "ext4", "btrfs", "xfs", "zfs", "f2fs", "jfs", "reiserfs",
        "tmpfs", "ramfs", "overlay", "apfs", "hfs", "hfsplus", "ntfs", "ntfs3",
        "refs", "fat", "fat32", "vfat", "msdos", "exfat", "ufs"
    };
    if (!volume.isValid() || !volume.isReady() || !localTypes.contains(volume.fileSystemType().toLower()))
        return false;
    const QFileInfo folder(path);
    if (!folder.exists() || !folder.isDir() || !folder.isReadable())
        return false;
#ifdef Q_OS_WIN
    return QString::compare(folder.canonicalFilePath(), path, Qt::CaseInsensitive) == 0;
#else
    return folder.canonicalFilePath() == path;
#endif
}

bool FileSuggestions::folderUnchanged() const
{
    if (!localFolder(m_folder))
        return false;
    const auto birth = QFileInfo(m_folder).birthTime();
    return m_folderBirth < 0 || (birth.isValid() && birth.toMSecsSinceEpoch() == m_folderBirth);
}

bool FileSuggestions::validName(const QString &name)
{
    return plain(name, 255) && name != u"." && name != u".." && !name.contains(u'/') && !name.contains(u'\\');
}

FileSuggestions::Stamp FileSuggestions::stamp(const QString &file)
{
    const QFileInfo info(file);
    if (info.isSymLink() || info.isJunction() || !info.isFile() || !info.exists())
        return {};
    const auto modified = info.lastModified();
    if (!modified.isValid())
        return {};
    const auto created = info.birthTime();
    return {info.size(), modified.toMSecsSinceEpoch(), created.isValid() ? created.toMSecsSinceEpoch() : -1};
}

QList<FileSuggestions::Rule> FileSuggestions::parseRules(const QVariantList &rules)
{
    if (rules.isEmpty() || rules.size() > MaxRules)
        return {};
    static const QRegularExpression idPattern(QStringLiteral("^[A-Za-z0-9_-]{1,48}$"));
    static const QRegularExpression extensionPattern(QStringLiteral("^[a-z0-9]{1,12}$"));
    QList<Rule> result;
    QSet<QString> ids;
    for (const auto &value : rules) {
        const auto data = value.toMap();
        const auto id = data.value("id").toString(), label = data.value("label").toString().trimmed();
        const auto extensions = data.value("extensions").toList();
        if (!idPattern.match(id).hasMatch() || ids.contains(id) || !plain(label, 64)
                || extensions.isEmpty() || extensions.size() > MaxExtensions)
            return {};
        Rule rule{id, label, {}};
        for (const auto &value : extensions) {
            const auto extension = value.toString().toLower();
            if (!extensionPattern.match(extension).hasMatch())
                return {};
            rule.extensions.insert(extension);
        }
        ids.insert(id);
        result.append(std::move(rule));
    }
    return result;
}

int FileSuggestions::matchingRule(const QString &name) const
{
    if (!validName(name))
        return -1;
    const auto extension = QFileInfo(name).suffix().toLower();
    for (int i = 0; i < m_rules.size(); ++i)
        if (m_rules[i].extensions.contains(extension))
            return i;
    return -1;
}

FileSuggestions::Snapshot FileSuggestions::snapshot(bool &ok, bool &limit, bool baseline) const
{
    ok = false;
    limit = false;
    if (!folderUnchanged())
        return {};
    Snapshot result;
    QDirIterator files(m_folder, QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
    while (files.hasNext()) {
        const auto path = files.next();
        const auto name = files.fileName();
        result.names.insert(name);
        if (result.names.size() > MaxEntries) {
            limit = true;
            return {};
        }
        // The activation baseline is names only. Later scans read metadata
        // only for new names, settling candidates, or displayed suggestions.
        if (baseline || matchingRule(name) < 0)
            continue;
        if (m_seen.contains(name) && !m_pending.contains(name)
                && std::none_of(m_suggestions.cbegin(), m_suggestions.cend(), [&name](const Suggestion &item) { return item.name == name; }))
            continue;
        const auto meta = stamp(path);
        if (meta.size >= 0)
            result.regular.insert(name, meta);
    }
    ok = true;
    return result;
}

void FileSuggestions::reset(const QString &status)
{
    m_scanTimer.stop();
    m_folderHealth.stop();
    if (!m_watcher.directories().isEmpty())
        m_watcher.removePaths(m_watcher.directories());
    m_folder.clear();
    m_folderBirth = -1;
    m_rules.clear();
    m_seen.clear();
    m_pending.clear();
    m_suggestions.clear();
    m_status = status;
    Q_EMIT changed();
}

bool FileSuggestions::start(const QUrl &local, const QVariantList &rules)
{
    reset(m_presentation ? QStringLiteral("presentation") : QStringLiteral("idle"));
    if (m_presentation)
        return false;
    if (!local.isLocalFile() || !local.host().isEmpty() || local.hasQuery() || local.hasFragment()) {
        reset(QStringLiteral("invalid-folder"));
        return false;
    }
    const auto raw = QDir::fromNativeSeparators(local.toLocalFile());
    const auto parts = raw.split(u'/');
    // Do not normalize away dot segments: a path with a symlink and ".."
    // could otherwise be interpreted as a different directory.
    if (!plain(raw, 4096) || parts.contains(QStringLiteral(".")) || parts.contains(QStringLiteral(".."))) {
        reset(QStringLiteral("invalid-folder"));
        return false;
    }
    const auto path = QDir::cleanPath(raw);
    if (!localFolder(path)) {
        reset(QStringLiteral("invalid-folder"));
        return false;
    }
    m_rules = parseRules(rules);
    if (m_rules.isEmpty()) {
        reset(QStringLiteral("invalid-rules"));
        return false;
    }
    // Watch before taking the baseline; changes after it is taken will queue
    // another scan. Existing files are never candidates on activation.
    m_folder = path;
    const auto birth = QFileInfo(path).birthTime();
    m_folderBirth = birth.isValid() ? birth.toMSecsSinceEpoch() : -1;
    if (!m_watcher.addPath(path)) {
        reset(QStringLiteral("watch-unavailable"));
        return false;
    }
    bool ok = false, limit = false;
    auto baseline = snapshot(ok, limit, true);
    if (!ok) {
        reset(limit ? QStringLiteral("folder-limit") : QStringLiteral("invalid-folder"));
        return false;
    }
    m_seen = std::move(baseline.names);
    m_status = QStringLiteral("watching");
    m_folderHealth.start();
    Q_EMIT changed();
    return true;
}

void FileSuggestions::stop()
{
    reset(m_presentation ? QStringLiteral("presentation") : QStringLiteral("idle"));
}

void FileSuggestions::setPresentationMode(bool presenting)
{
    if (presenting == m_presentation)
        return;
    m_presentation = presenting;
    // Explicit reactivation after presentation is a fresh baseline, never a backlog.
    stop();
}

void FileSuggestions::schedule(int interval)
{
    if (!m_scanTimer.isActive() || m_scanTimer.remainingTime() > interval)
        m_scanTimer.start(interval);
}

void FileSuggestions::scan()
{
    if (!active() || m_presentation)
        return;
    if (!m_watcher.directories().contains(m_folder)) {
        reset(QStringLiteral("watch-unavailable"));
        return;
    }
    bool ok = false, limit = false;
    const auto current = snapshot(ok, limit);
    if (!ok) {
        reset(limit ? QStringLiteral("folder-limit") : QStringLiteral("invalid-folder"));
        return;
    }
    const auto now = m_clock.elapsed();
    bool changed = false;
    // Never keep an actionable reference to a changed, deleted or replaced file.
    changed = m_suggestions.removeIf([&current](const Suggestion &item) {
        return !current.regular.contains(item.name) || !(current.regular.value(item.name) == item.stamp);
    }) > 0;

    // Names that existed before activation or a previous scan are not fresh.
    auto names = current.regular.keys();
    std::sort(names.begin(), names.end());
    for (const auto &name : names) {
        if (m_pending.size() >= MaxCandidates)
            break;
        if (!m_seen.contains(name))
            m_pending.insert(name, {current.regular.value(name), now, now, matchingRule(name)});
    }
    m_seen = current.names;

    auto waiting = m_pending.keys();
    std::sort(waiting.begin(), waiting.end());
    for (const auto &name : waiting) {
        auto &candidate = m_pending[name];
        if (now - candidate.first >= expireMs || !current.regular.contains(name)) {
            m_pending.remove(name);
            continue;
        }
        const auto currentStamp = current.regular.value(name);
        if (!(currentStamp == candidate.stamp)) {
            candidate.stamp = currentStamp;
            candidate.unchangedSince = now;
        }
        if (now - candidate.unchangedSince < settleMs)
            continue;
        if (m_suggestions.size() < MaxSuggestions
                && std::none_of(m_suggestions.cbegin(), m_suggestions.cend(), [&name](const Suggestion &item) { return item.name == name; })) {
            m_suggestions.append({QUuid::createUuid().toString(QUuid::WithoutBraces), name, candidate.stamp, candidate.rule});
            changed = true;
        }
        m_pending.remove(name);
    }
    if (!m_pending.isEmpty())
        schedule(settleMs);
    if (changed)
        Q_EMIT this->changed();
}

QVariantList FileSuggestions::suggestions() const
{
    QVariantList rows;
    for (const auto &item : m_suggestions) {
        const auto &rule = m_rules[item.rule];
        rows.append(QVariantMap{{"id", item.id}, {"name", item.name}, {"ruleId", rule.id}, {"label", rule.label}});
    }
    return rows;
}

void FileSuggestions::dismiss(const QString &id)
{
    if (m_suggestions.removeIf([&id](const Suggestion &row) { return row.id == id; }) > 0)
        Q_EMIT changed();
}

QUrl FileSuggestions::reference(const QString &id)
{
    if (!active() || m_presentation)
        return {};
    const auto found = std::find_if(m_suggestions.cbegin(), m_suggestions.cend(), [&id](const Suggestion &item) { return item.id == id; });
    if (found == m_suggestions.cend())
        return {};
    const auto path = QDir(m_folder).filePath(found->name);
    if (!folderUnchanged() || !m_watcher.directories().contains(m_folder) || !(stamp(path) == found->stamp)) {
        dismiss(id);
        return {};
    }
    // No opener, move, or content access. Callers must explicitly ask for this reference.
    return QUrl::fromLocalFile(path);
}

#include "recent_folder.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QUrl>
#include <algorithm>

RecentFolder::RecentFolder(const QString &folder, QObject *parent) : QObject(parent), m_folder(folder)
{
    m_settle.setSingleShot(true);
    m_settle.setInterval(250);
    connect(&m_settle, &QTimer::timeout, this, &RecentFolder::refresh);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
}

QVariantList RecentFolder::read(const QString &folder, int most)
{
    if (folder.isEmpty())
        return {};
    auto files = QDir(folder).entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable);
    // What a browser is still writing.
    files.removeIf([](const QFileInfo &file) {
        static const QStringList unfinished{QStringLiteral("part"), QStringLiteral("crdownload"), QStringLiteral("download"), QStringLiteral("tmp")};
        return unfinished.contains(file.suffix().toLower());
    });
    // A download can keep the date its server gave it; the moment it arrived here is what counts.
    const auto arrived = [](const QFileInfo &file) { return std::max(file.metadataChangeTime(), file.lastModified()); };
    std::stable_sort(files.begin(), files.end(), [&](const QFileInfo &a, const QFileInfo &b) { return arrived(a) > arrived(b); });
    QVariantList rows;
    const QMimeDatabase types;
    for (const auto &file : files.mid(0, most)) {
        const auto type = types.mimeTypeForFile(file, QMimeDatabase::MatchExtension);
        const bool picture = type.name().startsWith(QStringLiteral("image/")) && file.size() < 40 * 1024 * 1024;
        rows.append(QVariantMap{{"name", file.fileName()}, {"path", file.absoluteFilePath()},
                                {"url", QUrl::fromLocalFile(file.absoluteFilePath()).toString(QUrl::FullyEncoded)}, {"folder", file.isDir()},
                                {"size", file.isDir() ? qint64(-1) : file.size()}, {"at", arrived(file).toMSecsSinceEpoch()},
                                {"icon", file.isDir() ? QStringLiteral("folder") : type.iconName()}, {"picture", picture}});
    }
    return rows;
}

void RecentFolder::setWatching(bool watching)
{
    if (watching == m_watching)
        return;
    m_watching = watching;
    if (watching && !m_folder.isEmpty()) {
        m_watcher.addPath(m_folder);
        refresh();
        return;
    }
    if (!m_watcher.directories().isEmpty())
        m_watcher.removePaths(m_watcher.directories());
    m_settle.stop();
    m_entries.clear();
    Q_EMIT entriesChanged();
}

void RecentFolder::refresh()
{
    m_entries = read(m_folder, 30);
    Q_EMIT entriesChanged();
}

bool RecentFolder::offered(const QString &path) const
{
    return std::any_of(m_entries.cbegin(), m_entries.cend(), [&path](const QVariant &row) { return row.toMap().value("path") == path; });
}

bool RecentFolder::open(const QString &path) const
{
    return offered(path) && QFileInfo::exists(path) && QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

bool RecentFolder::openFolder() const
{
    return QFileInfo(m_folder).isDir() && QDesktopServices::openUrl(QUrl::fromLocalFile(m_folder));
}

bool RecentFolder::trash(const QString &path)
{
    if (!offered(path) || !QFile::moveToTrash(path))
        return false;
    refresh();
    return true;
}

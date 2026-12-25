#include "disk_space.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QProcess>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>
#include <QtConcurrentRun>

#include <algorithm>
#include <sys/stat.h>

namespace {
// What a file really occupies; a sparse disk image may claim far more.
qint64 occupied(const QString &path)
{
    struct stat info {};
    return ::lstat(QFile::encodeName(path).constData(), &info) == 0 && S_ISREG(info.st_mode) ? qint64(info.st_blocks) * 512 : 0;
}

qint64 folderSize(const QString &path, const std::atomic_bool &stop)
{
    qint64 sum = 0;
    QDirIterator files(path, QDir::Files | QDir::Hidden | QDir::System | QDir::NoSymLinks, QDirIterator::Subdirectories);
    while (files.hasNext() && !stop)
        sum += occupied(files.next());
    return sum;
}

QVariantMap describe(const QString &path, qint64 size, const QString &home)
{
    const QFileInfo info(path);
    auto place = info.path();
    if (place == home)
        place = QStringLiteral("~");
    else if (place.startsWith(home + u'/'))
        place = u'~' + place.mid(home.size());
    return {{"path", path}, {"name", info.fileName()}, {"place", place}, {"size", double(size)}, {"at", double(info.lastModified().toMSecsSinceEpoch())}};
}

QVariantList largest(QList<std::pair<qint64, QString>> found, qsizetype count, const QString &home)
{
    std::sort(found.begin(), found.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QVariantList list;
    for (const auto &[size, path] : found.mid(0, count))
        list.append(describe(path, size, home));
    return list;
}
}

DiskSpace::DiskSpace(const QString &home, QObject *parent) : QObject(parent), m_live(!home.isEmpty())
{
    m_places = {home, QStandardPaths::writableLocation(QStandardPaths::DownloadLocation), QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation),
                QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/files"), QStringLiteral("/var/cache/pacman/pkg")};
}

DiskSpace::~DiskSpace()
{
    if (m_stop)
        *m_stop = true;
}

QVariantMap DiskSpace::measure(const Places &places, const std::atomic_bool &stop, qint64 large)
{
    QVariantMap state;
    const QStorageInfo disk(places.home);
    state.insert("total", double(disk.bytesTotal()));
    state.insert("free", double(disk.bytesAvailable()));
    state.insert("trash", double(folderSize(places.trash, stop)));
    state.insert("packages", double(folderSize(places.packages, stop)));

    QList<std::pair<qint64, QString>> caches;
    for (const auto &folder : QDir(places.cache).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden | QDir::NoSymLinks)) {
        if (stop)
            return {};
        if (const auto size = folderSize(folder.filePath(), stop); size >= large / 5)
            caches.append({size, folder.filePath()});
    }
    state.insert("caches", largest(caches, 8, places.home));

    QList<std::pair<qint64, QString>> old;
    const auto limit = QDateTime::currentDateTime().addDays(-90);
    for (const auto &file : QDir(places.downloads).entryInfoList(QDir::Files | QDir::NoSymLinks)) {
        // Read lately counts as used lately, where the disk keeps note of that.
        if (file.lastModified() < limit && (!file.lastRead().isValid() || file.lastRead() < limit))
            old.append({occupied(file.filePath()), file.filePath()});
    }
    state.insert("old", largest(old, 60, places.home));

    // Hidden folders belong to programs, which would miss their files. Other disks are not this one's concern.
    QList<std::pair<qint64, QString>> files;
    QStringList folders{places.home};
    struct stat home {};
    ::stat(QFile::encodeName(places.home).constData(), &home);
    while (!folders.isEmpty()) {
        const auto folder = folders.takeLast();
        QDirIterator entries(folder, QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks);
        while (entries.hasNext()) {
            if (stop)
                return {};
            const auto path = entries.next();
            struct stat info {};
            if (::lstat(QFile::encodeName(path).constData(), &info) != 0)
                continue;
            if (S_ISDIR(info.st_mode)) {
                if (entries.fileName() != u"steamapps" && entries.fileName() != u"node_modules")
                    folders.append(path);
            } else if (S_ISREG(info.st_mode) && qint64(info.st_blocks) * 512 >= large) {
                files.append({qint64(info.st_blocks) * 512, path});
            }
        }
    }
    state.insert("large", largest(files, 60, places.home));
    return state;
}

void DiskSpace::look()
{
    if (!m_live || m_busy)
        return;
    m_busy = true;
    Q_EMIT changed();
    m_stop = std::make_shared<std::atomic_bool>(false);
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher] {
        watcher->deleteLater();
        m_state = watcher->result();
        m_busy = false;
        Q_EMIT changed();
    });
    watcher->setFuture(QtConcurrent::run([places = m_places, stop = m_stop] { return measure(places, *stop); }));
}

bool DiskSpace::discard(const QString &path)
{
    for (const auto *kind : {"large", "old"}) {
        for (const auto &row : m_state.value(kind).toList()) {
            if (row.toMap().value("path").toString() != path)
                continue;
            if (!QFileInfo(path).isFile() || !QFile::moveToTrash(path))
                return false;
            const auto size = row.toMap().value("size").toDouble();
            for (const auto *list : {"large", "old"}) {
                auto rows = m_state.value(list).toList();
                rows.removeIf([&path](const QVariant &entry) { return entry.toMap().value("path").toString() == path; });
                m_state.insert(list, rows);
            }
            m_state.insert("trash", m_state.value("trash").toDouble() + size);
            Q_EMIT changed();
            return true;
        }
    }
    return false;
}

bool DiskSpace::reveal(const QString &path) const
{
    const QFileInfo info(path);
    return info.exists() && QDesktopServices::openUrl(QUrl::fromLocalFile(info.isDir() ? path : info.path()));
}

void DiskSpace::emptyTrash()
{
    if (!m_live || m_busy)
        return;
    // Plasma's own way, which also knows the trash of other disks.
    auto *process = new QProcess(this);
    const auto finish = [this, process](bool worked) {
        process->deleteLater();
        if (worked)
            look();
        else
            Q_EMIT failed();
    };
    connect(process, &QProcess::finished, this, [finish](int code, QProcess::ExitStatus status) { finish(status == QProcess::NormalExit && code == 0); });
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    process->start(QStringLiteral("ktrash6"), {QStringLiteral("--empty")});
}

bool DiskSpace::cleanPackages()
{
    if (!m_live || QStandardPaths::findExecutable(QStringLiteral("paccache")).isEmpty() || QStandardPaths::findExecutable(QStringLiteral("konsole")).isEmpty())
        return false;
    // The two newest of each package stay, so that a bad update can be taken back.
    return QProcess::startDetached(QStringLiteral("systemd-run"), {QStringLiteral("--user"), QStringLiteral("--scope"), QStringLiteral("--quiet"), QStringLiteral("--collect"), QStringLiteral("--slice=app.slice"),
        QStringLiteral("konsole"), QStringLiteral("--separate"), QStringLiteral("--hold"), QStringLiteral("-e"), QStringLiteral("sudo"), QStringLiteral("paccache"), QStringLiteral("-rk2")});
}

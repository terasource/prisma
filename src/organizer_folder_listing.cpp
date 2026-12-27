#include "organizer_folder_listing.h"
#include "local_folder_guard.h"

#include <QDateTime>
#include <QDirIterator>
#include <QFile>
#include <QFutureWatcher>
#include <QUuid>
#include <QtConcurrentRun>

#include <algorithm>

namespace {
qint64 milliseconds(const QDateTime &date) { return date.isValid() ? date.toMSecsSinceEpoch() : -1; }

bool forbidden(const QString &name)
{
    // Match the organizer's reference policy for script/launcher types,
    // including directories such as macOS application bundles.
    static const QRegularExpression executables(QStringLiteral(
        "\\.(?:app|bundle|desktop|lnk|url|exe|com|scr|msi|pkg|run|command|bat|cmd|ps1|psm1|sh|bash|zsh|fish|vbs|vbe|wsf|wsh|hta|reg|js|jse|jar|py|rb|pl)$"),
        QRegularExpression::CaseInsensitiveOption);
    QString cleaned = name;
    while (cleaned.endsWith(u' ') || cleaned.endsWith(u'.'))
        cleaned.chop(1);
    return executables.match(cleaned).hasMatch();
}

// Only familiar passive document/image types may be sent to the OS handler.
// Unfamiliar extensions (including shortcuts and script formats) remain copy-only.
bool openableName(const QString &name)
{
    static const QSet<QString> allowed{QStringLiteral("pdf"), QStringLiteral("txt"),
        QStringLiteral("png"), QStringLiteral("jpg"), QStringLiteral("jpeg"),
        QStringLiteral("webp"), QStringLiteral("gif"), QStringLiteral("bmp"),
        QStringLiteral("tif"), QStringLiteral("tiff")};
    return allowed.contains(QFileInfo(name).suffix().toLower());
}

QVariantMap failed(const QString &status)
{
    return {{"status", status}, {"items", QVariantList{}}, {"skipped", 0}, {"truncated", false}};
}
}

OrganizerFolderListing::OrganizerFolderListing(QObject *parent) : QObject(parent) {}
OrganizerFolderListing::~OrganizerFolderListing() { if (m_stop) *m_stop = true; }

OrganizerFolderListing::Stamp OrganizerFolderListing::stamp(const QString &path)
{
    const QFileInfo info(path);
    const auto name = info.fileName();
    if (!LocalFolderGuard::validName(name) || name.startsWith(u'.') || name.contains(u':')
            || forbidden(name) || info.isSymLink() || info.isJunction() || info.isHidden()
            || !info.exists())
        return {};
    QString kind;
    if (info.isDir() && LocalFolderGuard::localFolder(path))
        kind = QStringLiteral("folder");
    else if (info.isFile() && !info.isExecutable()) {
#ifndef Q_OS_WIN
        // On POSIX reject a regular file with any executable mode bit. Windows
        // uses suffix/launchability rather than the POSIX mode-bit convention.
        if (info.permissions() & (QFileDevice::ExeOwner | QFileDevice::ExeGroup | QFileDevice::ExeOther))
            return {};
#endif
        kind = QStringLiteral("file");
    }
    if (kind.isEmpty() || !info.lastModified().isValid())
        return {};
    return {kind, kind == u"file" ? info.size() : 0, milliseconds(info.lastModified()), milliseconds(info.birthTime())};
}

OrganizerFolderListing::Review OrganizerFolderListing::scan(const QString &folder, const std::atomic_bool &stopped)
{
    Review review;
    if (stopped || !LocalFolderGuard::localFolder(folder)) {
        review.result = failed(QStringLiteral("invalid-folder"));
        return review;
    }
    review.folder = folder;
    review.folderBirth = milliseconds(QFileInfo(folder).birthTime());
    QDirIterator entries(folder, QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
    QList<QString> names;
    int scanned = 0, skipped = 0;
    while (!stopped && entries.hasNext()) {
        const auto path = entries.next();
        // Count all immediate entries, including ineligible names, before metadata checks.
        if (++scanned > MaxEntries) {
            return {{}, -1, {}, failed(QStringLiteral("folder-limit"))};
        }
        const auto metadata = stamp(path);
        if (metadata.kind.isEmpty()) {
            ++skipped;
            continue;
        }
        const auto name = entries.fileName();
        names.append(name);
        review.stamps.insert(name, metadata);
    }
    if (stopped || !LocalFolderGuard::localFolder(folder)
            || (review.folderBirth >= 0 && milliseconds(QFileInfo(folder).birthTime()) != review.folderBirth))
        return {{}, -1, {}, failed(QStringLiteral("invalid-folder"))};

    std::sort(names.begin(), names.end(), [](const QString &a, const QString &b) {
        const int order = QString::compare(a, b, Qt::CaseInsensitive);
        return order == 0 ? a < b : order < 0;
    });
    const bool truncated = names.size() > MaxItems;
    QVariantList items;
    for (qsizetype i = 0; i < names.size(); ++i) {
        const auto &name = names[i];
        if (i >= MaxItems) {
            review.stamps.remove(name);
            continue;
        }
        const auto ref = QUrl::fromLocalFile(QDir(folder).filePath(name)).toString(QUrl::FullyEncoded);
        const auto metadata = review.stamps.value(name);
        // The shared explorer may display this metadata; directory sizes are
        // intentionally unknown (never recurse into their contents).
        items.append(QVariantMap{{"kind", metadata.kind}, {"ref", ref}, {"name", name},
                                 {"size", metadata.kind == u"file" ? metadata.size : -1},
                                 {"openable", metadata.kind == u"file" && openableName(name)}});
    }
    review.result = {{"status", "ok"}, {"items", items}, {"skipped", skipped}, {"truncated", truncated}};
    return review;
}

QString OrganizerFolderListing::request(const QUrl &folder)
{
    if (m_blocked || m_inFlight)
        return {};
    const auto path = LocalFolderGuard::pathFromUrl(folder);
    if (path.isEmpty())
        return {};
    cancel();
    const auto token = QUuid::createUuid().toString(QUuid::WithoutBraces);
    m_requestId = token;
    m_stop = std::make_shared<std::atomic_bool>(false);
    m_inFlight = true;
    auto *watcher = new QFutureWatcher<Review>(this);
    connect(watcher, &QFutureWatcher<Review>::finished, this, [this, watcher, token] {
        watcher->deleteLater();
        m_inFlight = false;
        if (m_blocked || token != m_requestId)
            return; // Privacy/cancellation: discard the whole result, never emit names.
        m_requestId.clear();
        auto review = watcher->result();
        const auto result = review.result;
        if (result.value("status").toString() == u"ok") {
            m_reviewId = token;
            m_review = std::move(review);
        }
        Q_EMIT changed();
        Q_EMIT completed(token, result);
    });
    watcher->setFuture(QtConcurrent::run([path, stopped = m_stop] { return scan(path, *stopped); }));
    Q_EMIT changed();
    return token;
}

void OrganizerFolderListing::cancel()
{
    if (m_stop)
        *m_stop = true;
    m_requestId.clear();
    m_reviewId.clear();
    m_review = {};
    Q_EMIT changed();
}

void OrganizerFolderListing::setBlocked(bool blocked)
{
    if (blocked == m_blocked)
        return;
    m_blocked = blocked;
    if (blocked)
        cancel();
    else
        Q_EMIT changed();
}

bool OrganizerFolderListing::verify(const QString &token, const QVariantList &selected) const
{
    if (m_blocked || token.isEmpty() || token != m_reviewId || selected.isEmpty() || selected.size() > MaxItems
            || !LocalFolderGuard::localFolder(m_review.folder)
            || (m_review.folderBirth >= 0 && milliseconds(QFileInfo(m_review.folder).birthTime()) != m_review.folderBirth))
        return false;
    QSet<QString> seen;
    for (const auto &value : selected) {
        const auto row = value.toMap();
        const auto raw = row.value("ref").toString();
        const auto path = LocalFolderGuard::pathFromUrl(QUrl::fromEncoded(raw.toUtf8(), QUrl::StrictMode));
        const auto name = QFileInfo(path).fileName();
        if (path.isEmpty() || seen.contains(name) || !m_review.stamps.contains(name)
                || path != QDir(m_review.folder).filePath(name))
            return false;
        const auto previous = m_review.stamps.value(name);
        if (row.value("kind").toString() != previous.kind || !(stamp(path) == previous))
            return false;
        seen.insert(name);
    }
    return true;
}


bool OrganizerFolderListing::verifyOpen(const QString &token, const QString &ref) const
{
    const auto path = LocalFolderGuard::pathFromUrl(QUrl::fromEncoded(ref.toUtf8(), QUrl::StrictMode));
    if (m_blocked || token.isEmpty() || token != m_reviewId || path.isEmpty()
            || !openableName(QFileInfo(path).fileName())
            || !verify(token, {QVariantMap{{"kind", QStringLiteral("file")}, {"ref", ref}}})
            || !LocalFolderGuard::localVolume(path))
        return false;
    const QFileInfo file(path);
    return file.isReadable() && file.isFile() && !file.isSymLink() && !file.isJunction()
        && !file.isExecutable();
}

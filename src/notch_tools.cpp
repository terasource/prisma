#include "notch_tools.h"
#include "clipboard_kinds.h"
#include "stash_preview.h"
#include <QFutureWatcher>
#include <QtConcurrentRun>

#include <QBuffer>
#include <QClipboard>
#include <QDateTime>
#include <QCryptographicHash>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QMimeData>
#include <QPixmap>
#include <QProcess>
#include <QSettings>
#include <QSet>
#include <QStandardPaths>
#include <QTimer>
#include <QUuid>
#include <QVariantMap>

#include <algorithm>
#include <utility>

using namespace Qt::StringLiterals;

namespace {
constexpr qsizetype maxShelfEntries = 80;
constexpr qsizetype maxStashEntries = 24;
constexpr qint64 stashRetention = 10 * 60 * 1000LL;

bool usableStashFile(const QString &path)
{
    const QFileInfo file(path);
    return file.isAbsolute() && !path.startsWith(u"//") && QDir::cleanPath(path) == path && file.isFile()
        && !file.isSymLink() && file.isReadable();
}
constexpr qsizetype maxClipboardEntries = 30;
constexpr qsizetype maxTextLength = 64 * 1024;
constexpr qsizetype maxDecodedImageBytes = 48 * 1024 * 1024;
constexpr qsizetype maxItemImageBytes = 6 * 1024 * 1024;
constexpr qsizetype maxClipboardImageBytes = 24 * 1024 * 1024;

const auto shelfKey = u"notchTools/shelfPaths"_s;

QString projectShelfKey(const QString &path)
{
    if (!QDir::isAbsolutePath(path)) return {};
    const auto digest = QCryptographicHash::hash(QDir::cleanPath(path).toUtf8(), QCryptographicHash::Sha256);
    return u"notchTools/projectShelves/"_s + QString::fromLatin1(digest.toHex());
}

QByteArray encodePng(const QImage &image)
{
    QByteArray data;
    QBuffer buffer(&data);
    if (!buffer.open(QIODevice::WriteOnly) || !image.save(&buffer, "PNG")) {
        return {};
    }
    return data;
}

bool isWebLink(const QString &text)
{
    const QUrl url(text, QUrl::StrictMode);
    return url.isValid() && !url.host().isEmpty()
        && (url.scheme() == u"https" || url.scheme() == u"http");
}
}

NotchTools::NotchTools(QObject *parent, std::function<qint64()> clipboardClock)
    : QObject(parent)
    , m_shelfPaths(QSettings().value(shelfKey).toStringList().mid(0, maxShelfEntries))
    , m_snippets(QSettings().value(u"notchTools/snippets"_s).toList())
    , m_spectacle(QStandardPaths::findExecutable(u"spectacle"_s))
    , m_kdeConnect(QStandardPaths::findExecutable(u"kdeconnect-app"_s))
    , m_shareHandler(QStandardPaths::findExecutable(u"kdeconnect-handler"_s))
{
    m_clipboardClock = std::move(clipboardClock);
    m_elapsed.start();
    m_retentionMinutes = qBound(1, QSettings().value(u"notchTools/clipboardRetentionMinutes"_s, 15).toInt(), 1440);
    m_stashExpiry.setSingleShot(true);
    connect(&m_stashExpiry, &QTimer::timeout, this, &NotchTools::expireStash);
    m_expiry.setSingleShot(true);
    connect(&m_expiry, &QTimer::timeout, this, &NotchTools::expireClipboard);
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &NotchTools::captureClipboard);
}

QVariantList NotchTools::stashEntries() const
{
    QVariantList rows;
    if (!stashAvailable()) return rows;
    const auto now = clipboardTime();
    for (const auto &entry : m_stash) {
        if (!entry.kept && entry.expiresAt <= now) continue;
        rows.append(QVariantMap{{"id", entry.id}, {"name", QFileInfo(entry.path).fileName()},
            {"available", usableStashFile(entry.path)}, {"kept", entry.kept}});
    }
    return rows;
}

int NotchTools::addStashFiles(const QList<QUrl> &urls)
{
    if (!stashAvailable()) return 0;
    expireStash();
    const auto now = clipboardTime();
    QStringList accepted;
    // Also bound invalid/duplicate URL processing, not just stored entries.
    for (const auto &url : urls.mid(0, 256)) {
        if (!url.isLocalFile() || !url.host().isEmpty() || !url.isValid() || url.toLocalFile().size() > 4096)
            continue;
        const auto path = QDir::cleanPath(QDir::fromNativeSeparators(url.toLocalFile()));
        if (accepted.contains(path) || !usableStashFile(path)) continue;
        auto old = std::find_if(m_stash.begin(), m_stash.end(), [&](const StashEntry &entry) { return entry.path == path; });
        if (old != m_stash.end()) {
            if (!old->kept) old->expiresAt = now + stashRetention;
        } else {
            if (m_stash.size() >= maxStashEntries) continue;
            m_stash.append({QUuid::createUuid().toString(QUuid::WithoutBraces), path, now + stashRetention, false});
        }
        accepted.append(path);
    }
    if (!accepted.isEmpty()) Q_EMIT stashChanged();
    scheduleStashExpiry();
    return int(accepted.size());
}

bool NotchTools::keepStashEntry(const QString &id, bool keep)
{
    if (!stashAvailable()) return false;
    expireStash();
    for (auto &entry : m_stash) {
        if (entry.id != id) continue;
        if (entry.kept != keep) {
            entry.kept = keep;
            entry.expiresAt = clipboardTime() + stashRetention;
            Q_EMIT stashChanged();
            scheduleStashExpiry();
        }
        return true;
    }
    return false;
}

void NotchTools::removeStashEntry(const QString &id)
{
    if (!stashAvailable()) return;
    if (m_stash.removeIf([&id](const StashEntry &entry) { return entry.id == id; })) {
        if (m_stashPreviewId == id) clearStashPreview();
        Q_EMIT stashChanged();
    }
    scheduleStashExpiry();
}

void NotchTools::clearStash()
{
    m_stashExpiry.stop();
    clearStashPreview();
    if (m_stash.isEmpty()) return;
    m_stash.clear();
    Q_EMIT stashChanged();
}

QUrl NotchTools::stashDragUrl(const QString &id) const
{
    if (!stashAvailable()) return {};
    const auto now = clipboardTime();
    for (const auto &entry : m_stash) {
        if (entry.id == id && (entry.kept || entry.expiresAt > now) && usableStashFile(entry.path))
            return QUrl::fromLocalFile(entry.path);
    }
    return {};
}

bool NotchTools::copyStashEntry(const QString &id)
{
    return copyStashEntries({id});
}

bool NotchTools::copyStashEntries(const QStringList &ids)
{
    if (!stashAvailable() || ids.isEmpty() || ids.size() > maxStashEntries) return false;
    // Validate the complete, explicitly selected package before replacing the
    // clipboard. A stale, unknown or duplicated member must not silently
    // produce a partial list. Only paths already in the temporary stash qualify.
    QSet<QString> seen;
    QList<QUrl> urls;
    urls.reserve(ids.size());
    for (const auto &id : ids) {
        if (id.isEmpty() || id.size() > 64 || seen.contains(id)) return false;
        const auto url = stashDragUrl(id);
        if (url.isEmpty()) return false;
        seen.insert(id);
        urls.append(url);
    }
    // Re-check immediately before the single clipboard mutation. Nothing
    // reads or copies the file bytes, opens an app, or sends the references.
    if (!stashAvailable()) return false;
    for (qsizetype i = 0; i < ids.size(); ++i)
        if (stashDragUrl(ids.at(i)) != urls.at(i)) return false;
    auto *mime = new QMimeData;
    mime->setUrls(urls);
    m_restoringClipboard = true;
    QGuiApplication::clipboard()->setMimeData(mime);
    m_restoringClipboard = false;
    return true;
}

QVariantMap NotchTools::stashMetadata(const QString &id) const
{
    const auto url = stashDragUrl(id);
    if (url.isEmpty()) return {};
    const QFileInfo info(url.toLocalFile());
    return {{"id", id}, {"name", info.fileName()}, {"bytes", info.size()},
            {"suffix", info.suffix().left(24).toUpper()}, {"modified", info.lastModified().toMSecsSinceEpoch()},
            {"previewEligible", StashPreview::eligible(info)}, {"pdfAvailable", StashPreview::pdfAvailable()}};
}

void NotchTools::clearStashPreview()
{
    if (m_stashPreviewCancel) m_stashPreviewCancel->store(true);
    m_stashPreviewId.clear();
    if (m_stashPreview.isEmpty()) return;
    m_stashPreview.clear();
    Q_EMIT stashPreviewChanged();
}

bool NotchTools::requestStashPreview(const QString &id)
{
    if (!stashAvailable() || m_stashPreviewBusy) return false;
    const auto url = stashDragUrl(id);
    if (url.isEmpty() || !StashPreview::eligible(QFileInfo(url.toLocalFile()))) return false;
    const auto stamp = StashPreview::sourceStamp(url.toLocalFile());
    if (!stamp.valid()) return false;
    clearStashPreview();
    const auto cancelled = std::make_shared<std::atomic_bool>(false);
    m_stashPreviewCancel = cancelled;
    m_stashPreviewId = id;
    m_stashPreviewBusy = true;
    m_stashPreview = {{"id", id}, {"state", u"loading"_s}};
    Q_EMIT stashPreviewChanged();
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, cancelled, id, url, stamp] {
        m_stashPreviewBusy = false;
        if (m_stashPreviewCancel == cancelled && !cancelled->load() && stashDragUrl(id) == url) {
            auto result = stamp.matches(StashPreview::sourceStamp(url.toLocalFile()))
                ? watcher->result() : StashPreview::changedSource();
            if (!result.isEmpty()) {
                result.insert("id", id);
                m_stashPreview = result;
            }
        } else {
            m_stashPreview.clear();
            m_stashPreviewId.clear();
        }
        m_stashPreviewCancel.reset();
        watcher->deleteLater();
        Q_EMIT stashPreviewChanged();
    });
    watcher->setFuture(QtConcurrent::run([path = url.toLocalFile(), cancelled, stamp] {
        return StashPreview::read(path, *cancelled, stamp);
    }));
    return true;
}

void NotchTools::scheduleStashExpiry()
{
    m_stashExpiry.stop();
    const auto now = clipboardTime();
    qint64 delay = stashRetention + 1;
    for (const auto &entry : m_stash)
        if (!entry.kept) delay = qMin(delay, entry.expiresAt - now);
    if (delay <= stashRetention) m_stashExpiry.start(int(qMax(1LL, delay)));
}

void NotchTools::expireStash()
{
    const auto now = clipboardTime();
    if (m_stash.removeIf([now](const StashEntry &entry) { return !entry.kept && entry.expiresAt <= now; })) {
        if (!m_stashPreviewId.isEmpty() && stashDragUrl(m_stashPreviewId).isEmpty()) clearStashPreview();
        Q_EMIT stashChanged();
    }
    scheduleStashExpiry();
}

QVariantList NotchTools::shelfEntries() const
{
    QVariantList entries;
    if (m_presentationMode) return entries;
    entries.reserve(m_shelfPaths.size());
    for (const QString &path : m_shelfPaths) {
        const QFileInfo info(path);
        if (!info.isAbsolute() || QDir::cleanPath(path) != path) continue;
        entries.append(QVariantMap{
            {u"url"_s, QUrl::fromLocalFile(path)},
            {u"name"_s, info.fileName().isEmpty() ? path : info.fileName()},
            {u"path"_s, QDir::toNativeSeparators(path)},
            {u"exists"_s, info.exists()},
            {u"directory"_s, info.isDir()},
        });
    }
    return entries;
}

QVariantList NotchTools::projectShelf(const QString &projectPath) const
{
    const auto key = projectShelfKey(projectPath);
    if (m_presentationMode || key.isEmpty()) return {};
    QVariantList entries;
    const auto raw = QSettings().value(key).toList();
    for (const auto &entry : raw) {
        auto row = entry.toMap();
        const auto id = row.value(u"id"_s).toString();
        const auto kind = row.value(u"kind"_s).toString();
        const auto value = row.value(u"path"_s).toString();
        if (QUuid(id).isNull() || value.trimmed().isEmpty() || value.size() > maxTextLength)
            continue;
        QString label = value.simplified().left(96);
        bool exists = true, directory = false;
        if (kind == u"file"_s) {
            const QFileInfo file(value);
            if (!file.isAbsolute() || QDir::cleanPath(value) != value) continue;
            exists = file.exists() && (file.isDir() || file.isFile());
            directory = file.isDir();
            if (!file.fileName().isEmpty()) label = file.fileName();
        } else if (kind == u"link"_s) {
            if (!isWebLink(value) || !QUrl(value, QUrl::StrictMode).userInfo().isEmpty()) continue;
        } else if (kind != u"note"_s && kind != u"command"_s) {
            continue;
        }
        entries.append(QVariantMap{{u"id"_s, id}, {u"kind"_s, kind}, {u"name"_s, label},
                                   {u"path"_s, value}, {u"exists"_s, exists},
                                   {u"directory"_s, directory}});
        if (entries.size() == maxShelfEntries) break;
    }
    return entries;
}

bool NotchTools::addProjectShelfItem(const QString &projectPath, const QString &kind, const QString &value)
{
    const auto key = projectShelfKey(projectPath);
    QString payload = value.trimmed();
    if (m_presentationMode || key.isEmpty() || payload.isEmpty() || payload.size() > maxTextLength) return false;
    QString name = payload.simplified().left(96);
    if (kind == u"link"_s) {
        if (!isWebLink(payload)) return false;
        const QUrl link(payload, QUrl::StrictMode);
        if (!link.isValid() || link.host().isEmpty() || !link.userInfo().isEmpty()) return false;
        payload = link.toString(QUrl::FullyEncoded);
    } else if (kind == u"file"_s) {
        payload = QDir::cleanPath(payload);
        const QFileInfo file(payload);
        if (!file.isAbsolute() || (!file.isFile() && !file.isDir())) return false;
        if (!file.fileName().isEmpty()) name = file.fileName();
    } else if (kind != u"note"_s && kind != u"command"_s) {
        return false;
    }
    QSettings settings;
    auto entries = settings.value(key).toList();
    const auto existing = std::find_if(entries.begin(), entries.end(), [&](const QVariant &entry) {
        const auto row = entry.toMap();
        return row.value(u"kind"_s) == kind && row.value(u"path"_s) == payload;
    });
    if (existing != entries.end()) return true;
    if (entries.size() >= maxShelfEntries) {
        setStatus(tr("Proje rafı dolu."));
        return false;
    }
    entries.prepend(QVariantMap{{u"id"_s, QUuid::createUuid().toString(QUuid::WithoutBraces)},
            {u"kind"_s, kind}, {u"name"_s, name}, {u"path"_s, payload}, {u"exists"_s, true}});
    settings.setValue(key, entries);
    Q_EMIT shelfChanged();
    return true;
}

int NotchTools::addProjectShelfFiles(const QString &projectPath, const QList<QUrl> &urls)
{
    int added = 0;
    for (const auto &url : urls)
        if (url.isLocalFile() && url.host().isEmpty() && addProjectShelfItem(projectPath, u"file"_s, url.toLocalFile())) ++added;
    return added;
}

bool NotchTools::useProjectShelfItem(const QString &projectPath, const QString &id)
{
    for (const auto &entry : projectShelf(projectPath)) {
        const auto row = entry.toMap();
        if (row.value(u"id"_s) != id) continue;
        const auto kind = row.value(u"kind"_s).toString();
        const auto value = row.value(u"path"_s).toString();
        if (kind == u"file"_s) return openLocalFile(QUrl::fromLocalFile(value));
        if (kind == u"link"_s && isWebLink(value)) return QDesktopServices::openUrl(QUrl(value, QUrl::StrictMode));
        if (kind != u"note"_s && kind != u"command"_s) return false;
        QGuiApplication::clipboard()->setText(value);
        setStatus(tr("Raf metni panoya kopyalandı."));
        return true;
    }
    return false;
}

void NotchTools::removeProjectShelfItem(const QString &projectPath, const QString &id)
{
    const auto key = projectShelfKey(projectPath);
    if (m_presentationMode || key.isEmpty()) return;
    QSettings settings;
    auto entries = settings.value(key).toList();
    if (entries.removeIf([&id](const QVariant &entry) { return entry.toMap().value(u"id"_s) == id; }) > 0) {
        if (entries.isEmpty()) settings.remove(key);
        else settings.setValue(key, entries);
        Q_EMIT shelfChanged();
    }
}

int NotchTools::addShelfFiles(const QList<QUrl> &urls)
{
    if (m_presentationMode) return 0;
    QStringList added;
    for (const QUrl &url : urls) {
        if (!url.isLocalFile() || !url.host().isEmpty()) {
            continue;
        }

        const QString path = QDir::cleanPath(url.toLocalFile());
        const QFileInfo file(path);
        if (file.isAbsolute() && (file.isFile() || file.isDir()) && !added.contains(path)) {
            added.append(path);
            if (added.size() == maxShelfEntries) {
                break;
            }
        }
    }
    if (added.isEmpty()) {
        setStatus(tr("Rafa eklenebilecek yerel dosya veya klasör bulunamadı."));
        return 0;
    }

    for (const auto &path : added) {
        m_shelfPaths.removeAll(path);
    }
    m_shelfPaths = (added + m_shelfPaths).mid(0, maxShelfEntries);
    saveShelf();
    setStatus(tr("%1 öğe rafa yerleştirildi.").arg(added.size()));
    return int(added.size());
}

void NotchTools::removeShelfEntry(const QUrl &url)
{
    if (m_presentationMode) return;
    if (m_shelfPaths.removeAll(url.toLocalFile())) {
        saveShelf();
        setStatus(tr("Öğe raftan kaldırıldı."));
    }
}

void NotchTools::saveShelf()
{
    QSettings settings;
    settings.setValue(shelfKey, m_shelfPaths);
    Q_EMIT shelfChanged();
}

bool NotchTools::openLocalFile(const QUrl &url)
{
    const QFileInfo file(url.toLocalFile());
    if (m_presentationMode || !url.isLocalFile() || !url.host().isEmpty() || !file.isAbsolute()
        || (!file.isFile() && !file.isDir())) {
        setStatus(tr("Dosya bu konumda bulunamadı."));
        return false;
    }
    if (!QDesktopServices::openUrl(url)) {
        setStatus(tr("Dosya açılamadı."));
        return false;
    }
    return true;
}

QVariantList NotchTools::clipboardEntries() const
{
    QVariantList entries;
    if (m_clipboardPrivate || m_presentationMode) return entries;
    entries.reserve(m_history.size());
    const auto cutoff = clipboardTime() - m_retentionMinutes * 60000LL;
    for (const auto &entry : m_history) {
        if (!entry.kept && entry.capturedAt <= cutoff) continue;
        entries.append(QVariantMap{
            {u"id"_s, entry.id},
            {u"kind"_s, entry.kind},
            {u"title"_s, entry.title},
            {u"thumbnail"_s, entry.thumbnail},
            {u"text"_s, entry.text.left(4096)},
            {u"length"_s, entry.text.size()},
            {u"lines"_s, entry.text.count(u'\n') + 1},
            {u"color"_s, entry.kind == u"color" ? entry.text.trimmed() : QString()},
            {u"fileCount"_s, entry.urls.size()},
            {u"kept"_s, entry.kept},
        });
    }
    return entries;
}

bool NotchTools::saveSnippet(const QString &text)
{
    if (m_presentationMode) return false;
    if (text.trimmed().isEmpty() || text.size() > maxTextLength || m_snippets.size() >= 80) {
        setStatus(tr("Parça kaydedilemedi. En fazla 80 parça ve parça başına 65.536 karakter desteklenir."));
        return false;
    }
    m_snippets.prepend(QVariantMap{{u"id"_s, QUuid::createUuid().toString(QUuid::WithoutBraces)},
        {u"kind"_s, u"snippet"_s}, {u"title"_s, text.simplified().left(160)}, {u"text"_s, text}});
    QSettings().setValue(u"notchTools/snippets"_s, m_snippets);
    Q_EMIT snippetsChanged();
    return true;
}

bool NotchTools::copySnippet(const QString &id)
{
    if (m_presentationMode) return false;
    for (const auto &value : std::as_const(m_snippets)) {
        const auto snippet = value.toMap();
        if (snippet.value(u"id"_s).toString() == id) {
            QGuiApplication::clipboard()->setText(snippet.value(u"text"_s).toString());
            setStatus(tr("Metin parçası panoya kopyalandı."));
            return true;
        }
    }
    return false;
}

void NotchTools::removeSnippet(const QString &id)
{
    if (m_presentationMode) return;
    if (m_snippets.removeIf([&id](const QVariant &item) {
        return item.toMap().value(u"id"_s).toString() == id;
    })) {
        QSettings().setValue(u"notchTools/snippets"_s, m_snippets);
        Q_EMIT snippetsChanged();
    }
}

bool NotchTools::isWayland() const
{
    return QGuiApplication::platformName().startsWith(u"wayland");
}

void NotchTools::setClipboardEnabled(bool enabled)
{
    if (m_clipboardEnabled == enabled) {
        return;
    }
    m_clipboardEnabled = enabled;
    Q_EMIT clipboardEnabledChanged();
    if (enabled) {
        setStatus(tr("Oturum için pano geçmişi açıldı."));
    } else {
        clearClipboard();
    }
}

void NotchTools::setClipboardPrivate(bool enabled)
{
    if (m_clipboardPrivate == enabled) return;
    m_clipboardPrivate = enabled;
    if (enabled) { cancelPendingCapture(); clearClipboard(); clearStash(); }
    Q_EMIT clipboardPrivacyChanged();
}

void NotchTools::setPresentationMode(bool enabled)
{
    if (m_presentationMode == enabled) return;
    m_presentationMode = enabled;
    if (enabled) { cancelPendingCapture(); clearClipboard(); clearStash(); }
    Q_EMIT clipboardPrivacyChanged();
    Q_EMIT shelfChanged();
    Q_EMIT snippetsChanged();
}

void NotchTools::setClipboardRetentionMinutes(int minutes)
{
    minutes = qBound(1, minutes, 1440);
    if (m_retentionMinutes == minutes) return;
    m_retentionMinutes = minutes;
    QSettings().setValue(u"notchTools/clipboardRetentionMinutes"_s, minutes);
    expireClipboard();
    Q_EMIT clipboardRetentionChanged();
}

qint64 NotchTools::clipboardTime() const
{
    return m_clipboardClock ? m_clipboardClock() : m_elapsed.elapsed();
}

void NotchTools::scheduleClipboardExpiry()
{
    m_expiry.stop();
    const auto now = clipboardTime();
    qint64 delay = m_retentionMinutes * 60000LL + 1;
    for (const auto &entry : m_history)
        if (!entry.kept) delay = qMin(delay, entry.capturedAt + m_retentionMinutes * 60000LL - now);
    if (delay <= m_retentionMinutes * 60000LL) m_expiry.start(int(qMax(1LL, delay)));
}

void NotchTools::expireClipboard()
{
    const auto cutoff = clipboardTime() - m_retentionMinutes * 60000LL;
    if (m_history.removeIf([cutoff](const ClipboardEntry &entry) { return !entry.kept && entry.capturedAt <= cutoff; }) > 0)
        Q_EMIT clipboardChanged();
    scheduleClipboardExpiry();
}

void NotchTools::collectClipboard()
{
    if (m_clipboardEnabled && !m_clipboardPrivate && !m_presentationMode) {
        captureClipboard();
        setStatus(tr("Pano kontrol edildi. Desteklenen içerikler geçmişte görünür."));
    }
}

void NotchTools::captureClipboard()
{
    if (!m_clipboardEnabled || m_restoringClipboard || m_clipboardPrivate || m_presentationMode) {
        return;
    }

    const auto *mime = QGuiApplication::clipboard()->mimeData();
    if (!mime || mime->hasFormat(u"x-kde-passwordManagerHint"_s)
        || mime->hasFormat(u"application/x-kde-passwordManagerHint"_s)
        || mime->hasFormat(u"application/x-keepassxc-browser"_s)) {
        return;
    }

    ClipboardEntry entry;
    const auto fileUrls = mime->hasUrls() ? mime->urls() : QList<QUrl>{};
    const bool files = ClipboardKinds::localFileMime(fileUrls);
    const auto imageData = !files && mime->hasImage() ? mime->imageData() : QVariant();
    auto image = qvariant_cast<QImage>(imageData);
    if (image.isNull() && imageData.canConvert<QPixmap>()) {
        image = qvariant_cast<QPixmap>(imageData).toImage();
    }
    if (!image.isNull()) {
        if (image.sizeInBytes() > maxDecodedImageBytes) {
            return;
        }
        entry.png = encodePng(image);
        if (entry.png.isEmpty() || entry.png.size() > maxItemImageBytes) {
            return;
        }
        entry.kind = u"image"_s;
        entry.title = tr("Görsel · %1 × %2").arg(image.width()).arg(image.height());
    } else if (files) {
        entry.urls = fileUrls;
        entry.kind = u"path"_s;
        entry.title = QFileInfo(entry.urls.constFirst().toLocalFile()).fileName().left(160);
        if (entry.urls.size() > 1) entry.title += u" · +"_s + QString::number(entry.urls.size() - 1);
        QStringList names;
        for (const auto &url : entry.urls) names << QFileInfo(url.toLocalFile()).fileName();
        entry.text = names.join(u'\n').left(maxTextLength);
    } else if (mime->hasText() || mime->hasUrls()) {
        entry.text = mime->text();
        if (entry.text.isEmpty() && mime->hasUrls()) {
            const auto urls = mime->urls();
            if (urls.size() == 1) {
                entry.text = urls.constFirst().toString(QUrl::FullyEncoded);
            }
        }
        const auto trimmed = entry.text.trimmed();
        if (trimmed.isEmpty() || entry.text.size() > maxTextLength) {
            return;
        }
        entry.kind = ClipboardKinds::describe(trimmed);
        entry.title = trimmed.left(160).simplified();
    } else {
        return;
    }

    expireClipboard();
    auto match = std::find_if(m_history.begin(), m_history.end(), [&entry](const ClipboardEntry &previous) {
        return previous.text == entry.text && previous.png == entry.png && previous.urls == entry.urls;
    });
    if (match != m_history.end()) {
        entry = *match;
        m_history.erase(match);
    } else {
        entry.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
        if (!image.isNull()) {
            const auto thumb = image.scaled(256, 160, Qt::KeepAspectRatio, Qt::SmoothTransformation);
            const auto thumbData = encodePng(thumb);
            entry.thumbnail = u"data:image/png;base64,"_s + QString::fromLatin1(thumbData.toBase64());
        }
    }
    entry.capturedAt = clipboardTime();
    m_history.prepend(std::move(entry));

    qsizetype imageBytes = 0;
    for (const auto &item : m_history) imageBytes += item.png.size();
    // Pinned entries never bypass memory or count limits. Evict oldest unpinned
    // records first; if all older records are pinned, drop the new one instead.
    while (m_history.size() > maxClipboardEntries || imageBytes > maxClipboardImageBytes) {
        auto oldest = std::find_if(m_history.rbegin(), m_history.rend(), [](const ClipboardEntry &item) {
            return !item.kept;
        });
        if (oldest == m_history.rend()) break; // invariant: only a new unpinned record can exceed a bound
        imageBytes -= oldest->png.size();
        m_history.erase(std::next(oldest).base());
    }
    scheduleClipboardExpiry();
    Q_EMIT clipboardChanged();
}

bool NotchTools::restoreClipboard(const QString &id)
{
    if (m_clipboardPrivate || m_presentationMode) return false;
    expireClipboard();
    for (const auto &entry : m_history) {
        if (entry.id != id) {
            continue;
        }
        m_restoringClipboard = true;
        if (entry.kind == u"image") {
            QGuiApplication::clipboard()->setImage(QImage::fromData(entry.png, "PNG"));
        } else if (!entry.urls.isEmpty()) {
            auto *mime = new QMimeData;
            mime->setUrls(entry.urls);
            QGuiApplication::clipboard()->setMimeData(mime);
        } else {
            QGuiApplication::clipboard()->setText(entry.text);
        }
        m_restoringClipboard = false;
        setStatus(tr("Öğe panoya kopyalandı."));
        return true;
    }
    return false;
}

bool NotchTools::keepClipboardEntry(const QString &id, bool keep)
{
    if (m_clipboardPrivate || m_presentationMode || !m_clipboardEnabled) return false;
    expireClipboard();
    for (auto &entry : m_history) {
        if (entry.id != id) continue;
        if (entry.kept != keep) {
            entry.kept = keep;
            entry.capturedAt = clipboardTime();
            scheduleClipboardExpiry();
            Q_EMIT clipboardChanged();
        }
        return true;
    }
    return false;
}

bool NotchTools::removeClipboardEntry(const QString &id)
{
    if (m_clipboardPrivate || m_presentationMode || !m_clipboardEnabled) return false;
    expireClipboard();
    const auto removed = m_history.removeIf([&id](const ClipboardEntry &entry) { return entry.id == id; });
    if (!removed) return false;
    scheduleClipboardExpiry();
    Q_EMIT clipboardChanged();
    return true;
}

void NotchTools::clearClipboard()
{
    m_history.clear();
    m_expiry.stop();
    Q_EMIT clipboardChanged();
    setStatus(m_clipboardEnabled ? tr("Pano geçmişi temizlendi.") : tr("Pano geçmişi kapatıldı."));
}

void NotchTools::cancelPendingCapture()
{
    m_captureEpoch.invalidate();
    auto *process = std::exchange(m_captureProcess, nullptr);
    auto stage = std::exchange(m_captureStage, std::shared_ptr<ScreenshotStage>{});
    if (process && process->state() != QProcess::NotRunning) process->kill();
    if (stage) stage->discard();
    if (m_captureBusy) {
        m_captureBusy = false;
        Q_EMIT captureBusyChanged();
    }
}

void NotchTools::captureScreenshot(bool region)
{
    if (!stashAvailable() || !captureAvailable() || m_captureBusy) return;
    const auto token = m_captureEpoch.begin();
    m_captureBusy = true;
    Q_EMIT captureBusyChanged();
    if (!m_captureEpoch.allows(token, stashAvailable())) return;
    setStatus(region ? tr("Spectacle'da yakalanacak alanı seç.") : tr("Ekran görüntüsü hazırlanıyor."));

    QTimer::singleShot(260, this, [this, region, token] {
        if (!m_captureEpoch.allows(token, stashAvailable())) return;
        auto stage = std::make_shared<ScreenshotStage>();
        if (!stage->isValid()) {
            finishScreenshot(token, *stage, false);
            return;
        }
        m_captureStage = stage;
        auto *process = new QProcess(this);
        m_captureProcess = process;
        process->setStandardOutputFile(QProcess::nullDevice());
        process->setStandardErrorFile(QProcess::nullDevice());
        const auto complete = [this, process, stage, token](bool completed) {
            if (m_captureProcess == process && m_captureEpoch.allows(token, stashAvailable())) {
                m_captureProcess = nullptr;
                m_captureStage.reset();
                finishScreenshot(token, *stage, completed);
            }
            // A stale process can only clean its own staging directory.
            stage->discard();
            process->deleteLater();
        };
        connect(process, &QProcess::errorOccurred, this, [complete](QProcess::ProcessError error) {
            if (error == QProcess::FailedToStart) complete(false);
        });
        connect(process, &QProcess::finished, this, [complete](int code, QProcess::ExitStatus exit) {
            complete(exit == QProcess::NormalExit && code == 0);
        });
        QTimer::singleShot(region ? 300000 : 20000, process, [process] {
            if (process->state() != QProcess::NotRunning) process->kill();
        });
        process->start(m_spectacle,
                       {u"--new-instance"_s, u"--background"_s, u"--nonotify"_s,
                        region ? u"--region"_s : u"--fullscreen"_s, u"--output"_s, stage->path()});
    });
}

void NotchTools::finishScreenshot(CaptureEpoch::Token token, const ScreenshotStage &stage, bool completed)
{
    if (!m_captureEpoch.allows(token, stashAvailable())) return;
    const QFileInfo staged(stage.path());
    const QImage image = completed && stage.isValid() && staged.isFile() && !staged.isSymLink()
        ? QImageReader(stage.path(), "png").read() : QImage();
    QUrl promoted;
    if (!image.isNull() && m_captureEpoch.allows(token, stashAvailable())) {
        auto location = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
        if (location.isEmpty()) location = QDir::homePath();
        const auto folder = QDir(location).filePath(u"Prizma"_s);
        const auto time = QDateTime::currentDateTime().toString(u"yyyy-MM-dd_HH-mm-ss-zzz"_s);
        promoted = stage.promote(m_captureEpoch, token, stashAvailable(), folder, u"Prizma_%1.png"_s.arg(time));
    }
    if (!m_captureEpoch.allows(token, stashAvailable())) return;
    if (!promoted.isEmpty()) {
        m_latestCapture = promoted;
        QGuiApplication::clipboard()->setImage(image);
        if (!m_captureEpoch.allows(token, stashAvailable())) return;
        setStatus(tr("Ekran görüntüsü kaydedildi ve panoya kopyalandı."));
        if (m_captureEpoch.allows(token, stashAvailable())) Q_EMIT captureSaved(promoted);
    } else {
        setStatus(tr("Ekran görüntüsü kaydedilmedi."));
    }
    if (m_captureEpoch.allows(token, stashAvailable())) {
        m_captureBusy = false;
        Q_EMIT captureBusyChanged();
    }
}

void NotchTools::recordRegion()
{
    if (!stashAvailable() || !captureAvailable() || !isWayland() || m_captureBusy) return;
    const auto token = m_captureEpoch.begin();
    QTimer::singleShot(260, this, [this, token] {
        if (!m_captureEpoch.allows(token, stashAvailable()) || m_captureBusy) return;
        const bool started = QProcess::startDetached(m_spectacle, {u"--record"_s, u"region"_s, u"--background"_s});
        setStatus(started ? tr("Kayıt alanını Spectacle'da seç. Kaydı sistem tepsisinden durdur.")
                          : tr("Spectacle başlatılamadı."));
    });
}

void NotchTools::shareShelfFile(const QUrl &url)
{
    if (m_presentationMode || !shareAvailable() || !url.isLocalFile() || !url.host().isEmpty()
        || !QFileInfo(url.toLocalFile()).isFile()
        || !m_shelfPaths.contains(url.toLocalFile())) {
        setStatus(tr("Bu dosya paylaşılamıyor."));
        return;
    }
    if (!QProcess::startDetached(m_shareHandler, {url.toString(QUrl::FullyEncoded)}))
        setStatus(tr("Cihaz seçici açılamadı."));
}

void NotchTools::openPhone()
{
    if (phoneAvailable() && !QProcess::startDetached(m_kdeConnect)) {
        setStatus(tr("KDE Connect başlatılamadı."));
    }
}

void NotchTools::setStatus(const QString &status)
{
    if (m_status == status) {
        return;
    }
    m_status = status;
    Q_EMIT statusChanged();
}

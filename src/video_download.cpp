#include "video_download.h"

#include <QDir>
#include <QFileInfo>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QUrl>

namespace {
constexpr qint64 maxBytes = 512LL * 1024 * 1024;
constexpr qint64 chunkBytes = 64 * 1024;
const QString invalid = QStringLiteral("Doğrudan HTTPS MP4 veya WebM bağlantısı gerekli.");
const QString badResponse = QStringLiteral("Geçerli video yanıtı alınamadı.");
const QString tooLarge = QStringLiteral("Video boyutu bilinmiyor veya 512 MB sınırını aşıyor.");
const QString fileError = QStringLiteral("Video kaydedilemedi.");
const QString collision = QStringLiteral("Bu isimde bir dosya zaten var.");
bool occupied(const QString &path) {
    const QFileInfo info(path);
    return info.exists() || info.isSymLink();
}
}

VideoDownload::VideoDownload(QString folder, bool enabled, QNetworkAccessManager *testNetwork)
    : m_folder(QFileInfo(folder).canonicalFilePath()), m_enabled(enabled && !folder.isEmpty()),
      m_transport(testNetwork ? testNetwork : &m_network)
{
    m_deadline.setSingleShot(true);
    m_deadline.setInterval(10 * 60 * 1000);
    connect(&m_deadline, &QTimer::timeout, this, [this] { stop(QStringLiteral("İndirme zaman aşımına uğradı.")); });
}

VideoDownload::~VideoDownload()
{
    if (m_reply) {
        disconnect(m_reply, nullptr, this, nullptr);
        m_reply->abort();
        m_reply->deleteLater();
    }
}

bool VideoDownload::available() const
{
    return m_enabled && !m_blocked && !m_folder.isEmpty() && QFileInfo(m_folder).isDir();
}

bool VideoDownload::fail(const QString &status)
{
    m_status = status;
    m_progress = 0;
    Q_EMIT changed();
    return false;
}

bool VideoDownload::start(const QString &link, bool authorized)
{
    if (busy() || !available()) return false;
    if (!authorized) return fail(QStringLiteral("İndirme iznini onayla."));
    if (link.size() > 4096) return fail(invalid);
    const QUrl url(link.trimmed(), QUrl::StrictMode);
    if (!url.isValid() || url.scheme() != QStringLiteral("https") || url.host().isEmpty()
        || !url.userInfo().isEmpty() || url.hasFragment()) return fail(invalid);
    const QString name = url.fileName();
    const QString extension = QFileInfo(name).suffix().toLower();
    static const QRegularExpression safeName(QStringLiteral("^[A-Za-z0-9][A-Za-z0-9_.-]{0,119}\\.(?:mp4|webm)$"),
                                             QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression reserved(QStringLiteral("^(?:CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(?:\\.|$)"),
                                             QRegularExpression::CaseInsensitiveOption);
    if (!safeName.match(name).hasMatch() || reserved.match(name).hasMatch()) return fail(invalid);
    const QString destination = QDir(m_folder).filePath(name);
    if (occupied(destination)) return fail(collision);
    auto file = std::make_unique<QTemporaryFile>(QDir(m_folder).filePath(QStringLiteral(".prisma-video-XXXXXX.part")));
    if (!file->open()) return fail(fileError);
    m_file = std::move(file);
    m_destination = destination;
    m_extension = extension;
    m_received = m_expected = 0;
    m_header.clear();
    m_progress = 0;
    m_status = QStringLiteral("Video indiriliyor…");
    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::AuthenticationReuseAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    request.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    request.setRawHeader("Accept", extension == QStringLiteral("mp4") ? "video/mp4" : "video/webm");
    request.setRawHeader("Accept-Encoding", "identity");
    request.setTransferTimeout(30000);
    m_reply = m_transport->get(request);
    m_reply->setReadBufferSize(2 * chunkBytes);
    connect(m_reply, &QNetworkReply::metaDataChanged, this, [this] { validateResponse(); });
    connect(m_reply, &QIODevice::readyRead, this, &VideoDownload::receive);
    connect(m_reply, &QNetworkReply::finished, this, &VideoDownload::complete);
    m_deadline.start();
    Q_EMIT changed();
    return true;
}

bool VideoDownload::validateResponse()
{
    if (!busy()) return false;
    const auto responseStatus = m_reply->attribute(QNetworkRequest::HttpStatusCodeAttribute);
    const QByteArray mime = m_reply->header(QNetworkRequest::ContentTypeHeader).toByteArray().split(';').value(0).trimmed().toLower();
    if (!responseStatus.isValid() || responseStatus.toInt() != 200
        || mime != (m_extension == QStringLiteral("mp4") ? "video/mp4" : "video/webm")
        || (!m_reply->rawHeader("Content-Encoding").isEmpty() && m_reply->rawHeader("Content-Encoding").toLower() != "identity")) {
        stop(badResponse); return false;
    }
    bool ok = false;
    const qint64 expected = m_reply->header(QNetworkRequest::ContentLengthHeader).toLongLong(&ok);
    if (!ok || expected < 12 || expected > maxBytes || (m_expected && m_expected != expected)) {
        stop(tooLarge); return false;
    }
    m_expected = expected;
    return true;
}

void VideoDownload::receive()
{
    if (!busy() || !validateResponse()) return;
    while (m_reply && m_reply->bytesAvailable() > 0) {
        const auto bytes = m_reply->read(chunkBytes);
        if (bytes.isEmpty()) break;
        if (bytes.size() > m_expected - m_received) { stop(badResponse); return; }
        if (m_header.size() < 12) {
            m_header.append(bytes.left(12 - m_header.size()));
            if (m_header.size() >= 12) {
                const bool valid = m_extension == QStringLiteral("mp4")
                    ? m_header.mid(4, 4) == "ftyp" : m_header.startsWith(QByteArray::fromHex("1a45dfa3"));
                if (!valid) { stop(badResponse); return; }
            }
        }
        if (m_file->write(bytes) != bytes.size()) { stop(fileError); return; }
        m_received += bytes.size();
        const double ratio = double(m_received) / double(m_expected);
        // At most 100 visible progress updates; reserve 100% for the completed file.
        if (ratio - m_progress >= 0.01) { m_progress = qMin(0.99, ratio); Q_EMIT changed(); }
    }
}

void VideoDownload::complete()
{
    if (!busy()) return;
    if (m_reply->error() != QNetworkReply::NoError) { stop(badResponse); return; }
    receive();
    if (!busy()) return;
    if (m_received != m_expected || m_header.size() < 12) { stop(badResponse); return; }
    if (occupied(m_destination)) { stop(collision); return; }
    if (!m_file->flush() || !m_file->rename(m_destination)) { stop(fileError); return; }
    m_file->setAutoRemove(false);
    stop(QStringLiteral("Video İndirilenler klasörüne kaydedildi."), 1);
}

void VideoDownload::stop(const QString &status, double progress)
{
    m_deadline.stop();
    if (auto *reply = m_reply.data()) {
        m_reply.clear();
        disconnect(reply, nullptr, this, nullptr);
        if (!reply->isFinished()) reply->abort();
        reply->deleteLater();
    }
    m_file.reset();
    m_destination.clear();
    m_header.clear();
    m_extension.clear();
    m_expected = m_received = 0;
    m_status = status;
    m_progress = progress;
    Q_EMIT changed();
}

void VideoDownload::cancel()
{
    if (busy()) stop(QStringLiteral("İndirme iptal edildi."));
}

void VideoDownload::setBlocked(bool blocked)
{
    if (m_blocked == blocked) return;
    m_blocked = blocked;
    if (blocked) stop(QString());
    else Q_EMIT changed();
}

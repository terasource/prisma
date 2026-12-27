#include "limit_feed_transport.h"

#include <QNetworkAccessManager>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QTimer>
#include <utility>

namespace {
constexpr int deadlineMs = 10000;
}

QUrl HttpsLimitFeedTransport::allowedUrl(const QString &text)
{
    if (text.isEmpty() || text.size() > 2048 || text != text.trimmed()) return {};
    for (const auto c : text)
        if (c.isSpace() || !c.isPrint()) return {};
    const QUrl url(text, QUrl::StrictMode);
    // Query strings frequently carry API tokens. This intentionally accepts
    // only an unauthenticated endpoint with an ordinary HTTPS path.
    return url.isValid() && url.scheme() == "https" && !url.host().isEmpty()
        && url.userInfo().isEmpty() && !url.authority(QUrl::FullyEncoded).contains('@')
        && !url.hasQuery() && !url.hasFragment() ? url : QUrl{};
}

QNetworkRequest HttpsLimitFeedTransport::requestFor(const QUrl &url)
{
    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::AuthenticationReuseAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    request.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    request.setRawHeader("Accept", "application/json");
    request.setRawHeader("Accept-Encoding", "identity");
    request.setRawHeader("Cache-Control", "no-cache, no-store");
    request.setTransferTimeout(deadlineMs);
    return request;
}

HttpsLimitFeedTransport::HttpsLimitFeedTransport(QObject *parent, QNetworkAccessManager *manager, int timeoutMs)
    : LimitFeedTransport(parent), m_manager(manager ? manager : new QNetworkAccessManager(this)),
      m_deadline(new QTimer(this)), m_timeoutMs(qBound(1, timeoutMs, deadlineMs))
{
    // This private manager never consults application-wide proxy credentials
    // or any pre-existing browser/device session.
    m_manager->setProxy(QNetworkProxy(QNetworkProxy::NoProxy));
    m_manager->setRedirectPolicy(QNetworkRequest::ManualRedirectPolicy);
    connect(m_manager, &QNetworkAccessManager::authenticationRequired, this,
        [this](QNetworkReply *reply, QAuthenticator *) { if (reply == m_reply) finish("unavailable"); });
    m_deadline->setSingleShot(true);
    m_deadline->setTimerType(Qt::PreciseTimer);
    connect(m_deadline, &QTimer::timeout, this, [this] { finish("unavailable"); });
}

HttpsLimitFeedTransport::~HttpsLimitFeedTransport()
{
    cancel();
}

void HttpsLimitFeedTransport::fetch(const QUrl &url, quint64 requestId)
{
    cancel();
    m_requestId = requestId;
    if (allowedUrl(url.toString(QUrl::FullyEncoded)).isEmpty()) {
        Q_EMIT completed(requestId, {}, "invalid");
        return;
    }
    m_reply = m_manager->get(requestFor(url));
    m_reply->setReadBufferSize(maxBytes + 1);
    connect(m_reply, &QNetworkReply::metaDataChanged, this, [this] {
        const auto error = headerError();
        if (!error.isEmpty()) finish(error);
    });
    connect(m_reply, &QIODevice::readyRead, this, &HttpsLimitFeedTransport::consume);
    connect(m_reply, &QNetworkReply::finished, this, [this] {
        if (!m_reply) return;
        const auto error = headerError();
        if (!error.isEmpty()) { finish(error); return; }
        consume();
        if (!m_reply) return;
        const auto status = m_reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        finish(m_reply->error() == QNetworkReply::NoError && status == 200 ? QString() : QStringLiteral("unavailable"));
    });
    // TLS verification errors are never ignored; the default Qt reply error
    // path rejects the response without altering the trust configuration.
    m_deadline->start(m_timeoutMs);
}

QString HttpsLimitFeedTransport::headerError() const
{
    if (!m_reply) return {};
    const auto status = m_reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const auto length = m_reply->header(QNetworkRequest::ContentLengthHeader).toLongLong();
    const auto encoding = m_reply->rawHeader("Content-Encoding").trimmed().toLower();
    // No redirects at all, including TLS redirects. No compressed response
    // accepted; the 128 KiB budget therefore covers all accepted body bytes.
    if (status && status != 200) return "unavailable";
    if (length > maxBytes || (!encoding.isEmpty() && encoding != "identity")) return "invalid";
    return {};
}

void HttpsLimitFeedTransport::consume()
{
    if (!m_reply) return;
    const auto chunk = m_reply->read(maxBytes + 1 - m_bytes.size());
    m_bytes.append(chunk);
    if (m_bytes.size() > maxBytes) finish("invalid");
}

void HttpsLimitFeedTransport::finish(const QString &error)
{
    if (!m_reply) return;
    auto bytes = std::exchange(m_bytes, {});
    const auto request = m_requestId;
    cancel();
    Q_EMIT completed(request, error.isEmpty() ? bytes : QByteArray(), error);
}

void HttpsLimitFeedTransport::cancel()
{
    m_deadline->stop();
    m_bytes.clear();
    if (!m_reply) return;
    auto *reply = std::exchange(m_reply, nullptr);
    disconnect(reply, nullptr, this, nullptr);
    if (!reply->isFinished()) reply->abort();
    reply->deleteLater();
}

#include "release_updates.h"
#include "prizma_release_config.h"
#include <QDesktopServices>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QTimer>
#include <array>
#include <optional>

namespace {
constexpr qsizetype maximumBytes = 64 * 1024;
constexpr qsizetype maximumNotes = 4096;
constexpr int deadlineMs = 8000;
using Version = std::array<int, 3>;
std::optional<Version> version(const QString &text) {
    // Stable releases only. Build snapshots and prerelease versions do not opt in.
    static const QRegularExpression grammar("\\A(0|[1-9][0-9]{0,8})\\.(0|[1-9][0-9]{0,8})\\.(0|[1-9][0-9]{0,8})\\z");
    const auto match = grammar.match(text);
    if (!match.hasMatch()) return std::nullopt;
    return Version{match.captured(1).toInt(), match.captured(2).toInt(), match.captured(3).toInt()};
}
bool publicHttps(const QUrl &url) {
    static const QRegularExpression domain("\\A(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\\.)+[A-Za-z]{2,63}\\z");
    return url.isValid() && url.scheme() == "https" && domain.match(url.host()).hasMatch()
        && url.userInfo().isEmpty() && url.port(-1) == -1 && !url.hasQuery() && !url.hasFragment()
        && !url.path().isEmpty();
}
bool plainNotes(const QString &notes) {
    if (notes.size() > maximumNotes) return false;
    for (const QChar ch : notes) {
        if ((ch.category() == QChar::Other_Control && ch != '\n' && ch != '\t') || ch.category() == QChar::Other_Format)
            return false;
    }
    return true;
}
}

ReleaseUpdates::Config ReleaseUpdates::buildConfig(bool enabled) {
    return {QStringLiteral(PRIZMA_RELEASE_VERSION), enabled ? QUrl(QStringLiteral(PRIZMA_RELEASE_MANIFEST)) : QUrl(),
        enabled ? QUrl(QStringLiteral(PRIZMA_RELEASE_PAGE)) : QUrl()};
}
ReleaseUpdates::ReleaseUpdates(Config config, QNetworkAccessManager *transport, QObject *parent)
    : QObject(parent), m_config(std::move(config)), m_transport(transport ? transport : new QNetworkAccessManager(this)) {
    if (version(m_config.version) && publicHttps(m_config.manifest) && publicHttps(m_config.page)) m_state = "idle";
}
void ReleaseUpdates::check() {
    if (m_state == "disabled" || m_state == "checking") return;
    m_state = "checking";
    m_latest.clear(); m_notes.clear(); m_data.clear(); m_oversize = false;
    QNetworkRequest request(m_config.manifest);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::AuthenticationReuseAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    request.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    request.setRawHeader("Accept", "application/json");
    request.setRawHeader("User-Agent", "Prizma-release-check");
    request.setTransferTimeout(deadlineMs);
    auto *reply = m_transport->get(request);
    reply->setReadBufferSize(maximumBytes + 1);
    m_reply = reply;
    connect(reply, &QNetworkReply::readyRead, this, [this, reply] { consume(reply); });
    connect(reply, &QNetworkReply::finished, this, [this, reply] { finish(reply); });
    QTimer::singleShot(deadlineMs, reply, [reply] { if (!reply->isFinished()) reply->abort(); });
    Q_EMIT changed();
    if (reply->isFinished()) finish(reply);
}
void ReleaseUpdates::consume(QNetworkReply *reply) {
    if (m_reply != reply || m_oversize) return;
    m_data += reply->read(maximumBytes + 1 - m_data.size());
    if (m_data.size() > maximumBytes) {
        m_oversize = true;
        if (!reply->isFinished()) reply->abort();
    }
}
void ReleaseUpdates::finish(QNetworkReply *reply) {
    if (m_reply != reply) return;
    consume(reply);
    m_reply.clear();
    m_state = "error";
    if (!m_oversize && reply->error() == QNetworkReply::NoError && reply->url() == m_config.manifest
        && reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() == 200) {
        const auto json = QJsonDocument::fromJson(m_data);
        const auto obj = json.object();
        const auto remote = obj.value("version").toString();
        const auto notes = obj.value("notes").toString();
        const auto parsed = version(remote);
        if (json.isObject() && obj.value("schema").toDouble() == 1 && parsed
            && (!obj.contains("notes") || obj.value("notes").isString()) && plainNotes(notes)) {
            m_latest = remote;
            m_state = *parsed > *version(m_config.version) ? "available" : "current";
            if (m_state == "available") m_notes = notes;
        }
    }
    m_data.clear();
    reply->deleteLater();
    Q_EMIT changed();
}
bool ReleaseUpdates::openRelease() const {
    return m_state == "available" && QDesktopServices::openUrl(m_config.page);
}

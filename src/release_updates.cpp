#include "release_updates.h"
#include "prizma_release_config.h"
#include <QDesktopServices>
#include <QDateTime>
#include <algorithm>
#include <QJsonDocument>
#include <QJsonArray>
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
// QJsonDocument performs JSON syntax/type decoding but collapses duplicates.
// Inspect the already validated, bounded object just for top-level semantic
// member occurrences. Skip string contents and nested containers; decode
// candidate member names with Qt itself so escaped spellings are equivalent.
// Unknown fields remain inert and are deliberately not interpreted.
bool uniqueMetadataMembers(const QByteArray &raw) {
    int depth = 0;
    unsigned seen = 0;
    for (qsizetype i = 0; i < raw.size();) {
        const char ch = raw.at(i);
        if (ch != '"') {
            if (ch == '{' || ch == '[') ++depth;
            else if (ch == '}' || ch == ']') --depth;
            ++i;
            continue;
        }

        const auto begin = i++;
        while (i < raw.size() && raw.at(i) != '"') {
            if (raw.at(i) == '\\') ++i; // skip the escaped byte
            ++i;
        }
        if (i >= raw.size()) return false; // defensive; Qt validated first
        ++i; // include the closing quote in the key token
        if (depth != 1) continue;

        auto after = i;
        while (after < raw.size() && (raw.at(after) == ' ' || raw.at(after) == '\t'
            || raw.at(after) == '\r' || raw.at(after) == '\n')) ++after;
        if (after >= raw.size() || raw.at(after) != ':') continue;

        const auto keyDocument = QJsonDocument::fromJson("[" + raw.mid(begin, i - begin) + "]");
        if (!keyDocument.isArray() || keyDocument.array().size() != 1
            || !keyDocument.array().at(0).isString()) return false;
        const auto key = keyDocument.array().at(0).toString();
        const unsigned member = key == u"schema" ? 1u : key == u"version" ? 2u : key == u"notes" ? 4u : 0u;
        if (seen & member) return false;
        seen |= member;
    }
    return depth == 0;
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
    m_config.freshnessMs = std::clamp(m_config.freshnessMs, 1, maxFreshnessMs);
    m_config.deadlineMs = std::clamp(m_config.deadlineMs, 1, maxDeadlineMs);
    m_expiry.setSingleShot(true);
    m_expiry.setTimerType(Qt::PreciseTimer);
    connect(&m_expiry, &QTimer::timeout, this, &ReleaseUpdates::expire);
    if (version(m_config.version) && publicHttps(m_config.manifest) && publicHttps(m_config.page)) m_state = "idle";
}
bool ReleaseUpdates::freshResult() const {
    return (m_state == u"current" || m_state == u"available") && m_resultAge.isValid()
        && m_resultAge.elapsed() < m_config.freshnessMs;
}
QString ReleaseUpdates::state() const {
    if ((m_state == u"current" || m_state == u"available") && !freshResult()) return QStringLiteral("stale");
    return m_state;
}
void ReleaseUpdates::expire() {
    if (m_state != u"current" && m_state != u"available") return;
    if (freshResult()) {
        // The monotonic age is authoritative even if the timer is early.
        m_expiry.start(int(m_config.freshnessMs - m_resultAge.elapsed()));
        return;
    }
    m_resultAge.invalidate();
    m_state = "stale";
    m_latest.clear(); m_notes.clear();
    Q_EMIT changed();
}
void ReleaseUpdates::check() {
    if (m_state == "disabled" || m_state == "checking") return;
    m_state = "checking";
    m_expiry.stop(); m_resultAge.invalidate();
    m_latest.clear(); m_notes.clear(); m_errorKind.clear(); m_data.clear();
    m_oversize = false; m_deadlineHit = false;
    QNetworkRequest request(m_config.manifest);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::AuthenticationReuseAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    request.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    request.setRawHeader("Accept", "application/json");
    request.setRawHeader("User-Agent", "Prizma-release-check");
    request.setTransferTimeout(m_config.deadlineMs);
    auto *reply = m_transport->get(request);
    reply->setReadBufferSize(maximumBytes + 1);
    m_reply = reply;
    connect(reply, &QNetworkReply::readyRead, this, [this, reply] { consume(reply); });
    connect(reply, &QNetworkReply::finished, this, [this, reply] { finish(reply); });
    QTimer::singleShot(m_config.deadlineMs, this, [this, guarded = QPointer<QNetworkReply>(reply)] {
        if (guarded && m_reply.data() == guarded.data() && !guarded->isFinished()) {
            m_deadlineHit = true;
            guarded->abort();
        }
    });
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
    m_lastCheckedAt = QDateTime::currentMSecsSinceEpoch();
    const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const auto networkError = reply->error();
    // Fixed categories only: no raw network errors, backend text or URLs are
    // copied to UI/logs, and a failed request never remains actionable.
    if (m_oversize) m_errorKind = "metadata";
    else if (m_deadlineHit || networkError == QNetworkReply::TimeoutError) m_errorKind = "timeout";
    else if (reply->url() != m_config.manifest || (httpStatus >= 300 && httpStatus < 400)) m_errorKind = "redirect";
    else if (networkError == QNetworkReply::SslHandshakeFailedError) m_errorKind = "tls";
    else if (httpStatus > 0 && httpStatus != 200) m_errorKind = "http";
    else if (networkError != QNetworkReply::NoError) m_errorKind = "network";
    else if (httpStatus != 200) m_errorKind = "http";
    else {
        const auto json = QJsonDocument::fromJson(m_data);
        const auto obj = json.object();
        const auto remote = obj.value("version").toString();
        const auto notes = obj.value("notes").toString();
        const auto parsed = version(remote);
        if (json.isObject() && uniqueMetadataMembers(m_data) && obj.value("schema").toDouble() == 1 && parsed
            && (!obj.contains("notes") || obj.value("notes").isString()) && plainNotes(notes)) {
            m_latest = remote;
            m_state = *parsed > *version(m_config.version) ? "available" : "current";
            if (m_state == "available") m_notes = notes;
            m_lastSuccessAt = m_lastCheckedAt;
            m_resultAge.start();
            m_expiry.start(m_config.freshnessMs);
        } else m_errorKind = "metadata";
    }
    m_data.clear();
    reply->deleteLater();
    Q_EMIT changed();
}
bool ReleaseUpdates::openRelease() const {
    return state() == u"available" && QDesktopServices::openUrl(m_config.page);
}

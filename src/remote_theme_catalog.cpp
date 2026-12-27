#include "remote_theme_catalog.h"
#include "prizma_catalog_config.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSet>
#include <QTimer>
#include <algorithm>
#include <optional>

namespace {
constexpr qsizetype maxBytes = 64 * 1024;
constexpr int maxEntries = 64, maxDeadline = 8000;

bool endpoint(const QUrl &url) {
    static const QRegularExpression domain(R"(\A(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}\z)");
    static const QRegularExpression path(R"(\A/[A-Za-z0-9._~/-]+\z)");
    return url.isValid() && url.scheme() == "https" && domain.match(url.host()).hasMatch()
        && url.userInfo().isEmpty() && url.port(-1) == -1 && !url.hasQuery() && !url.hasFragment()
        && path.match(url.path(QUrl::FullyEncoded)).hasMatch();
}
bool exact(const QJsonObject &obj, std::initializer_list<QString> keys) {
    if (obj.size() != qsizetype(keys.size())) return false;
    for (const auto &key : keys) if (!obj.contains(key)) return false;
    return true;
}
bool nameValid(const QString &name) {
    if (name.isEmpty() || name.size() > 32 || name.trimmed() != name) return false;
    for (const auto ch : name)
        if (ch == '<' || ch == '>' || ch.category() == QChar::Other_Control || ch.category() == QChar::Other_Format
            || ch.category() == QChar::Separator_Line || ch.category() == QChar::Separator_Paragraph) return false;
    return true;
}
bool manifestValid(const QString &relative, const QUrl &index) {
    static const QRegularExpression grammar(R"(\A(?:[A-Za-z0-9][A-Za-z0-9_-]{0,62}/)*[A-Za-z0-9][A-Za-z0-9_-]{0,62}\.prizmatheme\z)");
    if (relative.size() > 240 || !grammar.match(relative).hasMatch()) return false;
    const auto url = index.resolved(QUrl(relative, QUrl::StrictMode));
    return endpoint(url) && url.scheme() == index.scheme() && url.host() == index.host() && url.port() == index.port();
}
std::optional<QVariantList> parse(const QByteArray &data, const QUrl &index) {
    static const QRegularExpression idGrammar(R"(\Acommunity\.[a-z0-9][a-z0-9-]{0,47}\z)");
    static const QRegularExpression hashGrammar(R"(\A[0-9a-f]{64}\z)");
    const auto doc = QJsonDocument::fromJson(data);
    const auto root = doc.object();
    if (!doc.isObject() || !exact(root, {"format", "version", "entries"})
        || root.value("format") != QJsonValue("prizma-theme-index") || root.value("version") != QJsonValue(1)
        || !root.value("entries").isArray()) return std::nullopt;
    const auto entries = root.value("entries").toArray();
    if (entries.size() > maxEntries) return std::nullopt;
    QVariantList result;
    QSet<QString> ids, paths;
    for (const auto &value : entries) {
        const auto row = value.toObject();
        if (!value.isObject() || !exact(row, {"id", "name", "sha256", "manifest"})) return std::nullopt;
        const auto id = row.value("id").toString(), name = row.value("name").toString();
        const auto hash = row.value("sha256").toString(), path = row.value("manifest").toString();
        if (!idGrammar.match(id).hasMatch() || !nameValid(name) || !hashGrammar.match(hash).hasMatch()
            || !manifestValid(path, index) || ids.contains(id) || paths.contains(path)) return std::nullopt;
        ids.insert(id); paths.insert(path);
        // Never expose remote paths/URLs or imply that content hashes have been verified.
        result.append(QVariantMap{{"id", id}, {"name", name}});
    }
    return result;
}
}

RemoteThemeCatalog::Config RemoteThemeCatalog::buildConfig(bool enabled) {
    return {enabled ? QUrl(QStringLiteral(PRIZMA_THEME_CATALOG_INDEX)) : QUrl()};
}
RemoteThemeCatalog::RemoteThemeCatalog(Config config, QNetworkAccessManager *transport, QObject *parent)
    : QObject(parent), m_config(std::move(config)), m_transport(transport ? transport : new QNetworkAccessManager(this)) {
    m_config.deadlineMs = std::clamp(m_config.deadlineMs, 1, maxDeadline);
    if (endpoint(m_config.index)) m_state = "idle";
}
void RemoteThemeCatalog::check() {
    if (m_state == "disabled" || m_state == "checking") return;
    m_state = "checking"; m_entries.clear(); m_error.clear(); m_data.clear();
    m_oversize = false; m_timedOut = false; m_started.start();
    QNetworkRequest request(m_config.index);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::AuthenticationReuseAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    request.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    request.setRawHeader("Accept", "application/json");
    request.setRawHeader("User-Agent", "Prizma-theme-index");
    request.setTransferTimeout(m_config.deadlineMs);
    auto *reply = m_transport->get(request);
    reply->setReadBufferSize(maxBytes + 1);
    m_reply = reply;
    connect(reply, &QNetworkReply::readyRead, this, [this, reply] { consume(reply); });
    connect(reply, &QNetworkReply::finished, this, [this, reply] { finish(reply); });
    QTimer::singleShot(m_config.deadlineMs, Qt::PreciseTimer, this, [this, guarded = QPointer<QNetworkReply>(reply)] {
        if (guarded && m_reply == guarded && !guarded->isFinished()) {
            m_timedOut = true; guarded->abort();
        }
    });
    Q_EMIT changed();
    if (m_reply == reply && reply->isFinished()) finish(reply);
}
void RemoteThemeCatalog::clear() {
    if (m_state == "disabled" || m_state == "idle") return;
    auto reply = m_reply;
    m_reply.clear(); m_entries.clear(); m_data.clear(); m_error.clear(); m_state = "idle";
    if (reply) { reply->abort(); reply->deleteLater(); }
    Q_EMIT changed();
}
void RemoteThemeCatalog::consume(QNetworkReply *reply) {
    if (m_reply != reply || m_oversize) return;
    m_data += reply->read(maxBytes + 1 - m_data.size());
    if (m_data.size() > maxBytes) {
        m_oversize = true;
        if (!reply->isFinished()) reply->abort();
    }
}
void RemoteThemeCatalog::finish(QNetworkReply *reply) {
    if (m_reply != reply) return;
    consume(reply); m_reply.clear(); m_state = "error";
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const auto error = reply->error();
    if (m_oversize) m_error = "metadata";
    else if (m_timedOut || m_started.elapsed() >= m_config.deadlineMs || error == QNetworkReply::TimeoutError) m_error = "timeout";
    else if (reply->url() != m_config.index || (status >= 300 && status < 400)) m_error = "redirect";
    else if (error == QNetworkReply::SslHandshakeFailedError) m_error = "tls";
    else if (status > 0 && status != 200) m_error = "http";
    else if (error != QNetworkReply::NoError) m_error = "network";
    else if (status != 200) m_error = "http";
    else if (auto entries = parse(m_data, m_config.index)) {
        m_entries = *entries; m_state = "ready";
    } else m_error = "metadata";
    m_data.clear(); reply->deleteLater(); Q_EMIT changed();
}

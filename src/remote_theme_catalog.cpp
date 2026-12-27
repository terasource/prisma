#include "remote_theme_catalog.h"
#include "prizma_catalog_config.h"
#include <QCryptographicHash>
#include <QStringDecoder>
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
constexpr qsizetype maxIndexBytes = 64 * 1024, maxPackBytes = 8 * 1024;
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
}

std::optional<QVector<RemoteThemeCatalog::Entry>> RemoteThemeCatalog::parseIndex(const QByteArray &data, const QUrl &index) {
    static const QRegularExpression idGrammar(R"(\Acommunity\.[a-z0-9][a-z0-9-]{0,47}\z)");
    static const QRegularExpression hashGrammar(R"(\A[0-9a-f]{64}\z)");
    const auto doc = QJsonDocument::fromJson(data);
    const auto root = doc.object();
    if (!doc.isObject() || !exact(root, {"format", "version", "entries"})
        || root.value("format") != QJsonValue("prizma-theme-index") || root.value("version") != QJsonValue(1)
        || !root.value("entries").isArray()) return std::nullopt;
    const auto entries = root.value("entries").toArray();
    if (entries.size() > maxEntries) return std::nullopt;
    QVector<Entry> result;
    QSet<QString> ids, paths;
    for (const auto &value : entries) {
        const auto row = value.toObject();
        if (!value.isObject() || !exact(row, {"id", "name", "sha256", "manifest"})) return std::nullopt;
        const auto id = row.value("id").toString(), name = row.value("name").toString();
        const auto hash = row.value("sha256").toString(), path = row.value("manifest").toString();
        if (!idGrammar.match(id).hasMatch() || !nameValid(name) || !hashGrammar.match(hash).hasMatch()
            || !manifestValid(path, index) || ids.contains(id) || paths.contains(path)) return std::nullopt;
        ids.insert(id); paths.insert(path);
        result.append(Entry{id, name, hash.toLatin1(), index.resolved(QUrl(path, QUrl::StrictMode))});
    }
    return result;
}

RemoteThemeCatalog::Config RemoteThemeCatalog::buildConfig(bool enabled) {
    return {enabled ? QUrl(QStringLiteral(PRIZMA_THEME_CATALOG_INDEX)) : QUrl()};
}
RemoteThemeCatalog::RemoteThemeCatalog(Config config, QNetworkAccessManager *transport, QObject *parent)
    : QObject(parent), m_config(std::move(config)), m_transport(transport ? transport : new QNetworkAccessManager(this)) {
    m_config.deadlineMs = std::clamp(m_config.deadlineMs, 1, maxDeadline);
    if (endpoint(m_config.index)) m_state = "idle";
}
QVariantList RemoteThemeCatalog::entries() const {
    QVariantList result;
    for (const auto &entry : m_index) result.append(QVariantMap{{"id", entry.id}, {"name", entry.name}});
    return result;
}
void RemoteThemeCatalog::cancelRequest() {
    auto reply = m_reply;
    m_reply.clear(); m_data.clear();
    if (reply) { reply->abort(); reply->deleteLater(); }
}
void RemoteThemeCatalog::resetPack() {
    m_selected.reset(); m_packCode.clear(); m_packError.clear(); m_packState = "idle";
}
void RemoteThemeCatalog::check() {
    if (m_state == "disabled" || m_state == "checking") return;
    cancelRequest(); resetPack();
    m_state = "checking"; m_index.clear(); m_error.clear();
    startRequest(m_config.index, RequestKind::Index);
}
void RemoteThemeCatalog::fetch(const QString &id, const QString &token) {
    if (m_state != "ready" || token.isEmpty() || token != generation() || m_packState == "checking") return;
    const auto found = std::find_if(m_index.cbegin(), m_index.cend(), [&](const Entry &entry) { return entry.id == id; });
    if (found == m_index.cend()) return;
    resetPack();
    m_selected = *found;
    m_packState = "checking";
    startRequest(m_selected->manifest, RequestKind::Manifest);
}
void RemoteThemeCatalog::discardPack() {
    if (m_packState == "idle") return;
    if (m_requestKind == RequestKind::Manifest) cancelRequest();
    resetPack(); Q_EMIT changed();
}
void RemoteThemeCatalog::startRequest(const QUrl &url, RequestKind kind) {
    m_requestUrl = url; m_requestKind = kind;
    m_byteLimit = kind == RequestKind::Index ? maxIndexBytes : maxPackBytes;
    m_data.clear(); m_oversize = false; m_timedOut = false; m_started.start();
    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::AuthenticationReuseAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    request.setAttribute(QNetworkRequest::CacheSaveControlAttribute, false);
    request.setRawHeader("Accept", "application/json");
    // Prefer uncompressed representation so the digest covers the literal
    // manifest file bytes and the bounded reader need not inflate a payload.
    request.setRawHeader("Accept-Encoding", "identity");
    request.setRawHeader("User-Agent", "Prizma-theme-catalog");
    request.setTransferTimeout(m_config.deadlineMs);
    auto *reply = m_transport->get(request);
    reply->setReadBufferSize(m_byteLimit + 1);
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
    cancelRequest(); resetPack(); m_index.clear(); m_error.clear(); m_state = "idle";
    Q_EMIT changed();
}
void RemoteThemeCatalog::consume(QNetworkReply *reply) {
    if (m_reply != reply || m_oversize) return;
    m_data += reply->read(m_byteLimit + 1 - m_data.size());
    if (m_data.size() > m_byteLimit) {
        m_oversize = true;
        if (!reply->isFinished()) reply->abort();
    }
}
void RemoteThemeCatalog::finish(QNetworkReply *reply) {
    if (m_reply != reply) return;
    consume(reply); m_reply.clear();
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const auto error = reply->error();
    QString failure;
    if (m_oversize) failure = "metadata";
    else if (m_timedOut || m_started.elapsed() >= m_config.deadlineMs || error == QNetworkReply::TimeoutError) failure = "timeout";
    else if (reply->url() != m_requestUrl || (status >= 300 && status < 400)) failure = "redirect";
    else if (error == QNetworkReply::SslHandshakeFailedError) failure = "tls";
    else if (status > 0 && status != 200) failure = "http";
    else if (error != QNetworkReply::NoError) failure = "network";
    else if (status != 200) failure = "http";
    if (m_requestKind == RequestKind::Index) {
        if (failure.isEmpty()) {
            if (auto entries = parseIndex(m_data, m_config.index)) {
                m_index = std::move(*entries); ++m_generation;
            } else failure = "metadata";
        }
        m_error = failure; m_state = failure.isEmpty() ? "ready" : "error";
    } else {
        // Verify the exact received bytes before any decoding or JSON parse.
        // The indexed digest is not a signature or publication endorsement.
        if (failure.isEmpty()) {
            if (!m_selected || QCryptographicHash::hash(m_data, QCryptographicHash::Sha256).toHex() != m_selected->sha256)
                failure = "hash";
            else {
                QStringDecoder decoder(QStringDecoder::Utf8);
                const QString decoded = decoder(m_data);
                const auto doc = QJsonDocument::fromJson(m_data);
                const auto obj = doc.object();
                const auto theme = obj.value("theme").toObject();
                if (decoder.hasError() || !doc.isObject() || theme.value("id").toString() != m_selected->id
                    || theme.value("name").toString() != m_selected->name)
                    failure = "metadata";
                else m_packCode = decoded;
                // Full data schema/contrast validation occurs in ThemePacks
                // before the UI exposes any comparison or explicit Add.
            }
        }
        m_packError = failure; m_packState = failure.isEmpty() ? "ready" : "error";
    }
    m_data.clear(); reply->deleteLater(); Q_EMIT changed();
}

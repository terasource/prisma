#include "local_command_server.h"
#include <QJsonArray>
#include <QFileInfo>
#include <QDir>
#ifdef Q_OS_UNIX
#include <unistd.h>
#endif
#include <QJsonDocument>
#include <QLocalSocket>
#include <QRegularExpression>
#include <QSet>
#include <QStringConverter>
#include <QTimer>

namespace LocalAgent {
namespace {
QJsonObject response(const QString &id, const QJsonObject &result)
{
    return {{"version", 1}, {"id", id}, {"result", result}};
}
QJsonObject error(const QString &id, const QString &code)
{
    return {{"version", 1}, {"id", id}, {"error", code}};
}
bool exact(const QJsonObject &object, std::initializer_list<QString> keys)
{
    if (object.size() != qsizetype(keys.size())) return false;
    for (const auto &key : keys) if (!object.contains(key)) return false;
    return true;
}
bool matches(const QJsonValue &value, const QString &pattern)
{
    return value.isString() && QRegularExpression(pattern).match(value.toString()).hasMatch();
}
bool identifier(const QJsonValue &value)
{
    return matches(value, QStringLiteral("\\A[A-Za-z0-9_-]{1,64}\\z"));
}
bool name(const QJsonValue &value)
{
    const auto text = value.toString();
    if (!value.isString() || text.isEmpty() || text.size() > 48 || text != text.trimmed()) return false;
    for (const auto ch : text) {
        const auto u = ch.unicode();
        if (u <= 0x1f || (u >= 0x7f && u <= 0x9f) || (u >= 0x202a && u <= 0x202e) || (u >= 0x2066 && u <= 0x2069)) return false;
    }
    return true;
}
bool validIntent(const QJsonObject &params)
{
    if (!exact(params, {"action", "arguments"}) || !params.value("arguments").isObject()) return false;
    const auto action = params.value("action").toString();
    const auto args = params.value("arguments").toObject();
    // Mirrors ui/AgentCommandPolicy.js. The local server, not the caller or
    // MCP bridge, is the authoritative validator of the bounded wire schema.
    if (action == "theme.select") return exact(args, {"themeId"}) && matches(args.value("themeId"), "\\A[a-z0-9][a-z0-9._-]{0,63}\\z");
    if (action == "group.create") return exact(args, {"name"}) && name(args.value("name"));
    if (action == "group.rule") return exact(args, {"selectionId", "groupId", "extension"}) && identifier(args.value("selectionId"))
        && matches(args.value("groupId"), "\\Ag[1-9][0-9]{0,8}\\z") && matches(args.value("extension"), "\\A[a-z0-9]{1,12}\\z");
    if (action == "file-rule.prepare") return exact(args, {"extension"}) && matches(args.value("extension"), "\\A[a-z0-9]{1,12}\\z");
    if (action == "dock-clock.prepare") return exact(args, {"side"}) && (args.value("side") == "left" || args.value("side") == "right");
    if (action == "today.place") return exact(args, {"side"}) && (args.value("side") == "left" || args.value("side") == "right" || args.value("side") == "off");
    if (action == "today.anchor") return exact(args, {"side", "outputId"}) && identifier(args.value("outputId"))
        && (args.value("side") == "left" || args.value("side") == "right");
    if (action == "workspace.restore") return exact(args, {"profileId"}) && identifier(args.value("profileId"));
    return false;
}
// Qt's JSON parser accepts repeated keys. Reject them explicitly so the wire
// schema cannot be interpreted differently by the bridge and native endpoint.
bool uniqueKeys(const QByteArray &bytes)
{
    struct Frame { bool object; QSet<QString> keys; };
    QList<Frame> stack;
    for (qsizetype i = 0; i < bytes.size(); ++i) {
        const char c = bytes.at(i);
        if (c == '{' || c == '[') {
            stack.append(Frame{c == '{', {}});
            if (stack.size() > 8) return false;
        } else if (c == '}' || c == ']') {
            if (stack.isEmpty()) return false;
            stack.removeLast();
        } else if (c == '"') {
            const auto start = i++;
            while (i < bytes.size() && bytes.at(i) != '"') {
                if (bytes.at(i) == '\\') ++i;
                ++i;
            }
            if (i >= bytes.size()) return false;
            auto next = i + 1;
            while (next < bytes.size() && (bytes.at(next) == ' ' || bytes.at(next) == '\t' || bytes.at(next) == '\r')) ++next;
            if (next >= bytes.size() || bytes.at(next) != ':' || stack.isEmpty() || !stack.last().object) continue;
            const auto key = QJsonDocument::fromJson("[" + bytes.mid(start, i - start + 1) + "]").array().first().toString();
            if (stack.last().keys.contains(key)) return false;
            stack.last().keys.insert(key);
        }
    }
    return stack.isEmpty();
}
}

QJsonObject handleRequest(const QByteArray &bytes, const PreviewController &preview, PreviewMode mode)
{
    if (bytes.isEmpty() || bytes.size() > maxRequestBytes || bytes.contains('\n') || bytes.contains('\0')) return error({}, "invalid_request");
    QStringDecoder decoder(QStringDecoder::Utf8, QStringConverter::Flag::Stateless);
    const QString text = decoder.decode(bytes);
    if (decoder.hasError()) return error({}, "invalid_request");
    Q_UNUSED(text);
    QJsonParseError parseError;
    const auto doc = QJsonDocument::fromJson(bytes, &parseError);
    if (parseError.error != QJsonParseError::NoError || !doc.isObject() || !uniqueKeys(bytes)) return error({}, "invalid_request");
    const auto request = doc.object();
    if (!exact(request, {"version", "id", "method", "params"}) || request.value("version") != 1 || !identifier(request.value("id"))
        || !request.value("method").isString() || !request.value("params").isObject()) return error({}, "invalid_request");
    const auto id = request.value("id").toString();
    const auto method = request.value("method").toString();
    const auto params = request.value("params").toObject();
    const bool live = mode == PreviewMode::LocalReview;
    const auto modeName = live ? QStringLiteral("local-preview") : QStringLiteral("fixture-only");
    if (method == "capabilities" && params.isEmpty()) {
        QJsonObject capabilities{{"mode", modeName}, {"methods", QJsonArray{"capabilities", "preview"}}, {"apply", false}, {"undo", false}};
        if (live) capabilities.insert("actions", QJsonArray{"theme.select", "today.place", "file-rule.prepare", "dock-clock.prepare"});
        return response(id, capabilities);
    }
    if (method == "preview" && validIntent(params)) {
        const auto action = params.value("action").toString();
        if (live && action != "theme.select" && action != "today.place" && action != "file-rule.prepare" && action != "dock-clock.prepare") return error(id, "preview_unsupported");
        try {
            if (!preview || preview(action, params.value("arguments").toObject()) != PreviewDecision::Accepted)
                return error(id, "preview_unsupported");
        } catch (...) { return error(id, "preview_unsupported"); }
        return response(id, {{"mode", modeName}, {"action", action}, {"status", live ? "review-prepared" : "preview-only"}, {"executable", false}});
    }
    if ((method == "apply" || method == "undo") && exact(params, {"token"})
        && matches(params.value("token"), "\\A[A-Za-z0-9_-]{32,128}\\z")) return error(id, "unsupported_method");
    return error(id, "invalid_request");
}

Server::Server(PreviewController preview, QObject *parent, PreviewMode mode) : QObject(parent), m_preview(std::move(preview)), m_mode(mode)
{
    m_server.setSocketOptions(QLocalServer::UserAccessOption);
    m_server.setMaxPendingConnections(maxClients);
    m_server.setListenBacklogSize(maxClients);
    connect(&m_server, &QLocalServer::newConnection, this, &Server::accept);
}
Server::~Server() { stop(); }
bool Server::start(const QString &socketName)
{
    if (m_server.isListening() || socketName.isEmpty() || socketName.size() > 240 || socketName.contains(QChar(0))
        || socketName.contains('\n') || socketName.contains('\r')) return false;
#ifdef Q_OS_UNIX
    // Qt may publish a temporary socket via rename when UserAccessOption is
    // set. Require a private owner directory and serialize cooperating starts;
    // never deliberately replace an existing endpoint (including a stale one).
    const QFileInfo endpoint(socketName);
    const QFileInfo directory(endpoint.absolutePath());
    const auto publicAccess = QFileDevice::ReadGroup | QFileDevice::WriteGroup | QFileDevice::ExeGroup
        | QFileDevice::ReadOther | QFileDevice::WriteOther | QFileDevice::ExeOther;
    if (!endpoint.isAbsolute() || socketName.startsWith("//") || !directory.isDir() || directory.isSymLink()
        || directory.ownerId() != geteuid() || (directory.permissions() & publicAccess)) return false;
    auto lock = std::make_unique<QLockFile>(socketName + ".lock");
    lock->setStaleLockTime(0);
    if (!lock->tryLock(0) || QFileInfo::exists(socketName) || QFileInfo(socketName).isSymLink()) return false;
    if (!m_server.listen(socketName)) return false;
    m_lock = std::move(lock);
    return true;
#else
    return m_server.listen(socketName);
#endif
}
void Server::stop()
{
    m_server.close();
    m_lock.reset();
    const auto sockets = m_clients.keys();
    for (auto *socket : sockets) { socket->abort(); socket->deleteLater(); }
    m_clients.clear();
    while (m_server.hasPendingConnections()) {
        auto *socket = m_server.nextPendingConnection();
        socket->abort(); socket->deleteLater();
    }
}
void Server::accept()
{
    while (m_server.hasPendingConnections()) {
        auto *socket = m_server.nextPendingConnection();
        if (m_clients.size() >= maxClients) { socket->abort(); socket->deleteLater(); continue; }
        m_clients.insert(socket, {});
        socket->setReadBufferSize(maxRequestBytes + 2);
        connect(socket, &QLocalSocket::readyRead, this, [this, socket] { receive(socket); });
        connect(socket, &QLocalSocket::disconnected, this, [this, socket] { m_clients.remove(socket); socket->deleteLater(); });
        QTimer::singleShot(deadlineMs, socket, [this, socket] {
            if (m_clients.contains(socket)) { m_clients.remove(socket); socket->abort(); socket->deleteLater(); }
        });
        if (socket->bytesAvailable()) receive(socket);
    }
}
void Server::receive(QLocalSocket *socket)
{
    if (!m_clients.contains(socket)) return;
    auto &buffer = m_clients[socket];
    buffer += socket->read(maxRequestBytes + 2 - buffer.size());
    const auto newline = buffer.indexOf('\n');
    if (buffer.size() > maxRequestBytes + 1 || (newline < 0 && buffer.size() > maxRequestBytes)
        || (newline >= 0 && (newline != buffer.size()-1 || socket->bytesAvailable() > 0))) {
        reply(socket, error({}, "invalid_frame"));
        return;
    }
    if (newline >= 0) reply(socket, handleRequest(buffer.left(newline), m_preview, m_mode));
}
void Server::reply(QLocalSocket *socket, const QJsonObject &message)
{
    // One response and close. Input after the accepted frame is never parsed.
    // Keep the client counted until output is drained or the deadline fires.
    disconnect(socket, &QLocalSocket::readyRead, this, nullptr);
    socket->write(QJsonDocument(message).toJson(QJsonDocument::Compact) + '\n');
    socket->disconnectFromServer();
}
}

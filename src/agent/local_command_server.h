#pragma once

#include <QByteArray>
#include <QHash>
#include <QJsonObject>
#include <QLocalServer>
#include <QObject>
#include <QLockFile>
#include <memory>
#include <functional>

class QLocalSocket;

namespace LocalAgent {
constexpr qsizetype maxRequestBytes = 16 * 1024;
constexpr int maxClients = 4;
constexpr int deadlineMs = 1500;

// Read-only fixture boundary. It cannot request a token, choose a command,
// return arbitrary JSON, or authorize an operation.
enum class PreviewDecision { Unsupported, Accepted };
enum class PreviewMode { Fixture, LocalReview };
using PreviewController = std::function<PreviewDecision(const QString &, const QJsonObject &)>;
QJsonObject handleRequest(const QByteArray &utf8, const PreviewController &preview = {}, PreviewMode mode = PreviewMode::Fixture);

class Server final : public QObject {
public:
    explicit Server(PreviewController preview = {}, QObject *parent = nullptr, PreviewMode mode = PreviewMode::Fixture);
    ~Server() override;
    bool start(const QString &socketName); // Explicit opt-in; no default name.
    void stop();
    bool listening() const { return m_server.isListening(); }
    QString fullName() const { return m_server.fullServerName(); }
private:
    void accept();
    void receive(QLocalSocket *socket);
    void reply(QLocalSocket *socket, const QJsonObject &message);
    QLocalServer m_server;
    std::unique_ptr<QLockFile> m_lock;
    QHash<QLocalSocket *, QByteArray> m_clients;
    PreviewController m_preview;
    PreviewMode m_mode;
};
}

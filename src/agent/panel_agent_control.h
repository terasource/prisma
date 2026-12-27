#pragma once

#include "local_command_server.h"
#include <QTemporaryDir>

// Session-only controller: external clients may ask the trusted local UI to
// prepare a theme, Today, global dock clock or new-file rule preview, not apply it. No settings, tokens or approval state
// are persisted. The synchronous acknowledgement must come from that UI.
class PanelAgentControl final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool supported READ supported CONSTANT)
    Q_PROPERTY(bool enabled READ enabled NOTIFY changed)
    Q_PROPERTY(bool blocked READ blocked NOTIFY changed)
    Q_PROPERTY(QString command READ command NOTIFY changed)
    Q_PROPERTY(QString bridgeStatus READ bridgeStatus NOTIFY changed)
    Q_PROPERTY(QString socketPath READ socketPath NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
public:
    explicit PanelAgentControl(bool supported, const QString &runtimeRoot, QObject *parent = nullptr);
    ~PanelAgentControl() override;
    bool supported() const { return m_supported; }
    bool enabled() const { return m_server.listening(); }
    bool blocked() const { return m_blocked; }
    QString command() const;
    QString bridgeStatus() const;
    QString socketPath() const { return enabled() && !blocked() ? m_server.fullName() : QString(); }
    QString status() const { return m_status; }
    Q_INVOKABLE bool enable();
    Q_INVOKABLE void disable();
    void setBlocked(bool blocked);
    Q_INVOKABLE void acknowledgePreview(const QString &themeId);
    Q_INVOKABLE void acknowledgeDockClockPreview(const QString &side);
    Q_INVOKABLE void acknowledgeTodayPreview(const QString &side);
    Q_INVOKABLE void acknowledgeFileRulePreview(const QString &extension);
    QString endpointForTest() const { return enabled() ? m_server.fullName() : QString(); }
Q_SIGNALS:
    void changed();
    void previewRequested(const QString &themeId);
    void dockClockPreviewRequested(const QString &side);
    void todayPreviewRequested(const QString &side);
    void fileRulePreviewRequested(const QString &extension);
private:
    LocalAgent::PreviewDecision preview(const QString &action, const QJsonObject &args);
    const bool m_supported;
    const QString m_runtimeRoot;
    bool m_blocked = false, m_acknowledged = false;
    void acknowledge(const QString &action, const QString &value);
    QString m_pendingAction, m_pendingValue;
    QString m_status = QStringLiteral("disabled");
    std::unique_ptr<QTemporaryDir> m_directory;
    LocalAgent::Server m_server;
};

#pragma once

#include <QObject>
#include <QUrl>
#include <QPointer>
#include <QByteArray>

class QNetworkAccessManager;
class QNetworkReply;

// Informational Prizma release checks, separate from system package updates.
// No background fetching, installer, artifact download or manifest-controlled URL.
class ReleaseUpdates final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString currentVersion READ currentVersion CONSTANT)
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY changed)
    Q_PROPERTY(QString notes READ notes NOTIFY changed)
    Q_PROPERTY(QString sourceHost READ sourceHost CONSTANT)
public:
    struct Config { QString version; QUrl manifest; QUrl page; };
    static Config buildConfig(bool enabled);
    explicit ReleaseUpdates(Config config, QNetworkAccessManager *transport = nullptr, QObject *parent = nullptr);
    QString state() const { return m_state; }
    QString currentVersion() const { return m_config.version; }
    QString latestVersion() const { return m_latest; }
    QString notes() const { return m_notes; }
    QString sourceHost() const { return m_config.manifest.host(); }
    QUrl releasePage() const { return m_config.page; }
    Q_INVOKABLE void check();
    Q_INVOKABLE bool openRelease() const;
Q_SIGNALS:
    void changed();
private:
    void consume(QNetworkReply *reply);
    void finish(QNetworkReply *reply);
    Config m_config;
    QNetworkAccessManager *m_transport;
    QPointer<QNetworkReply> m_reply;
    QByteArray m_data;
    QString m_state = "disabled", m_latest, m_notes;
    bool m_oversize = false;
};

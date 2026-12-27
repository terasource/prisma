#pragma once

#include <QObject>
#include <QUrl>
#include <QPointer>
#include <QVariantList>
#include <QByteArray>
#include <QElapsedTimer>

class QNetworkAccessManager;
class QNetworkReply;

// One-shot informational index only. No manifest fetch, installation, assets,
// background refresh, command evaluation, or remote-controlled navigation.
class RemoteThemeCatalog final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString sourceHost READ sourceHost CONSTANT)
    Q_PROPERTY(QString errorKind READ errorKind NOTIFY changed)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
public:
    struct Config { QUrl index; int deadlineMs = 8000; };
    static Config buildConfig(bool enabled);
    explicit RemoteThemeCatalog(Config config, QNetworkAccessManager *transport = nullptr, QObject *parent = nullptr);
    QString state() const { return m_state; }
    QString sourceHost() const { return m_state == "disabled" ? QString() : m_config.index.host(); }
    QString errorKind() const { return m_error; }
    QVariantList entries() const { return m_entries; }
    Q_INVOKABLE void check();
    Q_INVOKABLE void clear();
Q_SIGNALS:
    void changed();
private:
    void consume(QNetworkReply *reply);
    void finish(QNetworkReply *reply);
    Config m_config;
    QNetworkAccessManager *m_transport;
    QPointer<QNetworkReply> m_reply;
    QByteArray m_data;
    QElapsedTimer m_started;
    QString m_state = "disabled", m_error;
    QVariantList m_entries;
    bool m_oversize = false, m_timedOut = false;
};

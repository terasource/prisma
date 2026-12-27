#pragma once

#include <QObject>
#include <QUrl>
#include <QPointer>
#include <QByteArray>
#include <QElapsedTimer>
#include <QTimer>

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
    Q_PROPERTY(QString pageHost READ pageHost CONSTANT)
    Q_PROPERTY(QString releasePageUrl READ releasePageUrl NOTIFY changed)
    Q_PROPERTY(QString errorKind READ errorKind NOTIFY changed)
    Q_PROPERTY(qint64 lastCheckedAt READ lastCheckedAt NOTIFY changed)
    Q_PROPERTY(qint64 lastSuccessAt READ lastSuccessAt NOTIFY changed)
public:
    static constexpr int maxFreshnessMs = 24 * 60 * 60 * 1000;
    static constexpr int maxDeadlineMs = 8000;
    struct Config {
        QString version;
        QUrl manifest, page;
        // Shorter intervals permit deterministic tests; remote metadata can
        // never alter freshness or the request deadline.
        int freshnessMs = maxFreshnessMs;
        int deadlineMs = maxDeadlineMs;
    };
    static Config buildConfig(bool enabled);
    explicit ReleaseUpdates(Config config, QNetworkAccessManager *transport = nullptr, QObject *parent = nullptr);
    QString state() const;
    QString currentVersion() const { return m_config.version; }
    QString latestVersion() const { return freshResult() ? m_latest : QString(); }
    QString notes() const { return freshResult() ? m_notes : QString(); }
    QString sourceHost() const { return m_config.manifest.host(); }
    QString pageHost() const { return m_config.page.host(); }
    QUrl releasePage() const { return m_config.page; }
    QString releasePageUrl() const { return state() == u"available" ? m_config.page.toString(QUrl::FullyEncoded) : QString(); }
    QString errorKind() const { return m_errorKind; }
    qint64 lastCheckedAt() const { return m_lastCheckedAt; }
    qint64 lastSuccessAt() const { return m_lastSuccessAt; }
    Q_INVOKABLE void check();
    Q_INVOKABLE bool openRelease() const;
Q_SIGNALS:
    void changed();
private:
    void consume(QNetworkReply *reply);
    void finish(QNetworkReply *reply);
    bool freshResult() const;
    void expire();
    Config m_config;
    QNetworkAccessManager *m_transport;
    QPointer<QNetworkReply> m_reply;
    QByteArray m_data;
    QString m_state = "disabled", m_latest, m_notes, m_errorKind;
    QElapsedTimer m_resultAge;
    QTimer m_expiry;
    qint64 m_lastCheckedAt = 0, m_lastSuccessAt = 0;
    bool m_oversize = false, m_deadlineHit = false;
};

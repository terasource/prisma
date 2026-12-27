#pragma once

#include <QObject>
#include <QMap>
#include <QElapsedTimer>
#include <QByteArray>
#include <QTimer>
#include <QVariantList>
#include <QUrl>

class LimitFeedTransport;

// Legacy T3 Code plus one opt-in custom JSON source: file or HTTPS.
class UsageLimits final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList limits READ limits NOTIFY limitsChanged)
    Q_PROPERTY(bool customFeedSupported READ customFeedSupported CONSTANT)
    Q_PROPERTY(bool customFeedEnabled READ customFeedEnabled NOTIFY customFeedChanged)
    Q_PROPERTY(QString customFeedStatus READ customFeedStatus NOTIFY customFeedChanged)
    Q_PROPERTY(QString customFeedKind READ customFeedKind NOTIFY customFeedChanged)

public:
    explicit UsageLimits(bool live, QObject *parent = nullptr, LimitFeedTransport *transport = nullptr);
    QVariantList limits() const { return m_limits; }
    static QVariantList read(const QString &directory, qint64 now, QMap<QString, QString> *uniqueStreams = nullptr);
    static qint64 estimateExhaustion(const QVariantMap &previous, const QVariantMap &current,
                                     const QVariantMap &window, qint64 now);

    struct CustomResult { QVariantList rows; QString status; qint64 validUntil = 0; };
    static CustomResult readCustom(const QString &path, qint64 now);
    bool customFeedSupported() const { return m_live; }
    bool customFeedEnabled() const { return !m_customPath.isEmpty() || !m_httpsUrl.isEmpty(); }
    QString customFeedKind() const { return !m_customPath.isEmpty() ? QStringLiteral("file")
        : !m_httpsUrl.isEmpty() ? QStringLiteral("https") : QStringLiteral("disabled"); }
    Q_INVOKABLE bool chooseCustomHttps(const QString &text);
    Q_INVOKABLE bool validCustomHttps(const QString &text) const;
    QString customFeedStatus() const { return m_customStatus; }
    Q_INVOKABLE bool chooseCustomFeed(const QUrl &url);
    Q_INVOKABLE void removeCustomFeed();
    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void limitsChanged();
    void customFeedChanged();

private:
    static CustomResult parseCustom(const QByteArray &bytes, qint64 now, qint64 receivedAt, bool remote);
    void refreshInternal(bool manual);
    void stopRemote();
    void expireRemote(qint64 now);
    void remoteFinished(quint64 requestId, const QByteArray &bytes, const QString &error);
    void applyRunway(QVariantList &rows, const QMap<QString, QString> &streams, qint64 now);
    struct Samples { QString stream; QVariantMap older; QVariantMap newer; };
    QMap<QString, Samples> m_samples;
    bool m_live;
    LimitFeedTransport *m_transport = nullptr;
    QUrl m_httpsUrl;
    QElapsedTimer m_lastFetch;
    quint64 m_requestSerial = 0;
    bool m_fetching = false;
    CustomResult m_remote{{}, QStringLiteral("unavailable")};
    QString m_customPath;
    QString m_customStatus = QStringLiteral("disabled");
    QTimer m_timer;
    QVariantList m_limits;
};

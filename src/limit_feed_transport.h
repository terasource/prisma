#pragma once

#include <QByteArray>
#include <QNetworkRequest>
#include <QObject>
#include <QUrl>

class QNetworkAccessManager;
class QNetworkReply;
class QTimer;

// Injectable boundary: unit tests exercise the controller with a fake local
// transport rather than contacting any network service.
class LimitFeedTransport : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    static constexpr qsizetype maxBytes = 128 * 1024;
    virtual void fetch(const QUrl &url, quint64 requestId) = 0;
    virtual void cancel() = 0;
Q_SIGNALS:
    void completed(quint64 requestId, const QByteArray &bytes, const QString &error);
};

class HttpsLimitFeedTransport final : public LimitFeedTransport
{
public:
    explicit HttpsLimitFeedTransport(QObject *parent = nullptr, QNetworkAccessManager *manager = nullptr, int timeoutMs = 10000);
    ~HttpsLimitFeedTransport() override;
    static QUrl allowedUrl(const QString &text);
    static QNetworkRequest requestFor(const QUrl &url);
    void fetch(const QUrl &url, quint64 requestId) override;
    void cancel() override;
private:
    void consume();
    QString headerError() const;
    void finish(const QString &error);
    QNetworkAccessManager *m_manager;
    QTimer *m_deadline;
    QNetworkReply *m_reply = nullptr;
    quint64 m_requestId = 0;
    int m_timeoutMs;
    QByteArray m_bytes;
};

#pragma once

#include <QObject>
#include <QUrl>
#include <QPointer>
#include <QVariantList>
#include <QByteArray>
#include <QElapsedTimer>
#include <QVector>
#include <optional>

class QNetworkAccessManager;
class QNetworkReply;

// Explicit data-only index and single digest-bound manifest retrieval. No
// installation, assets, background refresh or remote-controlled navigation.
class RemoteThemeCatalog final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString sourceHost READ sourceHost CONSTANT)
    Q_PROPERTY(QString errorKind READ errorKind NOTIFY changed)
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
    Q_PROPERTY(QString generation READ generation NOTIFY changed)
    Q_PROPERTY(QString packState READ packState NOTIFY changed)
    Q_PROPERTY(QString packError READ packError NOTIFY changed)
    Q_PROPERTY(QString packId READ packId NOTIFY changed)
    Q_PROPERTY(QString packCode READ packCode NOTIFY changed)
public:
    struct Config { QUrl index; int deadlineMs = 8000; };
    static Config buildConfig(bool enabled);
    explicit RemoteThemeCatalog(Config config, QNetworkAccessManager *transport = nullptr, QObject *parent = nullptr);
    QString state() const { return m_state; }
    QString sourceHost() const { return m_state == "disabled" ? QString() : m_config.index.host(); }
    QString errorKind() const { return m_error; }
    QVariantList entries() const;
    QString generation() const { return m_state == "ready" ? QString::number(m_generation) : QString(); }
    QString packState() const { return m_packState; }
    QString packError() const { return m_packError; }
    QString packId() const { return m_selected ? m_selected->id : QString(); }
    QString packCode() const { return m_packCode; }
    Q_INVOKABLE void check();
    Q_INVOKABLE void fetch(const QString &id, const QString &generation);
    Q_INVOKABLE void discardPack();
    Q_INVOKABLE void clear();
Q_SIGNALS:
    void changed();
private:
    struct Entry { QString id, name; QByteArray sha256; QUrl manifest; };
    static std::optional<QVector<Entry>> parseIndex(const QByteArray &data, const QUrl &index);
    enum class RequestKind { Index, Manifest };
    void startRequest(const QUrl &url, RequestKind kind);
    void cancelRequest();
    void resetPack();
    void consume(QNetworkReply *reply);
    void finish(QNetworkReply *reply);
    Config m_config;
    QNetworkAccessManager *m_transport;
    QPointer<QNetworkReply> m_reply;
    QUrl m_requestUrl;
    RequestKind m_requestKind = RequestKind::Index;
    qsizetype m_byteLimit = 0;
    QByteArray m_data;
    QElapsedTimer m_started;
    QString m_state = "disabled", m_error;
    QVector<Entry> m_index;
    quint64 m_generation = 0;
    std::optional<Entry> m_selected;
    QString m_packState = "idle", m_packError, m_packCode;
    bool m_oversize = false, m_timedOut = false;
};

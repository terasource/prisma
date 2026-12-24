#pragma once

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QPointer>
#include <QSettings>
#include <QVariantList>

class IslandChat final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList messages READ messages NOTIFY changed)
    Q_PROPERTY(QString provider READ provider NOTIFY changed)
    Q_PROPERTY(QString model READ model NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool hasKey READ hasKey NOTIFY changed)

public:
    explicit IslandChat(QObject *parent = nullptr);
    QVariantList messages() const { return m_messages; }
    QString provider() const { return m_provider; }
    QString model() const { return m_model; }
    QString status() const { return m_status; }
    bool busy() const { return !m_request.isNull(); }
    bool hasKey() const;
    Q_INVOKABLE void configure(const QString &provider, const QString &model, const QString &key);
    Q_INVOKABLE bool send(const QString &message);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void clear();

Q_SIGNALS:
    void changed();

private:
    QNetworkAccessManager m_network;
    QPointer<QNetworkReply> m_request;
    QSettings m_settings;
    QVariantList m_messages;
    QString m_provider;
    QString m_model;
    QString m_status;
    QByteArray m_key;
};

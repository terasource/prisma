#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QVariantMap>

// The European Central Bank's daily reference rates, fetched only when a currency is converted.
class ExchangeRates final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap rates READ rates NOTIFY ratesChanged)
    Q_PROPERTY(QString day READ day NOTIFY ratesChanged)

public:
    explicit ExchangeRates(bool online, QObject *parent = nullptr);
    QVariantMap rates() const { return m_rates; }
    QString day() const { return m_day; }
    Q_INVOKABLE void need();
    bool read(const QByteArray &xml);

Q_SIGNALS:
    void ratesChanged();

private:
    QNetworkAccessManager m_network;
    bool m_online, m_busy = false;
    qint64 m_fetched = 0;
    QVariantMap m_rates;
    QString m_day;
};

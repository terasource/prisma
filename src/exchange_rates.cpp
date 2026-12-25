#include "exchange_rates.h"

#include <QDateTime>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSettings>
#include <QXmlStreamReader>

ExchangeRates::ExchangeRates(bool online, QObject *parent) : QObject(parent), m_online(online)
{
    if (!online)
        return;
    const QSettings settings;
    m_rates = settings.value("rates/values").toMap();
    m_day = settings.value("rates/day").toString();
    m_fetched = settings.value("rates/fetched").toLongLong();
}

void ExchangeRates::need()
{
    const auto now = QDateTime::currentMSecsSinceEpoch();
    // Published once per working day, so a few hours is often enough.
    if (!m_online || m_busy || (!m_rates.isEmpty() && now - m_fetched < 6 * 60 * 60 * 1000))
        return;
    m_busy = true;
    QNetworkRequest request(QUrl(QStringLiteral("https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")));
    request.setTransferTimeout(6000);
    auto *reply = m_network.get(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply, now] {
        reply->deleteLater();
        m_busy = false;
        if (reply->error() != QNetworkReply::NoError || !read(reply->read(512 * 1024)))
            return;
        m_fetched = now;
        QSettings settings;
        settings.setValue("rates/values", m_rates);
        settings.setValue("rates/day", m_day);
        settings.setValue("rates/fetched", m_fetched);
    });
}

bool ExchangeRates::read(const QByteArray &xml)
{
    QXmlStreamReader reader(xml);
    QVariantMap rates{{"EUR", 1.0}};
    QString day;
    while (!reader.atEnd()) {
        if (reader.readNext() != QXmlStreamReader::StartElement || reader.name() != u"Cube")
            continue;
        const auto attributes = reader.attributes();
        if (attributes.hasAttribute("time"))
            day = attributes.value("time").toString();
        bool valid = false;
        const auto rate = attributes.value("rate").toDouble(&valid);
        const auto code = attributes.value("currency").toString();
        if (valid && rate > 0 && code.size() == 3)
            rates.insert(code, rate);
    }
    if (reader.hasError() || rates.size() < 5)
        return false;
    m_rates = rates;
    m_day = day;
    Q_EMIT ratesChanged();
    return true;
}

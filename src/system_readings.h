#pragma once

#include <QElapsedTimer>
#include <QString>
#include <QVariantMap>

class SystemReadings
{
public:
    explicit SystemReadings(QString proc = QStringLiteral("/proc"),
                            QString power = QStringLiteral("/sys/class/power_supply"));
    QVariantMap read();
    QVariantList applicationMemory() const;

private:
    QString m_proc;
    QString m_power;
    QElapsedTimer m_networkTimer;
    QString m_networkDevice;
    quint64 m_rx = 0, m_tx = 0;
    quint64 m_cpuTotal = 0;
    quint64 m_cpuIdle = 0;
};

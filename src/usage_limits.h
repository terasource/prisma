#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>

// How much of each assistant's plan is used, as T3 Code last recorded it on this computer.
class UsageLimits final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList limits READ limits NOTIFY limitsChanged)

public:
    explicit UsageLimits(bool live, QObject *parent = nullptr);
    QVariantList limits() const { return m_limits; }
    static QVariantList read(const QString &directory, qint64 now);

Q_SIGNALS:
    void limitsChanged();

private:
    void refresh();
    QTimer m_timer;
    QVariantList m_limits;
};

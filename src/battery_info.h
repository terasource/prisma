#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantMap>

// What UPower knows about the laptop's battery. Asked only while the battery page is open.
class BatteryInfo final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap state READ state NOTIFY stateChanged)
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY watchingChanged)

public:
    explicit BatteryInfo(bool live, QObject *parent = nullptr);
    QVariantMap state() const { return m_state; }
    bool watching() const { return m_timer.isActive(); }
    void setWatching(bool watching);
    // Stops charging at the firmware's limit, usually 80 percent, to spare the battery.
    Q_INVOKABLE void limitCharge(bool limited);
    static QVariantMap describe(const QVariantMap &properties);

Q_SIGNALS:
    void stateChanged();
    void watchingChanged();
    void failed(const QString &message);

private:
    void find();
    void refresh();
    bool m_live;
    QString m_path;
    QVariantMap m_state;
    QTimer m_timer;
};

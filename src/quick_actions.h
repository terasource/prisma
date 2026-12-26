#pragma once

#include <QObject>
#include <QVariantList>

#include <functional>

// What the quick panel does beyond simple switches: networks, Bluetooth devices, staying awake and the night light.
class QuickActions final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList networks READ networks NOTIFY networksChanged) // [{ name, signal, secure, active, known }]
    Q_PROPERTY(QVariantList bluetooth READ bluetooth NOTIFY bluetoothChanged) // [{ address, name, connected }]
    Q_PROPERTY(QString working READ working NOTIFY workingChanged) // The network or device being connected.
    Q_PROPERTY(bool awake READ awake WRITE setAwake NOTIFY awakeChanged)
    Q_PROPERTY(bool nightAvailable READ nightAvailable NOTIFY nightLightChanged)
    Q_PROPERTY(bool nightLight READ nightLight NOTIFY nightLightChanged)

public:
    explicit QuickActions(bool live, QObject *parent = nullptr);
    QVariantList networks() const { return m_networks; }
    QVariantList bluetooth() const { return m_bluetooth; }
    QString working() const { return m_working; }
    bool awake() const { return m_awake; }
    void setAwake(bool awake);
    bool nightAvailable() const { return m_nightAvailable; }
    bool nightLight() const { return m_nightLight; }
    Q_INVOKABLE void toggleNightLight();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshNetworks();
    Q_INVOKABLE void refreshBluetooth();
    // Emits passwordNeeded for a protected network this computer does not know yet.
    Q_INVOKABLE void join(const QString &network);
    Q_INVOKABLE void toggleBluetooth(const QString &address);

    static QStringList splitTerse(const QString &line);
    static QVariantList parseNetworks(const QString &output, const QStringList &known);
    static QVariantList parseDevices(const QString &all, const QString &connected);

Q_SIGNALS:
    void networksChanged();
    void bluetoothChanged();
    void workingChanged();
    void awakeChanged();
    void nightLightChanged();
    void passwordNeeded();
    void finished(const QString &name, bool worked);

private:
    void run(const QString &program, const QStringList &arguments, int timeout, std::function<void(bool, const QString &)> done);
    void setWorking(const QString &name);
    Q_SLOT void readNightLight();
    QVariantList m_networks, m_bluetooth;
    QString m_working;
    uint m_cookie = 0;
    quint64 m_nightRevision = 0;
    bool m_nightAvailable = false;
    bool m_live, m_awake = false, m_nightLight = false;
};

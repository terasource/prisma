#pragma once

#include <QDBusArgument>
#include <QDBusConnection>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

struct KeyboardLayoutNames {
    QString shortName, displayName, longName;
};
Q_DECLARE_METATYPE(KeyboardLayoutNames)
QDBusArgument &operator<<(QDBusArgument &, const KeyboardLayoutNames &);
const QDBusArgument &operator>>(const QDBusArgument &, KeyboardLayoutNames &);

class KeyboardLayouts final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)
public:
    explicit KeyboardLayouts(bool live, const QDBusConnection &bus = QDBusConnection::sessionBus(), QObject *parent = nullptr);
    QVariantMap state() const { return m_state; }
    Q_INVOKABLE bool select(const QString &revision, int index);
Q_SIGNALS:
    void changed();
    void actionFailed();
private Q_SLOTS:
    void refresh();
    void layoutChanged(uint index);
private:
    using ReadResult = std::function<void(const QString &, const QVariantList &, int)>;
    QString owner() const;
    void readSnapshot(const QString &owner, ReadResult finished);
    void publish(const QString &owner, const QVariantList &rows, int active);
    QDBusConnection m_bus;
    bool m_live, m_busy = false, m_reading = false, m_again = false;
    QString m_owner;
    QVariantMap m_state;
    quint64 m_epoch = 0;
};

#pragma once

#include <QDBusContext>
#include <QObject>
#include <QVariantList>

class DesktopFeed final : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.NotificationWatcher")
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)

public:
    explicit DesktopFeed(bool enabled, QObject *parent = nullptr);
    QVariantList history() const { return m_history; }
    Q_INVOKABLE bool open(uint id);
    Q_INVOKABLE bool openReceipt(uint id, const QString &receipt);

Q_SIGNALS:
    void historyChanged();

public Q_SLOTS:
    Q_SCRIPTABLE void Notify(uint id, const QString &app, uint replaces, const QString &icon,
                             const QString &summary, const QString &body, const QStringList &actions,
                             const QVariantMap &hints, int timeout);
    Q_SCRIPTABLE void CloseNotification(uint id);
private Q_SLOTS:
    void notificationClosed(uint id, uint reason);

private:
    void changeOwner(const QString &owner);
    void finish(uint id);
    int currentIndex(uint id) const;

    QString m_owner;
    quint64 m_receipt = 0;
    QVariantList m_history;
};

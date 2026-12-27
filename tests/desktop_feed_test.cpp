#include "desktop_feed.h"
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QtTest>

// This executable runs under dbus-run-session with a private notification daemon.
class TestManager : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.NotificationManager")
public:
    QString client;
    uint invoked = 0;
public Q_SLOTS:
    void RegisterWatcher() { client = message().service(); }
    void InvokeAction(uint id, const QString &action) { if (action == "default") invoked = id; }
};

class FeedTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void normalReplacementAndClose()
    {
        auto server = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "fixture-server");
        TestManager manager;
        QVERIFY(server.registerObject("/org/freedesktop/Notifications", &manager, QDBusConnection::ExportAllSlots));
        QVERIFY(server.registerService("org.freedesktop.Notifications"));
        DesktopFeed feed(true);
        QTRY_VERIFY(!manager.client.isEmpty());
        const auto notify = [&](uint replaces, const QString &subject, QVariantMap hints = {}) {
            auto call = QDBusMessage::createMethodCall(manager.client, "/NotificationWatcher", "org.kde.NotificationWatcher", "Notify");
            call.setArguments({uint(21), "Takvim", replaces, "", subject, "<b>Deneme</b>",
                QStringList{"default", "Aç"}, hints, -1});
            return server.send(call);
        };
        QVERIFY(notify(0, "Etkinlik"));
        QTRY_COMPARE(feed.history().size(), 1);
        QCOMPARE(feed.history().first().toMap().value("body").toString(), "Deneme");
        const auto receipt = feed.history().first().toMap().value("receipt").toString();
        QVERIFY(!receipt.isEmpty());
        QVERIFY(feed.open(21));
        QTRY_COMPARE(manager.invoked, 21u);
        QVERIFY(notify(21, "Güncellendi"));
        QTRY_COMPARE(feed.history().first().toMap().value("summary").toString(), "Güncellendi");
        QCOMPARE(feed.history().size(), 1);
        const auto replacement = feed.history().first().toMap().value("receipt").toString();
        QVERIFY(!replacement.isEmpty() && replacement != receipt);
        manager.invoked = 0;
        QVERIFY(!feed.openReceipt(21, receipt));
        QCOMPARE(manager.invoked, 0u);
        QVERIFY(feed.openReceipt(21, replacement));
        QTRY_COMPARE(manager.invoked, 21u);
        auto close = QDBusMessage::createMethodCall(manager.client, "/NotificationWatcher", "org.kde.NotificationWatcher", "CloseNotification");
        close << uint(21);
        QVERIFY(server.send(close));
        QTRY_VERIFY(!feed.history().first().toMap().value("actionable").toBool());
        QVERIFY(!feed.open(21));
    }
};

QTEST_GUILESS_MAIN(FeedTest)
#include "desktop_feed_test.moc"

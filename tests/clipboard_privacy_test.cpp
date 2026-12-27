#include "clipboard_history.h"
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QTimer>
#include <QtTest>

// Private D-Bus fixture; never contacts the user's Klipper or clipboard.
class FakeKlipper : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.klipper.klipper")
public:
    int requests = 0;
public Q_SLOTS:
    QStringList getClipboardHistoryMenu()
    {
        ++requests;
        setDelayedReply(true);
        const auto request = message();
        const auto bus = connection();
        QTimer::singleShot(160, this, [request, bus] {
            bus.send(request.createReply(QVariantList{QStringList{QStringLiteral("synthetic fixture")}}));
        });
        return {};
    }
};

class ClipboardPrivacyTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void ignoresDelayedHistoryAfterPrivacyAndClose()
    {
        auto bus = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "clipboard-fixture");
        FakeKlipper fake;
        QVERIFY(bus.registerObject("/klipper", &fake, QDBusConnection::ExportAllSlots));
        QVERIFY(bus.registerService("org.kde.klipper"));

        ClipboardHistory history(true, [] { return QString(); });
        history.refresh();
        QTRY_COMPARE(fake.requests, 1);
        history.setBlocked(true);
        QTest::qWait(250);
        QVERIFY(history.entries().isEmpty());
        history.refresh();
        QTest::qWait(150);
        QCOMPARE(fake.requests, 1);
        history.setBlocked(false);
        history.refresh();
        QTRY_COMPARE(history.entries().size(), 1);
        QCOMPARE(history.entries().first().toMap().value("text").toString(), QString("synthetic fixture"));
        history.forget();
        history.refresh();
        QTRY_COMPARE(fake.requests, 3);
        history.forget();
        QTest::qWait(250);
        QVERIFY(history.entries().isEmpty());
    }
};

QTEST_GUILESS_MAIN(ClipboardPrivacyTest)
#include "clipboard_privacy_test.moc"

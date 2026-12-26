#include "session.h"
#include "quick_actions.h"
#include <QDBusConnection>
#include <QSettings>
#include <QTemporaryDir>
#include <QTest>

class Display : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.ScreenBrightness.Display")
    Q_PROPERTY(int MaxBrightness MEMBER maximum)
    Q_PROPERTY(int Brightness MEMBER value)
    Q_PROPERTY(QString Label MEMBER label)
public:
    int maximum = 100;
    int value = 42;
    QString label;
    int writes = 0;
public slots:
    void SetBrightness(int percent, uint) { value = percent; ++writes; }
};

class Outputs : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.ScreenBrightness")
    Q_PROPERTY(QStringList DisplaysDBusNames MEMBER names)
public:
    QStringList names = {"first", "second", "unavailable"};
signals:
    void DisplayRemoved(QString name);
};

class Night : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.KWin.NightLight")
    Q_PROPERTY(bool enabled MEMBER enabled)
    Q_PROPERTY(bool available MEMBER available)
public:
    bool enabled = false, available = true;
};

class DisplayControlsTest : public QObject {
    Q_OBJECT
private slots:
    void controls() {
        QTemporaryDir home;
        QVERIFY(home.isValid());
        qputenv("XDG_CONFIG_HOME", home.path().toUtf8());
        qputenv("HOME", home.path().toUtf8());
        qputenv("PATH", home.path().toUtf8());
        QCoreApplication::setOrganizationName("PrizmaTest");
        QCoreApplication::setApplicationName("DisplayControls");
        auto bus = QDBusConnection::sessionBus();
        QVERIFY(bus.registerService("org.kde.ScreenBrightness"));
        QVERIFY(bus.registerService("org.kde.KWin"));
        const QString root = "/org/kde/ScreenBrightness";
        Outputs outputs;
        Display first, second;
        first.label = "Internal";
        second.label = "External";
        second.maximum = 10000;
        second.value = 8000;
        Night night;
        QVERIFY(bus.registerObject(root, &outputs, QDBusConnection::ExportAllContents));
        QVERIFY(bus.registerObject(root + "/first", &first, QDBusConnection::ExportAllContents));
        QVERIFY(bus.registerObject(root + "/second", &second, QDBusConnection::ExportAllContents));
        QVERIFY(bus.registerObject("/org/kde/KWin/NightLight", &night, QDBusConnection::ExportAllContents));
        PanelSession session(true);
        session.refreshDevices();
        const auto rows = [&] { return session.devices().value("brightnessDisplays").toList(); };
        QTRY_COMPARE(rows().size(), 2);
        QCOMPARE(rows().last().toMap().value("value").toInt(), 80);
        session.setBrightness(64, "second");
        QTRY_COMPARE(second.value, 6400);
        QCOMPARE(first.writes, 0);
        for (int n = 5; n <= 72; ++n) session.setBrightness(n);
        QTRY_COMPARE(first.value, 72);
        QTRY_COMPARE(second.value, 7200);
        QVERIFY(first.writes <= 2);
        QTest::qWait(450);
        outputs.names.removeOne("first");
        emit outputs.DisplayRemoved("first");
        QTRY_COMPARE(rows().size(), 1);
        QCOMPARE(rows().first().toMap().value("label").toString(), "External");

        QSettings config(home.filePath("kwinrc"), QSettings::IniFormat);
        config.setValue("NightColor/Mode", "DarkLight");
        config.sync();
        QuickActions actions(true);
        QTRY_VERIFY(actions.nightAvailable());
        actions.toggleNightLight();
        QVERIFY(actions.nightLight());
        config.sync();
        QCOMPARE(config.value("NightColor/Mode").toString(), "Constant");
        QVERIFY(config.value("NightColor/Active").toBool());
        actions.toggleNightLight();
        config.sync();
        QCOMPARE(config.value("NightColor/Mode").toString(), "DarkLight");
        QVERIFY(!config.value("NightColor/Active").toBool());
    }
};

QTEST_GUILESS_MAIN(DisplayControlsTest)
#include "display_controls_test.moc"

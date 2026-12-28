#include "keyboard_layout.h"
#include <QTest>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QSignalSpy>

class FakeLayouts : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface","org.kde.KeyboardLayouts")
public:
    QList<KeyboardLayoutNames> rows{{"tr","","Turkish"},{"us","","English (US)"}};
    uint active=0;
    int writes=0;
public Q_SLOTS:
    QList<KeyboardLayoutNames> getLayoutsList() { return rows; }
    uint getLayout() { return active; }
    bool setLayout(uint index) {
        if (index >= uint(rows.size())) return false;
        ++writes;
        active=index;
        Q_EMIT layoutChanged(index);
        return true;
    }
Q_SIGNALS:
    void layoutChanged(uint index);
    void layoutListChanged();
};
class KeyboardLayoutTest final : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void configuredOnly() {
        auto bus=QDBusConnection::sessionBus();
        qDBusRegisterMetaType<KeyboardLayoutNames>();
        qDBusRegisterMetaType<QList<KeyboardLayoutNames>>();
        FakeLayouts fake;
        QVERIFY(bus.registerService("org.kde.KWin"));
        QVERIFY(bus.registerService("org.kde.keyboard"));
        QVERIFY(bus.registerObject("/Layouts",&fake,QDBusConnection::ExportAllSlots|QDBusConnection::ExportAllSignals));
        KeyboardLayouts source(true,bus);
        const auto ready=[&]{return source.state().value("available").toBool();};
        const auto revision=[&]{return source.state().value("revision").toString();};
        QTRY_VERIFY(ready());
        QCOMPARE(source.state().value("code").toString(),"TR");
        auto old=revision();
        QVERIFY(!source.select(old,7));
        QVERIFY(!source.select(old,0));
        QVERIFY(source.select(old,1));
        QTRY_COMPARE(fake.writes,1);
        QTRY_COMPARE(source.state().value("code").toString(),"US");
        QVERIFY(!source.select(old,0));
        // External layout changes and list replacements are read, not written.
        fake.active=0; Q_EMIT fake.layoutChanged(0);
        QTRY_COMPARE(source.state().value("code").toString(),"TR");
        fake.rows.removeLast(); Q_EMIT fake.layoutListChanged();
        QTRY_COMPARE(source.state().value("rows").toList().size(),1);
        QVERIFY(!source.select(revision(),1));
        QCOMPARE(fake.writes,1);
        fake.rows.append({"us","","English (US)"});
        Q_EMIT fake.layoutListChanged();
        QTRY_COMPARE(source.state().value("rows").toList().size(),2);
        const auto fresh=revision();
        // Simulate an unannounced reorder, stale index must fail after fresh read.
        std::swap(fake.rows[0],fake.rows[1]);
        QSignalSpy failed(&source,&KeyboardLayouts::actionFailed);
        QVERIFY(source.select(fresh,1));
        QTRY_COMPARE(failed.count(),1);
        QCOMPARE(fake.writes,1);
        QTRY_VERIFY(ready());
        QVERIFY(bus.unregisterService("org.kde.keyboard"));
        QTRY_VERIFY(!ready());
        KeyboardLayouts preview(false,bus);
        QVERIFY(!preview.select("",0));
        QVERIFY(!preview.state().value("available").toBool());
    }
};
QTEST_GUILESS_MAIN(KeyboardLayoutTest)
#include "keyboard_layout_test.moc"

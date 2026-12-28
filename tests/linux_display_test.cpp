#include "../src/native/linux_display.h"
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <QFileInfo>

namespace {
void put(const QString &path, const QByteArray &value)
{
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate) || file.write(value) != value.size())
        qFatal("fixture write failed");
}
void fixture(const QString &root) {
    QDir().mkpath(root + "/drm/card1-eDP-1");
    QDir().mkpath(root + "/backlight/panel0");
    put(root + "/drm/card1-eDP-1/status", "connected\n");
    put(root + "/backlight/panel0/type", "firmware\n");
    put(root + "/backlight/panel0/max_brightness", "1000\n");
    put(root + "/backlight/panel0/brightness", "400\n");
    put(root + "/backlight/panel0/actual_brightness", "390\n");
}
}

class LinuxDisplayTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void exactHardwareAndStaleTopology() {
        QTemporaryDir root;
        QVERIFY(root.isValid());
        fixture(root.path());
        auto rows = LinuxDisplay::Detail::backlights(root.path());
        QCOMPARE(rows.size(), 1);
        auto row = rows.first().toMap();
        QCOMPARE(row.value("value").toInt(), 39);
        QVERIFY(row.value("internal").toBool());
        QVERIFY(!row.value("id").toString().isEmpty());
        int count = 0;
        unsigned raw = 0;
        const auto writer = [&](const QString &name, unsigned value) {
            if (name != "panel0") return false;
            ++count; raw = value; return true;
        };
        row["value"] = 1;
        QVERIFY(LinuxDisplay::Detail::applyBacklight(root.path(), row, writer));
        QCOMPARE(raw, 10u);
        QCOMPARE(count, 1);
        row["value"] = 0;
        QVERIFY(!LinuxDisplay::Detail::applyBacklight(root.path(), row, writer));
        row["value"] = 60;
        put(root.path() + "/backlight/panel0/max_brightness", "2000\n");
        QVERIFY(!LinuxDisplay::Detail::applyBacklight(root.path(), row, writer));
        QCOMPARE(count, 1);
        put(root.path() + "/backlight/panel0/max_brightness", "1000\n");
        QDir().mkpath(root.path() + "/drm/card2-eDP-2");
        put(root.path() + "/drm/card2-eDP-2/status", "connected\n");
        QVERIFY(LinuxDisplay::Detail::backlights(root.path()).isEmpty());
        QVERIFY(!LinuxDisplay::Detail::applyBacklight(root.path(), row, writer));
        QCOMPARE(count, 1);
    }
    void nightStateMustBeExactAndReadBack() {
        QStringList commands;
        bool identity = true;
        int kelvin = 4500;
        const auto request = [&](const QByteArray &command) -> QByteArray {
            commands << QString::fromLatin1(command);
            if (command == "identity get") return identity ? "true" : "false";
            if (command == "temperature") return QByteArray::number(kelvin);
            if (command == "identity") { identity = true; return "ok"; }
            if (command.startsWith("temperature ")) { identity = false; kelvin = command.mid(12).toInt(); return "ok"; }
            return {};
        };
        const auto old = LinuxDisplay::Detail::readNight("exact", request);
        QVERIFY(old.value("available").toBool());
        QVERIFY(!old.value("enabled").toBool());
        QCOMPARE(commands, QStringList({"identity get", "temperature"}));
        commands.clear();
        const auto fresh = LinuxDisplay::Detail::applyNight(old, "exact", true, 100, request);
        QVERIFY(fresh.value("enabled").toBool());
        QCOMPARE(kelvin, 2500);
        QVERIFY(!commands.contains("gamma"));
        commands.clear();
        QVERIFY(LinuxDisplay::Detail::applyNight(old, "replacement", false, 45, request).isEmpty());
        QVERIFY(commands.isEmpty());
        commands.clear();
        QVERIFY(LinuxDisplay::Detail::applyNight(old, "exact", false, 45, request).isEmpty());
        QVERIFY(!commands.contains("identity"));
        commands.clear();
        auto malformed = [&](const QByteArray &command) -> QByteArray {
            commands << QString::fromLatin1(command);
            return "ok";
        };
        QVERIFY(LinuxDisplay::Detail::readNight("unknown", malformed).isEmpty());
        QCOMPARE(commands, QStringList({"identity get"}));
    }
};
QTEST_GUILESS_MAIN(LinuxDisplayTest)
#include "linux_display_test.moc"

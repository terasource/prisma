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
    void externalDdcRequiresExactBusAndEdidAndReadback() {
        QTemporaryDir root;
        QVERIFY(root.isValid());
        const auto drm = root.path() + "/drm";
        const auto monitor = drm + "/card1-DP-1";
        const auto i2c = root.path() + "/devices/i2c-7";
        QDir().mkpath(monitor);
        QDir().mkpath(i2c);
        put(monitor + "/status", "connected\n");
        QVERIFY(QFile::link(i2c, monitor + "/ddc"));
        QByteArray edid(128, 0);
        edid.replace(0, 8, QByteArray::fromHex("00ffffffffffff00"));
        edid[8] = 3; edid[9] = 4;
        int sum = 0;
        for (int i = 0; i < 127; ++i) sum += uchar(edid[i]);
        edid[127] = char(-sum);
        put(monitor + "/edid", edid);
        const auto device = [](unsigned bus) { return bus == 7 ? QStringLiteral("fake-char-device") : QString(); };
        QList<QStringList> commands;
        unsigned maximum = 200, current = 80;
        bool confirm = true;
        const auto request = [&](const QStringList &args) -> std::optional<QByteArray> {
            commands.append(args);
            if (!args.contains("--noconfig") || args.value(args.indexOf("--bus") + 1) != "7"
                || args.value(args.indexOf("--edid") + 1) != QString::fromLatin1(edid.toHex())) return {};
            if (args.contains("getvcp")) return QByteArray("VCP 10 C ") + QByteArray::number(current) + ' ' + QByteArray::number(maximum);
            if (args.contains("setvcp") && args.contains("--verify")) {
                if (confirm) current = args.last().toUInt();
                return QByteArray();
            }
            return {};
        };
        const auto rows = LinuxDisplay::Detail::ddcDisplays(root.path(), device, request);
        QCOMPARE(rows.size(), 1);
        auto row = rows.first().toMap();
        QCOMPARE(row.value("value").toInt(), 40);
        QCOMPARE(row.value("method").toString(), "DDC/CI");
        QVERIFY(!row.contains("edid"));
        QCOMPARE(commands.size(), 1);
        row["value"] = 55;
        QVERIFY(LinuxDisplay::Detail::applyDdc(root.path(), row, device, request));
        QCOMPARE(current, 110u);
        const auto write = commands.at(2);
        QCOMPARE(write.last(), "110");
        commands.clear();
        maximum = 100;
        QVERIFY(!LinuxDisplay::Detail::applyDdc(root.path(), row, device, request));
        QCOMPARE(commands.size(), 1); // wrong range or readback
        maximum = 200;
        current = 80;
        confirm = false;
        QVERIFY(!LinuxDisplay::Detail::applyDdc(root.path(), row, device, request));
        commands.clear();
        // The EDID is changed while the known connector/bus remains.
        auto altered = edid;
        altered[8] = 4; altered[127] = char(uchar(altered[127]) - 1);
        put(monitor + "/edid", altered);
        QVERIFY(!LinuxDisplay::Detail::applyDdc(root.path(), row, device, request));
        QVERIFY(commands.isEmpty());
        put(monitor + "/edid", edid);
        // Two connected outputs using the same DDC bus are ambiguous.
        const auto duplicate = drm + "/card1-DP-2";
        QDir().mkpath(duplicate);
        put(duplicate + "/status", "connected\n");
        put(duplicate + "/edid", edid);
        QVERIFY(QFile::link(i2c, duplicate + "/ddc"));
        QVERIFY(LinuxDisplay::Detail::ddcDisplays(root.path(), device, request).isEmpty());
        QVERIFY(commands.isEmpty());
        // Identical EDID across separate buses is also ambiguous, even if
        // both char devices would otherwise be accessible.
        QVERIFY(QFile::remove(duplicate + "/ddc"));
        const auto otherI2c = root.path() + "/devices/i2c-8";
        QDir().mkpath(otherI2c);
        QVERIFY(QFile::link(otherI2c, duplicate + "/ddc"));
        const auto both = [](unsigned bus) { return "device-" + QString::number(bus); };
        QVERIFY(LinuxDisplay::Detail::ddcDisplays(root.path(), both, request).isEmpty());
        QVERIFY(commands.isEmpty());
        put(duplicate + "/status", "disconnected\n");
        // Permission denied must not call the CLI at all.
        const auto denied = [](unsigned) { return QString(); };
        QVERIFY(LinuxDisplay::Detail::ddcDisplays(root.path(), denied, request).isEmpty());
        QVERIFY(commands.isEmpty());
        auto bad = edid; bad[127] = char(uchar(bad[127]) + 1);
        put(monitor + "/edid", bad);
        QVERIFY(LinuxDisplay::Detail::ddcDisplays(root.path(), device, request).isEmpty());
        QVERIFY(commands.isEmpty());
        put(monitor + "/edid", edid);
        QVERIFY(QDir().rename(monitor, drm + "/card1-DP-1-2")); // ambiguous MST
        QVERIFY(LinuxDisplay::Detail::ddcDisplays(root.path(), device, request).isEmpty());
        QVERIFY(commands.isEmpty());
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

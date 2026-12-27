#include "system_readings.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QThread>
#include <QDateTime>

#include <cstdio>

namespace {
bool writeFile(const QDir &root, const QString &path, const QByteArray &bytes)
{
    QFile file(root.filePath(path));
    return QDir().mkpath(QFileInfo(file.fileName()).absolutePath())
        && file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size();
}

bool contains(const QVariantMap &actual, const QVariantMap &expected)
{
    for (auto it = expected.cbegin(); it != expected.cend(); ++it) {
        if (actual.value(it.key()) != it.value()) {
            std::fprintf(stderr, "%s: expected %s, got %s\n", qPrintable(it.key()),
                         qPrintable(it.value().toString()), qPrintable(actual.value(it.key()).toString()));
            return false;
        }
    }
    return true;
}
}

int main()
{
    QTemporaryDir fixture;
    if (!fixture.isValid()) {
        return 1;
    }
    const QDir root(fixture.path());
    if (!writeFile(root, "proc/stat", "cpu 20 0 10 60 10 0 0 0 45 2\n")
        || !writeFile(root, "proc/meminfo", "MemTotal: 16000 kB\nMemFree: 1000 kB\nMemAvailable: 10000 kB\n")
        || !writeFile(root, "power/BAT0/type", "Battery\n")
        || !writeFile(root, "power/BAT0/capacity", "50\n")
        || !writeFile(root, "power/BAT0/energy_now", "20000\n")
        || !writeFile(root, "power/BAT0/energy_full", "40000\n")
        || !writeFile(root, "power/BAT0/status", "Charging\n")
        || !writeFile(root, "power/BAT1/type", "Battery\n")
        || !writeFile(root, "power/BAT1/energy_now", "60000\n")
        || !writeFile(root, "power/BAT1/energy_full", "60000\n")
        || !writeFile(root, "power/mouse/type", "Battery\n")
        || !writeFile(root, "power/mouse/scope", "Device\n")
        || !writeFile(root, "power/mouse/capacity", "10\n")) {
        return 1;
    }

    SystemReadings readings(root.filePath("proc"), root.filePath("power"));
    if (!contains(readings.read(), {{"cpu", -1}, {"memory", 38}, {"battery", 80}, {"charging", true}, {"batteryState", "unknown"}})) {
        return 1;
    }
    if (!writeFile(root, "proc/stat", "cpu 40 0 20 120 20 0 0 0 60 4\n")) {
        return 1;
    }
    if (!contains(readings.read(), {{"cpu", 30}})) {
        return 1;
    }

    // Current status is evidence; lack of charging alone is not.
    if (!writeFile(root, "power/BAT0/status", "Discharging\n")
        || !writeFile(root, "power/BAT1/status", "Discharging\n")
        || !contains(readings.read(), {{"batteryState", "discharging"}, {"charging", false}})
        || !writeFile(root, "power/BAT1/status", "Not charging\n")
        || !contains(readings.read(), {{"batteryState", "plugged"}, {"charging", false}})
        || !writeFile(root, "power/BAT0/status", "Charging\n")
        || !contains(readings.read(), {{"batteryState", "charging"}, {"charging", true}})
        || !writeFile(root, "power/BAT1/status", "Unknown\n")
        || !contains(readings.read(), {{"batteryState", "unknown"}})) return 1;

    if (!writeFile(root, "proc/101/status", "Name: browser\nVmRSS: 1000 kB\n")
        || !writeFile(root, "proc/102/status", "Name: helper\nVmRSS: 200 kB\n")
        || !writeFile(root, "proc/101/cgroup", "0::/app.slice/app-browser-123.scope\n")
        || !writeFile(root, "proc/102/cgroup", "0::/app.slice/app-browser-123.scope\n")
        || !writeFile(root, "proc/103/status", "Name: editor\nVmRSS: 999 kB\n"))
        return 1;
    const auto apps = readings.applicationMemory();
    if (apps.size() != 2 || !contains(apps.first().toMap(), {{"name", "browser"}, {"kib", 1200}, {"processes", 2}}))
        return 1;

    // A rate needs two consecutive valid readings of the same routed device.
    const auto route = [&](const QByteArray &device) {
        return writeFile(root, "proc/net/route", device + " 00000000 00000000 0001 0 0 10 00000000\n");
    };
    const auto net = [&](const QByteArray &device, const QByteArray &rx, const QByteArray &tx) {
        return writeFile(root, "proc/net/dev", device + ": " + rx + " 0 0 0 0 0 0 0 " + tx + " 0 0 0 0 0 0 0\n");
    };
    const QVariantMap invalid{{"networkRateValid", false}, {"networkSampledAt", 0},
                             {"rxBytesPerSecond", -1}, {"txBytesPerSecond", -1}};
    if (!route("eth0") || !net("eth0", "100", "200") || !contains(readings.read(), invalid)) return 1;
    QThread::msleep(15);
    auto sample = readings.read();
    if (!contains(sample, {{"networkRateValid", true}, {"rxBytesPerSecond", 0}, {"txBytesPerSecond", 0}})
        || sample.value("networkSampledAt").toLongLong() <= 0
        || sample.value("networkSampledAt").toLongLong() > QDateTime::currentMSecsSinceEpoch()) return 1;
    QThread::msleep(15);
    if (!net("eth0", "200", "400")) return 1;
    sample = readings.read();
    if (!contains(sample, {{"networkRateValid", true}}) || sample.value("rxBytesPerSecond").toLongLong() <= 0
        || sample.value("txBytesPerSecond").toLongLong() <= sample.value("rxBytesPerSecond").toLongLong()) return 1;
    if (!route("wlan0") || !net("wlan0", "500", "600") || !contains(readings.read(), invalid)) return 1;
    QThread::msleep(15);
    if (!contains(readings.read(), {{"networkRateValid", true}})) return 1;
    if (!net("wlan0", "1", "2") || !contains(readings.read(), invalid)) return 1; // Counter reset.
    QThread::msleep(15);
    if (!contains(readings.read(), {{"networkRateValid", true}})) return 1;
    if (!net("wlan0", "bad", "2") || !contains(readings.read(), invalid)
        || !net("wlan0", "1000", "1000") || !contains(readings.read(), invalid)) return 1;
    if (!QFile::remove(root.filePath("proc/net/dev")) || !contains(readings.read(), invalid)
        || !net("wlan0", "1100", "1100") || !contains(readings.read(), invalid)) return 1;
    QThread::msleep(15);
    if (!contains(readings.read(), {{"networkRateValid", true}})) return 1;
    if (!route("other") || !contains(readings.read(), invalid)
        || !route("wlan0") || !contains(readings.read(), invalid)) return 1;
    QThread::msleep(6100); // Stalled source cannot show the average as current.
    if (!contains(readings.read(), invalid)) return 1;
    QThread::msleep(15);
    if (!contains(readings.read(), {{"networkRateValid", true}})) return 1;

    SystemReadings noBattery(root.filePath("proc"), root.filePath("missing-power"));
    return contains(noBattery.read(), {{"battery", -1}, {"charging", false}, {"full", false}, {"batteryState", "unknown"}}) ? 0 : 1;
}

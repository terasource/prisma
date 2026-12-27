#include "system_readings.h"
#include "process_app.h"

#include <QStorageInfo>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QRegularExpression>
#include <algorithm>
#include <limits>

#include <utility>

namespace {
QByteArray fileValue(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.read(128).trimmed() : QByteArray();
}

QVariantMap memoryReadings(const QString &path)
{
    QFile file(path);
    QHash<QByteArray, qint64> kib;
    if (file.open(QIODevice::ReadOnly)) {
        for (auto line = file.readLine(); !line.isEmpty(); line = file.readLine()) {
            const auto fields = line.simplified().split(' ');
            bool valid = false;
            const auto value = fields.value(1).toLongLong(&valid);
            if (valid && value >= 0 && fields.value(2) == "kB")
                kib.insert(fields.first().chopped(1), value);
        }
    }
    const auto total = kib.value("MemTotal", -1);
    const auto available = kib.value("MemAvailable", -1);
    const auto used = available >= 0 && available <= total ? total - available : -1;
    return {{"memory", used >= 0 && total > 0 ? qRound(100.0 * used / total) : -1},
            {"totalKiB", total}, {"availableKiB", available}, {"usedKiB", used},
            {"freeKiB", kib.value("MemFree", -1)}, {"commitKiB", kib.value("Committed_AS", -1)},
            {"commitLimitKiB", kib.value("CommitLimit", -1)}, {"swapTotalKiB", kib.value("SwapTotal", -1)},
            {"swapFreeKiB", kib.value("SwapFree", -1)}};
}

int sensor(const QString &path, int scale = 1)
{
    bool valid = false;
    const int value = fileValue(path).toInt(&valid);
    return valid && value >= 0 ? qRound(qreal(value) / scale) : -1;
}

QVariantMap thermalReadings()
{
    int cpuTemp = -1, gpuTemp = -1, gpu = -1, ramTemp = -1, ramLimit = -1;
    const QDir chips("/sys/class/hwmon");
    for (const auto &entry : chips.entryList({"hwmon*"}, QDir::Dirs)) {
        const QDir chip(chips.filePath(entry));
        const auto name = fileValue(chip.filePath("name"));
        if (name == "spd5118" || name == "jc42") {
            const int heat = sensor(chip.filePath("temp1_input"), 1000);
            if (heat > ramTemp && heat < 150) {
                ramTemp = heat;
                ramLimit = sensor(chip.filePath("temp1_crit"), 1000);
            }
            continue;
        }
        const bool cpu = name == "coretemp" || name == "k10temp" || name == "zenpower"
            || name == "cpu_thermal";
        if (!cpu && name != "amdgpu" && name != "nouveau" && name != "i915" && name != "xe")
            continue;
        int &temperature = cpu ? cpuTemp : gpuTemp;
        temperature = std::max(temperature, sensor(chip.filePath("temp1_input"), 1000));
    }
    const QDir cards("/sys/class/drm");
    for (const auto &entry : cards.entryList({"card[0-9]*"}, QDir::Dirs))
        gpu = std::max(gpu, sensor(cards.filePath(entry + "/device/gpu_busy_percent")));
    return {{"cpuTemp", cpuTemp}, {"gpuTemp", gpuTemp}, {"gpu", gpu <= 100 ? gpu : -1}, {"ramTemp", ramTemp}, {"ramLimit", ramLimit}};
}
}

SystemReadings::SystemReadings(QString proc, QString power)
    : m_proc(std::move(proc))
    , m_power(std::move(power))
{
}

QVariantMap SystemReadings::read()
{
    int cpu = -1;
    QFile stat(QDir(m_proc).filePath(QStringLiteral("stat")));
    if (stat.open(QIODevice::ReadOnly)) {
        const auto counters = stat.readLine().simplified().split(' ');
        if (counters.value(0) == "cpu" && counters.size() >= 5) {
            quint64 total = 0;
            quint64 idle = 0;
            for (int i = 1; i < qMin(9, counters.size()); ++i) {
                const auto ticks = counters.at(i).toULongLong();
                total += ticks;
                if (i == 4 || i == 5) {
                    idle += ticks;
                }
            }
            if (m_cpuTotal && total > m_cpuTotal && idle >= m_cpuIdle && idle - m_cpuIdle <= total - m_cpuTotal) {
                cpu = qRound(100.0 * (1.0 - qreal(idle - m_cpuIdle) / (total - m_cpuTotal)));
            }
            m_cpuTotal = total;
            m_cpuIdle = idle;
        }
    }

    const QDir power(m_power);
    int count = 0;
    qreal sum = 0;
    qreal energy = 0;
    qreal energyFull = 0;
    bool charging = false, plugged = false, discharging = false, unknown = false;
    bool full = true;
    bool hasEnergy = true;
    for (const auto &name : power.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QDir supply(power.filePath(name));
        if (fileValue(supply.filePath(QStringLiteral("type"))) != "Battery"
            || fileValue(supply.filePath(QStringLiteral("scope"))) == "Device"
            || fileValue(supply.filePath(QStringLiteral("present"))) == "0") {
            continue;
        }
        bool hasNow = false;
        const auto now = fileValue(supply.filePath(QStringLiteral("energy_now"))).toDouble(&hasNow);
        const auto maximum = fileValue(supply.filePath(QStringLiteral("energy_full"))).toDouble();
        bool hasCapacity = false;
        int capacity = fileValue(supply.filePath(QStringLiteral("capacity"))).toInt(&hasCapacity);
        if (!hasCapacity && hasNow && maximum > 0) {
            capacity = qRound(100 * now / maximum);
            hasCapacity = true;
        }
        if (!hasCapacity || capacity < 0 || capacity > 100) {
            continue;
        }
        ++count;
        sum += capacity;
        energy += now;
        energyFull += maximum;
        hasEnergy = hasEnergy && hasNow && maximum > 0 && now >= 0 && now <= maximum;
        const auto state = fileValue(supply.filePath(QStringLiteral("status")));
        charging = charging || state == "Charging";
        discharging = discharging || state == "Discharging";
        unknown = unknown || (state != "Charging" && state != "Discharging" && state != "Full" && state != "Not charging");
        full = full && state == "Full";
        // Held at its limit: on the mains, neither filling nor emptying.
        plugged = plugged || state == "Not charging";
    }
    const int battery = count ? qRound(hasEnergy ? 100 * energy / energyFull : sum / count) : -1;
    auto values = memoryReadings(QDir(m_proc).filePath("meminfo"));
    values.insert(thermalReadings());
    if (const QStorageInfo home(QDir::homePath()); home.isValid() && home.bytesTotal() > 0) {
        values.insert(QStringLiteral("diskTotal"), home.bytesTotal());
        values.insert(QStringLiteral("diskFree"), home.bytesAvailable());
    }
    qint64 rxSpeed = -1, txSpeed = -1, sampledAt = 0;
    bool countersObserved = false;
    // Read the primary routed interface, avoiding double counting bridge or tunnel traffic.
    QFile routes(QDir(m_proc).filePath("net/route"));
    QString device;
    int lowestMetric = std::numeric_limits<int>::max();
    if (routes.open(QIODevice::ReadOnly)) {
        for (const auto &line : routes.readAll().split('\n')) {
            const auto fields = line.simplified().split(' ');
            if (fields.size() < 8 || fields[1] != "00000000" || fields[7] != "00000000")
                continue;
            const int metric = fields[6].toInt();
            if ((fields[3].toUInt(nullptr, 16) & 1) && metric < lowestMetric) {
                lowestMetric = metric;
                device = QString::fromUtf8(fields[0]);
            }
        }
    }
    QFile net(QDir(m_proc).filePath("net/dev"));
    if (!device.isEmpty() && net.open(QIODevice::ReadOnly)) {
        for (const auto &line : net.readAll().split('\n')) {
            const auto columns = line.simplified().split(' ');
            if (columns.size() < 10 || columns.first() != device.toUtf8() + ':')
                continue;
            bool rxOk = false, txOk = false;
            const auto rx = columns[1].toULongLong(&rxOk), tx = columns[9].toULongLong(&txOk);
            if (!rxOk || !txOk || columns[1].startsWith('-') || columns[9].startsWith('-'))
                break;
            countersObserved = true;
            const qint64 elapsed = m_networkTimer.isValid() ? m_networkTimer.elapsed() : 0;
            // Normal refresh is 2s. Do not average across a suspended/stalled
            // session or a missing sample and call it a current reading.
            if (device == m_networkDevice && elapsed > 0 && elapsed <= 6000 && rx >= m_rx && tx >= m_tx) {
                const double down = (rx - m_rx) * 1000.0 / elapsed;
                const double up = (tx - m_tx) * 1000.0 / elapsed;
                constexpr double maxExactInteger = 9007199254740991.0; // QML JS number.
                if (down <= maxExactInteger && up <= maxExactInteger) {
                    rxSpeed = qRound64(down);
                    txSpeed = qRound64(up);
                    sampledAt = QDateTime::currentMSecsSinceEpoch();
                }
            }
            m_rx = rx;
            m_tx = tx;
            m_networkTimer.start();
            break;
        }
    }
    if (!countersObserved) m_networkTimer.invalidate();
    m_networkDevice = countersObserved ? device : QString();
    values.insert(QVariantMap{
        {"rxBytesPerSecond", rxSpeed}, {"txBytesPerSecond", txSpeed},
        {"networkRateValid", sampledAt > 0}, {"networkSampledAt", sampledAt},
        {QStringLiteral("cpu"), cpu},
        {QStringLiteral("battery"), battery},
        // Keep uncertain or contradictory battery supplies from becoming a
        // false claim that this device is actually discharging.
        {QStringLiteral("batteryState"), !count || unknown ? QStringLiteral("unknown")
            : charging ? QStringLiteral("charging") : plugged ? QStringLiteral("plugged")
            : full ? QStringLiteral("full") : discharging ? QStringLiteral("discharging") : QStringLiteral("unknown")},
        {QStringLiteral("charging"), charging},
        {QStringLiteral("plugged"), plugged},
        {QStringLiteral("full"), count > 0 && full},
    });
    return values;
}

QVariantList SystemReadings::applicationMemory() const
{
    struct App { quint64 kib = 0; int processes = 0; };
    QHash<QString, App> apps;
    const QDir root(m_proc);
    for (const auto &pid : root.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Unsorted)) {
        bool numeric = false;
        pid.toUInt(&numeric);
        if (!numeric)
            continue;
        const QDir process(root.filePath(pid));
        QFile status(process.filePath("status"));
        if (!status.open(QIODevice::ReadOnly))
            continue;
        QString name;
        quint64 rss = 0;
        for (const auto &line : status.readAll().split('\n')) {
            if (line.startsWith("Name:"))
                name = QString::fromUtf8(line.mid(5).trimmed());
            if (line.startsWith("VmRSS:"))
                rss = line.mid(6).simplified().split(' ').value(0).toULongLong();
        }
        if (!rss)
            continue;
        name = processApp(process.path(), name);
        if (name.isEmpty())
            continue;
        auto &app = apps[name];
        app.kib += rss;
        ++app.processes;
    }
    auto names = apps.keys();
    std::sort(names.begin(), names.end(), [&apps](const QString &a, const QString &b) {
        return apps[a].kib == apps[b].kib ? a < b : apps[a].kib > apps[b].kib;
    });
    QVariantList result;
    for (const auto &name : names)
        result.append(QVariantMap{{"name", name}, {"kib", apps[name].kib}, {"processes", apps[name].processes}});
    return result;
}

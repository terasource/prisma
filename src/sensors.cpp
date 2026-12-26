#include "sensors.h"
#include "process_app.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusArgument>
#include <QDBusVariant>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QtConcurrentRun>
#include <algorithm>
#include <thread>
#include <unistd.h>

namespace {
QString text(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.read(65536)).trimmed() : QString();
}

// -1 for whatever cannot be read or is not a number.
double number(const QString &path, double scale = 1)
{
    bool valid = false;
    const double value = text(path).toDouble(&valid);
    return valid ? value / scale : -1;
}

void keep(QVariantMap &map, const QString &name, double value)
{
    if (value >= 0)
        map.insert(name, value);
}

QStringList folders(const QString &path, const QStringList &names = {QStringLiteral("*")})
{
    auto found = QDir(path).entryList(names, QDir::Dirs | QDir::NoDotAndDotDot);
    // card2 before card10.
    std::sort(found.begin(), found.end(), [](const QString &a, const QString &b) {
        return a.size() == b.size() ? a < b : a.size() < b.size();
    });
    return found;
}

// The temperatures of one hwmon folder: [{ name, value, limit }].
QVariantList temperatures(const QString &chip)
{
    QVariantList found;
    for (int i = 1; i <= 24; ++i) {
        const auto base = chip + QStringLiteral("/temp%1_").arg(i);
        const double value = number(base + QStringLiteral("input"), 1000);
        // Unwired sensors answer with zero or with nonsense.
        if (value <= 0 || value > 150)
            continue;
        double limit = number(base + QStringLiteral("crit"), 1000);
        if (limit <= 0 || limit > 150)
            limit = number(base + QStringLiteral("max"), 1000);
        QVariantMap row{{"name", text(base + QStringLiteral("label"))}, {"value", value}};
        if (limit > 30 && limit <= 150)
            row.insert(QStringLiteral("limit"), limit);
        found.append(row);
    }
    return found;
}

double hottest(const QVariantList &rows)
{
    double value = -1;
    for (const auto &row : rows)
        value = std::max(value, row.toMap().value(QStringLiteral("value")).toDouble());
    return value;
}

QString run(const QString &program, const QStringList &arguments)
{
    const auto path = QStandardPaths::findExecutable(program);
    if (path.isEmpty())
        return {};
    QProcess process;
    process.start(path, arguments);
    if (!process.waitForFinished(4000)) {
        process.kill();
        process.waitForFinished(500);
        return {};
    }
    return process.exitCode() == 0 ? QString::fromUtf8(process.readAllStandardOutput()) : QString();
}
}

QVariantMap Sensors::processor(const QString &root, Memory &memory, qint64)
{
    QVariantMap cpu;
    if (memory.cpuName.isEmpty()) {
        static const QRegularExpression model(QStringLiteral("^model name\\s*:\\s*(.+)$"), QRegularExpression::MultilineOption);
        memory.cpuName = model.match(text(root + QStringLiteral("/proc/cpuinfo"))).captured(1).simplified();
    }
    cpu.insert(QStringLiteral("name"), memory.cpuName);
    QVariantList cores;
    for (const auto &line : text(root + QStringLiteral("/proc/stat")).split(u'\n')) {
        if (!line.startsWith(QLatin1String("cpu")))
            break;
        const auto fields = line.simplified().split(u' ');
        quint64 total = 0, idle = 0;
        for (int i = 1; i < std::min<int>(9, fields.size()); ++i) {
            total += fields.at(i).toULongLong();
            if (i == 4 || i == 5)
                idle += fields.at(i).toULongLong();
        }
        const auto key = QStringLiteral("cpu:") + fields.first();
        const auto before = memory.counters.value(key);
        memory.counters.insert(key, {total, idle});
        double load = -1;
        if (before.size() == 2 && total > before.at(0) && idle >= before.at(1))
            load = std::clamp(100.0 * (1.0 - double(idle - before.at(1)) / double(total - before.at(0))), 0.0, 100.0);
        if (fields.first() == QLatin1String("cpu")) {
            keep(cpu, QStringLiteral("load"), load);
            continue;
        }
        const auto frequency = root + QStringLiteral("/sys/devices/system/cpu/") + fields.first() + QStringLiteral("/cpufreq/");
        cores.append(QVariantMap{{"load", load}, {"mhz", number(frequency + QStringLiteral("scaling_cur_freq"), 1000)}});
        keep(cpu, QStringLiteral("topMhz"), std::max(cpu.value(QStringLiteral("topMhz"), -1).toDouble(),
                                                     number(frequency + QStringLiteral("cpuinfo_max_freq"), 1000)));
    }
    cpu.insert(QStringLiteral("cores"), cores);
    cpu.insert(QStringLiteral("governor"), text(root + QStringLiteral("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor")));
    const auto load = text(root + QStringLiteral("/proc/loadavg")).split(u' ');
    if (load.size() >= 4) {
        cpu.insert(QStringLiteral("average"), QVariantList{load.at(0).toDouble(), load.at(1).toDouble(), load.at(2).toDouble()});
        cpu.insert(QStringLiteral("threads"), load.at(3).section(u'/', 1).toInt());
    }
    keep(cpu, QStringLiteral("uptime"), text(root + QStringLiteral("/proc/uptime")).section(u' ', 0, 0).toDouble());
    return cpu;
}

// Every hwmon folder: { chip, path, device, temps, fans }.
QVariantList Sensors::chips(const QString &root)
{
    QVariantList found;
    const auto base = root + QStringLiteral("/sys/class/hwmon/");
    for (const auto &entry : folders(base, {QStringLiteral("hwmon*")})) {
        const auto path = base + entry;
        QVariantList fans;
        for (int i = 1; i <= 10; ++i) {
            const double speed = number(path + QStringLiteral("/fan%1_input").arg(i));
            if (speed >= 0)
                fans.append(QVariantMap{{"name", text(path + QStringLiteral("/fan%1_label").arg(i))}, {"rpm", speed}});
        }
        found.append(QVariantMap{{"chip", text(path + QStringLiteral("/name"))}, {"path", path},
                                 {"device", QFileInfo(path + QStringLiteral("/device")).canonicalFilePath()},
                                 {"temps", temperatures(path)}, {"fans", fans}});
    }
    return found;
}

// Cards of AMD and Intel, from the kernel; NVIDIA's own tool tells about the others.
QVariantList Sensors::cards(const QString &root, const QString &cpuName)
{
    QVariantList found;
    const auto base = root + QStringLiteral("/sys/class/drm/");
    static const QRegularExpression whole(QStringLiteral("^card\\d+$"));
    for (const auto &entry : folders(base, {QStringLiteral("card*")})) {
        if (!whole.match(entry).hasMatch())
            continue;
        const auto device = base + entry + QStringLiteral("/device/");
        const auto vendor = text(device + QStringLiteral("vendor"));
        if (vendor != QLatin1String("0x1002") && vendor != QLatin1String("0x8086"))
            continue;
        const bool amd = vendor == QLatin1String("0x1002");
        const auto inside = cpuName.section(QStringLiteral(" w/ "), 1).remove(QStringLiteral(" Graphics")).trimmed();
        auto name = text(device + QStringLiteral("product_name"));
        if (name.isEmpty())
            name = amd ? QStringLiteral("AMD ") + (inside.isEmpty() ? QStringLiteral("Radeon") : inside) : QStringLiteral("Intel Graphics");
        QVariantMap card{{"name", name}};
        keep(card, QStringLiteral("load"), number(device + QStringLiteral("gpu_busy_percent")));
        keep(card, QStringLiteral("memoryUsed"), number(device + QStringLiteral("mem_info_vram_used")));
        keep(card, QStringLiteral("memoryTotal"), number(device + QStringLiteral("mem_info_vram_total")));
        keep(card, QStringLiteral("mhz"), number(base + entry + QStringLiteral("/gt_cur_freq_mhz")));
        for (const auto &chip : folders(device + QStringLiteral("hwmon"), {QStringLiteral("hwmon*")})) {
            const auto path = device + QStringLiteral("hwmon/") + chip;
            card.insert(QStringLiteral("temps"), temperatures(path));
            double watts = number(path + QStringLiteral("/power1_average"), 1e6);
            keep(card, QStringLiteral("watts"), watts >= 0 ? watts : number(path + QStringLiteral("/power1_input"), 1e6));
            keep(card, QStringLiteral("mhz"), number(path + QStringLiteral("/freq1_input"), 1e6));
            keep(card, QStringLiteral("memoryMhz"), number(path + QStringLiteral("/freq2_input"), 1e6));
            keep(card, QStringLiteral("rpm"), number(path + QStringLiteral("/fan1_input")));
        }
        keep(card, QStringLiteral("temp"), hottest(card.value(QStringLiteral("temps")).toList()));
        found.append(card);
    }
    return found;
}

// "nvidia-smi pmon": card, process, type, share of the card. A dash where nothing was measured.
QHash<QString, double> Sensors::nvidiaShares(const QString &lines)
{
    QHash<QString, double> shares;
    for (const auto &line : lines.split(u'\n')) {
        const auto fields = line.simplified().split(u' ');
        bool valid = false;
        const double share = fields.value(3).toDouble(&valid);
        if (valid && !line.startsWith(u'#') && fields.value(1) != QLatin1String("-"))
            shares[fields.at(1)] += share;
    }
    return shares;
}

QVariantList Sensors::heaviest(const QString &root, Memory &memory, qint64 now, const QHash<QString, double> &nvidia)
{
    struct Load { double cpu = 0, gpu = 0; int processes = 0; };
    QHash<QString, Load> loads;
    QHash<QString, std::pair<quint64, quint64>> spent;
    const auto base = root + QStringLiteral("/proc/");
    const double seconds = (now - memory.spentAt) / 1000.0;
    const double ticks = sysconf(_SC_CLK_TCK) * std::max(1u, std::thread::hardware_concurrency());
    static const QRegularExpression engine(QStringLiteral("^drm-engine-(?!capacity)[\\w-]+:\\s+(\\d+) ns$"), QRegularExpression::MultilineOption);
    static const QRegularExpression client(QStringLiteral("^drm-client-id:\\s+(\\d+)$"), QRegularExpression::MultilineOption);
    QStringList clients;
    for (const auto &pid : QDir(base).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Unsorted)) {
        if (!pid.at(0).isDigit())
            continue;
        const auto process = base + pid;
        const auto stat = text(process + QStringLiteral("/stat"));
        // The name stands in brackets and may hold anything, brackets too.
        const auto end = stat.lastIndexOf(u')');
        const auto fields = stat.mid(end + 2).split(u' ');
        if (end < 0 || fields.size() < 13)
            continue;
        std::pair<quint64, quint64> had{fields.at(11).toULongLong() + fields.at(12).toULongLong(), 0};
        // Only one's own processes can be asked for their graphics time.
        const auto files = process + QStringLiteral("/fd/");
        for (const auto &file : QDir(files).entryList(QDir::Files | QDir::System | QDir::NoDotAndDotDot, QDir::Unsorted)) {
            char target[24];
            const auto length = readlink(QFile::encodeName(files + file).constData(), target, sizeof target);
            if (length < 15 || !QByteArrayView(target, length).startsWith("/dev/dri/render"))
                continue;
            const auto info = text(process + QStringLiteral("/fdinfo/") + file);
            const auto id = client.match(info).captured(1);
            if (id.isEmpty() || clients.contains(id))
                continue;
            clients.append(id);
            for (auto times = engine.globalMatch(info); times.hasNext();)
                had.second += times.next().captured(1).toULongLong();
        }
        spent.insert(pid, had);
        const auto before = memory.spent.constFind(pid);
        if (before == memory.spent.cend() || seconds <= 0)
            continue;
        const double cpu = had.first > before->first ? 100.0 * (had.first - before->first) / ticks / seconds : 0;
        const double gpu = (had.second > before->second ? (had.second - before->second) / 1e7 / seconds : 0) + nvidia.value(pid);
        if (cpu < 0.05 && gpu < 0.05)
            continue;
        auto &load = loads[processApp(process, stat.section(u'(', 1).section(u')', 0, -2))];
        load.cpu += cpu;
        load.gpu += gpu;
        ++load.processes;
    }
    memory.spent = spent;
    memory.spentAt = now;
    QVariantList found;
    for (auto load = loads.cbegin(); load != loads.cend(); ++load)
        if (!load.key().isEmpty())
            found.append(QVariantMap{{"name", load.key()}, {"cpu", std::min(100.0, load->cpu)}, {"gpu", std::min(100.0, load->gpu)}, {"processes", load->processes}});
    std::sort(found.begin(), found.end(), [](const QVariant &a, const QVariant &b) {
        const auto weight = [](const QVariant &row) { return row.toMap().value(QStringLiteral("cpu")).toDouble() + row.toMap().value(QStringLiteral("gpu")).toDouble(); };
        return weight(a) > weight(b);
    });
    return found.mid(0, 6);
}

// One line of nvidia-smi, in the order asked for in readAll().
QVariantMap Sensors::nvidia(const QString &line)
{
    const auto fields = line.split(u',');
    if (fields.size() != 14)
        return {};
    QVariantMap card{{"name", fields.at(0).trimmed().remove(QStringLiteral("NVIDIA "))}, {"state", fields.at(1).trimmed()}};
    const char *names[] = {"temp", "memoryTemp", "margin", "load", "memoryUsed", "memoryTotal", "watts", "wattsLimit",
                           "mhz", "topMhz", "memoryMhz", "fan"};
    for (int i = 0; i < 12; ++i) {
        bool valid = false;
        double value = fields.at(i + 2).trimmed().toDouble(&valid);
        if (!valid)
            continue;
        if (i == 4 || i == 5)
            value *= 1024 * 1024;
        keep(card, QLatin1String(names[i]), value);
    }
    QVariantList temps;
    if (card.contains(QStringLiteral("temp"))) {
        QVariantMap row{{"name", QStringLiteral("core")}, {"value", card.value(QStringLiteral("temp"))}};
        // The driver tells how far away the point is where the card slows itself down.
        if (card.contains(QStringLiteral("margin")))
            row.insert(QStringLiteral("limit"), qRound(card.value(QStringLiteral("temp")).toDouble() + card.value(QStringLiteral("margin")).toDouble()));
        temps.append(row);
    }
    if (card.contains(QStringLiteral("memoryTemp")))
        temps.append(QVariantMap{{"name", QStringLiteral("mem")}, {"value", card.value(QStringLiteral("memoryTemp"))}});
    card.insert(QStringLiteral("temps"), temps);
    return card;
}

// Memory modules as udev knows them from the firmware.
QVariantList Sensors::modules(const QString &properties)
{
    QMap<int, QVariantMap> places;
    static const QRegularExpression row(QStringLiteral("MEMORY_DEVICE_(\\d+)_(SIZE|TYPE|CONFIGURED_SPEED_MTS|MANUFACTURER|PART_NUMBER|BANK_LOCATOR)=(.*)"));
    for (const auto &line : properties.split(u'\n')) {
        const auto match = row.match(line);
        if (match.hasMatch())
            places[match.captured(1).toInt()].insert(match.captured(2), match.captured(3).trimmed());
    }
    QVariantList found;
    for (const auto &slot : std::as_const(places)) {
        const double size = slot.value(QStringLiteral("SIZE")).toDouble();
        if (size <= 0) // An empty slot.
            continue;
        const auto known = [&slot](const char *key) {
            const auto value = slot.value(QLatin1String(key)).toString();
            return value == QLatin1String("Unknown") || value == QLatin1String("Not Specified") ? QString() : value;
        };
        found.append(QVariantMap{{"size", size}, {"type", known("TYPE")}, {"speed", slot.value(QStringLiteral("CONFIGURED_SPEED_MTS")).toInt()},
                                 {"model", (known("MANUFACTURER") + u' ' + known("PART_NUMBER")).trimmed()}, {"place", known("BANK_LOCATOR")}});
    }
    return found;
}

QVariantList Sensors::disks(const QString &root, Memory &memory, qint64 now)
{
    QVariantList found;
    const auto base = root + QStringLiteral("/sys/block/");
    static const QRegularExpression passing(QStringLiteral("^(loop|ram|zram|dm-|sr|md|fd|nbd)"));
    for (const auto &entry : folders(base)) {
        if (passing.match(entry).hasMatch())
            continue;
        const auto path = base + entry;
        const double size = number(path + QStringLiteral("/size")) * 512;
        if (size <= 0)
            continue;
        auto model = text(path + QStringLiteral("/device/model"));
        QVariantMap disk{{"id", entry}, {"model", model.isEmpty() ? entry : model.replace(u'_', u' ')}, {"size", size},
                         {"spinning", text(path + QStringLiteral("/queue/rotational")) == QLatin1String("1")},
                         {"removable", text(path + QStringLiteral("/removable")) == QLatin1String("1")},
                         {"device", QFileInfo(path + QStringLiteral("/device")).canonicalFilePath()}};
        const auto fields = text(path + QStringLiteral("/stat")).simplified().split(u' ');
        if (fields.size() >= 10) {
            const QList<quint64> counts{fields.at(2).toULongLong(), fields.at(6).toULongLong(), fields.at(9).toULongLong()};
            const auto before = memory.counters.value(QStringLiteral("disk:") + entry);
            memory.counters.insert(QStringLiteral("disk:") + entry, counts);
            const double passed = (now - memory.at) / 1000.0;
            if (before.size() == 3 && passed > 0 && counts.at(0) >= before.at(0) && counts.at(1) >= before.at(1) && counts.at(2) >= before.at(2)) {
                disk.insert(QStringLiteral("read"), (counts.at(0) - before.at(0)) * 512 / passed);
                disk.insert(QStringLiteral("write"), (counts.at(1) - before.at(1)) * 512 / passed);
                disk.insert(QStringLiteral("busy"), std::min(100.0, (counts.at(2) - before.at(2)) / 10.0 / passed));
            }
        }
        found.append(disk);
    }
    return found;
}

QVariantMap Sensors::wear(const QVariantMap &attributes)
{
    QVariantMap health;
    const std::pair<const char *, const char *> names[] = {{"percent_used", "worn"}, {"avail_spare", "spare"}, {"total_data_written", "written"},
        {"total_data_read", "readTotal"}, {"power_cycles", "cycles"}, {"unsafe_shutdowns", "unsafe"}, {"media_errors", "errors"}};
    for (const auto &[from, to] : names) {
        const auto value = attributes.value(QLatin1String(from));
        // A byte arrives as uchar, which toDouble() reads as a character.
        if (value.isValid())
            health.insert(QLatin1String(to), double(value.toULongLong()));
    }
    return health;
}

namespace {
// Which disk a mounted device lies on, also through encryption or volume groups.
QString diskOf(const QString &device, const QStringList &disks)
{
    auto name = QFileInfo(QFileInfo(device).canonicalFilePath()).fileName();
    for (int depth = 0; depth < 4 && name.startsWith(QLatin1String("dm-")); ++depth) {
        const auto below = folders(QStringLiteral("/sys/block/") + name + QStringLiteral("/slaves"));
        if (below.isEmpty())
            break;
        name = below.first();
    }
    for (const auto &disk : disks)
        if (name == disk || QFileInfo::exists(QStringLiteral("/sys/block/") + disk + u'/' + name))
            return disk;
    return {};
}

QVariantMap askHealth()
{
    QVariantMap found;
    auto bus = QDBusConnection::systemBus();
    const auto service = QStringLiteral("org.freedesktop.UDisks2");
    const auto call = [&](const QString &path, const QString &interface, const QString &method, const QVariantList &arguments) {
        auto message = QDBusMessage::createMethodCall(service, path, interface, method);
        message.setArguments(arguments);
        message.setInteractiveAuthorizationAllowed(false);
        return bus.call(message, QDBus::Block, 2500);
    };
    // Block devices of NVMe do not always name their drive, but a drive's name ends with its serial number.
    const auto base = QStringLiteral("/org/freedesktop/UDisks2/drives");
    const auto listing = call(base, QStringLiteral("org.freedesktop.DBus.Introspectable"), QStringLiteral("Introspect"), {});
    if (listing.type() != QDBusMessage::ReplyMessage || listing.arguments().isEmpty())
        return found;
    QStringList drives;
    static const QRegularExpression node(QStringLiteral("<node name=\"([^\"/]+)\""));
    for (auto names = node.globalMatch(listing.arguments().first().toString()); names.hasNext();)
        drives.append(names.next().captured(1));
    for (const auto &disk : folders(QStringLiteral("/sys/block"), {QStringLiteral("nvme*")})) {
        static const QRegularExpression odd(QStringLiteral("[^A-Za-z0-9]"));
        const auto serial = text(QStringLiteral("/sys/block/%1/device/serial").arg(disk)).replace(odd, QStringLiteral("_"));
        const auto drive = std::find_if(drives.cbegin(), drives.cend(), [&serial](const QString &name) { return name.endsWith(u'_' + serial); });
        if (serial.isEmpty() || drive == drives.cend())
            continue;
        const auto path = base + u'/' + *drive;
        const auto controller = QStringLiteral("org.freedesktop.UDisks2.NVMe.Controller");
        const auto reply = call(path, controller, QStringLiteral("SmartGetAttributes"), {QVariantMap()});
        if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
            continue;
        auto health = Sensors::wear(qdbus_cast<QVariantMap>(reply.arguments().first()));
        const auto hours = call(path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"), {controller, QStringLiteral("SmartPowerOnHours")});
        if (hours.type() == QDBusMessage::ReplyMessage && !hours.arguments().isEmpty())
            health.insert(QStringLiteral("hours"), qvariant_cast<QDBusVariant>(hours.arguments().first()).variant().toDouble());
        found.insert(disk, health);
    }
    return found;
}
}

QVariantMap Sensors::readAll(Memory &memory)
{
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    auto cpu = processor({}, memory, now);
    const auto found = chips({});
    QVariantList others, fans, moduleHeat;
    QHash<QString, QVariantList> byDevice;
    for (const auto &entry : found) {
        const auto chip = entry.toMap();
        const auto name = chip.value(QStringLiteral("chip")).toString();
        const auto temps = chip.value(QStringLiteral("temps")).toList();
        for (const auto &fan : chip.value(QStringLiteral("fans")).toList())
            if (name != QLatin1String("amdgpu"))
                fans.append(fan);
        if (temps.isEmpty())
            continue;
        if (name == QLatin1String("coretemp") || name == QLatin1String("k10temp") || name == QLatin1String("zenpower") || name == QLatin1String("cpu_thermal")) {
            cpu.insert(QStringLiteral("temps"), cpu.value(QStringLiteral("temps")).toList() + temps);
            // The first one is the whole chip; the rest are cores and dies.
            if (!cpu.contains(QStringLiteral("temp")))
                cpu.insert(QStringLiteral("temp"), temps.first().toMap().value(QStringLiteral("value")));
        } else if (name == QLatin1String("spd5118") || name == QLatin1String("jc42")) {
            moduleHeat.append(QVariantMap{{"device", chip.value(QStringLiteral("device"))}, {"heat", temps.first()}});
        } else if (name == QLatin1String("nvme") || name == QLatin1String("drivetemp")) {
            byDevice.insert(chip.value(QStringLiteral("device")).toString(), temps);
        } else if (name != QLatin1String("amdgpu") && name != QLatin1String("nouveau") && name != QLatin1String("i915") && name != QLatin1String("xe")) {
            for (const auto &temp : temps) {
                auto row = temp.toMap();
                row.insert(QStringLiteral("chip"), name);
                others.append(row);
            }
        }
    }

    auto graphics = cards({}, memory.cpuName);
    // Asking a sleeping card would wake it and cost battery.
    QStringList awake;
    const auto driver = QStringLiteral("/sys/bus/pci/drivers/nvidia/");
    for (const auto &device : folders(driver, {QStringLiteral("0*")})) {
        if (text(driver + device + QStringLiteral("/power/runtime_status")) == QLatin1String("suspended")) {
            static const QRegularExpression model(QStringLiteral("Model:\\s*(?:NVIDIA )?(.+)"));
            const auto name = model.match(text(QStringLiteral("/proc/driver/nvidia/gpus/%1/information").arg(device))).captured(1).trimmed();
            graphics.prepend(QVariantMap{{"name", name.isEmpty() ? QStringLiteral("NVIDIA") : name}, {"asleep", true}});
        } else {
            awake.append(device);
        }
    }
    QHash<QString, double> shares;
    if (!awake.isEmpty()) {
        const auto lines = run(QStringLiteral("nvidia-smi"), {QStringLiteral("--id=") + awake.join(u','),
            QStringLiteral("--query-gpu=name,pstate,temperature.gpu,temperature.memory,temperature.gpu.tlimit,utilization.gpu,memory.used,memory.total,"
                           "power.draw,power.limit,clocks.gr,clocks.max.gr,clocks.mem,fan.speed"), QStringLiteral("--format=csv,noheader,nounits")});
        shares = nvidiaShares(run(QStringLiteral("nvidia-smi"), {QStringLiteral("pmon"), QStringLiteral("-c"), QStringLiteral("1"), QStringLiteral("-s"), QStringLiteral("u")}));
        QVariantList own;
        for (const auto &line : lines.split(u'\n', Qt::SkipEmptyParts))
            if (const auto card = nvidia(line); !card.isEmpty())
                own.append(card);
        graphics = own + graphics;
    }

    if (!memory.sticksKnown) {
        memory.sticksKnown = true;
        memory.sticks = modules(run(QStringLiteral("udevadm"), {QStringLiteral("info"), QStringLiteral("--query=property"), QStringLiteral("--path=/sys/class/dmi/id")}));
    }
    // The sensors sit on the modules in the order of the places.
    std::sort(moduleHeat.begin(), moduleHeat.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("device")).toString() < b.toMap().value(QStringLiteral("device")).toString();
    });
    auto sticks = memory.sticks;
    if (sticks.size() != moduleHeat.size() && !moduleHeat.isEmpty())
        sticks = QVariantList(moduleHeat.size(), QVariantMap());
    for (int i = 0; i < moduleHeat.size(); ++i) {
        auto stick = sticks.at(i).toMap();
        const auto heat = moduleHeat.at(i).toMap().value(QStringLiteral("heat")).toMap();
        stick.insert(QStringLiteral("temp"), heat.value(QStringLiteral("value")));
        if (heat.contains(QStringLiteral("limit")))
            stick.insert(QStringLiteral("limit"), heat.value(QStringLiteral("limit")));
        sticks[i] = stick;
    }
    QVariantMap ram{{"sticks", sticks}};
    static const QRegularExpression amount(QStringLiteral("^(\\w+):\\s+(\\d+) kB$"), QRegularExpression::MultilineOption);
    QHash<QString, double> bytes;
    for (auto rows = amount.globalMatch(text(QStringLiteral("/proc/meminfo"))); rows.hasNext();) {
        const auto row = rows.next();
        bytes.insert(row.captured(1), row.captured(2).toDouble() * 1024);
    }
    ram.insert(QVariantMap{{"total", bytes.value("MemTotal")}, {"available", bytes.value("MemAvailable")}, {"free", bytes.value("MemFree")},
                           {"cached", bytes.value("Cached") + bytes.value("Buffers") + bytes.value("SReclaimable")},
                           {"used", bytes.value("MemTotal") - bytes.value("MemAvailable")},
                           {"swapTotal", bytes.value("SwapTotal")}, {"swapUsed", bytes.value("SwapTotal") - bytes.value("SwapFree")}});

    auto drives = disks({}, memory, now);
    if (memory.healthAt == 0 || now - memory.healthAt > 60000) {
        memory.healthAt = now;
        memory.health = askHealth();
    }
    QStringList names;
    for (const auto &drive : std::as_const(drives))
        names.append(drive.toMap().value(QStringLiteral("id")).toString());
    QHash<QString, QVariantList> volumes;
    QStringList seen;
    auto mounted = QStorageInfo::mountedVolumes();
    // One entry for each file system, under its shortest name: "/" rather than "/var/log".
    std::sort(mounted.begin(), mounted.end(), [](const QStorageInfo &a, const QStorageInfo &b) { return a.rootPath().size() < b.rootPath().size(); });
    for (const auto &volume : std::as_const(mounted)) {
        const auto device = QString::fromUtf8(volume.device());
        if (!device.startsWith(QLatin1String("/dev/")) || seen.contains(device) || !volume.isReady() || volume.bytesTotal() <= 0)
            continue;
        seen.append(device);
        volumes[diskOf(device, names)].append(QVariantMap{{"path", volume.rootPath()}, {"kind", QString::fromUtf8(volume.fileSystemType())},
            {"total", double(volume.bytesTotal())}, {"free", double(volume.bytesAvailable())}});
    }
    for (auto &entry : drives) {
        auto drive = entry.toMap();
        const auto id = drive.value(QStringLiteral("id")).toString();
        const auto temps = byDevice.value(drive.take(QStringLiteral("device")).toString());
        drive.insert(QStringLiteral("temps"), temps);
        // The combined value is the one the maker's limit belongs to.
        if (!temps.isEmpty()) {
            drive.insert(QStringLiteral("temp"), temps.first().toMap().value(QStringLiteral("value")));
            if (temps.first().toMap().contains(QStringLiteral("limit")))
                drive.insert(QStringLiteral("limit"), temps.first().toMap().value(QStringLiteral("limit")));
        }
        drive.insert(QStringLiteral("volumes"), volumes.value(id));
        drive.insert(QStringLiteral("health"), memory.health.value(id));
        entry = drive;
    }
    memory.at = now;
    return {{"cpu", cpu}, {"gpus", graphics}, {"memory", ram}, {"disks", drives}, {"fans", fans}, {"others", others}, {"heaviest", heaviest({}, memory, now, shares)}, {"at", now}};
}

Sensors::Sensors(bool live, QObject *parent)
    : QObject(parent)
    , m_live(live)
{
    m_timer.setInterval(2000);
    connect(&m_timer, &QTimer::timeout, this, &Sensors::look);
}

void Sensors::watch(bool wanted)
{
    m_watchers = std::max(0, m_watchers + (wanted ? 1 : -1));
    if (!m_live || m_watchers == 0) {
        m_timer.stop();
    } else if (!m_timer.isActive()) {
        look();
        // Speeds and loads need two looks; the second comes soon.
        QTimer::singleShot(500, this, [this] { if (m_timer.isActive()) look(); });
        m_timer.start();
    }
}

void Sensors::look()
{
    if (m_busy)
        return;
    m_busy = true;
    // The thread keeps the memory alive by itself, should Prizma end in the meantime.
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher] {
        watcher->deleteLater();
        m_busy = false;
        m_readings = watcher->result();
        Q_EMIT readingsChanged();
    });
    watcher->setFuture(QtConcurrent::run([memory = m_memory] { return readAll(*memory); }));
}

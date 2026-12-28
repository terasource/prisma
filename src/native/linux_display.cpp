#include "linux_display.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLocalSocket>
#include <QMutex>
#include <QProcess>
#include <QRegularExpression>
#include <sys/socket.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <optional>
#include <algorithm>

namespace LinuxDisplay {
namespace {
const QString classRoot = QStringLiteral("/sys/class");
const QString logind = QStringLiteral("org.freedesktop.login1");
const QString sessionInterface = QStringLiteral("org.freedesktop.login1.Session");

QByteArray fileValue(const QString &path, int max = 128)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {};
    auto data = file.read(max + 1);
    return data.size() <= max ? data.trimmed() : QByteArray();
}
std::optional<unsigned> number(const QByteArray &value, unsigned maximum = 10000000)
{
    static const QRegularExpression decimal(QStringLiteral("^[0-9]{1,9}$"));
    if (!decimal.match(QString::fromLatin1(value)).hasMatch()) return {};
    bool ok = false;
    const auto n = value.toUInt(&ok);
    return ok && n <= maximum ? std::optional<unsigned>(n) : std::nullopt;
}
QString identity(const QString &path)
{
    const auto canonical = QFileInfo(path).canonicalFilePath();
    struct stat info{};
    if (canonical.isEmpty() || ::stat(QFile::encodeName(canonical).constData(), &info)) return {};
    return canonical + ':' + QString::number(qulonglong(info.st_dev)) + ':' + QString::number(qulonglong(info.st_ino));
}
QString opaque(const QString &value) {
    return QString::fromLatin1(QCryptographicHash::hash(value.toUtf8(), QCryptographicHash::Sha256).toHex());
}
bool safeName(const QString &name) {
    static const QRegularExpression pattern(QStringLiteral("^[A-Za-z0-9_.:-]{1,128}$"));
    return name != u"." && name != u".." && pattern.match(name).hasMatch();
}
struct Backlight { QString name, id; unsigned value = 0, maximum = 0; };
std::optional<Backlight> findBacklight(const QString &root)
{
    const QDir connectors(root + "/drm"), backlights(root + "/backlight");
    QStringList internal;
    static const QRegularExpression panel(QStringLiteral("^card[0-9]+-(eDP|LVDS|DSI)-[0-9]+$"));
    for (const auto &name : connectors.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (panel.match(name).hasMatch() && fileValue(connectors.filePath(name + "/status")) == "connected")
            internal.append(name);
    }
    // Firmware backlight controllers may not be children of the DRM connector.
    // Only a single connected internal panel and a single actual kernel
    // backlight justify the singleton route. Never guess between alternatives.
    const auto names = backlights.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    if (internal.size() != 1 || names.size() != 1 || !safeName(names.first())) return {};
    const auto name = names.first(), path = backlights.filePath(name);
    const auto type = fileValue(path + "/type");
    if (type != "firmware" && type != "platform" && type != "raw") return {};
    const auto maximum = number(fileValue(path + "/max_brightness"));
    const auto requested = number(fileValue(path + "/brightness"));
    const auto actual = number(fileValue(path + "/actual_brightness"));
    if (!maximum || *maximum < 2 || !requested || *requested > *maximum || (actual && *actual > *maximum)) return {};
    const auto connector = identity(connectors.filePath(internal.first()));
    const auto device = identity(path);
    const auto attribute = identity(path + "/brightness");
    if (connector.isEmpty() || device.isEmpty() || attribute.isEmpty()) return {};
    if (root == classRoot && (!QFileInfo(path).canonicalFilePath().startsWith(u"/sys/devices/")
        || !QFileInfo(connectors.filePath(internal.first())).canonicalFilePath().startsWith(u"/sys/devices/"))) return {};
    const auto id = opaque(connector + '|' + device + '|' + attribute + '|' + QString::number(*maximum));
    return Backlight{name, id, actual.value_or(*requested), *maximum};
}
int percent(const Backlight &backlight) {
    return int((quint64(backlight.value) * 100 + backlight.maximum / 2) / backlight.maximum);
}
QDBusMessage call(const QDBusConnection &bus, const QString &service, const QString &path,
    const QString &interface, const QString &method, const QVariantList &args = {})
{
    if (!bus.isConnected()) return {};
    auto message = QDBusMessage::createMethodCall(service, path, interface, method);
    message.setAutoStartService(false);
    message.setArguments(args);
    return bus.call(message, QDBus::Block, 250);
}
struct Session { QString owner, path, type; };
std::optional<Session> activeSession()
{
    const auto bus = QDBusConnection::systemBus();
    const QDBusReply<QString> owner = call(bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
        "org.freedesktop.DBus", "GetNameOwner", {logind});
    if (!owner.isValid() || !owner.value().startsWith(u':')) return {};
    const QDBusReply<QDBusObjectPath> session = call(bus, owner.value(), "/org/freedesktop/login1",
        "org.freedesktop.login1.Manager", "GetSessionByPID", {uint(QCoreApplication::applicationPid())});
    if (!session.isValid() || !session.value().path().startsWith(u"/org/freedesktop/login1/session/")) return {};
    const QDBusReply<QVariantMap> props = call(bus, owner.value(), session.value().path(),
        "org.freedesktop.DBus.Properties", "GetAll", {sessionInterface});
    if (!props.isValid()) return {};
    const auto values = props.value();
    const auto active = values.value("Active"), remote = values.value("Remote"), locked = values.value("LockedHint");
    const auto type = values.value("Type").toString();
    QString seat;
    if (values.value("Seat").canConvert<QDBusArgument>()) {
        const auto arg = values.value("Seat").value<QDBusArgument>();
        QDBusObjectPath seatPath;
        arg.beginStructure(); arg >> seat >> seatPath; arg.endStructure();
    }
    if (active.metaType().id() != QMetaType::Bool || !active.toBool()
        || remote.metaType().id() != QMetaType::Bool || remote.toBool()
        || locked.metaType().id() != QMetaType::Bool || locked.toBool() || seat != u"seat0"
        || (type != u"wayland" && type != u"x11")) return {};
    return Session{owner.value(), session.value().path(), type};
}

// The socket transport is independent of the compositor window-control socket.
// Require the same private instance directory and lock display, and the actual
// running, system-owned hyprsunset executable. No external config is changed.
bool privateDirectory(const QString &path)
{
    struct stat st{};
    return QFileInfo(path).canonicalFilePath() == path
        && ::lstat(QFile::encodeName(path).constData(), &st) == 0 && S_ISDIR(st.st_mode)
        && st.st_uid == ::getuid() && !(st.st_mode & 0022);
}
QString sunsetSocket(QString *sessionEpoch = nullptr)
{
    const auto runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    const auto instance = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    const auto display = qEnvironmentVariable("WAYLAND_DISPLAY");
    static const QRegularExpression signature(QStringLiteral("^[A-Za-z0-9_-]{1,96}$"));
    static const QRegularExpression wayland(QStringLiteral("^wayland-[A-Za-z0-9_-]{1,48}$"));
    if (!signature.match(instance).hasMatch() || !wayland.match(display).hasMatch()
        || !QDir::isAbsolutePath(runtime) || !privateDirectory(runtime)) return {};
    const auto base = runtime + "/hypr", dir = base + '/' + instance;
    if (!privateDirectory(base) || !privateDirectory(dir)) return {};
    const auto lock = dir + "/hyprland.lock";
    struct stat st{};
    if (::lstat(QFile::encodeName(lock).constData(), &st) || !S_ISREG(st.st_mode)
        || st.st_uid != ::getuid() || (st.st_mode & 0022) || st.st_size <= 0 || st.st_size > 256) return {};
    // Pin the lock file and exact compositor process lifetime, not just the
    // textual signature. The caller also probes the authenticated compositor.
    const int lockFd = ::open(QFile::encodeName(lock).constData(), O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (lockFd < 0) return {};
    struct stat opened{};
    char buffer[257]{};
    const bool exact = !::fstat(lockFd, &opened) && opened.st_dev == st.st_dev && opened.st_ino == st.st_ino
        && opened.st_size == st.st_size;
    const auto n = exact ? ::read(lockFd, buffer, sizeof(buffer)) : -1;
    ::close(lockFd);
    if (n != st.st_size) return {};
    const auto lines = QByteArray(buffer, n).trimmed().split('\n');
    if (lines.size() != 2 || !number(lines.first(), 2147483647) || QString::fromUtf8(lines.last()) != display) return {};
    const auto process = identity("/proc/" + QString::fromLatin1(lines.first()));
    const auto lockIdentity = identity(lock);
    if (process.isEmpty() || lockIdentity.isEmpty()) return {};
    if (sessionEpoch) *sessionEpoch = opaque(process + '|' + lockIdentity + '|' + display);
    const auto socket = dir + "/.hyprsunset.sock";
    if (::lstat(QFile::encodeName(socket).constData(), &st) || !S_ISSOCK(st.st_mode) || st.st_uid != ::getuid()) return {};
    return socket;
}
QString executableStamp(const QString &path)
{
    struct stat info{};
    if (::stat(QFile::encodeName(path).constData(), &info) || !S_ISREG(info.st_mode)
        || info.st_uid != 0 || (info.st_mode & 0022)) return {};
    return QString::number(qulonglong(info.st_dev)) + ':' + QString::number(qulonglong(info.st_ino))
        + ':' + QString::number(qlonglong(info.st_size))
        + ':' + QString::number(qlonglong(info.st_mtim.tv_sec)) + ':' + QString::number(qlonglong(info.st_mtim.tv_nsec))
        + ':' + QString::number(qlonglong(info.st_ctim.tv_sec)) + ':' + QString::number(qlonglong(info.st_ctim.tv_nsec));
}
QString verifiedVersion(const QString &executable, const QString &binary)
{
    // v0.4.0 is the first reviewed IPC generation with side-effect-free
    // "identity get"; older versions interpreted that command as a setter!
    static QMutex mutex;
    static QString cachedIdentity, cachedVersion;
    QMutexLocker lock(&mutex);
    if (binary.isEmpty() || executableStamp(executable) != binary) return {};
    if (cachedIdentity == binary) return cachedVersion;
    QProcess proc;
    proc.start(executable, {"--version"});
    if (!proc.waitForFinished(200)) { proc.kill(); proc.waitForFinished(50); return {}; }
    if (proc.exitStatus() != QProcess::NormalExit || proc.exitCode() != 0) return {};
    const auto output = QString::fromUtf8(proc.readAllStandardOutput()).trimmed();
    if (executableStamp(executable) != binary) return {};
    cachedIdentity = binary;
    // Exact upstream v0.4.0 source was audited; future versions require review.
    cachedVersion = output == u"hyprsunset v0.4.0" ? output : QString();
    return cachedVersion;
}

struct DdcRoute {
    QString name, id;
    unsigned bus = 0;
    QByteArray baseEdid;
};

// An exact, checksummed DRM EDID is required. File sizes of sysfs EDID
// attributes can be zero despite readable bytes; never infer from stat size.
QByteArray readEdid(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {};
    const auto bytes = file.read(513);
    if (bytes.size() < 128 || bytes.size() > 512 || bytes.size() % 128
        || bytes.left(8) != QByteArray::fromHex("00ffffffffffff00")
        || uchar(bytes.at(126)) != bytes.size() / 128 - 1) return {};
    for (qsizetype offset = 0; offset < bytes.size(); offset += 128) {
        unsigned sum = 0;
        for (qsizetype i = offset; i < offset + 128; ++i) sum += uchar(bytes.at(i));
        if (sum % 256) return {};
    }
    return bytes;
}

QList<DdcRoute> ddcRoutes(const QString &root, const Detail::DdcDevice &device)
{
    if (!device) return {};
    const QDir drm(root + "/drm");
    static const QRegularExpression connectorPattern(QStringLiteral("^card[0-9]+-(DP|HDMI-A|HDMI-B|DVI-D|DVI-I|VGA)-[0-9]+$"));
    static const QRegularExpression busPattern(QStringLiteral("^i2c-([0-9]{1,6})$"));
    QHash<unsigned, int> busCounts;
    QHash<QByteArray, int> edidCounts;
    QList<DdcRoute> candidates;
    for (const auto &name : drm.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const auto connector = drm.filePath(name);
        if (fileValue(connector + "/status") != "connected") continue;
        const auto edid = readEdid(connector + "/edid");
        if (!edid.isEmpty()) ++edidCounts[edid.left(128)];
        const QFileInfo link(connector + "/ddc");
        if (!link.isSymLink()) continue;
        const auto target = link.canonicalFilePath();
        const auto match = busPattern.match(QFileInfo(target).fileName());
        if (!match.hasMatch() || !QFileInfo(target).isDir() || (root == classRoot && !target.startsWith(u"/sys/devices/")))
            continue;
        bool valid = false;
        const auto bus = match.captured(1).toUInt(&valid);
        if (!valid) continue;
        // Include non-eligible (internal/MST) outputs when counting ambiguity.
        ++busCounts[bus];
        if (!connectorPattern.match(name).hasMatch() || edid.isEmpty()) continue;
        const auto connectorId = identity(connector);
        const auto busId = identity(target);
        const auto devId = device(bus);
        if (connectorId.isEmpty() || busId.isEmpty() || devId.isEmpty()) continue;
        candidates.append({name, opaque(connectorId + '|' + busId + '|' + devId + '|'
            + QString::fromLatin1(edid.toHex())), bus, edid.left(128)});
    }
    candidates.removeIf([&](const DdcRoute &route) {
        return busCounts.value(route.bus) != 1 || edidCounts.value(route.baseEdid) != 1;
    });
    return candidates;
}
struct DdcLevel { unsigned value, maximum; };
QStringList ddcSelector(const DdcRoute &route)
{
    // Both conditions must match (official ddcutil >=2.2.4 behavior).
    // Never use display number or a guessed bus. The base EDID is only passed
    // to the local native CLI, not published to QML, logs or settings.
    return {"--noconfig", "--bus", QString::number(route.bus), "--edid", QString::fromLatin1(route.baseEdid.toHex())};
}
std::optional<DdcLevel> readDdc(const DdcRoute &route, const Detail::DdcRequest &request)
{
    if (!request) return {};
    auto args = ddcSelector(route);
    args << "--terse" << "getvcp" << "10";
    const auto result = request(args);
    if (!result || result->size() > 128) return {};
    static const QRegularExpression format(QStringLiteral("^VCP 10 C ([0-9]{1,5}) ([0-9]{1,5})$"));
    const auto match = format.match(QString::fromLatin1(result->trimmed()));
    if (!match.hasMatch()) return {};
    const auto maximum = number(match.captured(2).toLatin1(), 65535);
    const auto value = number(match.captured(1).toLatin1(), 65535);
    if (!maximum || *maximum < 2 || !value || *value > *maximum) return {};
    return DdcLevel{*value, *maximum};
}
QString ddcId(const DdcRoute &route, const DdcLevel &level)
{
    return opaque(route.id + '|' + QString::number(level.maximum));
}

QString ddcDevice(unsigned bus)
{
    const auto path = QStringLiteral("/dev/i2c-") + QString::number(bus);
    const auto encoded = QFile::encodeName(path);
    struct stat st{};
    if (::lstat(encoded.constData(), &st) || !S_ISCHR(st.st_mode) || ::access(encoded.constData(), R_OK | W_OK))
        return {};
    return identity(path) + ':' + QString::number(qulonglong(st.st_rdev));
}

const QString ddcBinary = QStringLiteral("/usr/bin/ddcutil");
std::optional<QByteArray> runDdc(const QStringList &args, int timeout, const QString &reviewed = {})
{
    const auto before = executableStamp(ddcBinary);
    if (before.isEmpty() || (!reviewed.isEmpty() && before != reviewed)) return {};
    QProcess process;
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert("LC_ALL", "C");
    process.setProcessEnvironment(env);
    process.setStandardErrorFile(QProcess::nullDevice());
    process.start(ddcBinary, args, QIODevice::ReadOnly);
    if (!process.waitForFinished(timeout)) { process.kill(); process.waitForFinished(50); return {}; }
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() || executableStamp(ddcBinary) != before)
        return {};
    const auto output = process.readAllStandardOutput();
    return output.size() <= 4096 ? std::optional<QByteArray>(output.trimmed()) : std::nullopt;
}
QString reviewedDdc()
{
    static QMutex mutex;
    static QString stamp;
    static bool supported = false;
    const auto binary = executableStamp(ddcBinary);
    if (binary.isEmpty()) return {};
    QMutexLocker lock(&mutex);
    if (stamp == binary) return supported ? binary : QString();
    const auto result = runDdc({"--noconfig", "--version"}, 300, binary);
    if (!result) return {};
    const auto line = result->split('\n').value(0).trimmed();
    // Dual selectors first became conjunctive in v2.2.4. These release
    // generations are documented; unknown binary versions are not guessed.
    supported = line == "ddcutil 2.2.4" || line == "ddcutil 3.0.2";
    stamp = binary;
    return supported ? binary : QString();
}

class Sunset {
public:
    Sunset()
    {
        path = sunsetSocket(&sessionEpoch);
        if (path.isEmpty()) return;
        socketIdentity = identity(path);
        if (socketIdentity.isEmpty()) return;
        socket.connectToServer(path);
        if (!socket.waitForConnected(150)) return;
        struct ucred peer{};
        socklen_t size = sizeof(peer);
        if (::getsockopt(int(socket.socketDescriptor()), SOL_SOCKET, SO_PEERCRED, &peer, &size)
            || size != sizeof(peer) || peer.uid != ::getuid() || peer.pid <= 0) return;
        const auto peerPath = "/proc/" + QString::number(peer.pid);
        const auto peerExe = peerPath + "/exe";
        const auto exe = QFileInfo(peerExe).canonicalFilePath();
        // Only use a normal package-installed binary; a user-owned shim must
        // not be run to claim a protocol version or receive display commands.
        const auto binary = executableStamp(exe);
        const auto peerProcess = identity(peerPath);
        if (exe != u"/usr/bin/hyprsunset" || binary.isEmpty() || executableStamp(peerExe) != binary
            || peerProcess.isEmpty()) return;
        const auto version = verifiedVersion(exe, binary);
        QString currentEpoch;
        if (version.isEmpty() || sunsetSocket(&currentEpoch) != path || currentEpoch != sessionEpoch
            || identity(path) != socketIdentity || identity(peerPath) != peerProcess
            || executableStamp(peerExe) != binary) return;
        id = opaque(socketIdentity + '|' + sessionEpoch + '|' + peerProcess + '|' + binary + '|' + version);
    }
    QByteArray request(const QByteArray &command)
    {
        QString currentEpoch;
        if (id.isEmpty() || sunsetSocket(&currentEpoch) != path || currentEpoch != sessionEpoch
            || identity(path) != socketIdentity || socket.state() != QLocalSocket::ConnectedState
            || socket.bytesAvailable() || socket.write(command) != command.size()) return {};
        socket.flush();
        if (socket.bytesToWrite() && !socket.waitForBytesWritten(150)) return {};
        if (!socket.bytesAvailable() && !socket.waitForReadyRead(150)) return {};
        auto reply = socket.readAll();
        // IPC has no delimiter. Replies here are tiny numeric/boolean tokens.
        if (socket.waitForReadyRead(10)) reply += socket.readAll();
        return reply.size() <= 64 ? reply.trimmed() : QByteArray();
    }
    QLocalSocket socket;
    QString id, path, socketIdentity, sessionEpoch;
};
}

namespace Detail {
QVariantList backlights(const QString &root)
{
    const auto found = findBacklight(root);
    if (!found) return {};
    return {QVariantMap{{"id", found->id}, {"label", found->name}, {"internal", true},
        {"value", percent(*found)}, {"method", QStringLiteral("Hardware")}}};
}
bool applyBacklight(const QString &root, const QVariantMap &expected, const BacklightWriter &writer)
{
    const auto found = findBacklight(root);
    bool valid = false;
    const auto desired = expected.value("value").toInt(&valid);
    if (!found || found->id != expected.value("id").toString() || !valid || desired < 1 || desired > 100 || !writer)
        return false;
    const auto raw = unsigned(qMax<quint64>(1, (quint64(desired) * found->maximum + 50) / 100));
    return writer(found->name, raw);
}


QVariantList ddcDisplays(const QString &root, const DdcDevice &device, const DdcRequest &request)
{
    QVariantList result;
    // Limit work per visible refresh. No detect scan, USB probing or guessed
    // I2C candidates. Ambiguous routes never get a device command.
    const auto routes = ddcRoutes(root, device);
    for (const auto &route : routes.mid(0, 2)) {
        const auto level = readDdc(route, request);
        if (!level) continue;
        const auto fresh = ddcRoutes(root, device);
        if (std::none_of(fresh.cbegin(), fresh.cend(), [&](const DdcRoute &item) { return item.id == route.id; }))
            continue;
        result.append(QVariantMap{{"id", ddcId(route, *level)}, {"ddcRoute", route.id},
            {"label", route.name}, {"method", QStringLiteral("DDC/CI")},
            {"value", int((quint64(level->value) * 100 + level->maximum / 2) / level->maximum)}});
    }
    return result;
}
bool applyDdc(const QString &root, const QVariantMap &expected, const DdcDevice &device, const DdcRequest &request)
{
    bool valid = false;
    const auto desired = expected.value("value").toInt(&valid);
    if (!valid || desired < 1 || desired > 100 || !request) return false;
    const auto expectedRoute = expected.value("ddcRoute").toString();
    const auto routes = ddcRoutes(root, device);
    const auto match = std::find_if(routes.cbegin(), routes.cend(), [&](const DdcRoute &item) { return item.id == expectedRoute; });
    if (match == routes.cend()) return false;
    const auto route = *match;
    const auto level = readDdc(route, request);
    if (!level || expected.value("id").toString() != ddcId(route, *level)) return false;
    const auto fresh = ddcRoutes(root, device);
    if (std::none_of(fresh.cbegin(), fresh.cend(), [&](const DdcRoute &item) { return item.id == route.id; }))
        return false;
    const auto raw = unsigned(qMax<quint64>(1, (quint64(desired) * level->maximum + 50) / 100));
    auto args = ddcSelector(route);
    args << "--verify" << "setvcp" << "10" << QString::number(raw);
    // A write acknowledgment is not proof: reread the same exact monitor.
    if (!request(args)) return false;
    const auto confirmed = readDdc(route, request);
    const auto finalRoutes = ddcRoutes(root, device);
    return confirmed && confirmed->maximum == level->maximum && confirmed->value == raw
        && std::any_of(finalRoutes.cbegin(), finalRoutes.cend(), [&](const DdcRoute &item) { return item.id == route.id; });
}

QVariantMap readNight(const QString &identity, const NightRequest &request)
{
    if (identity.isEmpty() || !request) return {};
    const auto state = request("identity get");
    if (state != "true" && state != "false") return {};
    const auto temperature = number(request("temperature"), 20000);
    if (!temperature || *temperature < 1000) return {};
    return {{"identity", identity}, {"available", true}, {"enabled", state == "false"},
        {"temperature", *temperature}, {"warmth", qBound(1, int((6500 - qint64(*temperature)) * 100 / 4000), 100)}};
}
QVariantMap applyNight(const QVariantMap &expected, const QString &identity, bool enabled, int warmth, const NightRequest &request)
{
    if (identity.isEmpty() || expected.value("identity").toString() != identity || !expected.value("available").toBool()
        || warmth < 1 || warmth > 100) return {};
    const auto actual = readNight(identity, request);
    if (actual.isEmpty() || actual.value("enabled") != expected.value("enabled")
        || actual.value("temperature") != expected.value("temperature")) return {};
    const auto kelvin = 6500 - warmth * 40;
    const auto command = enabled ? QByteArray("temperature ") + QByteArray::number(kelvin) : QByteArray("identity");
    if (request(command) != "ok") return {};
    const auto confirmed = readNight(identity, request);
    return !confirmed.isEmpty() && confirmed.value("enabled").toBool() == enabled
        && (!enabled || confirmed.value("temperature").toInt() == kelvin) ? confirmed : QVariantMap();
}
}

QVariantList displays()
{
    if (!activeSession()) return {};
    auto rows = Detail::backlights(classRoot);
    const auto ddc = reviewedDdc();
    if (!ddc.isEmpty()) rows.append(Detail::ddcDisplays(classRoot, ddcDevice,
        [ddc](const QStringList &args) { return runDdc(args, 1100, ddc); }));
    return rows;
}
bool setBrightness(const QVariantMap &expected)
{
    const auto session = activeSession();
    if (!session) return false;
    if (expected.value("method").toString() == u"DDC/CI") {
        const auto ddc = reviewedDdc();
        if (ddc.isEmpty()) return false;
        return Detail::applyDdc(classRoot, expected, ddcDevice, [session, ddc, expected](const QStringList &args) {
            if (args.contains("setvcp")) {
                const auto current = activeSession();
                if (!current || current->owner != session->owner || current->path != session->path)
                    return std::optional<QByteArray>();
                const auto routes = ddcRoutes(classRoot, ddcDevice);
                const auto id = expected.value("ddcRoute").toString();
                if (std::none_of(routes.cbegin(), routes.cend(), [&](const DdcRoute &route) {
                    return route.id == id && args.value(args.indexOf("--bus") + 1) == QString::number(route.bus)
                        && args.value(args.indexOf("--edid") + 1) == QString::fromLatin1(route.baseEdid.toHex());
                })) return std::optional<QByteArray>();
            }
            return runDdc(args, 1400, ddc);
        });
    }
    return Detail::applyBacklight(classRoot, expected, [&](const QString &name, unsigned raw) {
        const auto message = call(QDBusConnection::systemBus(), session->owner, session->path,
            sessionInterface, "SetBrightness", {QStringLiteral("backlight"), name, raw});
        const auto result = number(fileValue(classRoot + "/backlight/" + name + "/brightness"));
        return message.type() == QDBusMessage::ReplyMessage && result && *result == raw;
    });
}
QVariantMap nightState()
{
    const auto session = activeSession();
    if (!session || session->type != u"wayland") return {};
    Sunset connection;
    return Detail::readNight(connection.id, [&](const QByteArray &command) { return connection.request(command); });
}
QVariantMap setNight(const QVariantMap &expected, bool enabled, int warmth)
{
    const auto session = activeSession();
    if (!session || session->type != u"wayland") return {};
    Sunset connection;
    return Detail::applyNight(expected, connection.id, enabled, warmth,
        [&](const QByteArray &command) {
            if (command == "identity" || command.startsWith("temperature ")) {
                const auto current = activeSession();
                if (!current || current->type != u"wayland" || current->owner != session->owner || current->path != session->path)
                    return QByteArray();
            }
            return connection.request(command);
        });
}
}

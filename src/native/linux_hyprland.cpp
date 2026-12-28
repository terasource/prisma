#include "linux_hyprland.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <fcntl.h>
#include <optional>
#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>

namespace {
constexpr int budgetMs = 320;
constexpr qsizetype maxReply = 2 * 1024 * 1024;

struct Fd {
    int value = -1;
    explicit Fd(int n) : value(n) {}
    ~Fd() { if (value >= 0) ::close(value); }
    Fd(const Fd &) = delete;
    Fd &operator=(const Fd &) = delete;
};

bool matches(const QString &s, const QString &pattern)
{
    return QRegularExpression(pattern).match(s).hasMatch();
}

bool ownedDirectory(const QString &path)
{
    struct stat st{};
    const QFileInfo fi(path);
    return fi.canonicalFilePath() == path
        && ::lstat(QFile::encodeName(path).constData(), &st) == 0
        && S_ISDIR(st.st_mode) && st.st_uid == ::getuid() && !(st.st_mode & 0022);
}

struct Endpoint {
    QByteArray socket;
    QString instance;
    int pid = 0;
};

std::optional<Endpoint> endpoint()
{
    const auto runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    const auto instance = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    const auto display = qEnvironmentVariable("WAYLAND_DISPLAY");
    if (!matches(instance, "^[A-Za-z0-9_-]{1,96}$") ||
        !matches(display, "^wayland-[A-Za-z0-9_-]{1,48}$") ||
        !QDir::isAbsolutePath(runtime) || runtime != QDir::cleanPath(runtime) ||
        !ownedDirectory(runtime)) return {};
    const auto base = runtime + "/hypr";
    const auto dir = base + "/" + instance;
    if (!ownedDirectory(base) || !ownedDirectory(dir)) return {};
    const Fd lock(::open(QFile::encodeName(dir + "/hyprland.lock").constData(),
                         O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK));
    struct stat st{};
    if (lock.value < 0 || ::fstat(lock.value, &st) || !S_ISREG(st.st_mode) ||
        st.st_uid != ::getuid() || st.st_size <= 0 || st.st_size > 256 || (st.st_mode & 0022)) return {};
    char buf[257];
    const auto count = ::read(lock.value, buf, sizeof(buf));
    if (count != st.st_size) return {};
    const auto lines = QByteArray(buf, count).trimmed().split('\n');
    if (lines.size() != 2 || QString::fromUtf8(lines[1]) != display ||
        !matches(QString::fromLatin1(lines[0]), "^[1-9][0-9]{0,9}$")) return {};
    bool ok = false;
    const int pid = lines[0].toInt(&ok);
    if (!ok || pid <= 0) return {};
    const auto socket = QFile::encodeName(dir + "/.socket.sock");
    if (socket.contains('\0') || socket.size() >= qsizetype(sizeof(sockaddr_un::sun_path)) ||
        ::lstat(socket.constData(), &st) || !S_ISSOCK(st.st_mode) || st.st_uid != ::getuid()) return {};
    return Endpoint{socket, instance, pid};
}

bool waitFd(int fd, short events, const QElapsedTimer &timer)
{
    while (timer.elapsed() < budgetMs) {
        pollfd p{fd, events, 0};
        const int n = ::poll(&p, 1, int(budgetMs - timer.elapsed()));
        if (n < 0 && errno == EINTR) continue;
        return n > 0 && (p.revents & (events | POLLHUP)) && !(p.revents & (POLLERR | POLLNVAL));
    }
    return false;
}

std::optional<QByteArray> request(const Endpoint &ep, const QByteArray &command, const QElapsedTimer &timer)
{
    if (timer.elapsed() >= budgetMs) return {};
    const Fd fd(::socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0));
    if (fd.value < 0) return {};
    sockaddr_un addr{};
    addr.sun_family = AF_UNIX;
    std::copy(ep.socket.begin(), ep.socket.end(), addr.sun_path);
    if (::connect(fd.value, reinterpret_cast<sockaddr *>(&addr), sizeof(addr))) {
        if (errno != EINPROGRESS || !waitFd(fd.value, POLLOUT, timer)) return {};
        int error = 0;
        socklen_t len = sizeof(error);
        if (::getsockopt(fd.value, SOL_SOCKET, SO_ERROR, &error, &len) || error) return {};
    }
    struct ucred peer{};
    socklen_t len = sizeof(peer);
    if (::getsockopt(fd.value, SOL_SOCKET, SO_PEERCRED, &peer, &len) ||
        len != sizeof(peer) || peer.uid != ::getuid() || peer.pid != ep.pid) return {};
    if (!waitFd(fd.value, POLLOUT, timer) ||
        ::send(fd.value, command.constData(), size_t(command.size()), MSG_NOSIGNAL) != command.size()) return {};
    QByteArray reply;
    char data[8192];
    while (waitFd(fd.value, POLLIN, timer)) {
        const auto bytes = ::recv(fd.value, data, sizeof(data), 0);
        if (bytes == 0) return reply;
        if (bytes < 0) {
            if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) continue;
            return {};
        }
        if (reply.size() + bytes > maxReply) return {};
        reply.append(data, bytes);
    }
    return {};
}

QJsonDocument json(const Endpoint &ep, const QByteArray &cmd, const QElapsedTimer &timer)
{
    const auto reply = request(ep, cmd, timer);
    return reply ? QJsonDocument::fromJson(*reply) : QJsonDocument{};
}

bool stableSelectorVersion(const QString &v)
{
    return v == "0.57.1" || v == "0.57.2";
}

QString version(const Endpoint &ep, const QElapsedTimer &timer)
{
    const auto doc = json(ep, "j/version", timer);
    const auto v = doc.object().value("version").toString();
    // Only source-inspected protocol generations. Unknown builds/versions remain unsupported.
    return (v == "0.51.0" || v == "0.54.0" || stableSelectorVersion(v)) ? v : QString{};
}

bool integer(const QJsonObject &obj, const QString &key, int &out)
{
    const auto v = obj.value(key);
    if (!v.isDouble()) return false;
    const double n = v.toDouble();
    if (!std::isfinite(n) || n < -2147483648.0 || n > 2147483647.0 || n != std::trunc(n)) return false;
    out = int(n);
    return true;
}

bool string(const QJsonObject &obj, const QString &key, QString &out, int max = 4096)
{
    const auto v = obj.value(key);
    if (!v.isString()) return false;
    out = v.toString();
    return out.size() <= max && !out.contains(QChar(0));
}

bool boolean(const QJsonObject &obj, const QString &key, bool &out)
{
    const auto v = obj.value(key);
    if (!v.isBool()) return false;
    out = v.toBool();
    return true;
}

struct Monitor { QString name, active, special; bool disabled; };

bool workspace(const QJsonObject &obj, const QString &key, const QString &v, QString &identity)
{
    const auto w = obj.value(key);
    QString name;
    if (!w.isObject() || !string(w.toObject(), "name", name)) return false;
    if (stableSelectorVersion(v)) {
        // Newer Hyprland uses addressable names; numbered IDs are optional.
        QString type;
        return string(w.toObject(), "address", identity, 255)
            && string(w.toObject(), "type", type, 64);
    }
    int id;
    if (!integer(w.toObject(), "id", id)) return false;
    identity = id == 0 ? QString{} : QString::number(id);
    return true;
}

QString desktopId(const QString &name)
{
    if (!matches(name, "^[A-Za-z0-9_.-]{1,255}$")) return name;
    const auto id = name.endsWith(".desktop") ? name : name + ".desktop";
    if (!QStandardPaths::locate(QStandardPaths::GenericDataLocation, "applications/" + id).isEmpty()) return id;
    return name;
}

std::optional<QVariantMap> client(const QJsonObject &c, const Endpoint &ep, const QString &v,
                                 const QHash<int, Monitor> &monitors)
{
    QString address, stable, app, title, initialClass, initialTitle;
    int pid, monitorId, fullscreen;
    QString workspaceId;
    bool mapped, hidden, pinned;
    if (!string(c,"address",address,18) || !matches(address,"^0x[1-9a-f][0-9a-f]{0,15}$") ||
        !string(c,"class",app,255) || !string(c,"title",title) ||
        !string(c,"initialClass",initialClass,255) || !string(c,"initialTitle",initialTitle) ||
        !integer(c,"pid",pid) || pid < -1 || !integer(c,"monitor",monitorId) ||
        !workspace(c,"workspace",v,workspaceId) || !integer(c,"fullscreen",fullscreen) ||
        fullscreen < 0 || fullscreen > 3 || !boolean(c,"mapped",mapped) ||
        !boolean(c,"hidden",hidden) || !boolean(c,"pinned",pinned)) return {};
    if (v != "0.51.0" && (!string(c,"stableId",stable,16) ||
        !matches(stable,"^[1-9a-f][0-9a-f]{0,15}$"))) return {};
    const auto m = monitors.constFind(monitorId);
    if (!mapped || hidden || pid == ::getpid() || m == monitors.cend() || m->disabled) return QVariantMap{};
    const bool current = pinned || (!workspaceId.isEmpty() && workspaceId == m->active) ||
        (!m->special.isEmpty() && workspaceId == m->special);
    // Focus is the only mutation. 0.51/0.54 use a fresh address-verified row;
    // 0.57 additionally matches the compositor's stable ID during dispatch.
    // Close remains disabled, including when a legacy address can be reused.
    const bool focus = pid > 0 && !app.isEmpty();
    const auto id = stable.isEmpty() ? address :
        QString("hypr:%1:%2:%3").arg(ep.instance, QString::number(ep.pid), stable);
    return QVariantMap{
        {"id", id}, {"hyprAddress", address}, {"pid",pid}, {"title",title}, {"app",app},
        {"desktopId",desktopId(app)}, {"output",m->name}, {"mainWindow",true},
        {"isCurrent",current}, {"active",false}, {"minimized",false},
        {"fullscreen",bool(fullscreen & 2)}, {"maximized",bool(fullscreen & 1)},
        {"canFocus",focus}, {"canMinimize",false}, {"canClose",false}, {"canMove",false},
        {"hyprInstance",ep.instance}, {"hyprPid",ep.pid}, {"hyprVersion",v},
        {"hyprStableId",stable}, {"hyprInitialClass",initialClass}, {"hyprInitialTitle",initialTitle}
    };
}

std::optional<Platform::Windows> snapshot(const Endpoint &ep, const QString &v, const QElapsedTimer &timer)
{
    const auto mo = json(ep,"j/monitors",timer);
    const auto cl = json(ep,"j/clients",timer);
    const auto aw = json(ep,"j/activewindow",timer);
    if (!mo.isArray() || !cl.isArray() || !aw.isObject() ||
        mo.array().size() > 64 || cl.array().size() > 1024) return {};
    QHash<int, Monitor> monitors;
    QSet<QString> names;
    for (const auto &value : mo.array()) {
        if (!value.isObject()) return {};
        const auto m = value.toObject();
        int id;
        QString name, active, special;
        bool disabled;
        if (!integer(m,"id",id) || id < 0 || monitors.contains(id) ||
            !string(m,"name",name,255) || name.isEmpty() || names.contains(name) ||
            !workspace(m,"activeWorkspace",v,active) || !workspace(m,"specialWorkspace",v,special) ||
            !boolean(m,"disabled",disabled)) return {};
        monitors.insert(id, {name,active,special,disabled});
        names.insert(name);
    }
    Platform::Windows result;
    QSet<QString> addresses, stableIds;
    const auto activeObject = aw.object();
    const auto activeRow = activeObject.isEmpty() ? std::optional<QVariantMap>(QVariantMap{}) :
        client(activeObject, ep, v, monitors);
    if (!activeRow) return {};
    for (const auto &value : cl.array()) {
        if (!value.isObject()) return {};
        const auto c = value.toObject();
        const auto row = client(c,ep,v,monitors);
        if (!row) return {};
        const auto address = c.value("address").toString();
        const auto stable = c.value("stableId").toString();
        if (addresses.contains(address) || (!stable.isEmpty() && stableIds.contains(stable))) return {};
        addresses.insert(address);
        stableIds.insert(stable);
        if (row->isEmpty()) continue;
        auto r = *row;
        const bool active = *activeRow == r;
        r["active"] = active;
        if (active) result.active = r.value("id").toString();
        if (r.value("isCurrent").toBool() && r.value("fullscreen").toBool()) {
            const auto output = r.value("output").toString();
            result.fullscreen.append(output);
            result.covered.append(output);
            result.dock.append(output);
        }
        result.rows.append(r);
    }
    result.fullscreen.removeDuplicates();
    result.covered.removeDuplicates();
    result.dock.removeDuplicates();
    result.backendReady = true;
    return result;
}

bool sameIdentity(const QVariantMap &a, const QVariantMap &b)
{
    for (const auto &key : {"id","hyprAddress","pid","app","title","hyprInstance","hyprPid","hyprVersion",
                            "hyprStableId","hyprInitialClass","hyprInitialTitle"})
        if (!a.contains(key) || a.value(key) != b.value(key)) return false;
    return true;
}
}

namespace LinuxHyprland {
bool available()
{
    const auto ep = endpoint();
    if (!ep) return false;
    QElapsedTimer timer;
    timer.start();
    return !version(*ep,timer).isEmpty();
}

Platform::Windows windows()
{
    const auto ep = endpoint();
    if (!ep) return {};
    QElapsedTimer timer;
    timer.start();
    const auto v = version(*ep,timer);
    if (v.isEmpty()) return {};
    return snapshot(*ep,v,timer).value_or(Platform::Windows{});
}

bool windowAction(const QVariantMap &row, const QString &operation, const QString &target)
{
    if (!target.isEmpty() || (operation != "focus" && operation != "exists")) return false;
    const auto ep = endpoint();
    if (!ep) return false;
    QElapsedTimer timer;
    timer.start();
    const auto v = version(*ep,timer);
    if (v.isEmpty()) return false;
    const auto current = snapshot(*ep,v,timer);
    if (!current) return false;
    for (const auto &value : current->rows) {
        const auto fresh = value.toMap();
        if (!sameIdentity(row,fresh)) continue;
        if (operation == "exists") return true;
        if (!fresh.value("canFocus").toBool() || !row.value("canFocus").toBool()) return false;
        const auto address = fresh.value("hyprAddress").toString();
        if (!matches(address,"^0x[1-9a-f][0-9a-f]{0,15}$")) return false;
        QByteArray command;
        if (stableSelectorVersion(v)) {
            // The upstream v0.57.1 and v0.57.2 exactWindowSelectors integration test uses
            // this literal stable-id focus dispatcher. No title, class or arbitrary
            // Lua/selector text is interpolated.
            const auto stableId = fresh.value("hyprStableId").toString();
            if (!matches(stableId,"^[1-9a-f][0-9a-f]{0,15}$")) return false;
            command = "/dispatch hl.dsp.focus({ window = 'stableid:" + stableId.toLatin1() + "' })";
        } else if (v == "0.51.0" || v == "0.54.0") {
            // Version-pinned legacy dispatcher accepts only this exact address.
            command = "dispatch focuswindow address:" + address.toLatin1();
        } else return false;
        const auto response = request(*ep, command, timer);
        return response && response->trimmed() == "ok";
    }
    return false;
}
}

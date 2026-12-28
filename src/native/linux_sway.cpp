#include "linux_sway.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <QtEndian>
#include <cmath>
#include <cerrno>
#include <cstring>
#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>

namespace {
// Sway's i3-compatible IPC: six-byte magic, two native-endian uint32s,
// then a JSON response. Refuse events, unexpected types and oversized frames.
constexpr quint32 Command = 0, GetOutputs = 3, GetTree = 4;
constexpr qsizetype MaxPayload = 4 * 1024 * 1024;
constexpr int DeadlineMs = 180;
constexpr int MaxDepth = 64, MaxNodes = 8192;
constexpr quint64 MaxNodeId = 2147483645; // signed IPC IDs, excluding synthetic scratchpad IDs

QString windowId(const QString &epoch, quint64 node)
{
    return QStringLiteral("sway:") + epoch + u':' + QString::number(node);
}

bool declaredSway()
{
    return qEnvironmentVariable("XDG_CURRENT_DESKTOP").trimmed().compare(u"Sway", Qt::CaseInsensitive) == 0
        && qEnvironmentVariable("XDG_SESSION_TYPE").compare(u"wayland", Qt::CaseInsensitive) == 0
        && !qEnvironmentVariableIsEmpty("WAYLAND_DISPLAY");
}

QString peerEpoch(pid_t pid)
{
    QFile proc(QStringLiteral("/proc/%1/stat").arg(pid));
    if (!proc.open(QIODevice::ReadOnly)) return {};
    const auto raw = proc.read(4096);
    const auto end = raw.lastIndexOf(')');
    if (end < 0) return {};
    // After comm, the first field is state (field 3), starttime is field 22.
    const auto fields = raw.mid(end + 2).simplified().split(' ');
    bool ok = false;
    if (fields.size() <= 19 || !fields[19].toULongLong(&ok) || !ok) return {};
    return QString::fromLatin1(fields[19]);
}

class Connection {
public:
    Connection()
    {
        if (!declaredSway()) return;
        const auto path = qgetenv("SWAYSOCK");
        sockaddr_un address{};
        if (path.isEmpty() || path.front() != '/' || path.size() >= qsizetype(sizeof(address.sun_path))
                || path.contains('\0') || QDir::cleanPath(QFile::decodeName(path)) != QFile::decodeName(path)) return;
        struct stat original{}, directory{};
        const auto parent = QFile::encodeName(QFileInfo(QFile::decodeName(path)).absolutePath());
        if (lstat(parent.constData(), &directory) || !S_ISDIR(directory.st_mode) || directory.st_uid != getuid()
                || (directory.st_mode & (S_IWGRP | S_IWOTH)) || lstat(path.constData(), &original)
                || !S_ISSOCK(original.st_mode) || original.st_uid != getuid()) return;
        m_fd = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
        if (m_fd < 0) return;
        address.sun_family = AF_UNIX;
        std::memcpy(address.sun_path, path.constData(), path.size());
        m_clock.start();
        if (connect(m_fd, reinterpret_cast<sockaddr *>(&address), sizeof(address))) {
            if ((errno != EINPROGRESS && errno != EAGAIN) || !wait(POLLOUT)) return;
            int error = 0; socklen_t size = sizeof(error);
            if (getsockopt(m_fd, SOL_SOCKET, SO_ERROR, &error, &size) || error) return;
        }
        struct ucred peer{}; socklen_t size = sizeof(peer); struct stat current{};
        if (getsockopt(m_fd, SOL_SOCKET, SO_PEERCRED, &peer, &size) || peer.uid != getuid() || peer.pid <= 0
                || lstat(path.constData(), &current) || original.st_dev != current.st_dev || original.st_ino != current.st_ino
                || current.st_uid != getuid() || !S_ISSOCK(current.st_mode)) return;
        const auto start = peerEpoch(peer.pid);
        if (start.isEmpty()) return;
        m_epoch = QStringLiteral("%1:%2:%3:%4").arg(qulonglong(original.st_dev)).arg(qulonglong(original.st_ino)).arg(peer.pid).arg(start);
    }
    ~Connection() { if (m_fd >= 0) close(m_fd); }
    Connection(const Connection &) = delete;
    Connection &operator=(const Connection &) = delete;
    QString epoch() const { return m_epoch; }
    QJsonDocument request(quint32 type, const QByteArray &payload = {})
    {
        if (m_epoch.isEmpty() || payload.size() > 128) return {};
        QByteArray header("i3-ipc", 6); header.resize(14);
        qToUnaligned<quint32>(quint32(payload.size()), header.data() + 6);
        qToUnaligned<quint32>(type, header.data() + 10);
        QByteArray packet = header + payload;
        if (!transfer(packet.data(), packet.size(), true) || !transfer(header.data(), header.size(), false)
                || header.left(6) != "i3-ipc" || qFromUnaligned<quint32>(header.constData() + 10) != type) return {};
        const auto length = qFromUnaligned<quint32>(header.constData() + 6);
        if (!length || length > MaxPayload) return {};
        QByteArray data(length, Qt::Uninitialized);
        if (!transfer(data.data(), data.size(), false)) return {};
        return QJsonDocument::fromJson(data);
    }
private:
    bool wait(short events)
    {
        for (;;) {
            const auto remaining = DeadlineMs - m_clock.elapsed();
            if (remaining <= 0) return false;
            pollfd p{m_fd, events, 0}; const auto result = poll(&p, 1, int(remaining));
            if (result < 0 && errno == EINTR) continue;
            return result > 0 && (p.revents & events) && !(p.revents & (POLLERR | POLLNVAL));
        }
    }
    bool transfer(char *data, qsizetype length, bool writing)
    {
        while (length > 0) {
            if (!wait(writing ? POLLOUT : POLLIN)) return false;
            const auto count = writing ? send(m_fd, data, length, MSG_NOSIGNAL) : recv(m_fd, data, length, 0);
            if (count < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)) continue;
            if (count <= 0) return false;
            data += count; length -= count;
        }
        return true;
    }
    int m_fd = -1;
    QElapsedTimer m_clock;
    QString m_epoch;
};

QString boundedString(const QJsonValue &value, int limit = 4096)
{
    if (!value.isString()) return {};
    const auto text = value.toString();
    return text.size() <= limit && !text.contains(QChar::Null) ? text : QString();
}
quint64 positiveInteger(const QJsonValue &value, quint64 maximum = 9007199254740991ULL)
{
    if (!value.isDouble()) return 0;
    const auto n = value.toDouble();
    return n > 0 && n <= double(maximum) && std::floor(n) == n ? quint64(n) : 0;
}

struct Snapshot {
    Platform::Windows windows;
    QHash<QString, QString> current;
    QSet<quint64> seen;
    QString epoch;
    int count = 0;
    bool visit(const QJsonObject &node, QString output = {}, QString workspace = {}, int depth = 0)
    {
        const auto id = positiveInteger(node.value("id"));
        if (!id || seen.contains(id) || depth > MaxDepth || ++count > MaxNodes) return false;
        seen.insert(id);
        const auto type = boundedString(node.value("type"), 64);
        if (type == u"output") { output = boundedString(node.value("name"), 256); workspace.clear(); }
        if (type == u"workspace") workspace = boundedString(node.value("name"), 256);
        const auto pid = positiveInteger(node.value("pid"), 2147483647);
        auto app = boundedString(node.value("app_id"), 256);
        if (app.isEmpty() && positiveInteger(node.value("window")))
            app = boundedString(node.value("window_properties").toObject().value("class"), 256);
        if ((type == u"con" || type == u"floating_con") && pid && pid != quint64(QCoreApplication::applicationPid())
                && id <= MaxNodeId && !app.isEmpty() && current.contains(output) && !workspace.isEmpty()) {
            const bool visible = current.value(output) == workspace || node.value("sticky").toBool();
            const bool focused = visible && node.value("focused").toBool();
            const auto mode = positiveInteger(node.value("fullscreen_mode"), 2);
            const auto rowId = windowId(epoch, id);
            if (focused) {
                if (!windows.active.isEmpty()) return false;
                windows.active = rowId;
            }
            if (visible && mode == 1) windows.fullscreen.append(output);
            if (visible && mode == 2) windows.fullscreen.append(current.keys());
            windows.rows.append(QVariantMap{{"id", rowId}, {"pid", uint(pid)},
                {"title", boundedString(node.value("name"))}, {"desktopId", app}, {"app", app},
                {"output", output}, {"desktop", workspace}, {"isCurrent", visible}, {"active", focused},
                {"mainWindow", !positiveInteger(node.value("window_properties").toObject().value("transient_for"))}, {"minimized", false}, {"fullscreen", bool(mode)}, {"maximized", false},
                {"canFocus", true}, {"canClose", true}, {"canMinimize", false}, {"canMove", false},
                {"swayEpoch", epoch}, {"swayNodeId", QString::number(id)}});
        }
        for (const auto *key : {"nodes", "floating_nodes"}) {
            const auto children = node.value(QLatin1String(key));
            if (children.isUndefined()) continue;
            if (!children.isArray()) return false;
            for (const auto &child : children.toArray())
                if (!child.isObject() || !visit(child.toObject(), output, workspace, depth + 1)) return false;
        }
        return true;
    }
};

bool readSnapshot(Connection &connection, Snapshot &snapshot)
{
    snapshot.epoch = connection.epoch();
    if (snapshot.epoch.isEmpty()) return false;
    const auto outputs = connection.request(GetOutputs);
    if (!outputs.isArray() || outputs.array().size() > 128) return false;
    QSet<QString> names;
    for (const auto &entry : outputs.array()) {
        if (!entry.isObject()) return false;
        const auto item = entry.toObject();
        const auto name = boundedString(item.value("name"), 256);
        if (name.isEmpty() || names.contains(name)) return false;
        names.insert(name);
        if (item.value("non_desktop").toBool()) continue;
        if (!item.value("active").isBool()) return false;
        if (!item.value("active").toBool()) continue;
        const auto workspace = boundedString(item.value("current_workspace"), 256);
        if (!workspace.isEmpty()) snapshot.current.insert(name, workspace);
    }
    const auto tree = connection.request(GetTree);
    if (!tree.isObject() || tree.object().value("type").toString() != u"root" || !snapshot.visit(tree.object())) return false;
    snapshot.windows.fullscreen.removeDuplicates();
    snapshot.windows.backendReady = true;
    return true;
}
}

namespace LinuxSway {
bool available()
{
    Connection connection;
    Snapshot snapshot;
    return readSnapshot(connection, snapshot);
}
Platform::Windows windows()
{
    Connection connection;
    Snapshot snapshot;
    return readSnapshot(connection, snapshot) ? snapshot.windows : Platform::Windows{};
}
bool windowAction(const QVariantMap &row, const QString &operation, const QString &target)
{
    if (!target.isEmpty() || (operation != u"focus" && operation != u"close" && operation != u"exists")) return false;
    const auto id = row.value("id").toString();
    const auto node = row.value("swayNodeId").toString();
    const auto epoch = row.value("swayEpoch").toString();
    bool ok = false;
    const auto numeric = node.toULongLong(&ok);
    if (!ok || !numeric || numeric > MaxNodeId || QString::number(numeric) != node
            || epoch.isEmpty() || id != windowId(epoch, numeric)) return false;
    Connection connection;
    Snapshot snapshot;
    if (epoch != connection.epoch()
            || !readSnapshot(connection, snapshot)) return false;
    for (const auto &item : snapshot.windows.rows) {
        const auto current = item.toMap();
        if (current.value("id").toString() != id) continue;
        if (current.value("pid").toUInt() != row.value("pid").toUInt()
                || current.value("desktopId").toString() != row.value("desktopId").toString()) return false;
        if (operation == u"exists") return true;
        // Sway allocates monotonically increasing node IDs in a running compositor
        // (sway/tree/node.c). A session epoch plus numeric node ID prevents targeting
        // a new compositor's recycled row. Labels/paths never enter the command.
        const auto command = QByteArray("[con_id=") + QByteArray::number(numeric) + "] " + (operation == u"focus" ? "focus" : "kill");
        const auto response = connection.request(Command, command);
        return response.isArray() && response.array().size() == 1 && response.array().first().isObject()
            && response.array().first().toObject().value("success").isBool()
            && response.array().first().toObject().value("success").toBool();
    }
    return false;
}
}

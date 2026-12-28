#include "linux_session.h"

#include "../media_source.h"
#include "../system_readings.h"

#include <QDateTime>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QDeadlineTimer>
#include <QFileInfo>
#include <QMutex>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <cmath>
#include <optional>

namespace LinuxSession {
namespace {
const auto prefix = QStringLiteral("org.mpris.MediaPlayer2.");
const auto playerInterface = QStringLiteral("org.mpris.MediaPlayer2.Player");
const auto playerPath = QStringLiteral("/org/mpris/MediaPlayer2");
const auto sink = QStringLiteral("@DEFAULT_AUDIO_SINK@");
const auto source = QStringLiteral("@DEFAULT_AUDIO_SOURCE@");

// Worker callers use short per-request and aggregate budgets. Unique names,
// not well-known names, are always the media service target.
QDBusMessage call(const QDBusConnection &bus, QDeadlineTimer &budget,
                  const QString &service, const QString &path, const QString &interface,
                  const QString &method, const QVariantList &arguments = {})
{
    if (!bus.isConnected() || budget.hasExpired()) return {};
    auto message = QDBusMessage::createMethodCall(service, path, interface, method);
    message.setAutoStartService(false);
    message.setArguments(arguments);
    return bus.call(message, QDBus::Block, int(qMin<qint64>(200, budget.remainingTime())));
}
QString ownerOf(const QDBusConnection &bus, QDeadlineTimer &budget, const QString &service)
{
    const QDBusReply<QString> reply = call(bus, budget, "org.freedesktop.DBus", "/org/freedesktop/DBus",
                                          "org.freedesktop.DBus", "GetNameOwner", {service});
    return reply.isValid() ? reply.value() : QString();
}

QVariantMap playerState(const QDBusConnection &bus, QDeadlineTimer &budget,
                        const QString &service, const QString &owner)
{
    const auto id = mediaSessionId(service, owner);
    if (id.isEmpty()) return {};
    const QDBusReply<QVariantMap> reply = call(bus, budget, owner, playerPath,
        "org.freedesktop.DBus.Properties", "GetAll", {playerInterface});
    if (!reply.isValid()) return {};
    const auto props = reply.value();
    const auto status = props.value("PlaybackStatus").toString();
    if (status != u"Playing" && status != u"Paused" && status != u"Stopped") return {};
    const auto meta = qdbus_cast<QVariantMap>(props.value("Metadata"));
    // Stopped players with no current track should not manufacture an island.
    if (status == u"Stopped" && meta.isEmpty()) return {};
    bool lengthOk = false, positionOk = false;
    const auto length = meta.value("mpris:length").toLongLong(&lengthOk);
    const auto position = props.value("Position").toLongLong(&positionOk);
    const bool knownPosition = positionOk && position >= 0;
    const auto can = [&](const char *name) {
        const auto control = props.value("CanControl"), flag = props.value(QLatin1StringView(name));
        return control.metaType().id() == QMetaType::Bool && control.toBool()
            && flag.metaType().id() == QMetaType::Bool && flag.toBool();
    };
    const auto address = meta.value("xesam:url").toString().left(1000);
    const QUrl art(meta.value("mpris:artUrl").toString().left(2048));
    // Local artwork only; no unsolicited remote cover fetch on generic Linux.
    const QFileInfo file(art.isLocalFile() ? art.toLocalFile() : QString());
    const auto artwork = art.isLocalFile() && file.isFile() && file.isReadable()
        && file.size() > 0 && file.size() <= 6 * 1024 * 1024 ? art : QUrl();
    bool rateOk = false;
    const double rate = props.value("Rate").toDouble(&rateOk);
    const auto title = meta.value("xesam:title").toString();
    QVariantMap result{{"sourceId", id}, {"available", true},
        {"player", mediaLine(service.mid(prefix.size()))}, {"app", mediaLine(service.mid(prefix.size()))},
        {"title", mediaLine(title)}, {"artist", mediaLine(meta.value("xesam:artist").toStringList().join(", "))},
        {"album", mediaLine(meta.value("xesam:album").toString())}, {"address", address.left(300)},
        {"brand", mediaBrand(address, title)}, {"artwork", artwork}, {"cover", artwork},
        {"duration", lengthOk && length > 0 ? length / 1000 : 0},
        {"position", knownPosition ? position / 1000 : -1},
        {"sampledAt", knownPosition ? QDateTime::currentMSecsSinceEpoch() : 0},
        {"rate", rateOk && std::isfinite(rate) && rate > 0 && rate <= 16 ? rate : 1.0},
        {"playing", status == u"Playing"}, {"previous", can("CanGoPrevious")},
        {"next", can("CanGoNext")}, {"playable", can("CanPlay")}, {"pausable", can("CanPause")},
        {"canSeek", can("CanSeek")}, {"trackPath", mediaTrackPath(meta.value("mpris:trackid"))}};
    result["canSeek"] = mediaSeekTarget(result, 0).has_value();
    return result;
}

QMutex mediaMutex;
QVariantMap lastMedia;

QVariantMap pollMedia(const QDBusConnection &bus)
{
    QDeadlineTimer budget(900);
    const QDBusReply<QStringList> reply = call(bus, budget, "org.freedesktop.DBus",
        "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames");
    if (!reply.isValid()) return {};
    auto names = reply.value();
    names.removeIf([](const QString &name) { return !name.startsWith(prefix) || name.size() > 255; });
    names.sort();
    // The prior selection is attempted first even when there are many players.
    const auto previous = lastMedia.value("sourceId").toString().section(u'|', 0, 0);
    if (names.removeOne(previous)) names.prepend(previous);
    QMap<QString, QVariantMap> players;
    for (const auto &name : names.mid(0, 16)) {
        if (budget.hasExpired()) break;
        const auto owner = ownerOf(bus, budget, name);
        auto state = playerState(bus, budget, name, owner);
        if (!state.isEmpty() && ownerOf(bus, budget, name) == owner)
            players.insert(state.value("sourceId").toString(), state);
    }
    const auto selected = chooseMediaSession(players, {}, lastMedia.value("sourceId").toString());
    return players.value(selected);
}

void mediaAction(const QDBusConnection &bus, const QVariantMap &expected,
                 const QString &command, qint64 position)
{
    const auto id = expected.value("sourceId").toString();
    const auto owner = mediaSessionOwner(id);
    const auto service = id.section(u'|', 0, 0);
    const bool seeking = command == u"Seek";
    if (owner.isEmpty() || (!seeking && !mediaCommandAllowed(expected, command))
        || (seeking && !mediaSeekTarget(expected, position))) return;
    QDeadlineTimer budget(650);
    if (ownerOf(bus, budget, service) != owner) return;
    const auto current = playerState(bus, budget, service, owner);
    if (current.isEmpty() || current.value("sourceId") != expected.value("sourceId")
        || current.value("trackPath") != expected.value("trackPath")
        || ownerOf(bus, budget, service) != owner) return;
    if (seeking) {
        const auto target = mediaSeekTarget(current, position);
        if (!target || current.value("duration") != expected.value("duration")) return;
        call(bus, budget, owner, playerPath, playerInterface, "SetPosition",
             {QVariant::fromValue(QDBusObjectPath(current.value("trackPath").toString())), *target * 1000});
    } else if (mediaCommandAllowed(current, command)) {
        call(bus, budget, owner, playerPath, playerInterface, command);
    }
}

std::optional<QByteArray> audioCommand(const QStringList &arguments)
{
    const auto program = QStandardPaths::findExecutable("wpctl");
    if (program.isEmpty()) return std::nullopt;
    QProcess process;
    auto environment = QProcessEnvironment::systemEnvironment();
    environment.insert("LC_ALL", "C");
    process.setProcessEnvironment(environment);
    process.setStandardErrorFile(QProcess::nullDevice());
    process.start(program, arguments, QIODevice::ReadOnly);
    if (!process.waitForFinished(150)) {
        process.kill();
        process.waitForFinished(50);
        return std::nullopt;
    }
    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0) return std::nullopt;
    const auto output = process.readAllStandardOutput();
    if (output.size() > 4096) return std::nullopt;
    return output.trimmed();
}
struct Audio { int level; bool muted; };
std::optional<Audio> audioState(const QString &device)
{
    const auto output = audioCommand({"get-volume", device});
    if (!output) return std::nullopt;
    static const QRegularExpression format(QStringLiteral(R"(^Volume: ([0-9]{1,2}(?:\.[0-9]{1,6})?)( \[MUTED\])?$)"));
    const auto match = format.match(QString::fromUtf8(*output));
    if (!match.hasMatch()) return std::nullopt;
    bool valid = false;
    const auto level = match.captured(1).toDouble(&valid);
    // WirePlumber may report amplification, which is an actual measured
    // reading; the setter nevertheless cannot amplify beyond 100 percent.
    if (!valid || !std::isfinite(level) || level < 0 || level > 10) return std::nullopt;
    return Audio{qRound(level * 100), !match.captured(2).isEmpty()};
}
QMutex readingsMutex;
QMutex audioMutex;
}

QVariantMap mediaFor(const QVariantMap &expected, const QString &command, qint64 position)
{
    QMutexLocker lock(&mediaMutex);
    const auto bus = QDBusConnection::sessionBus();
    // A queued UI action may not borrow the identity of a newer sample.
    if (!command.isEmpty() && expected.value("sourceId") == lastMedia.value("sourceId")
        && expected.value("trackPath") == lastMedia.value("trackPath"))
        mediaAction(bus, expected, command, position);
    lastMedia = pollMedia(bus);
    return lastMedia;
}

QVariantMap media(const QString &command, qint64 position)
{
    QMutexLocker lock(&mediaMutex);
    const auto bus = QDBusConnection::sessionBus();
    if (!command.isEmpty()) mediaAction(bus, lastMedia, command, position);
    lastMedia = pollMedia(bus);
    return lastMedia;
}

QVariantMap readings()
{
    QVariantMap result;
    {
        QMutexLocker lock(&readingsMutex);
        static SystemReadings system;
        result = system.read();
    }
    // Generic native host consumers use missing keys to indicate unsupported.
    for (auto it = result.begin(); it != result.end(); ) {
        bool numeric = false;
        const auto value = it.value().toLongLong(&numeric);
        if (numeric && value < 0) it = result.erase(it);
        else ++it;
    }
    if (!result.contains("battery")) {
        for (const auto key : {"batteryState", "charging", "full", "plugged"}) result.remove(key);
    }
    QMutexLocker audioLock(&audioMutex);
    if (const auto output = audioState(sink)) {
        result.insert("volume", output->level);
        result.insert("muted", output->muted);
    }
    if (const auto input = audioState(source)) result.insert("micMuted", input->muted);
    return result;
}

void setVolume(int percent, bool muted)
{
    QMutexLocker lock(&audioMutex);
    const auto present = audioState(sink);
    if (!present) return;
    const auto requested = qBound(0, percent, 100);
    if (present->level != requested && !audioCommand({"set-volume", sink, QString::number(requested) + u'%'}))
        return;
    if (present->muted != muted) audioCommand({"set-mute", sink, muted ? "1" : "0"});
}

bool setMicMuted(bool muted)
{
    QMutexLocker lock(&audioMutex);
    const auto present = audioState(source);
    return present && (present->muted == muted || audioCommand({"set-mute", source, muted ? "1" : "0"}).has_value());
}
}

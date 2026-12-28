#include "media_source.h"

#include <QDBusObjectPath>
#include <QRegularExpression>
#include <QUrl>
#include <QHash>
#include <QFileInfo>
#include <limits>

QString mediaBrand(const QString &address, const QString &title)
{
    // Browsers name streamed media "blob:https://host/...".
    const auto host = QUrl(address.startsWith(u"blob:") ? address.mid(5) : address).host().toLower();
    const auto on = [&host](QLatin1StringView site) { return host == site || host.endsWith(QLatin1Char('.') + site); };
    if (host == u"music.youtube.com")
        return QStringLiteral("youtubemusic");
    if (on(QLatin1StringView("youtube.com")) || on(QLatin1StringView("youtu.be")) || on(QLatin1StringView("ytimg.com"))
        || on(QLatin1StringView("youtube-nocookie.com")) || (host.isEmpty() && title.endsWith(u" - YouTube")))
        return QStringLiteral("youtube");
    if (on(QLatin1StringView("twitch.tv")))
        return QStringLiteral("twitch");
    if (on(QLatin1StringView("soundcloud.com")) || on(QLatin1StringView("sndcdn.com")))
        return QStringLiteral("soundcloud");
    if (on(QLatin1StringView("netflix.com")))
        return QStringLiteral("netflix");
    return {};
}

QUrl mediaPicture(const QString &address)
{
    static const QRegularExpression video(QStringLiteral(
        "^https://(?:(?:www\\.|m\\.|music\\.)?youtube\\.com/(?:watch\\?(?:[^#]*&)?v=|shorts/|live/|embed/)|youtu\\.be/)([A-Za-z0-9_-]{11})(?:[^A-Za-z0-9_-]|$)"));
    const auto match = video.match(address);
    return match.hasMatch() ? QUrl(QStringLiteral("https://i.ytimg.com/vi/%1/mqdefault.jpg").arg(match.captured(1))) : QUrl();
}

QString mediaTrackPath(const QVariant &id)
{
    const auto path = id.canConvert<QDBusObjectPath>() ? id.value<QDBusObjectPath>().path() : id.toString();
    static const QRegularExpression valid(QStringLiteral("^(?:/[A-Za-z0-9_]+)+$"));
    return valid.match(path).hasMatch() ? path : QString();
}

QString mediaLine(const QString &text)
{
    return text.left(1000).simplified().left(200);
}

QString mediaSessionId(const QString &service, const QString &owner)
{
    static const QRegularExpression serviceName(QStringLiteral("^org\\.mpris\\.MediaPlayer2\\.[A-Za-z0-9_.-]+$"));
    static const QRegularExpression uniqueName(QStringLiteral("^:[A-Za-z0-9_-]+(?:\\.[A-Za-z0-9_-]+)+$"));
    return service.size() <= 255 && owner.size() <= 255 && serviceName.match(service).hasMatch()
        && uniqueName.match(owner).hasMatch() ? service + u'|' + owner : QString();
}

QString mediaSessionOwner(const QString &id)
{
    const auto divider = id.indexOf(u'|');
    if (divider < 0)
        return {};
    const auto service = id.left(divider), owner = id.mid(divider + 1);
    return mediaSessionId(service, owner) == id ? owner : QString();
}

QString chooseMediaSession(const QMap<QString, QVariantMap> &players, const QString &explicitChoice, const QString &current)
{
    if (!explicitChoice.isEmpty())
        return players.contains(explicitChoice) ? explicitChoice : QString();
    const auto playing = [&players](const QString &id) {
        return players.value(id).value("playing").toBool();
    };
    // The browser API and Plasma integration sometimes report the same track.
    // Prefer the playing integration only when the active browser title is an
    // exact match; never remove other real browser sessions from the picker.
    const auto isBrowser = [](const QString &id) {
        const auto service = id.section(u'|', 0, 0).toLower();
        return service.contains(u".chromium.") || service.contains(u".firefox.") || service.contains(u".chrome.");
    };
    const auto preferIntegration = [&players, &playing, &isBrowser](const QString &candidate) {
        if (!isBrowser(candidate)) return candidate;
        const auto title = players.value(candidate).value("title").toString();
        if (title.isEmpty()) return candidate;
        for (auto it = players.cbegin(); it != players.cend(); ++it)
            if (it.key().startsWith(u"org.mpris.MediaPlayer2.plasma-browser-integration|") && playing(it.key())
                    && it.value().value("title").toString() == title)
                return it.key();
        return candidate;
    };
    if (playing(current))
        return preferIntegration(current);
    for (auto it = players.cbegin(); it != players.cend(); ++it)
        if (it.value().value("playing").toBool())
            return preferIntegration(it.key());
    return players.contains(current) ? current : players.isEmpty() ? QString() : players.firstKey();
}

QVariantMap mediaWithLocalCover(const QMap<QString, QVariantMap> &players, const QString &selected)
{
    auto result = players.value(selected);
    const auto title = result.take("coverTitle").toString();
    const auto length = result.take("coverLengthUs");
    result.remove("coverBrowserPid");
    if (result.isEmpty() || !result.value("available").toBool())
        return result;
    const auto localArtwork = [](const QUrl &url) {
        if (!url.isLocalFile()) return false;
        const QFileInfo file(url.toLocalFile());
        return file.isFile() && file.isReadable() && file.size() > 0 && file.size() <= 6 * 1024 * 1024;
    };
    if (localArtwork(result.value("artwork").toUrl()))
        return result;

    // Chromium and Plasma's browser companion expose the same video through
    // separate sessions. Borrow only its local artwork, never the identity,
    // playback state, timeline, URL, or command routing.
    static const QRegularExpression chromium(QStringLiteral(
        "^org\\.mpris\\.MediaPlayer2\\.chromium\\.instance([1-9][0-9]{0,9})$"));
    const auto match = chromium.match(selected.section(u'|', 0, 0));
    const auto suffix = QStringLiteral(" - YouTube");
    bool lengthOk = false, pidOk = false;
    const auto duration = length.toLongLong(&lengthOk);
    const auto pid = match.captured(1).toLongLong(&pidOk);
    if (!match.hasMatch() || mediaSessionOwner(selected).isEmpty() || !pidOk
        || !lengthOk || duration <= 0 || title.size() <= suffix.size()
        || title.size() > 1000 || !title.endsWith(suffix))
        return result;
    const auto canonical = title.chopped(suffix.size());
    QUrl candidate;
    int matches = 0;
    for (auto it = players.cbegin(); it != players.cend(); ++it) {
        if (!it.key().startsWith(u"org.mpris.MediaPlayer2.plasma-browser-integration|")
            || mediaSessionOwner(it.key()).isEmpty())
            continue;
        const auto &donor = it.value();
        bool donorPidOk = false, donorLengthOk = false;
        const auto donorPid = donor.value("coverBrowserPid").toLongLong(&donorPidOk);
        const auto donorLength = donor.value("coverLengthUs").toLongLong(&donorLengthOk);
        const auto address = donor.value("address").toString();
        if (!donor.value("available").toBool() || !donorPidOk || donorPid != pid
            || !donorLengthOk || donorLength != duration
            || donor.value("coverTitle").toString() != canonical
            || donor.value("playing").toBool() != result.value("playing").toBool()
            || mediaBrand(address, {}) != u"youtube" || mediaPicture(address).isEmpty())
            continue;
        ++matches;
        const auto artwork = donor.value("artwork").toUrl();
        if (localArtwork(artwork))
            candidate = artwork;
    }
    if (matches == 1 && !candidate.isEmpty()) {
        result.insert("artwork", candidate);
        result.insert("cover", candidate);
    }
    return result;
}

QVariantList mediaSourceRows(const QMap<QString, QVariantMap> &players)
{
    QVariantList rows;
    QHash<QString, int> totals, seen;
    const auto labelFor = [](const QVariantMap &state) {
        auto label = mediaLine(state.value("app").toString());
        if (label.isEmpty()) label = mediaLine(state.value("player").toString());
        return label.isEmpty() ? QStringLiteral("MPRIS") : label;
    };
    for (const auto &state : players)
        ++totals[labelFor(state)];
    for (auto it = players.cbegin(); it != players.cend(); ++it) {
        auto label = labelFor(it.value());
        if (totals[label] > 1)
            label += QStringLiteral(" · %1").arg(++seen[label]);
        rows.append(QVariantMap{{"id", it.key()}, {"label", label}, {"playing", it.value().value("playing").toBool()}});
    }
    return rows;
}

bool mediaCommandAllowed(const QVariantMap &media, const QString &command)
{
    if (!media.value("available").toBool())
        return false;
    if (command == u"Previous") return media.value("previous").toBool();
    if (command == u"Next") return media.value("next").toBool();
    if (command == u"PlayPause") return media.value(media.value("playing").toBool() ? "pausable" : "playable").toBool();
    return false;
}

std::optional<qint64> mediaSeekTarget(const QVariantMap &media, qint64 requested)
{
    bool durationOk = false, positionOk = false;
    const auto duration = media.value("duration").toLongLong(&durationOk);
    const auto position = media.value("position").toLongLong(&positionOk);
    if (!media.value("available").toBool() || !media.value("canSeek").toBool()
            || !durationOk || duration <= 0 || duration > std::numeric_limits<qint64>::max() / 1000
            || !positionOk || position < 0 || mediaTrackPath(media.value("trackPath")).isEmpty()
            || media.value("trackPath").toString() == u"/org/mpris/MediaPlayer2/TrackList/NoTrack")
        return std::nullopt;
    return qBound<qint64>(0, requested, duration);
}

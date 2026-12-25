#include "media_source.h"

#include <QDBusObjectPath>
#include <QRegularExpression>
#include <QUrl>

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

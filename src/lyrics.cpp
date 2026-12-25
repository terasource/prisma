#include "lyrics.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSaveFile>
#include <QUrlQuery>

#include <algorithm>
#include <cmath>
#include <limits>

Lyrics::Lyrics(const QString &folder, QObject *parent) : QObject(parent), m_folder(folder) {}

QVariantList Lyrics::parse(const QString &timed)
{
    static const QRegularExpression stamp(QStringLiteral(R"(\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\])"));
    QList<QPair<qint64, QString>> rows;
    const auto lines = timed.split(u'\n');
    for (const auto &line : lines) {
        QList<qint64> times;
        qsizetype end = 0;
        auto matches = stamp.globalMatch(line);
        while (matches.hasNext()) {
            const auto match = matches.next();
            if (match.capturedStart() != end)
                break; // A time inside the words belongs to a single word.
            const auto fraction = match.captured(3);
            times.append(match.captured(1).toLongLong() * 60000 + match.captured(2).toLongLong() * 1000
                         + (fraction.isEmpty() ? 0 : qRound64(fraction.toLongLong() * 1000 / std::pow(10.0, fraction.size()))));
            end = match.capturedEnd();
        }
        static const QRegularExpression inner(QStringLiteral(R"(<\d{1,3}:\d{1,2}[.:]?\d*>)"));
        const auto words = line.mid(end).remove(inner).simplified();
        for (const auto at : std::as_const(times))
            rows.append({at, words});
        if (rows.size() > 2000)
            break;
    }
    std::stable_sort(rows.begin(), rows.end(), [](const auto &a, const auto &b) { return a.first < b.first; });
    QVariantList result;
    for (const auto &row : std::as_const(rows))
        result.append(QVariantMap{{"at", row.first}, {"text", row.second}});
    return result;
}

QVariantList Lyrics::plain(const QString &words)
{
    QVariantList result;
    const auto lines = words.trimmed().split(u'\n');
    for (const auto &line : lines) {
        if (result.size() >= 1000)
            break;
        result.append(QVariantMap{{"at", -1}, {"text", line.simplified()}});
    }
    return result;
}

QPair<QString, QString> Lyrics::bare(const QString &title, const QString &artist)
{
    static const QRegularExpression remark(QStringLiteral(
        R"(\s*[\(\[][^\)\]]*(?:official|video|audio|lyrics?|visuali[sz]er|remaster(?:ed)?|\bhd\b|\b4k\b|klip|s[oö]zleri|\bmv\b)[^\)\]]*[\)\]])"),
        QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption);
    static const QRegularExpression channel(QStringLiteral(R"(\s*(?:- Topic|VEVO)$)"), QRegularExpression::CaseInsensitiveOption);
    auto song = title;
    song.remove(remark);
    song = song.section(QStringLiteral(" | "), 0, 0).simplified();
    auto who = artist;
    who.remove(channel);
    who = who.simplified();
    // "Artist - Song", as videos are named. The uploader is then of no interest.
    static const QRegularExpression dash(QStringLiteral("\\s+[-–—]\\s+"));
    const auto split = dash.match(song);
    if (split.hasMatch() && !artist.contains(QStringLiteral("- Topic"), Qt::CaseInsensitive)) {
        const auto before = song.left(split.capturedStart()), after = song.mid(split.capturedEnd());
        static const QRegularExpression edition(QStringLiteral("^(?:\\d{4}\\s+)?(?:remaster|live|radio edit|single|mono|stereo|bonus|from )"),
                                                QRegularExpression::CaseInsensitiveOption);
        if (edition.match(after).hasMatch())
            song = before;
        else if (!before.isEmpty() && !after.isEmpty()) {
            who = before;
            song = after;
        }
    }
    return {song.isEmpty() ? title.simplified() : song, who};
}

QVariantMap Lyrics::pick(const QByteArray &answer, qint64 duration)
{
    const auto rows = QJsonDocument::fromJson(answer).array();
    QJsonObject timed, words;
    double nearest = std::numeric_limits<double>::max(), nearestWords = nearest;
    for (const auto &value : rows) {
        const auto row = value.toObject();
        const auto away = duration > 0 ? std::abs(row.value("duration").toDouble() - duration / 1000.0) : 0;
        // Times of another recording would run ahead or behind.
        if (away <= 4 && away < nearest && !row.value("syncedLyrics").toString().isEmpty()) {
            nearest = away;
            timed = row;
        }
        if (away < nearestWords && !row.value("plainLyrics").toString().isEmpty()) {
            nearestWords = away;
            words = row;
        }
    }
    if (!timed.isEmpty())
        return {{"timed", timed.value("syncedLyrics").toString()}};
    return words.isEmpty() ? QVariantMap() : QVariantMap{{"plain", words.value("plainLyrics").toString()}};
}

void Lyrics::show(const QVariantMap &found, const QString &otherwise)
{
    m_lines = parse(found.value("timed").toString());
    m_state = QStringLiteral("ready");
    if (m_lines.isEmpty()) {
        const auto words = found.value("plain").toString();
        m_lines = words.isEmpty() ? QVariantList() : plain(words);
        m_state = m_lines.isEmpty() ? otherwise : QStringLiteral("plain");
    }
    Q_EMIT changed();
}

void Lyrics::want(const QString &title, const QString &artist, qint64 duration)
{
    const auto [song, who] = bare(title, artist);
    const auto key = song.isEmpty() ? QString() : song.toCaseFolded() + u'\n' + who.toCaseFolded() + u'\n' + QString::number(duration / 5000);
    if (key == m_song && m_state != u"offline")
        return;
    m_song = key;
    if (key.isEmpty() || m_folder.isEmpty()) {
        show({}, {});
        return;
    }
    QFile kept(QDir(m_folder).filePath(QString::fromLatin1(QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Sha256).toHex().left(32)) + QStringLiteral(".json")));
    if (kept.open(QIODevice::ReadOnly)) {
        const auto found = QJsonDocument::fromJson(kept.read(512 * 1024)).object().toVariantMap();
        if (!found.isEmpty()) {
            show(found, QStringLiteral("none"));
            return;
        }
    }
    show({}, QStringLiteral("loading"));
    ask(key, song, who, duration);
}

void Lyrics::ask(const QString &key, const QString &title, const QString &artist, qint64 duration)
{
    QUrl address(QStringLiteral("https://lrclib.net/api/search"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("track_name"), QString::fromLatin1(QUrl::toPercentEncoding(title.left(200))));
    if (!artist.isEmpty())
        query.addQueryItem(QStringLiteral("artist_name"), QString::fromLatin1(QUrl::toPercentEncoding(artist.left(200))));
    address.setQuery(query.toString(QUrl::FullyEncoded), QUrl::StrictMode);
    QNetworkRequest request(address);
    request.setTransferTimeout(12000);
    request.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("desktop-lyrics"));
    auto *reply = m_network.get(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply, key, duration] {
        reply->deleteLater();
        const auto data = reply->read(4 * 1024 * 1024);
        const bool failed = reply->error() != QNetworkReply::NoError;
        const auto found = failed ? QVariantMap() : pick(data, duration);
        if (!found.isEmpty() && QDir().mkpath(m_folder)) {
            const QDir folder(m_folder);
            // The newest few hundred songs are plenty.
            const auto known = folder.entryInfoList({QStringLiteral("*.json")}, QDir::Files, QDir::Time);
            for (qsizetype i = 400; i < known.size(); ++i)
                QFile::remove(known.at(i).filePath());
            QSaveFile file(folder.filePath(QString::fromLatin1(QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Sha256).toHex().left(32)) + QStringLiteral(".json")));
            if (file.open(QIODevice::WriteOnly)) {
                file.write(QJsonDocument(QJsonObject::fromVariantMap(found)).toJson(QJsonDocument::Compact));
                file.commit();
            }
        }
        if (key == m_song)
            show(found, failed ? QStringLiteral("offline") : QStringLiteral("none"));
    });
}

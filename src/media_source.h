#pragma once

#include <QString>
#include <QVariant>
#include <QMap>
#include <QVariantList>
#include <optional>

// The track a seek refers to. The standard asks for an object path; Spotify sends plain text.
QString mediaTrackPath(const QVariant &id);

// The site a browser is playing from, as the name of a bundled mark, or nothing for other sites.
// The small picture YouTube keeps of a video; empty for every other address.
QUrl mediaPicture(const QString &address);
QString mediaBrand(const QString &address, const QString &title);

// Titles are whatever a page says, sometimes a whole post with line breaks. Every place here shows one line.
QString mediaLine(const QString &text);


// Exact session identity includes the unique responding DBus owner. A new
// process taking the same MPRIS well-known name is a different session.
QString mediaSessionId(const QString &service, const QString &owner);
QString mediaSessionOwner(const QString &id);
QString chooseMediaSession(const QMap<QString, QVariantMap> &players, const QString &explicitChoice, const QString &current);
// Returns selected state with artwork-only enrichment from an exact companion.
QVariantMap mediaWithLocalCover(const QMap<QString, QVariantMap> &players, const QString &selected);
QVariantList mediaSourceRows(const QMap<QString, QVariantMap> &players);
bool mediaCommandAllowed(const QVariantMap &media, const QString &command);
std::optional<qint64> mediaSeekTarget(const QVariantMap &media, qint64 requested);
